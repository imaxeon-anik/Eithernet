import AppKit
import Combine
@preconcurrency import Sparkle

/// Wraps Sparkle's standard updater for a menu bar app.
///
/// - Only starts inside a packaged `.app` whose Info.plist has a feed URL and public EdDSA key, so
///   `swift run` and other unpackaged builds never show Sparkle errors.
/// - Uses Sparkle's "gentle reminders": updates found by scheduled background checks don't pop up a
///   window; the menu bar panel shows an "update available" row instead. Updates the user asks for
///   (Check for Updates…, or clicking that row) use Sparkle's normal dialogs.
@MainActor
final class AppUpdater: NSObject, ObservableObject {
    /// `true` once Sparkle started successfully (packaged builds only).
    @Published private(set) var isEnabled = false
    @Published private(set) var canCheckForUpdates = false
    @Published private(set) var automaticallyChecksForUpdates = false
    @Published private(set) var automaticallyDownloadsUpdates = false
    @Published private(set) var lastUpdateCheckDate: Date?
    /// Version found by a background check that the user hasn't looked at yet.
    @Published private(set) var pendingUpdateVersion: String?

    private var controller: SPUStandardUpdaterController?
    private var cancellables: Set<AnyCancellable> = []

    override init() {
        super.init()
        start()
    }

    // MARK: - Actions

    func checkForUpdates() {
        // A background check may have found an update and be waiting on the user (gentle reminder);
        // Sparkle resumes that session from `checkForUpdates`, so allow it even if a check is busy.
        guard let controller, canCheckForUpdates || pendingUpdateVersion != nil else { return }
        // The update is about to be shown in Sparkle's window, so stop advertising it in the panel.
        pendingUpdateVersion = nil
        // Sparkle's windows need the app frontmost (and in ⌘-Tab) while they're up.
        DockPresence.acquire(.updater)
        NSApp.activate(ignoringOtherApps: true)
        controller.checkForUpdates(nil)
    }

    func setAutomaticallyChecksForUpdates(_ enabled: Bool) {
        controller?.updater.automaticallyChecksForUpdates = enabled
    }

    func setAutomaticallyDownloadsUpdates(_ enabled: Bool) {
        controller?.updater.automaticallyDownloadsUpdates = enabled
    }

    /// Whether the "download and install automatically" option can be offered at all.
    var allowsAutomaticUpdates: Bool {
        controller?.updater.allowsAutomaticUpdates ?? false
    }

    // MARK: - Version info

    static var versionDescription: String {
        let info = Bundle.main.infoDictionary ?? [:]
        guard Bundle.main.bundleURL.pathExtension == "app",
            let version = info["CFBundleShortVersionString"] as? String
        else {
            return "Development build"
        }
        if let build = info["CFBundleVersion"] as? String, !build.isEmpty {
            return "\(version) (\(build))"
        }
        return version
    }

    // MARK: - Setup

    private static var isConfiguredForUpdates: Bool {
        let bundle = Bundle.main
        guard bundle.bundleURL.pathExtension == "app" else { return false }
        let feed = (bundle.object(forInfoDictionaryKey: "SUFeedURL") as? String) ?? ""
        let key = (bundle.object(forInfoDictionaryKey: "SUPublicEDKey") as? String) ?? ""
        return !feed.isEmpty && !key.isEmpty
    }

    private func start() {
        guard Self.isConfiguredForUpdates else { return }

        let controller = SPUStandardUpdaterController(
            startingUpdater: false,
            updaterDelegate: nil,
            userDriverDelegate: self
        )
        do {
            try controller.updater.start()
        } catch {
            NSLog("Eithernet: Sparkle updater failed to start: \(error.localizedDescription)")
            return
        }
        self.controller = controller
        isEnabled = true

        let updater = controller.updater
        updater.publisher(for: \.canCheckForUpdates)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] value in self?.canCheckForUpdates = value }
            .store(in: &cancellables)
        updater.publisher(for: \.automaticallyChecksForUpdates)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] value in self?.automaticallyChecksForUpdates = value }
            .store(in: &cancellables)
        updater.publisher(for: \.automaticallyDownloadsUpdates)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] value in self?.automaticallyDownloadsUpdates = value }
            .store(in: &cancellables)
        updater.publisher(for: \.lastUpdateCheckDate)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] value in self?.lastUpdateCheckDate = value }
            .store(in: &cancellables)
    }
}

// MARK: - SPUStandardUserDriverDelegate

extension AppUpdater: SPUStandardUserDriverDelegate {
    nonisolated var supportsGentleScheduledUpdateReminders: Bool { true }

    /// Never interrupt with a window from a background check; the panel shows the update instead.
    nonisolated func standardUserDriverShouldHandleShowingScheduledUpdate(
        _ update: SUAppcastItem,
        andInImmediateFocus immediateFocus: Bool
    ) -> Bool {
        false
    }

    nonisolated func standardUserDriverWillHandleShowingUpdate(
        _ handleShowingUpdate: Bool,
        forUpdate update: SUAppcastItem,
        state: SPUUserUpdateState
    ) {
        let version = update.displayVersionString
        MainActor.assumeIsolated {
            if handleShowingUpdate {
                DockPresence.acquire(.updater)
                NSApp.activate(ignoringOtherApps: true)
            } else {
                pendingUpdateVersion = version
            }
        }
    }

    nonisolated func standardUserDriverDidReceiveUserAttention(forUpdate update: SUAppcastItem) {
        MainActor.assumeIsolated {
            pendingUpdateVersion = nil
        }
    }

    nonisolated func standardUserDriverWillFinishUpdateSession() {
        MainActor.assumeIsolated {
            pendingUpdateVersion = nil
            DockPresence.release(.updater)
        }
    }
}
