#!/bin/zsh
# Re-renders everything in brand/ from the app's own icon code. Run from anywhere.
set -e
cd "$(dirname "$0")/../.."
BIN=$(mktemp -d)/render
swiftc -O Sources/ShareIt/Support/AppIcon.swift brand/tools/render.swift -o "$BIN"
"$BIN"
