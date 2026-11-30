import AppKit

/// Eithernet normally runs as a menu-bar-only (`.accessory`) app. Some windows — Settings and
/// Sparkle's update dialogs — should appear in the Dock and ⌘-Tab while they're open. Several can be
/// open at once, so track who needs the Dock icon and only drop back to `.accessory` when nobody does.
@MainActor
enum DockPresence {
    enum Reason: Hashable {
        case settingsWindow
        case updater
    }

    private static var reasons: Set<Reason> = []

    static func acquire(_ reason: Reason) {
        reasons.insert(reason)
        if NSApp.activationPolicy() != .regular {
            NSApp.setActivationPolicy(.regular)
        }
    }

    static func release(_ reason: Reason) {
        guard reasons.remove(reason) != nil else { return }
        if reasons.isEmpty {
            NSApp.setActivationPolicy(.accessory)
        }
    }
}
