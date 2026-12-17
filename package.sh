#!/bin/sh
set -eu
cd "$(dirname "$0")"
./build.sh
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
ditto "build/Thread Handoff.app" "$stage/Thread Handoff.app"
ln -s /Applications "$stage/Applications"
hdiutil create -ov -format UDZO -fs HFS+ -volname "Thread Handoff" -srcfolder "$stage" build/Thread-Handoff.dmg
hdiutil verify build/Thread-Handoff.dmg
(cd build && shasum -a 256 Thread-Handoff.dmg > SHA256SUMS)
