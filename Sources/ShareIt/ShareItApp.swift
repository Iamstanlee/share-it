import SwiftUI

@main
struct ShareItApp: App {
    @StateObject private var state = AppState()

    init() {
        AppFont.register()
    }

    var body: some Scene {
        MenuBarExtra {
            ContentView()
                .environmentObject(state)
        } label: {
            Image(systemName: (state.isTransferring || state.connectedDevice != nil)
                  ? "arrow.up.arrow.down.circle.fill"
                  : "arrow.up.arrow.down.circle")
        }
        .menuBarExtraStyle(.window)
    }
}
