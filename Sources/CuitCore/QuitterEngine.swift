import Foundation

public struct QuitterEngine: Sendable {
    public init() {}

    public func decide(
        runningApps: [RunningApp],
        idleSeconds: [String: TimeInterval],
        settings: CuitSettings,
        now: Date,
        foregroundBundleID: String? = nil
    ) -> [CuitAction] {
        var actions: [CuitAction] = []
        var seen = Set<String>()

        if settings.idleEnabled {
            let threshold = TimeInterval(settings.idleMinutes * 60)
            for app in runningApps {
                guard !settings.whitelist.contains(app.bundleID) else { continue }
                if app.bundleID == foregroundBundleID { continue }
                let idle = idleSeconds[app.bundleID] ?? 0
                if idle >= threshold {
                    actions.append(action(for: settings.idleAction, bundleID: app.bundleID))
                    seen.insert(app.bundleID)
                }
            }
        }

        let runningIDs = Set(runningApps.map { $0.bundleID })
        for rule in settings.countdownRules where rule.enabled {
            guard runningIDs.contains(rule.bundleID), !seen.contains(rule.bundleID) else { continue }
            guard let started = rule.startedAt else { continue }
            let elapsed = now.timeIntervalSince(started)
            let target = TimeInterval(rule.minutes * 60)
            if elapsed >= target {
                actions.append(action(for: rule.action, bundleID: rule.bundleID))
                seen.insert(rule.bundleID)
            }
        }

        return actions
    }

    private func action(for kind: QuitAction, bundleID: String) -> CuitAction {
        switch kind {
        case .quit: return .quit(bundleID: bundleID)
        case .hide: return .hide(bundleID: bundleID)
        }
    }
}
