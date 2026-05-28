import AppKit
import SwiftUI
import CuitCore
import Combine
import ServiceManagement

public final class AppStore: ObservableObject {
    @Published public var settings: CuitSettings {
        didSet { syncLaunchAtLoginIfNeeded(old: oldValue.launchAtLogin, new: settings.launchAtLogin) }
    }
    @Published public var runningApps: [RunningApp] = []
    @Published public var idleSeconds: [String: TimeInterval] = [:]
    @Published public var foregroundBundleID: String?
    @Published public var updateAvailable: UpdateResult?
    @Published public var launchAtLoginError: String?
    @Published public var lastUpdateCheck: Date?
    @Published public var isCheckingForUpdates: Bool = false

    public let storage: SettingsStorage
    public let controller: CuitController
    public let detector: IdleDetector
    public let lister: AppLister
    public let quitter: AppQuitter

    public init(
        storage: SettingsStorage = UserDefaultsSettingsStorage(),
        lister: AppLister = WorkspaceAppLister(),
        quitter: AppQuitter = WorkspaceAppQuitter()
    ) {
        let detector = IdleDetector()
        self.storage = storage
        self.detector = detector
        self.lister = lister
        self.quitter = quitter
        self.settings = storage.load()
        self.controller = CuitController(
            detector: detector,
            lister: lister,
            quitter: quitter,
            storage: storage
        )
        // Reconcile the persisted preference with the actual SMAppService state
        // on launch so the toggle reflects reality.
        let registered = SMAppService.mainApp.status == .enabled
        if settings.launchAtLogin != registered {
            settings.launchAtLogin = registered
        }
        refresh()
    }

    public func save() {
        storage.save(settings)
    }

    private func syncLaunchAtLoginIfNeeded(old: Bool, new: Bool) {
        guard old != new else { return }
        do {
            let service = SMAppService.mainApp
            if new {
                if service.status != .enabled {
                    try service.register()
                }
            } else {
                if service.status == .enabled {
                    try service.unregister()
                }
            }
            launchAtLoginError = nil
        } catch {
            launchAtLoginError = error.localizedDescription
        }
    }

    public func refresh() {
        runningApps = lister.list().sorted { $0.name.lowercased() < $1.name.lowercased() }
        foregroundBundleID = lister.frontmostBundleID()
        for app in runningApps {
            detector.registerIfMissing(bundleID: app.bundleID)
        }
        if let fg = foregroundBundleID { detector.markActive(bundleID: fg) }
        var map: [String: TimeInterval] = [:]
        for app in runningApps {
            map[app.bundleID] = detector.idleSeconds(for: app.bundleID)
        }
        idleSeconds = map
    }

    public func tickAndPerform() {
        _ = controller.tick()
        refresh()
    }

    public func quit(bundleID: String) {
        _ = quitter.quit(bundleID: bundleID)
        // Mark the app forgotten so the row disappears immediately instead of
        // waiting for the next refresh tick to drop it.
        detector.forget(bundleID: bundleID)
        refresh()
    }

    public func startCountdown(bundleID: String) {
        guard let idx = settings.countdownRules.firstIndex(where: { $0.bundleID == bundleID }) else { return }
        settings.countdownRules[idx].startedAt = Date()
        settings.countdownRules[idx].enabled = true
        save()
    }

    public func stopCountdown(bundleID: String) {
        guard let idx = settings.countdownRules.firstIndex(where: { $0.bundleID == bundleID }) else { return }
        settings.countdownRules[idx].startedAt = nil
        settings.countdownRules[idx].enabled = false
        save()
    }

    public func remainingCountdown(_ rule: CountdownRule) -> TimeInterval? {
        guard rule.enabled, let started = rule.startedAt else { return nil }
        let remaining = TimeInterval(rule.minutes * 60) - Date().timeIntervalSince(started)
        return max(0, remaining)
    }
}

@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate, ObservableObject {
    public let store = AppStore()
    private var statusItem: NSStatusItem?
    private var tickTimer: Timer?
    private var refreshTimer: Timer?
    private var updateTimer: Timer?
    private var updateChecker: UpdateChecker?
    private var popover: NSPopover?
    private var settingsWindow: NSWindow?

    public func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        setupStatusItem()
        startTimers()
        observeWorkspace()
        Task { await checkForUpdates() }
        // Re-check every 6 hours while the app stays running.
        updateTimer = Timer.scheduledTimer(withTimeInterval: 6 * 60 * 60, repeats: true) { [weak self] _ in
            Task { @MainActor in await self?.checkForUpdates() }
        }
    }

    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = item.button {
            let image = NSImage(systemSymbolName: "circle.dotted", accessibilityDescription: "cuit")
            image?.isTemplate = true
            button.image = image
            button.action = #selector(togglePopover(_:))
            button.target = self
        }
        statusItem = item

        let popover = NSPopover()
        popover.behavior = .transient
        popover.contentSize = NSSize(width: 340, height: 480)
        popover.contentViewController = NSHostingController(
            rootView: MenuBarView()
                .environmentObject(store)
                .environmentObject(self)
        )
        self.popover = popover
    }

    @objc private func togglePopover(_ sender: Any?) {
        guard let popover, let button = statusItem?.button else { return }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            store.refresh()
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        }
    }

    public func openSettingsWindow() {
        popover?.performClose(nil)
        NSApp.activate(ignoringOtherApps: true)

        if let window = settingsWindow {
            window.makeKeyAndOrderFront(nil)
            window.center()
            return
        }

        let content = SettingsView()
            .environmentObject(store)
            .frame(minWidth: 720, minHeight: 480)
        let hosting = NSHostingController(rootView: content)

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 760, height: 520),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "cuit Settings"
        window.contentViewController = hosting
        window.isReleasedWhenClosed = false
        window.titlebarAppearsTransparent = false
        window.center()
        window.makeKeyAndOrderFront(nil)
        settingsWindow = window
    }

    private func startTimers() {
        tickTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.store.tickAndPerform() }
        }
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.store.refresh() }
        }
    }

    private func observeWorkspace() {
        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            guard let bid = app?.bundleIdentifier else { return }
            Task { @MainActor [weak self] in
                self?.store.detector.markActive(bundleID: bid)
                self?.store.refresh()
            }
        }
        ws.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification,
            object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.store.refresh()
            }
        }
    }

    public func checkForUpdates() async {
        await MainActor.run { store.isCheckingForUpdates = true }
        defer { Task { @MainActor in store.isCheckingForUpdates = false } }

        let current = SemVer(Bundle.main.shortVersion ?? "0.1.0") ?? SemVer(0, 1, 0)
        let checker = UpdateChecker(
            fetcher: GitHubReleaseFetcher(owner: "sliday", repo: "cuit"),
            currentVersion: current
        )
        self.updateChecker = checker
        do {
            let result = try await checker.check()
            await MainActor.run {
                self.store.lastUpdateCheck = Date()
                self.store.updateAvailable = result.isUpdateAvailable ? result : nil
            }
        } catch {
            await MainActor.run { self.store.lastUpdateCheck = Date() }
        }
    }
}

extension Bundle {
    var shortVersion: String? {
        infoDictionary?["CFBundleShortVersionString"] as? String
    }
}
