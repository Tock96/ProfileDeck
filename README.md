<img src="Docs/Icon.png" width="92" alt="ProfileDeck icon">

# ProfileDeck

[Русская инструкция](README.ru.md) · [Build and release](Docs/Release.md)

Run a personal and a work ChatGPT side by side on a Mac. Add more profiles when you need them. Pick a different Dock icon for each extra profile and move between windows from the menu bar or with a shortcut.

![ProfileDeck showing a sample Work profile](Docs/Preview.png)

## ProfileDeck — Multiple ChatGPT Accounts for macOS

Manage your personal, work, and other ChatGPT accounts from one beautifully designed macOS menu bar app.

Run multiple ChatGPT windows simultaneously without constantly logging in and out. Give each profile its own identity with custom icons, colors, and keyboard shortcuts.

Features
- 🚀 Run multiple ChatGPT profiles simultaneously
- 🎨 Custom Dock icons and profile colors
- ⌨️ Global keyboard shortcuts
- 🔄 Quick account switching from the menu bar
- 📂 Separate local storage for each additional profile
- 🖥️ Automatic profile launch at startup
- 🌐 Browser routing through Finicky
- 🇺🇸 English and Russian localization
- 🔒 No telemetry or additional registration
Built with Swift and SwiftUI for a native macOS experience.

Requirements: macOS 14+ and a compatible official ChatGPT desktop application.

ProfileDeck is an independent project and is not affiliated with OpenAI.
Topics для GitHub
chatgpt macos multi-account profile-manager menu-bar swift swiftui productivity chatgpt-desktop account-switcher

## Get started

1. Install the official ChatGPT desktop client and sign in to your usual account. ProfileDeck requires **macOS 14 or later** and the compatible Electron client described below.
2. Extract the macOS ZIP and drag **ProfileDeck.app** to Applications. The local build is ad hoc signed and has no Apple notarization. If Gatekeeper blocks it, build from inspected source below or use a notarized release from a trusted publisher.
3. Open ProfileDeck. **Personal** points to your existing ChatGPT. Choose **Work → Open** to prepare a separate copy. Sign in inside ChatGPT and verify the displayed account and workspace. The first launch can take longer while the app is copied.
4. Use **⌥⌘1** and **⌥⌘2** to switch. Click **+** to add profiles and the pencil to rename one. Closing settings keeps the stack icon in the menu bar. Quitting ProfileDeck leaves the ChatGPT windows open.

**Always start an extra profile through ProfileDeck.** You can click a running window in the Dock. Relaunching a pinned copy from the Dock or Finder can omit its profile arguments. If a profile cannot be confirmed, save your work, quit that instance with ⌘Q, then open it from ProfileDeck. Check the account before sending anything.

## Customize

| Setting | What it does |
| --- | --- |
| Dock icon | Choose one of eight colors or import PNG, JPEG or ICNS up to 16 MB. Click a color to return to initials. Reopen the profile for changes to take effect. The original app keeps its icon. |
| Keyboard | Assign ⌥⌘1 through ⌥⌘9, or choose None. More profiles can use the menu. If a shortcut is in use, pick another digit. |
| Startup | Enable **Open with ProfileDeck** separately for each profile. To start at login, also enable **Launch at login** in Settings. Both are off by default. |
| Menu bar | Choose the compact icon or show the active profile name. Switch between English, Russian and system language. Existing names stay as entered. |
| Links | For an existing Finicky installation, select a browser. Paste **Copy rule** into the `handlers` array in `~/.finicky.js` before broad matches. The rule needs `opener.path`. Recopy after changing the source path. ProfileDeck never edits the file. |
| Archive | Quit the extra client and archive it. Restore it in Settings. Files and sessions remain on disk. Reassign shortcuts and startup preferences after restoring. |

## Build from source

Use a Mac with recent Apple Command Line Tools or Xcode. Install the tools with `xcode-select --install` if necessary. Review the files, then run `Build.command` or run these commands in the extracted repository.

```sh
bash Scripts/build.sh
# Output in build/ProfileDeck.app
```

`bash Scripts/build.sh test` runs the isolated checks. `bash Scripts/package.sh` builds both ZIPs under `dist/`. No external Swift packages, package manager, API key or ChatGPT login are needed to compile. Both arm64 and x86_64 slices are built for the launcher. The client has its own system and processor requirements.

## Compatibility and privacy

- ProfileDeck is an independent utility. OpenAI does not sponsor or maintain it. ChatGPT is installed separately. ProfileDeck checks the original app’s signature, identifier `com.openai.codex`, executable `ChatGPT` and signing team `2DC432GLL2`. Other builds, including versions with a different identifier, will be rejected. You can choose the original app in Settings.
- The main profile uses the normal ChatGPT storage. Each additional profile has a UUID directory under `~/Library/Application Support/ProfileDeck/` with a managed copy, `Home`, `UserData` and local artwork. Leave enough space for the copy and a temporary update. Update the original ChatGPT first, then quit and reopen the extra profiles. ProfileDeck checks the build number when preparing each copy.
- The launcher uses `CODEX_HOME`, `CODEX_ELECTRON_USER_DATA_PATH` and `--user-data-dir`. It checks the app location and Electron lock PID. These are implementation details that may change. It cannot verify your account identity. Keychain, macOS permissions, local tools and files can be shared. Simultaneous Local Work tasks may contend for the same resources.
- Use separate macOS users for stronger isolation. Signing in to the same account can sync the same history. Workspace access policies still apply. ProfileDeck has no analytics or account service and does not read chat contents. Keep your storage folder private. Finicky snippets contain local paths.
- To uninstall, disable login startup, quit ProfileDeck and remove the launcher. Extra profile data stays on the Mac. Back up any needed files and sign out before removing data from local storage. The main profile is separate.

## Project

SwiftUI views live in `Sources/SettingsView.swift`. `Controller.swift` manages the menu, keyboard and preferences. `Profiles.swift` handles paths, rules and persistence. `Launcher.swift` checks and prepares local copies. The app icon is drawn in `Scripts/Icon.swift`. The previews use example profiles and a placeholder for the personal icon.

See [release instructions](Docs/Release.md) for the manual test checklist, signing and publication. The proposed MIT text under Docs is a template. Check the repository root for an adopted license before redistributing the source.
