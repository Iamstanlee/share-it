import SwiftUI

struct ConnectionCard: View {
    @EnvironmentObject var state: AppState
    @State private var showQRWhileConnected = false
    @State private var copied = false

    private var expanded: Bool {
        state.connectedDevice == nil || showQRWhileConnected
    }

    var body: some View {
        Group {
            switch state.status {
            case .running:
                if expanded { qrCard } else { connectedRow }
            case .starting:
                message(icon: "antenna.radiowaves.left.and.right", title: "Starting server…", detail: nil)
            case .paused:
                message(icon: "pause.circle", title: "Sharing is paused",
                        detail: "Your phone can't connect until you resume.",
                        action: ("Resume", state.togglePaused))
            case .noNetwork:
                message(icon: "wifi.slash", title: "No network",
                        detail: "Connect your Mac to Wi‑Fi — the same network as your phone.")
            case .failed(let error):
                message(icon: "exclamationmark.triangle", title: "Couldn't start", detail: error,
                        action: ("Retry", state.restart))
            }
        }
        .animation(Theme.spring, value: expanded)
        .animation(Theme.spring, value: state.status)
        .onChange(of: state.connectedDevice?.host) { host in
            if host != nil { withAnimation(Theme.spring) { showQRWhileConnected = false } }
        }
    }

    // MARK: QR (not yet connected)

    private var qrCard: some View {
        HStack(alignment: .top, spacing: 14) {
            QRView(text: state.shareURL?.absoluteString ?? "")
                .frame(width: 112, height: 112)

            VStack(alignment: .leading, spacing: 6) {
                Text(state.connectedDevice == nil ? "Scan to connect" : "Connect another device")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(Theme.text)
                Text("Point your Android camera at the code. Both devices need to be on the same Wi‑Fi.")
                    .font(.system(size: 11.5))
                    .foregroundColor(Theme.muted)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: 0)

                HStack(spacing: 6) {
                    Text(state.displayAddress)
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundColor(Theme.text.opacity(0.85))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Button {
                        state.copyLink()
                        withAnimation(Theme.spring) { copied = true }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
                            withAnimation(Theme.spring) { copied = false }
                        }
                    } label: {
                        Image(systemName: copied ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundColor(copied ? Theme.accent : Theme.muted)
                            .frame(width: 22, height: 20)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Copy link")
                }
                .padding(.leading, 9).padding(.trailing, 3).padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.black.opacity(0.25)))
            }
            .frame(height: 112)
        }
        .overlay(alignment: .topTrailing) {
            if state.connectedDevice != nil {
                Button {
                    withAnimation(Theme.spring) { showQRWhileConnected = false }
                } label: {
                    Image(systemName: "chevron.up")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundColor(Theme.muted)
                        .frame(width: 20, height: 20)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(12)
        .card()
        .transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .top)))
    }

    // MARK: Connected (compact)

    private var connectedRow: some View {
        HStack(spacing: 11) {
            ZStack {
                Circle().fill(Theme.accent.opacity(0.14))
                Image(systemName: "iphone.gen3")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(Theme.accent)
            }
            .frame(width: 34, height: 34)

            VStack(alignment: .leading, spacing: 1) {
                Text(state.connectedDevice?.name ?? "Phone")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(Theme.text)
                    .lineLimit(1)
                Text("Connected · \(state.connectedDevice?.host ?? "")")
                    .font(.system(size: 11))
                    .foregroundColor(Theme.muted)
            }
            Spacer()
            Button {
                withAnimation(Theme.spring) { showQRWhileConnected = true }
            } label: {
                Image(systemName: "qrcode")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(Theme.muted)
                    .frame(width: 28, height: 28)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.surface))
            }
            .buttonStyle(.plain)
            .help("Show QR code")
        }
        .padding(10)
        .card()
        .transition(.opacity.combined(with: .scale(scale: 0.97, anchor: .top)))
    }

    // MARK: Status messages

    private func message(icon: String, title: String, detail: String?,
                         action: (String, () -> Void)? = nil) -> some View {
        HStack(spacing: 11) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(Theme.muted)
                .frame(width: 34, height: 34)
                .background(Circle().fill(Theme.surface))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .semibold)).foregroundColor(Theme.text)
                if let detail {
                    Text(detail).font(.system(size: 11)).foregroundColor(Theme.muted)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 0)
            if let action {
                Button(action.0, action: action.1)
                    .buttonStyle(PillButtonStyle())
            }
        }
        .padding(12)
        .card()
        .transition(.opacity)
    }
}

struct QRView: View {
    let text: String
    @State private var image: NSImage?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white)
            if let image {
                Image(nsImage: image)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .padding(8)
                    .transition(.opacity)
            }
        }
        .onAppear(perform: render)
        .onChange(of: text) { _ in render() }
    }

    private func render() {
        image = text.isEmpty ? nil : QRCode.image(for: text)
    }
}

struct PillButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11.5, weight: .semibold))
            .foregroundColor(Theme.bg)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(Capsule().fill(Theme.accent))
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
