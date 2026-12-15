#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
app=".build/Skyvoice Overlay.app"
mkdir -p "$app/Contents/MacOS"
cp Sources/Info.plist "$app/Contents/"
plutil -replace CFBundleName -string "Skyvoice Overlay" "$app/Contents/Info.plist"
plutil -replace CFBundleExecutable -string "Skyvoice Overlay" "$app/Contents/Info.plist"
plutil -replace CFBundleIdentifier -string dev.wjayesh.skyvoice.overlay "$app/Contents/Info.plist"
if [[ -d "$app/Contents/Resources" ]]; then rm -rf "$app/Contents/Resources"; fi
cp -cR .build/Skyvoice.app/Contents/Resources "$app/Contents/"
clang++ -std=c++17 -Wall -Werror -mmacosx-version-min=14.2 -O2 -fobjc-arc Sources/Overlay.mm -framework Cocoa -framework ScreenCaptureKit -framework Vision -framework CoreVideo -framework CoreMedia -framework CoreAudio -framework AVFoundation -o "$app/Contents/MacOS/Skyvoice Overlay"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
if [[ "${1:-}" == "--install" ]]; then
    dest="$HOME/Applications/Skyvoice Overlay.app"
    if [[ -e "$dest" ]]; then
        [[ ! -L "$dest" && "$(plutil -extract CFBundleIdentifier raw "$dest/Contents/Info.plist")" == dev.wjayesh.skyvoice.overlay ]]
        mv "$dest" "$(mktemp -d "$PWD/.build/previous.XXXXXXXX")/Overlay.app"
    fi
    cp -cR "$app" "$dest"
    codesign --verify --strict "$dest"
    open -g "$dest" --args --enable
fi
