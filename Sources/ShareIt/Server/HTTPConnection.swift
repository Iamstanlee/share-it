import Foundation
import Network

struct HTTPRequest {
    let method: String
    let path: String
    let query: [String: String]
    let headers: [String: String]   // keys lowercased
    let remoteHost: String

    var userAgent: String { headers["user-agent"] ?? "" }
}

/// One HTTP/1.1 exchange over a single TCP connection (always `Connection: close`).
/// All callbacks run on the server queue.
final class HTTPConnection {
    private let conn: NWConnection
    private let queue: DispatchQueue
    private var buffer = Data()
    private var closed = false

    var onRequest: ((HTTPRequest, HTTPConnection, Data) -> Void)?
    var onClose: ((HTTPConnection) -> Void)?
    /// Called once if the connection dies while a response is still streaming.
    private var onAbort: (() -> Void)?

    init(_ conn: NWConnection, queue: DispatchQueue) {
        self.conn = conn
        self.queue = queue
    }

    var remoteHost: String {
        if case let .hostPort(host, _) = conn.endpoint {
            var s = "\(host)"
            if let pct = s.firstIndex(of: "%") { s = String(s[..<pct]) }
            if s.hasPrefix("::ffff:") { s = String(s.dropFirst(7)) }
            return s
        }
        return "unknown"
    }

    func start() {
        conn.stateUpdateHandler = { [weak self] state in
            switch state {
            case .failed, .cancelled: self?.didClose()
            default: break
            }
        }
        conn.start(queue: queue)
        readHead()
    }

    // MARK: - Reading

    private func readHead() {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            if let data { self.buffer.append(data) }

            if let range = self.buffer.range(of: Data("\r\n\r\n".utf8)) {
                let head = Data(self.buffer[self.buffer.startIndex..<range.lowerBound])
                let rest = Data(self.buffer[range.upperBound...])
                self.buffer = Data()
                guard let request = self.parse(head) else {
                    self.respond(status: 400, body: Data("Bad Request".utf8), contentType: "text/plain")
                    return
                }
                if request.headers["expect"]?.lowercased() == "100-continue" {
                    self.conn.send(content: Data("HTTP/1.1 100 Continue\r\n\r\n".utf8), completion: .contentProcessed { _ in })
                }
                self.onRequest?(request, self, rest)
                return
            }
            if self.buffer.count > 64 * 1024 || isComplete || error != nil {
                self.close()
                return
            }
            self.readHead()
        }
    }

    private func parse(_ head: Data) -> HTTPRequest? {
        guard let text = String(data: head, encoding: .utf8) ?? String(data: head, encoding: .isoLatin1) else { return nil }
        let lines = text.components(separatedBy: "\r\n")
        guard let first = lines.first else { return nil }
        let parts = first.split(separator: " ", omittingEmptySubsequences: true)
        guard parts.count >= 2 else { return nil }

        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let key = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            headers[key] = value
        }

        let target = String(parts[1])
        let comps = URLComponents(string: "http://local" + target)
        var query: [String: String] = [:]
        for item in comps?.queryItems ?? [] { query[item.name] = item.value ?? "" }

        return HTTPRequest(
            method: String(parts[0]).uppercased(),
            path: comps?.percentEncodedPath.removingPercentEncoding ?? target,
            query: query,
            headers: headers,
            remoteHost: remoteHost
        )
    }

    /// Streams exactly `length` body bytes to `onChunk` without buffering the whole body.
    func receiveBody(length: Int64,
                     initial: Data,
                     onChunk: @escaping (Data) -> Bool,
                     completion: @escaping (Bool) -> Void) {
        var remaining = length

        if !initial.isEmpty && remaining > 0 {
            let take = Data(initial.prefix(Int(min(Int64(initial.count), remaining))))
            guard onChunk(take) else { completion(false); return }
            remaining -= Int64(take.count)
        }

        func next() {
            if remaining <= 0 { completion(true); return }
            let max = Int(min(remaining, 1 << 20))
            conn.receive(minimumIncompleteLength: 1, maximumLength: max) { data, _, isComplete, error in
                if let data, !data.isEmpty {
                    guard onChunk(data) else { completion(false); return }
                    remaining -= Int64(data.count)
                }
                if remaining <= 0 { completion(true); return }
                if error != nil || isComplete { completion(false); return }
                next()
            }
        }
        next()
    }

    // MARK: - Writing

    private func headerBlock(status: Int, headers: [(String, String)]) -> Data {
        var s = "HTTP/1.1 \(status) \(Self.reason(status))\r\n"
        for (k, v) in headers { s += "\(k): \(v)\r\n" }
        s += "Connection: close\r\n\r\n"
        return Data(s.utf8)
    }

    func respond(status: Int, body: Data, contentType: String, cacheable: Bool = false,
                 extraHeaders: [(String, String)] = []) {
        var headers: [(String, String)] = [
            ("Content-Type", contentType),
            ("Content-Length", "\(body.count)"),
            ("Cache-Control", cacheable ? "public, max-age=86400" : "no-store"),
        ]
        headers += extraHeaders
        var payload = headerBlock(status: status, headers: headers)
        payload.append(body)
        conn.send(content: payload, completion: .contentProcessed { [weak self] _ in self?.close() })
    }

    func respondJSON(status: Int = 200, _ object: Any) {
        let data = (try? JSONSerialization.data(withJSONObject: object)) ?? Data("{}".utf8)
        respond(status: status, body: data, contentType: "application/json; charset=utf-8")
    }

    func respondHeadOnly(status: Int, headers: [(String, String)]) {
        conn.send(content: headerBlock(status: status, headers: headers),
                  completion: .contentProcessed { [weak self] _ in self?.close() })
    }

    /// Sends headers followed by a byte range of a file, in chunks, honouring TCP back-pressure.
    func sendFile(_ url: URL,
                  status: Int,
                  headers: [(String, String)],
                  offset: Int64,
                  length: Int64,
                  completion: @escaping (Bool) -> Void) {
        guard let handle = try? FileHandle(forReadingFrom: url) else {
            respond(status: 404, body: Data("Not found".utf8), contentType: "text/plain")
            completion(false)
            return
        }
        do { try handle.seek(toOffset: UInt64(offset)) } catch {
            try? handle.close()
            respond(status: 500, body: Data(), contentType: "text/plain")
            completion(false)
            return
        }

        var remaining = length
        var finished = false
        let finish: (Bool) -> Void = { [weak self] ok in
            guard !finished else { return }
            finished = true
            self?.onAbort = nil
            try? handle.close()
            completion(ok)
            self?.close()
        }
        onAbort = { finish(false) }

        // Notice the client hanging up mid-transfer (otherwise sends can sit in the buffer indefinitely).
        conn.receive(minimumIncompleteLength: 1, maximumLength: 1) { [weak self] _, _, isComplete, error in
            if isComplete || error != nil {
                finish(false)
                self?.conn.forceCancel()
            }
        }

        func pump() {
            if remaining <= 0 { finish(true); return }
            let n = Int(min(Int64(256 * 1024), remaining))
            guard let chunk = try? handle.read(upToCount: n), !chunk.isEmpty else { finish(false); return }
            remaining -= Int64(chunk.count)
            conn.send(content: chunk, completion: .contentProcessed { error in
                if error != nil { finish(false) } else { pump() }
            })
        }

        conn.send(content: headerBlock(status: status, headers: headers), completion: .contentProcessed { error in
            if error != nil { finish(false) } else { pump() }
        })
    }

    func close() {
        guard !closed else { return }
        closed = true
        conn.cancel()   // graceful for TCP: flushes and sends FIN
    }

    private func didClose() {
        closed = true
        let abort = onAbort
        onAbort = nil
        abort?()
        onClose?(self)
        onClose = nil
        onRequest = nil
    }

    private static func reason(_ status: Int) -> String {
        switch status {
        case 200: return "OK"
        case 204: return "No Content"
        case 206: return "Partial Content"
        case 400: return "Bad Request"
        case 401: return "Unauthorized"
        case 404: return "Not Found"
        case 405: return "Method Not Allowed"
        case 411: return "Length Required"
        case 416: return "Range Not Satisfiable"
        default: return status < 400 ? "OK" : "Error"
        }
    }
}
