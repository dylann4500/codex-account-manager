![Codex Account Manager — switch accounts and keep the same local chat](docs/overview.png)

<p align="center">
  <a href="https://github.com/dylann4500/codex-account-manager/releases/latest/download/Codex-Account-Manager.dmg"><img alt="Download for macOS" src="https://img.shields.io/badge/Download_for_macOS-1268DB?style=for-the-badge&amp;logo=apple&amp;logoColor=white"></a>
  <a href="https://github.com/dylann4500/codex-account-manager/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/dylann4500/codex-account-manager?style=for-the-badge&amp;label=Release&amp;labelColor=174A8E&amp;color=CAE6FF"></a>
  <a href="LICENSE"><img alt="MIT license" src="https://img.shields.io/badge/License-MIT-CAE6FF?style=for-the-badge&amp;labelColor=174A8E"></a>
</p>

## Install Codex Account Manager

**macOS 14+ · Apple silicon and Intel** · Open a local Codex project in the ChatGPT Mac app before setup.

**Download for Mac** — [Open the disk image](https://github.com/dylann4500/codex-account-manager/releases/latest/download/Codex-Account-Manager.dmg), drag **Codex Account Manager** to **Applications**, then open it. If upgrading, quit the old switcher first.

**Or paste this into a coding agent** that can run commands on your Mac.

```text
Install and verify this app on my Mac, then open it.
https://github.com/dylann4500/codex-account-manager
Keep my current Codex session running.
```

## Quick start

1. Review the shared-history notice. Click the **people icon** in the menu bar. **Main** is your existing profile.
2. Save your drafts and finish running jobs. Choose **Add Profile…**, enter an optional name, then click **Add and Open**. Sign in through ChatGPT.
3. Press **⌃⌥⌘]** in Codex to reopen the same saved local chat in the next configured profile.

> [!IMPORTANT]
> Only connect accounts allowed to share local data. Continuing a chat can send its context to another workspace. Project removals sync too. Back up your Codex data before using this experimental app.

<details>
<summary><strong>macOS blocked the first launch?</strong></summary>

The app is ad hoc signed and has no Apple notarization. If you trust the download, try opening it once and then go to **System Settings → Privacy & Security → Open Anyway**. See [Apple’s instructions](https://support.apple.com/en-us/102445).

</details>

<details>
<summary><strong>Upgrading from Thread Handoff?</strong></summary>

Quit the previous switcher before opening Codex Account Manager. The app uses the same profile folders and preferences. You can remove the old app from Applications once you have verified your profiles.

</details>

## Manage profiles

Add as many profiles as you need. Existing profile folders are detected automatically. Each profile keeps its number when you remove another one.

| Menu item | What it does |
| --- | --- |
| **Add Profile…** | Creates a separate sign-in and opens it for setup. |
| **Rename Profile** | Changes the menu label without moving data. |
| **Remove Profile** | Removes a closed profile from the menu, shortcut rotation and project sync. |
| **Restore Profile** | Brings back a removed profile with its original number and data. |

Switch away from the profile before removing it. Main holds the shared workspace and stays available. **Removal keeps the saved sign-in on this Mac.** If you want to end the session, sign out in ChatGPT before removing the profile.

## Switching accounts

| Action | Result |
| --- | --- |
| **⌃⌥⌘]** in Codex | Switches to the next configured account and requests the same local thread. |
| **Next Profile** or a numbered profile | Switches accounts and keeps the destination’s own view. |
| **Resume Latest** | Opens the most recently active saved chat, which may differ from the one on screen. |

Switching quits all windows in the source profile. Finish jobs and save drafts first. Cloud conversations, running tasks and unsent text do not transfer. If Codex has no saved local thread ID, the shortcut just switches profiles.

## Auto-switch a goal

Open an active or usage-limited local goal in Codex. From the people icon in the menu bar, choose **Auto-Switch for Current Goal…**, then **Enable Auto-Switch**.

When a usage limit pauses the selected goal, the switcher looks for another signed-in account with available usage. It waits for other turns in the source profile to finish, quits that profile, then reopens and resumes the same goal. If no alternate account is available, it checks again in five minutes. Keep the switcher running and use profiles allowed to share the conversation.

Auto-switch is opt-in and watches one goal at a time. Open a different goal to change which one it watches. Choose **Turn Off Goal Auto-Switch** to stop watching. Manual pauses leave the goal paused, and completed goals stop being watched.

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
