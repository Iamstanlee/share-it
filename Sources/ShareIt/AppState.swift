import AppKit
import ServiceManagement
import SwiftUI
import UserNotifications

struct SharedItem: Identifiable, Equatable {
    let id: String
    var name: String
    var url: URL?               // nil while a folder is being zipped
    let sourceURL: URL
    var size: Int64
    var downloads = 0
    var isTemporary = false     // zip we created; delete on removal

    var isPreparing: Bool { url == nil }
}

struct ReceivedItem: Identifiable, Equatable {
    enum Status: Equatable { case receiving, done, failed }
    let id: UUID
    var name: String
    var size: Int64
    var received: Int64 = 0
    var status: Status = .receiving
    var url: URL?
    var device: String
    var date = Date()
    let startedAt = Date()

    var progress: Double { size > 0 ? min(1, Double(received) / Double(size)) : (status == .done ? 1 : 0) }
}

struct Device: Equatable {
    let host: String
    var name: String
    var lastSeen: Date
}

enum ServerStatus: Equatable {
    case starting, running, paused, noNetwork, failed(String)
}

enum Tab: String, CaseIterable { case send = "Send", received = "Received" }

@MainActor
final class AppState: ObservableObject {
    @Published var shared: [SharedItem] = []
    @Published var received: [ReceivedItem] = []
    @Published var status: ServerStatus = .starting
    @Published var devices: [String: Device] = [:]
    @Published var tab: Tab = .send
    @Published var ip: String?
    @Published var port: UInt16?
    @Published var token: String
    @Published var saveFolder: URL
    @Published var launchAtLogin = false

    private let server = FileServer()
    private var timer: Timer?
    private let hostName = Host.current().localizedName ?? "Mac"
    private lazy var tempDir: URL = {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ShareIt", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    init() {
        let defaults = UserDefaults.standard
        if let path = defaults.string(forKey: "saveFolder") {
            saveFolder = URL(fileURLWithPath: path, isDirectory: true)
        } else {
            saveFolder = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("ShareIt", isDirectory: true)
        }
        token = defaults.string(forKey: "token") ?? Self.makeToken()
        defaults.set(token, forKey: "token")

        server.hostName = hostName
        server.token = token
        server.saveFolder = saveFolder
        server.onEvent = { [weak self] event in
            MainActor.assumeIsolated { self?.handle(event) }
        }
        ip = NetworkInfo.localIPv4()
        server.start()

        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }

        if #available(macOS 13.0, *) { launchAtLogin = SMAppService.mainApp.status == .enabled }
        if Bundle.main.bundleIdentifier != nil {
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        }
    }

    // MARK: Derived

    var shareURL: URL? {
        guard let ip, let port, status == .running else { return nil }
        return URL(string: "http://\(ip):\(port)/?k=\(token)")
    }

    var displayAddress: String {
        guard let ip, let port else { return "—" }
        return "\(ip):\(port)"
    }

    var connectedDevice: Device? {
        devices.values.max(by: { $0.lastSeen < $1.lastSeen })
    }

    var isTransferring: Bool { received.contains { $0.status == .receiving } }

    // MARK: Server events

    private func handle(_ event: ServerEvent) {
        switch event {
        case .ready(let p):
            port = p
            status = ip == nil ? .noNetwork : .running
        case .failed(let message):
            status = .failed(message)
        case .heartbeat(let host, let name):
            if devices[host] == nil {
                withAnimation(Theme.spring) { devices[host] = Device(host: host, name: name, lastSeen: Date()) }
            } else {
                devices[host]?.lastSeen = Date()
                if devices[host]?.name != name { withAnimation(Theme.spring) { devices[host]?.name = name } }
            }
        case .uploadStarted(let id, let name, let size, let host):
            let device = devices[host]?.name ?? "Phone"
            withAnimation(Theme.spring) {
                received.insert(ReceivedItem(id: id, name: name, size: size, device: device), at: 0)
                if tab != .received { tab = .received }
            }
        case .uploadProgress(let id, let bytes):
            if let i = received.firstIndex(where: { $0.id == id }) { received[i].received = bytes }
        case .uploadFinished(let id, let url):
            guard let i = received.firstIndex(where: { $0.id == id }) else { return }
            withAnimation(Theme.spring) {
                received[i].received = received[i].size
                received[i].status = .done
                received[i].url = url
                received[i].name = url.lastPathComponent
                received[i].date = Date()
            }
            notifyReceived(received[i])
        case .uploadFailed(let id):
            guard let i = received.firstIndex(where: { $0.id == id }) else { return }
            withAnimation(Theme.spring) { received[i].status = .failed }
        case .downloadFinished(let fileID):
            if let i = shared.firstIndex(where: { $0.id == fileID }) {
                withAnimation(Theme.spring) { shared[i].downloads += 1 }
            }
        }
    }

    private func tick() {
        // Forget phones that stopped polling.
        let stale = devices.filter { Date().timeIntervalSince($0.value.lastSeen) > 7 }.map(\.key)
        if !stale.isEmpty { withAnimation(Theme.spring) { stale.forEach { devices.removeValue(forKey: $0) } } }

        // Follow network changes.
        let newIP = NetworkInfo.localIPv4()
        if newIP != ip {
            withAnimation(Theme.spring) {
                ip = newIP
                if status == .running || status == .noNetwork { status = newIP == nil ? .noNetwork : .running }
            }
        }
    }

    // MARK: Sharing (Mac -> phone)

    func share(_ urls: [URL]) {
        for url in urls {
            let resolved = url.resolvingSymlinksInPath()
            guard !shared.contains(where: { $0.sourceURL == resolved }) else { continue }
            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: resolved.path, isDirectory: &isDir) else { continue }
            let id = Self.makeToken(length: 10)

            if isDir.boolValue {
                let item = SharedItem(id: id, name: resolved.lastPathComponent + ".zip", url: nil,
                                      sourceURL: resolved, size: 0, isTemporary: true)
                withAnimation(Theme.spring) { shared.insert(item, at: 0) }
                zip(folder: resolved, id: id)
            } else {
                let size = FileServer.fileSize(resolved) ?? 0
                let item = SharedItem(id: id, name: resolved.lastPathComponent, url: resolved,
                                      sourceURL: resolved, size: size)
                withAnimation(Theme.spring) { shared.insert(item, at: 0) }
            }
        }
        withAnimation(Theme.spring) { tab = .send }
        syncServerFiles()
    }

    private func zip(folder: URL, id: String) {
        let dest = tempDir.appendingPathComponent("\(id)-\(folder.lastPathComponent).zip")
        Task.detached(priority: .userInitiated) {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
            p.arguments = ["-c", "-k", "--sequesterRsrc", "--keepParent", folder.path, dest.path]
            let ok = (try? p.run()) != nil && { p.waitUntilExit(); return p.terminationStatus == 0 }()
            await MainActor.run { [weak self] in
                guard let self, let i = self.shared.firstIndex(where: { $0.id == id }) else {
                    try? FileManager.default.removeItem(at: dest); return
                }
                withAnimation(Theme.spring) {
                    if ok {
                        self.shared[i].url = dest
                        self.shared[i].size = FileServer.fileSize(dest) ?? 0
                    } else {
                        self.shared.remove(at: i)
                    }
                }
                self.syncServerFiles()
            }
        }
    }

    func unshare(_ item: SharedItem) {
        withAnimation(Theme.spring) { shared.removeAll { $0.id == item.id } }
        if item.isTemporary, let url = item.url { try? FileManager.default.removeItem(at: url) }
        syncServerFiles()
    }

    func unshareAll() {
        shared.filter(\.isTemporary).compactMap(\.url).forEach { try? FileManager.default.removeItem(at: $0) }
        withAnimation(Theme.spring) { shared.removeAll() }
        syncServerFiles()
    }

    private func syncServerFiles() {
        server.files = shared.compactMap { item in
            item.url.map { ServedFile(id: item.id, name: item.name, url: $0) }
        }
    }

    func browseFiles() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.prompt = "Share"
        panel.message = "Choose files or folders to share with your phone"
        NSApp.activate(ignoringOtherApps: true)
        panel.begin { [weak self] response in
            guard response == .OK else { return }
            let urls = panel.urls
            MainActor.assumeIsolated { self?.share(urls) }
        }
    }

    // MARK: Received

    func open(_ item: ReceivedItem) {
        guard let url = item.url else { return }
        NSWorkspace.shared.open(url)
    }

    func reveal(_ item: ReceivedItem) {
        guard let url = item.url else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func clearReceived() {
        withAnimation(Theme.spring) { received.removeAll { $0.status != .receiving } }
    }

    func dismiss(_ item: ReceivedItem) {
        withAnimation(Theme.spring) { received.removeAll { $0.id == item.id } }
    }

    private func notifyReceived(_ item: ReceivedItem) {
        guard Bundle.main.bundleIdentifier != nil else { return }
        let content = UNMutableNotificationContent()
        content.title = "Received from \(item.device)"
        content.body = "\(item.name) · \(Fmt.size(item.size))"
        content.sound = .default
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: item.id.uuidString, content: content, trigger: nil))
    }

    // MARK: Settings

    func openSaveFolder() {
        try? FileManager.default.createDirectory(at: saveFolder, withIntermediateDirectories: true)
        NSWorkspace.shared.open(saveFolder)
    }

    func chooseSaveFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Use Folder"
        panel.message = "Where should files from your phone be saved?"
        panel.directoryURL = saveFolder
        NSApp.activate(ignoringOtherApps: true)
        panel.begin { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            MainActor.assumeIsolated {
                guard let self else { return }
                self.saveFolder = url
                self.server.saveFolder = url
                UserDefaults.standard.set(url.path, forKey: "saveFolder")
            }
        }
    }

    func resetLink() {
        token = Self.makeToken()
        UserDefaults.standard.set(token, forKey: "token")
        server.token = token
        server.dropConnections()
        withAnimation(Theme.spring) { devices.removeAll() }
    }

    func restart() {
        server.stop()
        status = .starting
        server.start()
    }

    func togglePaused() {
        if status == .paused {
            status = .starting
            server.start()
        } else {
            server.stop()
            withAnimation(Theme.spring) {
                status = .paused
                port = nil
                devices.removeAll()
            }
        }
    }

    func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("ShareIt: launch at login failed: \(error)")
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    func copyLink() {
        guard let url = shareURL else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(url.absoluteString, forType: .string)
    }

    func cleanup() {
        server.stop()
        try? FileManager.default.removeItem(at: tempDir)
    }

    static func makeToken(length: Int = 8) -> String {
        let alphabet = Array("abcdefghjkmnpqrstuvwxyz23456789")
        return String((0..<length).map { _ in alphabet.randomElement()! })
    }
}
