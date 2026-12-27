import AppKit

/// Says when the screen is locked and unlocked. macOS has long posted these notifications, but doesn't
/// document them: without them, Idleowl goes on as if the screen were never locked.
final class ScreenLockMonitor: NSObject {
    private static let locked = Notification.Name("com.apple.screenIsLocked")
    private static let unlocked = Notification.Name("com.apple.screenIsUnlocked")

    private(set) var isLocked = false
    var changed: ((Bool) -> Void)?

    func start() {
        isLocked = Self.sessionIsLocked
        for name in [Self.locked, Self.unlocked] {
            // AppKit holds the others back while the app isn't active, which Idleowl hardly ever is.
            DistributedNotificationCenter.default().addObserver(
                self, selector: #selector(received(_:)), name: name, object: nil,
                suspensionBehavior: .deliverImmediately
            )
        }
    }

    @objc private func received(_ notification: Notification) {
        let isLocked = notification.name == Self.locked
        guard isLocked != self.isLocked else { return }
        self.isLocked = isLocked
        AppLog.log(.app, "Screen \(isLocked ? "locked" : "unlocked")")
        changed?(isLocked)
    }

    private static var sessionIsLocked: Bool {
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        return session?["CGSSessionScreenIsLocked"] as? Bool ?? false
    }
}
