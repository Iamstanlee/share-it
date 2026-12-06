# ShareIt brand

**Icon: Waves.** A file broadcasting both ways (Mac <-> Android, over local Wi-Fi) on a softly lit electric-blue tile.

The icon is drawn in code by `Sources/ShareIt/Support/AppIcon.swift`, the same file that renders the macOS
`.icns`, the popover header, the phone web page and favicon, and the Android launcher. The brand assets are
rendered from that file too, so they always match the apps.

## Files

- `icon/icon-<size>.png`: full-bleed tile, 16–1024 px.
- `icon/macos/icon-<size>.png`: on the macOS icon grid, with the standard drop shadow.
- `icon/glyph-{black,white,blue}.png`: the mark alone, for template and monochrome use.
- `lockups/`: wordmark in the system font (SF Pro), dark and light, plus a 1200×630 social card.
- `sheets/small-sizes.png`: 16/32/64/128 px at actual pixels.
- `index.html`: everything on one page.

## Colour

| Name | Hex | Use |
|------|-----|-----|
| Electric blue | #4C8DFF | primary: buttons, progress, accents |
| Deep blue | #2C62E3 | icon tile base |
| Light blue | #76B0FF | icon tile light |
| Live green | #3DDC97 | success / live states only |
| Ink | #0E1015 | app background |

## Regenerating

- `brand/tools/render.sh` re-renders this folder.
- `scripts/build.sh` rebuilds the Mac app icon.
- For Android, compile `make_icon` (see the comment at the top of `scripts/make_icon.swift`) and run
  `make_icon --android android/app/src/main/res`.
