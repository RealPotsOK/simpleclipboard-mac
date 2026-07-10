#!/bin/bash

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
WORK_DIR="$ROOT_DIR/build/icon"
SOURCE_PNG="$WORK_DIR/AppIcon-1024.png"
ICONSET_DIR="$WORK_DIR/AppIcon.iconset"
OUTPUT_ICNS="$ROOT_DIR/Resources/AppIcon.icns"
OUTPUT_PNG="$ROOT_DIR/Resources/AppIcon.png"

rm -rf "$WORK_DIR"
mkdir -p "$ICONSET_DIR"

swift "$ROOT_DIR/Scripts/generate-icon.swift" "$SOURCE_PNG"
cp "$SOURCE_PNG" "$OUTPUT_PNG"

make_icon() {
    local pixels="$1"
    local filename="$2"
    sips -z "$pixels" "$pixels" "$SOURCE_PNG" --out "$ICONSET_DIR/$filename" >/dev/null
}

make_icon 16 icon_16x16.png
make_icon 32 icon_16x16@2x.png
make_icon 32 icon_32x32.png
make_icon 64 icon_32x32@2x.png
make_icon 128 icon_128x128.png
make_icon 256 icon_128x128@2x.png
make_icon 256 icon_256x256.png
make_icon 512 icon_256x256@2x.png
make_icon 512 icon_512x512.png
make_icon 1024 icon_512x512@2x.png

iconutil --convert icns --output "$OUTPUT_ICNS" "$ICONSET_DIR"
echo "Generated $OUTPUT_ICNS and $OUTPUT_PNG"

