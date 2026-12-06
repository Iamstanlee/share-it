import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject var state: AppState
    @State private var dropTargeted = false

    var body: some View {
        VStack(spacing: 12) {
            HeaderView()
            ConnectionCard()
            TabBar()
            Group {
                switch state.tab {
                case .send: SendView(dropTargeted: dropTargeted)
                        .transition(.asymmetric(insertion: .move(edge: .leading).combined(with: .opacity),
                                                removal: .move(edge: .leading).combined(with: .opacity)))
                case .received: ReceivedView()
                        .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                                removal: .move(edge: .trailing).combined(with: .opacity)))
                }
            }
            .frame(maxHeight: .infinity, alignment: .top)
            .clipped()
            FooterView()
        }
        .padding(14)
        .frame(width: 360, height: 580)
        .background(Theme.bg)
        .overlay(dropOverlay)
        .onDrop(of: [.fileURL], isTargeted: $dropTargeted, perform: handleDrop)
        .preferredColorScheme(.dark)
        .tint(Theme.accent)
    }

    @ViewBuilder private var dropOverlay: some View {
        if dropTargeted {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Theme.accent.opacity(0.8), lineWidth: 2)
                .padding(4)
                .allowsHitTesting(false)
                .transition(.opacity)
        }
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        var accepted = false
        for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            accepted = true
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                let url: URL? = (item as? Data).flatMap { URL(dataRepresentation: $0, relativeTo: nil) } ?? (item as? URL)
                guard let url else { return }
                DispatchQueue.main.async { state.share([url]) }
            }
        }
        return accepted
    }
}

// MARK: - Header

struct HeaderView: View {
    @EnvironmentObject var state: AppState
    private static let icon = AppIcon.image(points: 30)

    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: Self.icon)
                .resizable()
                .interpolation(.high)
                .frame(width: 30, height: 30)
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Theme.stroke))

            Text("ShareIt")
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(Theme.text)

            Spacer()
            StatusPill()
        }
    }
}

struct StatusPill: View {
    @EnvironmentObject var state: AppState

    private var info: (String, Color) {
        switch state.status {
        case .starting: return ("Starting…", Theme.muted)
        case .paused: return ("Paused", Theme.muted)
        case .noNetwork: return ("No network", Theme.danger)
        case .failed: return ("Error", Theme.danger)
        case .running:
            if state.isTransferring { return ("Receiving", Theme.accent2) }
            return state.connectedDevice != nil ? ("Connected", Theme.accent) : ("Ready", Theme.accent)
        }
    }

    var body: some View {
        let (label, color) = info
        HStack(spacing: 6) {
            PulseDot(color: color, pulsing: state.status == .running)
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(Theme.muted)
                .contentTransition(.opacity)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(Capsule().fill(Theme.surface).overlay(Capsule().strokeBorder(Theme.stroke)))
        .animation(Theme.spring, value: label)
    }
}

/// Status dot with a soft ripple. The ripple is computed from the clock (no repeating
/// animation state), so reopening the menu can never stack or leak animations.
struct PulseDot: View {
    var color: Color
    var pulsing: Bool

    private static let period = 1.8

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !pulsing)) { context in
            let phase = context.date.timeIntervalSinceReferenceDate
                .truncatingRemainder(dividingBy: Self.period) / Self.period
            let eased = 1 - pow(1 - phase, 2)
            ZStack {
                if pulsing {
                    Circle().fill(color.opacity(0.45))
                        .scaleEffect(1 + 1.4 * eased)
                        .opacity(1 - eased)
                }
                Circle().fill(color)
            }
            .frame(width: 7, height: 7)
        }
        .frame(width: 7, height: 7)
        .transaction { $0.animation = nil }
    }
}

// MARK: - Tabs

struct TabBar: View {
    @EnvironmentObject var state: AppState
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 4) {
            ForEach(Tab.allCases, id: \.self) { tab in
                let selected = state.tab == tab
                Button {
                    withAnimation(Theme.spring) { state.tab = tab }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: tab == .send ? "arrow.up.circle" : "arrow.down.circle")
                            .font(.system(size: 12, weight: .semibold))
                        Text(tab.rawValue).font(.system(size: 12, weight: .semibold))
                        if let count = badge(for: tab), count > 0 {
                            Text("\(count)")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(Theme.bg)
                                .padding(.horizontal, 5).padding(.vertical, 1)
                                .background(Capsule().fill(selected ? Theme.text : Theme.muted))
                                .transition(.scale.combined(with: .opacity))
                        }
                    }
                    .foregroundColor(selected ? Theme.text : Theme.muted)
                    .frame(maxWidth: .infinity)
                    .frame(height: 28)
                    .background {
                        if selected {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Theme.surfaceHover)
                                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.stroke))
                                .matchedGeometryEffect(id: "tab", in: ns)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .card(cornerRadius: 11)
    }

    private func badge(for tab: Tab) -> Int? {
        switch tab {
        case .send: return state.shared.count
        case .received: return state.received.count
        }
    }
}

// MARK: - Footer

struct FooterView: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        HStack(spacing: 8) {
            Button(action: state.openSaveFolder) {
                HStack(spacing: 6) {
                    Image(systemName: "folder").font(.system(size: 11, weight: .medium))
                    Text(Fmt.prettyPath(state.saveFolder))
                        .font(.system(size: 11))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .foregroundColor(Theme.muted)
                .contentShape(Rectangle())
            }
            .buttonStyle(HoverButtonStyle())
            .help("Open the folder where received files are saved")

            Spacer()

            Menu {
                Button("Change Save Folder…", action: state.chooseSaveFolder)
                Button("Copy Link", action: state.copyLink).disabled(state.shareURL == nil)
                Button("Reset Link", action: state.resetLink)
                Divider()
                Button(state.status == .paused ? "Resume Sharing" : "Pause Sharing", action: state.togglePaused)
                Toggle("Launch at Login", isOn: Binding(get: { state.launchAtLogin },
                                                         set: { state.setLaunchAtLogin($0) }))
                Divider()
                Button("Quit ShareIt") {
                    state.cleanup()
                    NSApp.terminate(nil)
                }
                .keyboardShortcut("q")
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Theme.muted)
                    .frame(width: 26, height: 22)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
        }
        .padding(.horizontal, 2)
    }
}

struct HoverButtonStyle: ButtonStyle {
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 6).padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(hovering ? Theme.surfaceHover : .clear))
            .opacity(configuration.isPressed ? 0.6 : 1)
            .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hovering = h } }
    }
}
