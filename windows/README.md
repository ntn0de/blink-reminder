# Blink Reminder for Windows

Native .NET 10 WPF application with a WinForms notification-area icon; no third-party packages. Windows desktop and the .NET 10 Desktop Runtime are required for a framework-dependent build.

```sh
dotnet run --project windows/BlinkReminder.SelfTests
dotnet build windows/BlinkReminder/BlinkReminder.csproj
# Run on Windows:
dotnet run --project windows/BlinkReminder/BlinkReminder.csproj
# Windows-only native smoke tests:
dotnet run --project windows/BlinkReminder.WindowsTests -c Release
# Optional standalone x64 Windows distribution:
dotnet publish windows/BlinkReminder/BlinkReminder.csproj -c Release -r win-x64 --self-contained true
```

Publish the entire output folder, not just the executable. `shared/Sprites/*.png` and `shared/quotes.json` are linked into output as `Sprites/` and `quotes.json`. The executable is `BlinkReminder.exe`. A second instance in the same Windows session exits immediately.

## Behavior

- Tray menu selects 20/10/5-minute intervals and 60/10-second tests; the tooltip shows a countdown. Intervals restart on a setting change, resume, wake, or unlock. Scheduled deadlines continue from the start of a break (not its dismissal); reminders never overlap.
- Full-screen topmost 20-second WPF break windows cover all currently attached monitors, with animated blinking eyes/breathing, a shared countdown, and optional quotes. English is the fallback language if no language is selected. Escape, Alt+F4, and Skip all obey the same restriction: strict mode must be off and the rolling-hour quota must allow another skip. Skipping is available immediately, matching macOS. Quotas are shared across monitors and reset when the application exits.
- Manual pause/resume, timed pauses of 15/30/60 minutes, and experimental camera auto-pause are independent. Ending a camera session does not cancel a manual pause. Sleep and session lock dismiss current overlays and reset scheduling on return.
- Tray characters default to Off for new settings; existing selections are preserved. Choose Off to immediately dismiss a character and disable automatic appearances and previews. When enabled, small sprites (at most 48 × 36 logical pixels, scaled for DPI) walk left-to-right across the primary taskbar for up to 60 seconds before a scheduled reminder (bounded by the selected interval). They are click-through and do not take focus. The tray menu also provides a 60-second walking preview. Missing sprites fall back to a character label. Double-clicking the tray icon or choosing Take break now starts a break unless paused.
- Settings live in `%LOCALAPPDATA%\BlinkReminder\settings.json`. Writes flush a same-directory temporary file then replace the settings file. Errors are displayed. An unreadable/invalid existing file is retained; the application runs with defaults and refuses to overwrite that file for the session. Repair or move it and restart to save settings again.
- Launch at login uses the current user's `HKCU\Software\Microsoft\Windows\CurrentVersion\Run` entry `BlinkReminder` with the executable path quoted. It is enabled on first launch and can be toggled in the tray. Move/install the app to its permanent folder before enabling it. Disabling/deleting the app does not automatically remove this registry entry: turn off Launch at login first.

## Experimental camera detection

This feature is **off by default**; enable “Camera auto-pause (experimental)” in the tray to try it. It **never activates or opens a camera**. Every two seconds it reads the current user's Windows ConsentStore `webcam` tree and treats positive `LastUsedTimeStart` with zero `LastUsedTimeStop` as active. This registry format is undocumented, can be stale, and does not reliably cover all desktop applications, drivers, other users, remote sessions, or future Windows versions. False pauses and missed calls are possible. Disable the option and use manual/timed pause when unreliable. Access errors disable that poll's camera pause and show a one-time warning.

## Validation and limitations

The portable scheduling/settings tests run without Windows or NuGet test frameworks. The WPF project supports cross-target compilation with `EnableWindowsTargeting`; compilation on macOS is not Windows runtime verification.

Windows runtime testing is still required: tray/taskbar placement at mixed DPI, multi-monitor topology changes, keyboard focus/Alt+F4, suspend/resume and lock/unlock, login registration, camera registry behavior, and packaging. Break screens are reminders, not a security boundary: Task Manager, quitting the tray app, and Windows system shortcuts are not blocked. Monitor changes during an active break are reflected only at the next break. Characters are transparent windows drawn over the primary taskbar, not embedded shell components. Bottom/top taskbars are detected from the working area; hidden or vertical taskbars use the screen's bottom edge. Uncheck “Use screen overlay” for native notification-area notifications; their appearance, duration, and delivery are controlled by Windows and may be suppressed by Do Not Disturb. Notification mode does not enforce a timed break, just as on macOS. See [the full feature-parity checklist](../docs/feature-parity.md).
