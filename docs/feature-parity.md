# Feature parity and Windows validation

This checklist is based on the existing macOS app, not just its older README. “Implemented” does **not** mean exercised on a Windows desktop. Both apps remain native; quotes and sprite frames are shared, scheduling code is platform-specific.

| Behavior | macOS | Windows implementation |
| --- | --- | --- |
| Background menu / notification-area app | AppKit menu bar | WPF + WinForms tray, eye icon, countdown tooltip |
| 20 / 10 / 5 minute intervals; 60 / 10 second tests | Existing | Implemented; selected interval persists |
| 20-second break, blinking eyes, breathing animation | SwiftUI overlay | Dimming WPF overlay per attached screen; synchronized deadline |
| Notification-only mode | UserNotifications | Native tray notification; OS settings / Do Not Disturb can suppress it |
| Manual and timed pause (15 / 30 / 60 minutes) | Existing | Implemented; pausing dismisses the active break |
| Camera pause and manual pause are independent | Existing | Implemented; camera detection itself is experimental |
| Sleep / wake resets interval | Existing | Implemented; Windows also handles session lock / unlock |
| Strict mode; 0 / 1 / 3 / 5 / unlimited skips per rolling hour | Existing | Central policy shared by all overlay windows; Escape and Alt+F4 count as skips |
| Motivation toggle; English / Hindi / Nepali | Existing | Shared JSON, English fallback when all languages are off |
| Off / random / cat / frog / fox pre-reminder character | Optional menu bar animation; new settings default Off | Optional small walking sprite across the primary taskbar; new settings default Off; existing selections preserved |
| Character preview and warning before each break | Up to 60 seconds | Up to 60 seconds, bounded by the selected interval |
| Trigger a break manually | Menu action | Tray action or double-click; does nothing while paused |
| Launch at login | macOS 13+ ServiceManagement | Per-user Run registry entry; enabled on first launch |
| Single running instance | Normal macOS app launch behavior | Named per-session mutex |
| Preferences | UserDefaults | Atomic local JSON; invalid files preserved with warning |
| Distribution | Ad-hoc-signed Apple Silicon app, Homebrew | Unsigned self-contained x64 ZIP; no installer / auto-update |

## Camera detection: best effort, not guaranteed parity

Windows does not offer a direct equivalent to the macOS camera-use APIs used here. The Windows implementation reads the current user's ConsentStore webcam timestamps; it **never opens the camera**. That registry schema is undocumented and can miss calls or remain stale after an app crashes. It does not cover every app, driver, user, or remote session.

**Decided: Windows camera auto-pause is off by default.** Enable “Camera auto-pause (experimental)” in the tray to try it; disable it and use a timed pause if it is unreliable. No camera access or administrator permission is requested. The macOS default stays unchanged.

Microsoft notes that desktop-app camera privacy information has limitations: [Manage camera, microphone, and location access for desktop apps](https://learn.microsoft.com/windows/client-management/manage-desktop-app-privacy-access).

## Automated checks

- Shared assets: all three nonempty quote lists and all 70 PNG sprite frames.
- Portable .NET assertions: deadlines, immediate skipping, shared quota and exact-hour expiration, strict mode, timed/manual/camera pauses, cancellation of active breaks, resume and wake, defaults, persisted notification mode, atomic settings replacement, and preserving corrupt / invalid settings.
- macOS compilation and bundle asset copying.
- WPF cross-build and self-contained `win-x64` publish.
- Windows-only smoke tests exercise native icon creation, preview and overlay window lifecycle, overlay bounds, and strict-mode / allowed-close behavior. These must run on Windows; cross-compiling them does not exercise those paths.

## Manual Windows acceptance checklist — not yet run

- [ ] Extract the ZIP on a Windows machine without .NET installed; launch, quit, relaunch, and try a second instance.
- [ ] Enable a character and select the 10-second test interval; observe the walking warning, 20-second break and automatic dismissal without overlapping breaks.
- [ ] Verify menus, tooltip countdown, saved settings and all quote languages. Check characters are small and walk across the taskbar; selecting Off immediately hides them and prevents previews and automatic appearances.
- [ ] Test strict mode and every skip limit. Skip on a secondary monitor and with Escape / Alt+F4; check the quota is shared.
- [ ] Pause during a break, then resume; test all timed pauses and overlapping camera/manual pauses.
- [ ] Check 100%, 150%, 200% and mixed monitor DPI, negative monitor coordinates, taskbar position and click-through character placement.
- [ ] Verify each display is covered; disconnect/reconnect a display between breaks. Display changes during a break take effect on the next break.
- [ ] Lock/unlock and sleep/wake, including a timed pause that expires while asleep. No immediate stale reminder should appear on return.
- [ ] Enable notification-only mode; verify delivery and acknowledge that Do Not Disturb / system notification settings can suppress it.
- [ ] Test startup registration with an executable path containing spaces, then toggle it off. Move/install before enabling startup.
- [ ] Opt into camera auto-pause and test actual conferencing apps and camera stop/start; disable it if it sticks or misses a call.
- [ ] Test invalid / read-only settings. Confirm the original file survives and the app explains that changes cannot be saved.

Strict mode prevents the app's normal early-dismissal controls, not Task Manager, quitting the tray app, secure desktop, or Windows system shortcuts. No keyboard hooks, service, or administrator access are used.
