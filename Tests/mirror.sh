#!/bin/bash
# Run after make build. Keep the installed Skyvoice app untouched.
set -euo pipefail
cd "$(dirname "$0")/.."
stage=$(mktemp -d "$PWD/.build/mirror.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
app="$stage/Skyvoice Test.app"
mkdir -p "$app/Contents/MacOS"
cp Sources/Info.plist "$app/Contents/"
plutil -replace CFBundleName -string "Skyvoice Test" "$app/Contents/Info.plist"
plutil -replace CFBundleIdentifier -string dev.wjayesh.skyvoice.test "$app/Contents/Info.plist"
cp -cR .build/Skyvoice.app/Contents/Resources "$app/Contents/"
source=Tests/Mirror.mm
if [[ "${1:-}" == "--check-playback" ]]; then source=Tests/playback.mm; fi
clang++ -std=c++17 -Wall -Werror -fobjc-arc -O2 "$source" \
    -framework Cocoa -framework ApplicationServices -framework AVFoundation -framework CoreAudio \
    -o "$app/Contents/MacOS/Skyvoice"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
if [[ "${1:-}" == "--install" ]]; then
    dest="$HOME/Applications/Skyvoice Test.app"
    if [[ -e "$dest" ]]; then echo "Already installed" >&2; exit 1; fi
    cp -cR "$app" "$dest"
    codesign --verify --strict "$dest"
    open -g "$dest"
elif [[ "${1:-}" != "--build-only" ]]; then
    "$app/Contents/MacOS/Skyvoice"
fi
