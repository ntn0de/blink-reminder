# BlinkReminder

## Overview
BlinkReminder is a native macOS menu bar and Windows tray application designed to reduce eye strain by reminding users to blink and look away from their screens periodically. macOS source and scripts live in `macos/`; Windows C#/.NET 10 WPF projects live in `windows/`. Both use `shared/quotes.json` and `shared/Sprites/`. See `docs/feature-parity.md` for Windows limitations and the validation checklist.

## Features
- **Menu Bar Utility:** Runs quietly in the background with a menu bar icon.
- **Adjustable Intervals:** Choose from preset intervals (e.g., 20 mins, 10 mins).
- **Smart Pause:** Pause reminders during meetings or movies.
- **Two Modes:**
  - **Screen Overlay:** A full-screen overlay with a breathing animation and timer (default).
  - **Notifications:** Standard system notifications (fallback).
- **Custom Icon:** Script-generated application icon using emoji.

## Tech Stack
- **Language:** Swift
- **Frameworks:** SwiftUI, AppKit, UserNotifications
- **Build System:** Shell script (`macos/build.sh`) using `swiftc`; root `build.sh` and `dist.sh` remain compatibility entry points.
- **Windows:** C# / .NET 10 WPF + WinForms tray; build with `dotnet publish windows/BlinkReminder -c Release -r win-x64 --self-contained true`.
- **Tests:** `python3 -m unittest discover -s tests -v`, `dotnet run --project windows/BlinkReminder.SelfTests`, and Windows-only `dotnet run --project windows/BlinkReminder.WindowsTests`.

## Build & Run

### Homebrew (Primary)
```bash
brew tap ntn0de/blink-reminder https://github.com/ntn0de/blink-reminder
brew install --cask blink-reminder
# To update:
brew update && brew upgrade --cask blink-reminder
```

### Manual Build
1.  **Build:**
    ```bash
    ./build.sh [version] # e.g., ./build.sh 1.0.2
    ```
2.  **Install:**
    Move the app to the Applications folder to ensure notifications work correctly:
    ```bash
    mv BlinkReminder.app /Applications/
    ```

## Release Protocol & Versioning
**Agent Instruction:** When the user requests a new app version (e.g., "Update to 1.0.3"), you must update the version in the following files:
1.  **`macos/build.sh` and `macos/dist.sh`**: Update the default `VERSION` / version argument.
    ```bash
    VERSION="${1:-1.0.3}"
    ```
2.  **`Casks/blink-reminder.rb`**: Update the `version` field.
    ```ruby
    version "1.0.3"
    ```
3.  **`windows/BlinkReminder/BlinkReminder.csproj`**: Update `<Version>` to match. Tagged release builds override this from the tag.
4.  **Docs**: Check if `README.md` or `GEMINI.md` references the specific version and update if necessary.

**Note:** `release.yml` handles macOS-only `v*` tags and passes the stripped version to `build.sh`. `release-windows.yml` handles Windows-only `windows-v*` tags and strips `windows-v` for the .NET version. Windows-only releases must not use a `v*` tag and must not replace the macOS release as GitHub's Latest.

## Recent Changes
- Updated menu bar to display app version (e.g., "Blink Reminder v1.0.2").
- Updated `build.sh` to accept version number as an argument.
- Updated GitHub Actions to pass tag version to build script.
- Added GitHub Actions workflow for automated releases and SHA256 calculation.
- Added Homebrew Cask template for easy installation.
- Added Pause/Resume functionality.
- Implemented "👀" emoji-based icon generation.
- Added ad-hoc code signing and Bundle ID updates for better notification support.
- Added "Launch at Login" functionality (macOS 13+).
- Added Motivation text settings with multi-language support (English, Hindi, Nepali).
- Added Nepali motivation quotes featuring Rajesh Hamal, Hari Bahadur, and Dhurmus.
- Added Hindi motivation quotes featuring Baburao.
- Added Strict Mode (no skipping allowed).
- Added "Max Skips Per Hour" setting (0, 1, 3, 5, Unlimited).

