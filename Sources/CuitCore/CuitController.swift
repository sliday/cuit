import Foundation

public final class CuitController: @unchecked Sendable {
    public let detector: IdleDetector
    public let engine: QuitterEngine
    public let lister: AppLister
    public let quitter: AppQuitter
    public let storage: SettingsStorage
    public let clock: Clock

    public init(
        detector: IdleDetector,
        engine: QuitterEngine = QuitterEngine(),
        lister: AppLister,
        quitter: AppQuitter,
        storage: SettingsStorage,
        clock: Clock = SystemClock()
    ) {
        self.detector = detector
        self.engine = engine
        self.lister = lister
        self.quitter = quitter
        self.storage = storage
        self.clock = clock
    }

    @discardableResult
    public func tick() -> [CuitAction] {
        let apps = lister.list()
        let foreground = lister.frontmostBundleID()
        if let foreground { detector.markActive(bundleID: foreground) }
        for app in apps { detector.registerIfMissing(bundleID: app.bundleID) }
        let idleMap = Dictionary(uniqueKeysWithValues: apps.map {
            ($0.bundleID, detector.idleSeconds(for: $0.bundleID))
        })
        let settings = storage.load()
        let actions = engine.decide(
            runningApps: apps,
            idleSeconds: idleMap,
            settings: settings,
            now: clock.now(),
            foregroundBundleID: foreground
        )
        for action in actions { perform(action) }
        return actions
    }

    public func perform(_ action: CuitAction) {
        switch action {
        case .quit(let bid):
            _ = quitter.quit(bundleID: bid)
        case .hide(let bid):
            _ = quitter.hide(bundleID: bid)
        }
    }
}
