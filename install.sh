#!/bin/sh
# macOS installer. Only the published app bundle is installed.
set -eu
PATH=/usr/bin:/bin:/usr/sbin:/sbin
export PATH
umask 077
version=0.3.0
sha=b47b3cfdb15e43543f9e1ed1230ca87be29c0319ac9f0af63437bf222f6d4aa6
url="https://github.com/dylann4500/codex-account-manager/releases/download/v$version/Codex-Account-Manager.dmg"
name='Codex Account Manager.app'
bundle=local.threadhandoff.profiles
fail() { printf 'Setup stopped. %s\n' "$*" >&2; exit 1; }
mode=${1:-install}
case "$mode" in
  install|--check|--no-launch) ;;
  *) fail "Usage: sh install.sh [--check | --no-launch]" ;;
esac
[ "$(uname -s)" = Darwin ] || fail "Run this on the user's Mac, not in a remote container."
[ "$(id -u)" != 0 ] || fail "Run as the signed-in Mac user without sudo."
[ "$(sw_vers -productVersion | cut -d. -f1)" -ge 14 ] || fail "macOS 14 or newer is required."
[ -d /Applications/ChatGPT.app ] || fail "Install ChatGPT in Applications and open a local Codex project first."
[ -n "${HOME:-}" ] && [ -d "$HOME" ] || fail "A local home folder is required."
apps="$HOME/Applications"
dest="$apps/$name"
if [ ! -e "$dest" ] && [ -d "/Applications/$name" ]; then dest="/Applications/$name"; apps=/Applications; fi
field() { /usr/libexec/PlistBuddy -c "Print :$2" "$1/Contents/Info.plist"; }
verify() {
  [ "$(field "$1" CFBundleIdentifier)" = "$bundle" ] &&
  [ "$(field "$1" CFBundleShortVersionString)" = "$version" ] &&
  codesign --verify --strict --all-architectures "$1" &&
  codesign -dv --arch arm64 --verbose=4 "$1" 2>&1 | grep -qx 'CDHash=fdb53a9b8c3a804e194f16c8c8a018d237021d34' &&
  codesign -dv --arch x86_64 --verbose=4 "$1" 2>&1 | grep -qx 'CDHash=e7b872c954c80fcbf0b44662117c65a5b630bea9'
}
ready=yes
for db in state_5.sqlite .codex-global-state.sqlite; do
  if [ ! -f "$HOME/.codex/$db" ]; then ready=no; fi
done
echo "Mac compatible. Local Codex databases present: $ready"
if [ "$mode" = --check ]; then
  if verify "$dest" 2>/dev/null; then echo "Verified $dest ($version)"; else echo "Expected build absent or different."; fi
  exit 0
fi
[ ! -L "$dest" ] || fail "Refusing to replace an app symlink."
if verify "$dest" 2>/dev/null; then
  echo "Already installed and verified."
else
  if [ -e "$dest" ]; then
    [ "$(field "$dest" CFBundleIdentifier)" = "$bundle" ] || fail "An unrelated app occupies $dest."
    case "$(field "$dest" CFBundleShortVersionString)" in
      0.1.0|0.1.1|0.1.2|0.2.0|0.2.1-local) ;;
      *) fail "Unexpected or modified build at $dest. Left it in place." ;;
    esac
    if pgrep -f '/Codex Account Manager.app/Contents/MacOS/Profiles$' >/dev/null; then
      fail "Choose Quit Switcher, then run setup again. Leave ChatGPT running."
    fi
  fi
  mkdir -p "$apps"
  [ -w "$apps" ] || fail "Cannot update $apps. Use the manual DMG installer."
  tmp=$(mktemp -d "$apps/.cam-install.XXXXXXXX")
  mounted=no
  cleanup() {
    if [ "$mounted" = yes ]; then
      hdiutil detach "$tmp/image" >/dev/null || { echo "Eject the installer in Finder. Staging folder: $tmp" >&2; return; }
    fi
    rm -rf "$tmp"
  }
  trap 'rc=$?; cleanup; exit "$rc"' EXIT
  trap 'exit 1' HUP INT TERM
  echo "Downloading Codex Account Manager ${version}..."
  curl -q --proto '=https' --proto-redir '=https' -fsSL --retry 2 --max-time 180 "$url" -o "$tmp/app.dmg"
  [ "$(shasum -a 256 "$tmp/app.dmg" | cut -d' ' -f1)" = "$sha" ] || fail "Disk image checksum mismatch."
  mkdir "$tmp/image"
  hdiutil attach "$tmp/app.dmg" -readonly -nobrowse -mountpoint "$tmp/image" >/dev/null
  mounted=yes
  ditto "$tmp/image/$name" "$tmp/$name"
  verify "$tmp/$name" || fail "The app failed verification."
  backup=""
  if [ -e "$dest" ]; then
    backup=$(mktemp -d "$apps/.cam-previous.XXXXXXXX")
    mv "$dest" "$backup/$name"
    echo "Previous version preserved in $backup"
  fi
  if ! mv "$tmp/$name" "$dest"; then
    if [ -n "$backup" ] && [ ! -e "$dest" ]; then mv "$backup/$name" "$dest"; fi
    fail "Could not install the app."
  fi
fi
echo "Verified $dest ($version)"
[ "$mode" = install ] || exit 0
if pgrep -f '/(Codex Profiles|Thread Handoff).app/Contents/MacOS/Profiles$' >/dev/null; then
  echo "Quit the old menu bar switcher before opening $dest. No apps were closed."
elif [ "$ready" = no ]; then
  echo "Open a local project in ChatGPT, then open $dest."
else
  open "$dest" || fail "Installed. Open the app in Finder and review any macOS security prompt."
  echo "Launch requested. Review the sharing notice, then choose Add Profile from the people menu to sign in."
fi
