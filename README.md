<p align="center"><img src="icon.png" width="88" alt=""></p>
<h1 align="center">Thread Handoff for Codex</h1>
<p align="center">Switch Mac profiles and pick up the same local Codex chat.</p>
<p align="center"><a href="https://github.com/dylann4500/codex-thread-handoff/releases/latest/download/Thread-Handoff.dmg"><strong>Download for Mac (.dmg)</strong></a> · <a href="https://github.com/dylann4500/codex-thread-handoff/releases/latest">Release notes & checksum</a></p>
<p align="center">Apple silicon and Intel · macOS 14+ · MIT · Experimental</p>

> [!IMPORTANT]
> Use only with accounts allowed to share all local data. Sign-ins stay separate, but conversations, attachments, worktrees and SQLite runtime state are shared. Continuing a conversation can send its context to the destination workspace. Project removals sync too. Back up your Codex data before using this experimental utility.

## Get started

1. In the **ChatGPT** Mac app, sign in and open a local Codex project. Keep the app in Applications.
2. [Download the disk image](https://github.com/dylann4500/codex-thread-handoff/releases/latest/download/Thread-Handoff.dmg), open it and drag **Thread Handoff** onto **Applications**. Open Thread Handoff from Applications.
3. Read the sharing notice. Click the **people icon** in your menu bar. **Main** is your original profile. Finish any running tasks, choose **Profile 2**, then sign in through ChatGPT. Repeat only for accounts you want to add.

**If macOS blocks the first launch**, this build is ad hoc signed and has no Apple notarization. If you trust this download, try opening it once, then use **System Settings → Privacy & Security → Open Anyway**. [Apple’s instructions](https://support.apple.com/en-us/102445). No Terminal commands or changes to system-wide security settings are required.

## Switch profiles

| Action | What happens |
| --- | --- |
| Press **Control + Option + Command + ]** in Codex | Quits this profile, waits for the local chat lock to clear and asks the next configured profile to open that thread. |
| Pick a profile in the menu | Quits the previous profile and opens the selected profile with its own view. |
| Choose **Recent Chats** or **Projects** | Opens saved local work in the selected profile. |
| Choose **Rename Profiles** | Gives any of the six slots a label. |

Finish running jobs and save drafts first. Quitting closes all windows of the source profile. The shortcut uses the last local thread ID saved by Codex. If none is available, it just switches profiles. Cloud conversations, in-flight tasks and unsent drafts do not transfer.

## Troubleshooting

- **No icon?** Open Thread Handoff again from Applications. It runs in the menu bar without a Dock window.
- **Chat locked?** Let the previous profile quit. If another app still has the chat open, close it there and retry. Avoid editing one thread in multiple windows.
- **Missing projects?** The menu checks for edits every three seconds. An idle destination may relaunch to refresh its sidebar. A busy window can defer the refresh until its next launch.
- **Removing the app?** Choose Quit Switcher and move Thread Handoff to Trash. Profile data remains on disk. Avoid deleting linked folders or their contents because they point into your main Codex home.

## How it works

The app launches ChatGPT with a separate Codex home and desktop folder for each extra profile. It uses the original SQLite runtime directory, links local session folders, and writes selected sidebar settings into each profile at launch. It checks which profile database is open and sends local thread links to the destination process. It uses no external service of its own.

The app expects a default ~/.codex home, state_5.sqlite, and .codex-global-state.sqlite. Extra profiles and the project sync file live under ~/Library/Application Support/Codex Profiles. Keep these files private. Never post databases, sign-in files, or chat logs in issues. This project relies on undocumented desktop behavior that may change after an update.

## Build from source

On a Mac with recent Xcode tools, run `./build.sh` for the fixture tests and universal app, or `./package.sh` to also create and verify the DMG. Artifacts go in `build/`. The tests use disposable sample data.

Independent project. Unaffiliated with OpenAI. [MIT license](LICENSE).
