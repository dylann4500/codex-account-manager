#!/bin/sh
set -eu
cd "$(dirname "$0")"
app="build/Codex Account Manager.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" build/App.iconset
swiftc -D TESTING main.swift -o build/tests
build/tests
swift Icon.swift
iconutil -c icns build/App.iconset -o "$app/Contents/Resources/App.icns"
cp Info.plist "$app/Contents/"
for arch in arm64 x86_64; do
    swiftc -O -target "$arch-apple-macosx14.0" main.swift -o "build/Profiles-$arch"
done
lipo -create build/Profiles-arm64 build/Profiles-x86_64 -output "$app/Contents/MacOS/Profiles"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
