# ShareIt

A light macOS menu bar app for moving files between your Mac and an Android phone over Wi‑Fi.
Nothing to install on the phone: scan the QR code and the phone's browser becomes the other end.

- **Mac → phone:** drop files or folders onto the menu (folders are zipped). They appear on the phone with a download button.
- **Phone → Mac:** tap **Send to Mac** on the phone. Files are streamed straight to `~/Downloads/ShareIt` (changeable), with live progress on both sides and a notification when they arrive.
- **Private by default:** traffic never leaves your local network. Every request needs the random key in the QR link. **Reset Link** in the ⋯ menu revokes it.

### Device names

Chrome on Android hides the phone model (every phone reports `Android 10; K`). The browser API that exposes the model only works on HTTPS pages. ShareIt works out a name from, in order:
1. A name typed on the phone. The page asks once if nothing better is found, and you can tap the name in its header to change it.
2. The model in the user agent, when the browser still includes it (e.g. Samsung Internet).
3. The phone's hostname from your router's reverse DNS.

## Build & run

Requires macOS 13+ and Xcode (or the Swift toolchain).

```bash
./scripts/build.sh              # → build/ShareIt.app
open build/ShareIt.app

./scripts/build.sh --install    # build and copy to /Applications
./scripts/build.sh --universal  # arm64 + x86_64
```

During development, `swift run` also works, but notifications and Launch at Login need the bundled `.app`.

On first launch macOS may ask whether ShareIt can accept incoming network connections. Allow it, or your phone can't connect.

## How it works

| Part | File |
|---|---|
| Menu bar scene | `Sources/ShareIt/ShareItApp.swift` |
| State, sharing, settings | `Sources/ShareIt/AppState.swift` |
| HTTP server (Network.framework, streaming uploads, Range downloads) | `Sources/ShareIt/Server/FileServer.swift`, `HTTPConnection.swift` |
| Phone web UI (single self-contained page) | `Sources/ShareIt/Server/WebPage.swift` |
| SwiftUI views | `Sources/ShareIt/Views/` |

The server listens on port **8642**, or a random free port if that one is taken. It exposes:

- `GET /`: the phone page
- `GET /api/state?k=…`: the shared file list (this also acts as the phone's heartbeat)
- `POST /api/upload?k=…&name=…`: raw-body upload, streamed to disk
- `GET|HEAD /api/file/<id>?k=…`: download, with `Range` support

The phone page uses [Rubik](https://github.com/googlefonts/rubik) (SIL OFL 1.1). It's bundled in the app, so it works without internet access. The app icon, the popover header icon and the web favicon are all drawn by `Sources/ShareIt/Support/AppIcon.swift`.
