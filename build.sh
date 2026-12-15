#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build
fetch() {
    local path=".build/$1" url="https://github.com/thewh1teagle/kokoro-onnx/releases/download/model-files-v1.0/$2"
    if [[ ! -f "$path" ]]; then
        curl --fail --location --retry 2 --proto '=https' "$url" -o "$path.part"
        echo "$3  $path.part" | shasum -a 256 -c -
        mv "$path.part" "$path"
    fi
    echo "$3  $path" | shasum -a 256 -c -
}
fetch kokoro.onnx kokoro-v1.0.int8.onnx 6e742170d309016e5891a994e1ce1559c702a2ccd0075e67ef7157974f6406cb
fetch voices.bin voices-v1.0.bin bca610b8308e8d99f32e6fe4197e7ec01679264efed0cac9140fe9c29f1fbf7d
stage=$(mktemp -d "$PWD/.build/stage.XXXXXXXX")
app="$stage/Skyvoice.app"
res="$app/Contents/Resources"
mkdir -p "$app/Contents/MacOS" "$res"
cp Sources/Info.plist "$app/Contents/"
cp Sources/{speak.py,worker.sb} "$res/"
cp -c .build/{kokoro.onnx,voices.bin} "$res/"
uv pip install --python 3.12 --target "$res/packages" --require-hashes -r requirements.txt
clang++ -std=c++17 -Wall -fobjc-arc -O2 -mmacosx-version-min=14.2 Sources/Main.mm \
  -framework Cocoa -framework ApplicationServices -framework AVFoundation -framework CoreAudio -o "$app/Contents/MacOS/Skyvoice"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
if [[ -e .build/Skyvoice.app ]]; then mv .build/Skyvoice.app "$stage/old.app"; fi
mv "$app" .build/
if [[ "$stage" == "$PWD"/.build/stage.* ]]; then find "$stage" -depth -delete; fi
