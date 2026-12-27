# Design decisions

What Idleowl was planned around, and still holds. [README.md](README.md) describes the app.

- **Native and small:** Swift and AppKit, without dependencies, a Dock icon or a main window.
- **No visible movement:** the keep-awake event is a mouse move to the pointer's own position. Should a macOS version ignore it, `ActivityController.makeStationaryMouseMove` is the place for a one-pixel move out and back.
- **IOKit rather than `caffeinate`:** the display-sleep assertion is the app's own, and goes when it does.
- **Off after launch,** also at login.
- **A private API for the lock screen only:** the badge gets above it through SkyLight, looked up at run time in `LockScreenSpace`, all of its functions or none. Unlocked, the badge is an ordinary window, so a macOS that changes SkyLight can only affect it on the lock screen.
- **Built from source:** signed locally, without Developer ID or notarization.
