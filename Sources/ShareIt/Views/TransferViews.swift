import SwiftUI
import UniformTypeIdentifiers

// MARK: - Send tab

struct SendView: View {
    @EnvironmentObject var state: AppState
    var dropTargeted: Bool

    var body: some View {
        VStack(spacing: 10) {
            DropZone(compact: !state.shared.isEmpty, highlighted: dropTargeted)

            if !state.shared.isEmpty {
                SectionHeader(title: "Available on phone", actionTitle: "Clear", action: state.unshareAll)
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 6) {
                        ForEach(state.shared) { item in
                            SharedRow(item: item)
                                .transition(.asymmetric(insertion: .move(edge: .top).combined(with: .opacity),
                                                        removal: .opacity.combined(with: .scale(scale: 0.96))))
                        }
                    }
                    .padding(.bottom, 4)
                }
            }
        }
        .animation(Theme.spring, value: state.shared.isEmpty)
    }
}

struct DropZone: View {
    @EnvironmentObject var state: AppState
    var compact: Bool
    var highlighted: Bool
    @State private var hovering = false

    var body: some View {
        Button(action: state.browseFiles) {
            Group {
                if compact {
                    HStack(spacing: 10) {
                        icon(size: 30)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Add more files")
                                .font(.ui(12.5, .medium)).foregroundColor(Theme.text)
                            Text("Drop here or click to browse")
                                .font(.ui(11)).foregroundColor(Theme.muted)
                        }
                        Spacer()
                        Image(systemName: "plus")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(Theme.muted)
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 52)
                } else {
                    VStack(spacing: 12) {
                        WavingLogo(size: 56)
                            .shadow(color: .black.opacity(0.35), radius: 8, y: 4)
                        VStack(spacing: 3) {
                            Text("Drop files to share")
                                .font(.ui(14, .medium)).foregroundColor(Theme.text)
                            Text("or click to browse — folders are zipped automatically")
                                .font(.ui(11.5)).foregroundColor(Theme.muted)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: 170)
                }
            }
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(highlighted || hovering ? Theme.surfaceHover : Theme.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(style: StrokeStyle(lineWidth: 1.2, dash: [5, 4]))
                    .foregroundColor(Color.white.opacity(highlighted ? 0.28 : 0.13))
            )
            .scaleEffect(highlighted ? 1.015 : 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hovering = h } }
        .animation(Theme.spring, value: highlighted)
    }

    private func icon(size: CGFloat) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.3, style: .continuous).fill(Theme.accent)
            Image(systemName: "arrow.up")
                .font(.system(size: size * 0.42, weight: .bold))
                .foregroundColor(.white)
                .offset(y: highlighted ? -2 : 0)
        }
        .frame(width: size, height: size)
    }
}

struct SharedRow: View {
    @EnvironmentObject var state: AppState
    let item: SharedItem

    var body: some View {
        FileRow(
            icon: FileIcon(url: item.sourceURL, preparing: item.isPreparing),
            title: item.name,
            subtitle: subtitle,
            subtitleColor: item.downloads > 0 ? Theme.ok : Theme.muted,
            progress: nil
        ) {
            RowAction(symbol: "xmark", help: "Stop sharing") { state.unshare(item) }
        }
        .contextMenu {
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([item.sourceURL]) }
            Button("Stop Sharing") { state.unshare(item) }
        }
    }

    private var subtitle: String {
        if item.isPreparing { return "Compressing folder…" }
        let size = Fmt.size(item.size)
        switch item.downloads {
        case 0: return "\(size) · Waiting for phone"
        case 1: return "\(size) · Downloaded"
        default: return "\(size) · Downloaded \(item.downloads)×"
        }
    }
}

// MARK: - Received tab

struct ReceivedView: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        if state.received.isEmpty {
            VStack(spacing: 12) {
                Spacer()
                ZStack {
                    Circle().fill(Theme.surface).frame(width: 64, height: 64)
                    Image(systemName: "tray.and.arrow.down")
                        .font(.system(size: 24, weight: .light))
                        .foregroundColor(Theme.accent)
                }
                VStack(spacing: 4) {
                    Text("Nothing received yet")
                        .font(.ui(13.5, .medium)).foregroundColor(Theme.text)
                    Text("Tap “Send to Mac” on your phone.\nFiles land in \(Fmt.prettyPath(state.saveFolder)).")
                        .font(.ui(11.5)).foregroundColor(Theme.muted)
                        .multilineTextAlignment(.center)
                }
                Spacer()
                Spacer()
            }
            .frame(maxWidth: .infinity)
        } else {
            VStack(spacing: 10) {
                SectionHeader(title: "From phone", actionTitle: "Clear", action: state.clearReceived)
                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 6) {
                        ForEach(state.received) { item in
                            ReceivedRow(item: item)
                                .transition(.asymmetric(insertion: .move(edge: .top).combined(with: .opacity),
                                                        removal: .opacity.combined(with: .scale(scale: 0.96))))
                        }
                    }
                    .padding(.bottom, 4)
                }
            }
        }
    }
}

struct ReceivedRow: View {
    @EnvironmentObject var state: AppState
    let item: ReceivedItem

    var body: some View {
        FileRow(
            icon: FileIcon(url: item.url, fallbackName: item.name, preparing: false),
            title: item.name,
            subtitle: subtitle,
            subtitleColor: item.status == .failed ? Theme.danger : Theme.muted,
            progress: item.status == .receiving ? item.progress : nil
        ) {
            switch item.status {
            case .done:
                RowAction(symbol: "magnifyingglass", help: "Show in Finder") { state.reveal(item) }
            case .failed:
                RowAction(symbol: "xmark", help: "Dismiss") { state.dismiss(item) }
            case .receiving:
                EmptyView()
            }
        }
        .onTapGesture(count: 2) { state.open(item) }
        .contextMenu {
            if item.status == .done {
                Button("Open") { state.open(item) }
                Button("Show in Finder") { state.reveal(item) }
                Divider()
            }
            Button("Remove from List") { state.dismiss(item) }
        }
    }

    private var subtitle: String {
        switch item.status {
        case .receiving:
            let elapsed = Date().timeIntervalSince(item.startedAt)
            let speed = elapsed > 0.5 ? " · \(Fmt.size(Int64(Double(item.received) / elapsed)))/s" : ""
            return "\(Int(item.progress * 100))% of \(Fmt.size(item.size))\(speed)"
        case .done:
            return "\(Fmt.size(item.size)) · \(item.device) · \(Fmt.ago(item.date))"
        case .failed:
            return "Transfer interrupted"
        }
    }
}

// MARK: - Shared building blocks

struct SectionHeader: View {
    let title: String
    let actionTitle: String
    let action: () -> Void

    var body: some View {
        HStack {
            Text(title.uppercased())
                .font(.ui(10, .medium))
                .kerning(0.8)
                .foregroundColor(Theme.muted)
            Spacer()
            Button(actionTitle, action: action)
                .buttonStyle(.plain)
                .font(.ui(11))
                .foregroundColor(Theme.muted)
        }
        .padding(.horizontal, 4)
    }
}

struct FileRow<Actions: View>: View {
    let icon: FileIcon
    let title: String
    let subtitle: String
    var subtitleColor: Color = Theme.muted
    let progress: Double?
    @ViewBuilder var actions: () -> Actions
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 10) {
            icon.frame(width: 34, height: 34)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.ui(12.5))
                    .foregroundColor(Theme.text)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(subtitle)
                    .font(.ui(10.5))
                    .foregroundColor(subtitleColor)
                    .lineLimit(1)
                    .monospacedDigit()
                if let progress {
                    ProgressBar(value: progress).frame(height: 3).padding(.top, 2)
                }
            }
            Spacer(minLength: 4)
            actions()
                .opacity(hovering ? 1 : 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .card(cornerRadius: 11, fill: hovering ? Theme.surfaceHover : Theme.surface)
        .contentShape(Rectangle())
        .onHover { h in withAnimation(.easeOut(duration: 0.12)) { hovering = h } }
    }
}

struct RowAction: View {
    let symbol: String
    let help: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundColor(Theme.muted)
                .frame(width: 24, height: 24)
                .background(Circle().fill(Color.white.opacity(0.06)))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(help)
    }
}

struct ProgressBar: View {
    var value: Double

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.08))
                Capsule().fill(Theme.accent)
                    .frame(width: max(3, geo.size.width * value))
                    .animation(.linear(duration: 0.15), value: value)
            }
        }
    }
}

/// Quick Look thumbnail for photos, videos and documents; Finder icon otherwise.
struct FileIcon: View {
    var url: URL?
    var fallbackName: String = ""
    var preparing: Bool

    @State private var thumbnail: NSImage?
    @State private var isPreview = false

    var body: some View {
        Group {
            if preparing {
                ProgressView().controlSize(.small)
            } else if let thumbnail, isPreview {
                Image(nsImage: thumbnail)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFill()
                    .frame(width: 34, height: 34)
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .transition(.opacity)
            } else {
                Image(nsImage: thumbnail ?? fallbackIcon)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
            }
        }
        .task(id: url) {
            guard let url, FileManager.default.fileExists(atPath: url.path) else { return }
            if let (image, preview) = await Thumbnailer.image(for: url, points: 34, scale: 2) {
                withAnimation(.easeOut(duration: 0.2)) {
                    thumbnail = image
                    isPreview = preview
                }
            }
        }
    }

    private var fallbackIcon: NSImage {
        if let url, FileManager.default.fileExists(atPath: url.path) {
            return NSWorkspace.shared.icon(forFile: url.path)
        }
        let ext = (fallbackName as NSString).pathExtension
        if let type = UTType(filenameExtension: ext) { return NSWorkspace.shared.icon(for: type) }
        return NSWorkspace.shared.icon(for: .data)
    }
}


/// The app logo with its waves rippling outward from the document. The waves are drawn live on top of the
/// wave-less logo; their opacity is computed from the clock, so reopening the menu never stacks animations.
struct WavingLogo: View {
    var size: CGFloat
    private static let base = AppIcon.image(points: 64, waves: false)
    private static let period = 1.8

    var body: some View {
        ZStack {
            Image(nsImage: Self.base).resizable().interpolation(.high)
            TimelineView(.animation(minimumInterval: 1 / 30)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate / Self.period
                Canvas { ctx, canvas in
                    let w = canvas.width, c = CGPoint(x: w / 2, y: w / 2)
                    for (i, wave) in AppIcon.waves.enumerated() {
                        let phase = (t - Double(i) * 0.22).truncatingRemainder(dividingBy: 1)
                        let pulse = pow(sin(.pi * phase), 2)           // 0 → 1 → 0 once per period
                        let alpha = wave.alpha * (0.25 + 0.75 * pulse)
                        for side in [CGFloat.pi, 0] {
                            var arc = Path()
                            arc.addArc(center: c, radius: wave.radius * w,
                                       startAngle: .radians(side - AppIcon.waveSpan), endAngle: .radians(side + AppIcon.waveSpan),
                                       clockwise: false)
                            ctx.stroke(arc, with: .color(.white.opacity(alpha)),
                                       style: StrokeStyle(lineWidth: AppIcon.waveWidth * w, lineCap: .round))
                        }
                    }
                }
            }
        }
        .frame(width: size, height: size)
    }
}
