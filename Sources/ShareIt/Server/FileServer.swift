import Foundation
import Network
import UniformTypeIdentifiers

/// Events delivered on the main queue.
enum ServerEvent {
    case ready(port: UInt16)
    case failed(String)
    case heartbeat(host: String, name: String)
    case uploadStarted(id: UUID, name: String, size: Int64, host: String)
    case uploadProgress(id: UUID, received: Int64)
    case uploadFinished(id: UUID, url: URL)
    case uploadFailed(id: UUID)
    case downloadFinished(fileID: String)
}

struct ServedFile {
    let id: String
    let name: String
    let url: URL
}

/// A tiny LAN file server: a web page for the phone, a JSON state endpoint,
/// streaming uploads to disk and range-capable downloads.
final class FileServer {
    static let preferredPort: UInt16 = 8642

    private let queue = DispatchQueue(label: "app.shareit.server", qos: .userInitiated)
    private var listener: NWListener?
    private var connections: [ObjectIdentifier: HTTPConnection] = [:]

    private let lock = NSLock()
    private var _files: [ServedFile] = []
    private var _token = ""
    private var _saveFolder: URL = FileManager.default.homeDirectoryForCurrentUser
    private var _hostName = "Mac"

    var onEvent: ((ServerEvent) -> Void)?

    // MARK: Thread-safe configuration

    var files: [ServedFile] {
        get { lock.sync { _files } }
        set { lock.sync { _files = newValue } }
    }
    var token: String {
        get { lock.sync { _token } }
        set { lock.sync { _token = newValue } }
    }
    var saveFolder: URL {
        get { lock.sync { _saveFolder } }
        set { lock.sync { _saveFolder = newValue } }
    }
    var hostName: String {
        get { lock.sync { _hostName } }
        set { lock.sync { _hostName = newValue } }
    }

    // MARK: Lifecycle

    func start() {
        queue.async { self.startListener(port: Self.preferredPort, allowFallback: true) }
    }

    func stop() {
        queue.async {
            self.listener?.cancel()
            self.listener = nil
            self.connections.values.forEach { $0.close() }
            self.connections.removeAll()
        }
    }

    /// Drops all open connections (e.g. after the access link was reset).
    func dropConnections() {
        queue.async {
            self.connections.values.forEach { $0.close() }
        }
    }

    private func startListener(port: UInt16, allowFallback: Bool) {
        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true
        params.includePeerToPeer = false

        let listener: NWListener
        do {
            if let p = NWEndpoint.Port(rawValue: port), port != 0 {
                listener = try NWListener(using: params, on: p)
            } else {
                listener = try NWListener(using: params)
            }
        } catch {
            if allowFallback { startListener(port: 0, allowFallback: false) }
            else { emit(.failed(error.localizedDescription)) }
            return
        }

        listener.stateUpdateHandler = { [weak self, weak listener] state in
            guard let self else { return }
            switch state {
            case .ready:
                if let port = listener?.port?.rawValue { self.emit(.ready(port: port)) }
            case .failed(let error):
                listener?.cancel()
                if self.listener === listener { self.listener = nil }
                if allowFallback { self.startListener(port: 0, allowFallback: false) }
                else { self.emit(.failed(error.localizedDescription)) }
            default:
                break
            }
        }
        // Advertise over Bonjour so the Android app can find the Mac again when its IP or port changes.
        listener.service = NWListener.Service(name: hostName, type: "_shareit._tcp")
        listener.newConnectionHandler = { [weak self] nw in self?.accept(nw) }
        self.listener = listener
        listener.start(queue: queue)
    }

    private func accept(_ nw: NWConnection) {
        let connection = HTTPConnection(nw, queue: queue)
        let key = ObjectIdentifier(connection)
        connections[key] = connection
        connection.onClose = { [weak self] _ in self?.connections.removeValue(forKey: key) }
        connection.onRequest = { [weak self] req, conn, body in self?.route(req, conn, body) }
        connection.start()
    }

    // MARK: Device names (accessed on `queue`)

    private var reverseNames: [String: String] = [:]   // "" = looked up, nothing useful
    private var lookupsInFlight: Set<String> = []

    /// Best display name for a phone, plus whether it is only a generic fallback.
    private func deviceName(host: String, userAgent: String, provided: String?) -> (name: String, generic: Bool) {
        if let name = DeviceNaming.cleanProvided(provided) { return (name, false) }
        if let model = DeviceNaming.model(fromUserAgent: userAgent) { return (model, false) }
        if let name = reverseNames[host], !name.isEmpty { return (name, false) }
        if reverseNames[host] == nil && !lookupsInFlight.contains(host) {
            lookupsInFlight.insert(host)
            DispatchQueue.global(qos: .utility).async {
                let name = DeviceNaming.reverseLookup(host) ?? ""
                self.queue.async {
                    self.lookupsInFlight.remove(host)
                    self.reverseNames[host] = name
                }
            }
        }
        return (DeviceNaming.generic(fromUserAgent: userAgent), true)
    }

    // MARK: Download tracking per phone (accessed on `queue`)

    private var downloadedBy: [String: Set<String>] = [:]   // file id -> hosts that received the whole file
    private var activeDownloads: [String: Int] = [:]         // "id|host" -> open transfers

    // MARK: Thumbnails (accessed on `queue`)

    private var thumbCache: [String: Data] = [:]
    private var thumbMisses: Set<String> = []

    private func handleThumb(_ req: HTTPRequest, _ c: HTTPConnection) {
        let id = String(req.path.dropFirst("/api/thumb/".count))
        guard let file = files.first(where: { $0.id == id }) else {
            c.respondJSON(status: 404, ["error": "not found"]); return
        }
        if let data = thumbCache[id] {
            c.respond(status: 200, body: data, contentType: "image/jpeg", cacheable: true); return
        }
        if thumbMisses.contains(id) {
            c.respond(status: 404, body: Data(), contentType: "text/plain"); return
        }
        Thumbnailer.jpeg(for: file.url) { [weak self] data in
            guard let self else { return }
            self.queue.async {
                if let data {
                    if self.thumbCache.count > 200 { self.thumbCache.removeAll() }
                    self.thumbCache[id] = data
                    c.respond(status: 200, body: data, contentType: "image/jpeg", cacheable: true)
                } else {
                    self.thumbMisses.insert(id)
                    c.respond(status: 404, body: Data(), contentType: "text/plain")
                }
            }
        }
    }

    // MARK: Static assets

    private lazy var iconPNG = AppIcon.png(pixels: 256, inset: 0)
    private lazy var faviconPNG = AppIcon.png(pixels: 64, inset: 0)
    private lazy var rubikFont: Data? = {
        let candidates = [
            Bundle.main.url(forResource: "Rubik", withExtension: "woff2"),
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("Resources/Rubik.woff2"),
        ]
        return candidates.compactMap { $0 }.lazy.compactMap { try? Data(contentsOf: $0) }.first
    }()

    private func emit(_ event: ServerEvent) {
        DispatchQueue.main.async { self.onEvent?(event) }
    }

    // MARK: Routing

    private func route(_ req: HTTPRequest, _ c: HTTPConnection, _ initialBody: Data) {
        switch (req.method, req.path) {
        case ("GET", "/"), ("GET", "/index.html"):
            c.respond(status: 200, body: Data(WebPage.html(hostName: hostName).utf8),
                      contentType: "text/html; charset=utf-8")
            return
        case ("GET", "/icon.png"), ("GET", "/apple-touch-icon.png"):
            c.respond(status: 200, body: iconPNG, contentType: "image/png", cacheable: true)
            return
        case ("GET", "/favicon.png"), ("GET", "/favicon.ico"):
            c.respond(status: 200, body: faviconPNG, contentType: "image/png", cacheable: true)
            return
        case ("GET", "/font/rubik.woff2"):
            if let font = rubikFont {
                c.respond(status: 200, body: font, contentType: "font/woff2", cacheable: true)
            } else {
                c.respond(status: 404, body: Data(), contentType: "text/plain")
            }
            return
        default:
            break
        }

        guard req.path.hasPrefix("/api/") else {
            c.respond(status: 404, body: Data("Not found".utf8), contentType: "text/plain")
            return
        }
        guard let key = req.query["k"], !key.isEmpty, key == token else {
            c.respondJSON(status: 401, ["error": "unauthorized"])
            return
        }

        switch (req.method, req.path) {
        case ("GET", "/api/state"):
            let device = deviceName(host: req.remoteHost, userAgent: req.userAgent, provided: req.query["n"])
            emit(.heartbeat(host: req.remoteHost, name: device.name))
            let list: [[String: Any]] = files.compactMap { f in
                guard let size = Self.fileSize(f.url) else { return nil }
                let host = req.remoteHost
                return ["id": f.id, "name": f.name, "size": size,
                        "downloaded": self.downloadedBy[f.id]?.contains(host) ?? false,
                        "downloading": (self.activeDownloads["\(f.id)|\(host)"] ?? 0) > 0]
            }
            c.respondJSON(["host": hostName, "files": list, "you": device.name, "generic": device.generic])

        case ("POST", "/api/upload"), ("PUT", "/api/upload"):
            handleUpload(req, c, initialBody)

        case ("GET", _) where req.path.hasPrefix("/api/thumb/"):
            handleThumb(req, c)

        case ("GET", _) where req.path.hasPrefix("/api/file/"),
             ("HEAD", _) where req.path.hasPrefix("/api/file/"):
            handleDownload(req, c)

        default:
            c.respondJSON(status: 404, ["error": "not found"])
        }
    }

    // MARK: Upload (phone -> Mac)

    private func handleUpload(_ req: HTTPRequest, _ c: HTTPConnection, _ initialBody: Data) {
        guard let lengthString = req.headers["content-length"], let length = Int64(lengthString), length >= 0 else {
            c.respondJSON(status: 411, ["error": "length required"])
            return
        }
        let name = Self.sanitize(req.query["name"] ?? "file")
        let folder = saveFolder
        let fm = FileManager.default

        do { try fm.createDirectory(at: folder, withIntermediateDirectories: true) } catch {
            c.respondJSON(status: 500, ["error": "cannot create folder"])
            return
        }
        let partURL = folder.appendingPathComponent(".\(UUID().uuidString).shareit-part")
        guard fm.createFile(atPath: partURL.path, contents: nil),
              let handle = try? FileHandle(forWritingTo: partURL) else {
            c.respondJSON(status: 500, ["error": "cannot write file"])
            return
        }

        let id = UUID()
        emit(.uploadStarted(id: id, name: name, size: length, host: req.remoteHost))

        var received: Int64 = 0
        var lastReport = Date.distantPast

        c.receiveBody(length: length, initial: initialBody, onChunk: { [weak self] chunk in
            do { try handle.write(contentsOf: chunk) } catch { return false }
            received += Int64(chunk.count)
            let now = Date()
            if now.timeIntervalSince(lastReport) > 0.08 {
                lastReport = now
                self?.emit(.uploadProgress(id: id, received: received))
            }
            return true
        }, completion: { [weak self] ok in
            try? handle.close()
            guard let self else { return }
            if ok {
                let dest = Self.uniqueURL(in: folder, name: name)
                do {
                    try fm.moveItem(at: partURL, to: dest)
                    self.emit(.uploadFinished(id: id, url: dest))
                    c.respondJSON(["ok": true, "name": dest.lastPathComponent])
                } catch {
                    try? fm.removeItem(at: partURL)
                    self.emit(.uploadFailed(id: id))
                    c.respondJSON(status: 500, ["error": "save failed"])
                }
            } else {
                try? fm.removeItem(at: partURL)
                self.emit(.uploadFailed(id: id))
                c.close()
            }
        })
    }

    // MARK: Download (Mac -> phone)

    private func handleDownload(_ req: HTTPRequest, _ c: HTTPConnection) {
        let id = String(req.path.dropFirst("/api/file/".count))
        guard let file = files.first(where: { $0.id == id }), let total = Self.fileSize(file.url) else {
            c.respondJSON(status: 404, ["error": "not found"])
            return
        }

        var start: Int64 = 0
        var end: Int64 = total - 1
        var status = 200

        if let range = req.headers["range"], total > 0, let parsed = Self.parseRange(range, total: total) {
            guard parsed.start <= parsed.end, parsed.start < total else {
                c.respondHeadOnly(status: 416, headers: [("Content-Range", "bytes */\(total)")])
                return
            }
            start = parsed.start
            end = min(parsed.end, total - 1)
            status = 206
        }
        let length = max(0, end - start + 1)

        let mime = UTType(filenameExtension: file.url.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
        var headers: [(String, String)] = [
            ("Content-Type", mime),
            ("Content-Length", "\(length)"),
            ("Accept-Ranges", "bytes"),
            ("Cache-Control", "no-store"),
            ("Content-Disposition", Self.contentDisposition(file.name)),
        ]
        if status == 206 { headers.append(("Content-Range", "bytes \(start)-\(end)/\(total)")) }

        if req.method == "HEAD" {
            c.respondHeadOnly(status: status, headers: headers)
            return
        }

        let host = req.remoteHost
        let activeKey = "\(id)|\(host)"
        activeDownloads[activeKey, default: 0] += 1
        c.sendFile(file.url, status: status, headers: headers, offset: start, length: length) { [weak self] ok in
            guard let self else { return }
            let left = (self.activeDownloads[activeKey] ?? 1) - 1
            self.activeDownloads[activeKey] = left > 0 ? left : nil
            if ok && (total == 0 || end == total - 1) {
                self.downloadedBy[id, default: []].insert(host)
                self.emit(.downloadFinished(fileID: id))
            }
        }
    }

    // MARK: Helpers

    static func fileSize(_ url: URL) -> Int64? {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              (attrs[.type] as? FileAttributeType) == .typeRegular,
              let size = attrs[.size] as? NSNumber else { return nil }
        return size.int64Value
    }

    static func sanitize(_ raw: String) -> String {
        var name = raw.components(separatedBy: CharacterSet(charactersIn: "/\\:\0")).joined(separator: "-")
        name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        while name.hasPrefix(".") { name.removeFirst() }
        if name.isEmpty { name = "file" }
        if name.utf8.count > 240 { name = String(name.prefix(200)) }
        return name
    }

    static func uniqueURL(in folder: URL, name: String) -> URL {
        let fm = FileManager.default
        var candidate = folder.appendingPathComponent(name)
        guard fm.fileExists(atPath: candidate.path) else { return candidate }
        let base = (name as NSString).deletingPathExtension
        let ext = (name as NSString).pathExtension
        var i = 2
        repeat {
            let n = ext.isEmpty ? "\(base) \(i)" : "\(base) \(i).\(ext)"
            candidate = folder.appendingPathComponent(n)
            i += 1
        } while fm.fileExists(atPath: candidate.path)
        return candidate
    }

    static func parseRange(_ header: String, total: Int64) -> (start: Int64, end: Int64)? {
        guard header.hasPrefix("bytes=") else { return nil }
        let spec = header.dropFirst(6).split(separator: ",").first.map(String.init) ?? ""
        let parts = spec.split(separator: "-", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count == 2 else { return nil }
        if parts[0].isEmpty, let suffix = Int64(parts[1]) {          // bytes=-500
            return (max(0, total - suffix), total - 1)
        }
        guard let s = Int64(parts[0]) else { return nil }
        let e = Int64(parts[1]) ?? (total - 1)                        // bytes=500-
        return (s, e)
    }

    static func contentDisposition(_ name: String) -> String {
        let ascii = String(name.unicodeScalars.map { $0.isASCII && $0 != "\"" && $0.value >= 0x20 ? Character($0) : "_" })
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
        let encoded = name.addingPercentEncoding(withAllowedCharacters: allowed) ?? ascii
        return "attachment; filename=\"\(ascii)\"; filename*=UTF-8''\(encoded)"
    }
}

private extension NSLock {
    func sync<T>(_ body: () -> T) -> T {
        lock(); defer { unlock() }
        return body()
    }
}
