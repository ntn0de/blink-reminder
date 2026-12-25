# BlinkReminder 👀

A small native menu bar / system tray app that reminds you to blink and look away from your screen. Follows the **20-20-20 rule**: every 20 minutes, look at something 20 feet away for 20 seconds.

- **macOS:** SwiftUI + AppKit, existing Apple Silicon app.
- **Windows:** C# / .NET 10 WPF + a native notification-area icon. **New port: builds successfully; Windows desktop validation is still pending.**
- No backend, account, database, or third-party runtime packages.

## Features

- 20-second multi-monitor break overlays with blinking eyes, breathing animation, and countdown.
- Optional system notifications instead of overlays.
- 20-, 10-, and 5-minute intervals, plus short test intervals.
- Pause/resume and timed pauses of 15, 30, or 60 minutes.
- Strict mode and rolling-hour skip limits (0, 1, 3, 5, unlimited).
- Optional motivation text in English, Hindi, and Nepali.
- Optional cat, frog, and fox pre-reminder characters (off by default for new settings). On Windows, small sprites walk across the primary taskbar.
- Launch at login; sleep/wake-aware scheduling.
- Camera auto-pause: native detection on macOS, **experimental and opt-in on Windows**.

See [feature parity and the Windows validation checklist](docs/feature-parity.md) for platform differences. Break overlays are reminders, not a security or parental-control boundary.

## Install on macOS

```sh
brew tap ntn0de/blink-reminder https://github.com/ntn0de/blink-reminder
brew install --cask blink-reminder
```

Update with `brew update && brew upgrade --cask blink-reminder`.

Or download `BlinkReminder.zip` from a macOS release and move `BlinkReminder.app` into `/Applications`.

### Build macOS from source

Requires Xcode Command Line Tools on an Apple Silicon Mac. From the repository root:

```sh
./build.sh                         # Compatibility wrapper for macos/build.sh
mv BlinkReminder.app /Applications/
open /Applications/BlinkReminder.app
```

`./macos/build.sh [version]` also works from any directory. The output remains `BlinkReminder.app` at the repository root. `./dist.sh [version]` builds and creates `BlinkReminder.zip`; Homebrew's existing download filename is unchanged.

The app is ad-hoc signed, not notarized. macOS may show a security warning. If you trust the download, use **System Settings → Privacy & Security → Open Anyway**. Notifications require the app in `/Applications` and permission in **System Settings → Notifications**.

## Install on Windows

The Windows app is new and has not yet been exercised on a Windows desktop. Windows 11 x64 is the recommended validation target.

Use a Windows build from GitHub Actions or a release tagged `windows-v…`:

1. Download `BlinkReminder-windows-x64.zip`.
2. **Extract the entire ZIP** into a permanent folder. Keep `Sprites/`, `quotes.json`, and the runtime files alongside the executable.
3. Run `BlinkReminder.exe`. Find the eye icon in the notification area (it may be under the hidden-icons arrow).
4. Right-click it for settings; double-click for a break. Launch at login is enabled on first run; disable it in the tray before deleting or moving the app.

Self-contained builds do not need .NET installed. The executable is not publisher-signed, so Windows SmartScreen may show a warning. No installer or automatic updater is included.

### Build Windows from source

Install the **.NET 10 SDK**, then run from the repository root:

```sh
dotnet run --project windows/BlinkReminder.SelfTests --configuration Release
dotnet publish windows/BlinkReminder -c Release -r win-x64 --self-contained true -o windows/artifacts/win-x64
```

On Windows, run `windows/artifacts/win-x64/BlinkReminder.exe`. To package it in PowerShell:

```powershell
Compress-Archive -Path windows/artifacts/win-x64/* -DestinationPath windows/artifacts/BlinkReminder-windows-x64.zip -Force
```

For framework-dependent development on Windows: `dotnet run --project windows/BlinkReminder`. WPF can be cross-compiled on macOS/Linux, but **can only run on Windows**. See [Windows behavior and limitations](windows/README.md).

## Repository layout

```text
macos/                         Swift app, icon generator, build/distribution scripts
windows/BlinkReminder/         WPF UI and Windows integration
windows/BlinkReminder.Core/    Portable scheduling and settings
windows/BlinkReminder.SelfTests/   Portable assertion-based tests
windows/BlinkReminder.WindowsTests/   Windows-only native smoke tests
shared/                       Shared quotes and sprite frames
Casks/                        Homebrew packaging
build.sh, dist.sh              Existing macOS entry points, kept compatible
```

## Checks and releases

```sh
python3 -m unittest discover -s tests -v
dotnet run --project windows/BlinkReminder.SelfTests --configuration Release
# Windows desktop only:
dotnet run --project windows/BlinkReminder.WindowsTests --configuration Release
```

Pushing a branch runs builds/tests and uploads a self-contained Windows artifact; it does not publish a release.

Release tags are platform-specific:
- `windows-v1.0.7` (pattern `windows-v*`) builds/tests and publishes **Windows only**, with a SHA256 checksum. It does not replace the macOS release as GitHub's Latest.
- `v1.0.7` (pattern `v*`) publishes **macOS only**, keeping the existing Homebrew asset name and checksum.

Do not create a `v*` tag for a Windows-only release.

## License

MIT License
