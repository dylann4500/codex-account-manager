<h1 align="center">Codex Account Manager</h1>

<p align="center">A Mac menu bar app for switching between up to six Codex accounts with one shared local workspace.</p>

<p align="center">
  <a href="https://github.com/dylann4500/codex-account-manager/releases/latest/download/Codex-Account-Manager.dmg"><img alt="Download for macOS" src="https://img.shields.io/badge/Download_for_macOS-1268DB?style=for-the-badge&amp;logo=apple&amp;logoColor=white"></a>
  <a href="https://github.com/dylann4500/codex-account-manager/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/dylann4500/codex-account-manager?style=for-the-badge&amp;label=Release&amp;labelColor=174A8E&amp;color=CAE6FF"></a>
  <a href="LICENSE"><img alt="MIT license" src="https://img.shields.io/badge/License-MIT-CAE6FF?style=for-the-badge&amp;labelColor=174A8E"></a>
</p>

### Install with a coding agent

Copy this into an agent that can run commands on your Mac.

```text
Install Codex Account Manager on my Mac from https://github.com/dylann4500/codex-account-manager
Follow AGENTS.md, verify the installation, and open the app. Leave my current Codex session running.
```

**For agents** · [Setup instructions](AGENTS.md) · [Installer](install.sh) · [Manual setup](#quick-start)

The installer checks the download and installs the Mac app without admin rights on a fresh setup. You review the shared-history notice and sign in yourself. Only connect accounts allowed to share local chats and files.

![Profile menu and keyboard shortcut for continuing the same chat](docs/overview.png)

<p align="center">
  <a href="#quick-start">Quick start</a> · <a href="#switching-accounts">Shortcuts</a> · <a href="#shared-data">Shared data</a> · <a href="#troubleshooting">Troubleshooting</a>
</p>

## At a glance

Sign in to each account once. When you want to continue a saved local chat under another account, press <kbd>Control</kbd> + <kbd>Option</kbd> + <kbd>Command</kbd> + <kbd>]</kbd> in Codex. The app remembers the thread, quits the current profile, waits for the chat lock to clear, then asks the next configured profile to reopen it.

| Feature | What you get |
| --- | --- |
| **Six named profiles** | Separate sign-ins with a menu bar number showing the last active profile. |
| **Shared Projects** | Folders, project order, pins and chat assignments follow you across profiles. |
| **Recent Chats** | Open the latest saved conversation or browse recent work from the menu bar. |
| **Local setup** | A universal Mac app with no Terminal setup or separate service to run. |

> [!IMPORTANT]
> Only connect accounts allowed to share all local data. Continuing a chat can send its context to another workspace. Project removals sync too. Back up your Codex data before using this experimental app.

## Quick start

**[Download Codex Account Manager for Mac](https://github.com/dylann4500/codex-account-manager/releases/latest/download/Codex-Account-Manager.dmg)** · macOS 14 or later · Apple silicon and Intel

1. **Open a local project** in the ChatGPT Mac app. Keep ChatGPT in Applications.
2. **Install the app.** Open the downloaded disk image, drag Codex Account Manager to Applications, then launch it from there.
3. **Add an account.** Accept the sharing notice and click the people icon in the menu bar. **Main** is your existing profile. Finish any running work, choose **Profile 2**, then sign in through ChatGPT.
4. **Try the shortcut.** Open a saved local chat and press **⌃⌥⌘]** to continue in the next configured profile. Add more profiles whenever you need them.

<details>
<summary><strong>macOS blocked the first launch?</strong></summary>

The app is ad hoc signed and has no Apple notarization. If you trust the download, try opening it once and then go to **System Settings → Privacy & Security → Open Anyway**. See [Apple’s instructions](https://support.apple.com/en-us/102445).

</details>

<details>
<summary><strong>Upgrading from Thread Handoff?</strong></summary>

Quit the previous switcher before opening Codex Account Manager. The app uses the same profile folders and preferences. You can remove the old app from Applications once you have verified your profiles.

</details>

## Switching accounts

| Action | Result |
| --- | --- |
| **⌃⌥⌘]** in Codex | Switches to the next configured account and requests the same local thread. |
| **Next Profile** or a numbered profile | Switches accounts and keeps the destination’s own view. |
| **Resume Latest** | Opens the most recently active saved chat, which may differ from the one on screen. |
| **Rename Profiles** | Sets a label for each slot, such as Main or Studio. |

Switching quits all windows in the source profile. Finish jobs and save drafts first. Cloud conversations, running tasks and unsent text do not transfer. If Codex has no saved local thread ID, the shortcut just switches profiles.

## Shared data

Each extra profile has its own sign-in and desktop settings. All profiles use the same local conversation history, attachments, worktrees and SQLite runtime state. The switcher checks for project edits every three seconds and when you switch.

<details>
<summary><strong>Storage, backups and removal</strong></summary>

The app expects a default <code>~/.codex</code> home with <code>state_5.sqlite</code> and <code>.codex-global-state.sqlite</code>. It links session folders and writes selected sidebar settings when a profile launches. Extra profiles and the sync file live in <code>~/Library/Application Support/Codex Profiles</code>.

Keep these folders private. Never post sign-in files, databases or chat logs in public issues. To uninstall, choose **Quit Switcher** and move Codex Account Manager to Trash. Profile data stays on disk. Avoid deleting the contents of linked folders because they point into the original Codex home.

</details>

## Troubleshooting

- **No icon?** Open Codex Account Manager again from Applications. It runs in the menu bar without a Dock window.
- **Chat locked?** Let the previous profile quit. If another app still has the chat open, close it there and retry. Avoid editing one thread in multiple windows.
- **Missing projects?** The menu checks for edits every three seconds. An idle destination may relaunch to refresh its sidebar. A busy window can defer the refresh until its next launch.
- **Removing the app?** Choose Quit Switcher and move Codex Account Manager to Trash. Profile data remains on disk. Avoid deleting linked folders or their contents because they point into your main Codex home.

## Build from source

On a Mac with recent Xcode tools, run `./build.sh` for the fixture tests and universal app, or `./package.sh` to also create and verify the DMG. Artifacts go in `build/`. The tests use disposable sample data.

Independent project. Unaffiliated with OpenAI. [MIT license](LICENSE).
