#!/bin/sh
set -eu
cd "$(dirname "$0")"
./build.sh
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
ditto "build/Codex Account Manager.app" "$stage/Codex Account Manager.app"
ln -s /Applications "$stage/Applications"
hdiutil create -ov -format UDZO -fs HFS+ -volname "Codex Account Manager" -srcfolder "$stage" build/Codex-Account-Manager.dmg
hdiutil verify build/Codex-Account-Manager.dmg
(cd build && shasum -a 256 Codex-Account-Manager.dmg > SHA256SUMS)
