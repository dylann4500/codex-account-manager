# Installing Codex Account Manager for a user

Use these steps when the user wants this app installed. A URL alone can also mean “review this project.” If intent is unclear, ask before installing. Do not install for source review or development tasks.

## Requirements

Run locally on the user's Mac as their standard desktop user. A remote agent, VM or cloud terminal cannot install into their Mac. Requires macOS 14+, /Applications/ChatGPT.app and a local Codex project. No GitHub account, Homebrew, Xcode, sudo or source build is needed.

Explain that switching quits the source profile and that accounts share local chats, files and runtime state. Project removals sync. The user must decide whether these accounts may share data. Avoid sharing data across restricted workspaces. Recommend a backup.

## Install and verify

If working in a trusted checkout, inspect install.sh and run `/bin/sh ./install.sh`. Otherwise use this pinned installer from the official repo. The final check is read-only.

```sh
(
  set -eu
  dir=$(mktemp -d)
  trap 'rm -f "$dir/install.sh"; rmdir "$dir"' EXIT
  cd "$dir"
  /usr/bin/curl -q -fsSL --proto '=https' --proto-redir '=https' --retry 2 https://raw.githubusercontent.com/dylann4500/codex-account-manager/709e327f4ecb48992a88429f7072d78d29ff64c5/install.sh -o install.sh
  echo '46176fd73e2ee1528501986f60a622e28843552d0aeeddf70cabcd714fbd2571  install.sh' | /usr/bin/shasum -a 256 -c -
  /bin/sh install.sh
  /bin/sh install.sh --check
)
```

- Expect a verified app path and version. The installer checks the release SHA-256 and both architecture signatures. It installs in ~/Applications, or updates an existing compatible copy in /Applications. Rerunning is safe. Use `--no-launch` if the user wants installation only.
- If the installer stops, report the exact issue. Never bypass a checksum failure, disable Gatekeeper, strip quarantine, edit sign-ins, read secrets, or close ChatGPT for testing.
- If ChatGPT is missing, direct the user to [the official Mac app](https://chatgpt.com/download/). If databases are missing, have them sign in and open a local Codex project, then reopen Codex Account Manager. If a previous switcher is running, ask them to quit that utility before opening the new app.
- If macOS blocks the ad hoc signed app, the user can review [Apple’s instructions](https://support.apple.com/en-us/102445). Leave system approval to the user.
- Distinguish an installed app from a successful launch. A launch request alone does not confirm onboarding. Report the verified install path, then only the remaining steps. The user reviews the shared-history notice and chooses Add Profile from the people menu to sign in. Never sign in for them or select another profile from an active coding session. Doing so quits the host app.
- After setup, the shortcut is Control + Option + Command + ] in Codex. A manual menu selection keeps the destination’s own view.

## Maintaining releases

When publishing a new build, update the pinned version, hashes and upgrade cases in install.sh. Commit it before updating the raw URL and installer checksum above. Test clean installation, repeat installation and checksum rejection in a disposable home. Keep credentials and user data out of commits.
