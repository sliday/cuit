import Foundation
import CuitCore

let runner = TestRunner()

runner.suite("Settings") {
    runner.test("defaultsHaveSafeWhitelist") {
        let s = CuitSettings.default
        try expect(s.whitelist.contains("com.apple.finder"))
        try expect(s.whitelist.contains("com.apple.dock"))
        try expectEqual(s.idleMinutes, 60)
        try expectEqual(s.idleAction, .quit)
        try expect(s.idleEnabled)
    }
    runner.test("inMemoryStorageRoundTrip") {
        let store = InMemorySettingsStorage()
        var s = CuitSettings.default
        s.idleMinutes = 90
        s.whitelist.insert("com.cuit.test")
        store.save(s)
        let loaded = store.load()
        try expectEqual(loaded.idleMinutes, 90)
        try expect(loaded.whitelist.contains("com.cuit.test"))
    }
    runner.test("countdownRulesPersist") {
        let store = InMemorySettingsStorage()
        var s = CuitSettings.default
        s.countdownRules = [
            CountdownRule(bundleID: "com.test.a", displayName: "A", minutes: 30, action: .quit, enabled: true),
            CountdownRule(bundleID: "com.test.b", displayName: "B", minutes: 1, action: .hide, enabled: true)
        ]
        store.save(s)
        let loaded = store.load()
        try expectEqual(loaded.countdownRules.count, 2)
        try expectEqual(loaded.countdownRules.first?.bundleID, "com.test.a")
        try expectEqual(loaded.countdownRules.last?.action, .hide)
    }
    runner.test("codableRoundTrip") {
        let original = CuitSettings.default
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(CuitSettings.self, from: data)
        try expectEqual(original, decoded)
    }
}

runner.suite("IdleDetector") {
    runner.test("zeroIdleForUnknownApp") {
        let det = IdleDetector(clock: FixedClock())
        try expectClose(det.idleSeconds(for: "com.nothing"), 0)
    }
    runner.test("idleGrowsAsClockAdvances") {
        let clock = FixedClock(Date(timeIntervalSince1970: 1_000_000))
        let det = IdleDetector(clock: clock)
        det.markActive(bundleID: "com.cuit.test")
        try expectClose(det.idleSeconds(for: "com.cuit.test"), 0)
        clock.advance(by: 30)
        try expectClose(det.idleSeconds(for: "com.cuit.test"), 30)
        clock.advance(by: 3570)
        try expectClose(det.idleSeconds(for: "com.cuit.test"), 3600)
    }
    runner.test("markActiveResetsIdle") {
        let clock = FixedClock()
        let det = IdleDetector(clock: clock)
        det.markActive(bundleID: "com.a")
        clock.advance(by: 600)
        try expectClose(det.idleSeconds(for: "com.a"), 600)
        det.markActive(bundleID: "com.a")
        try expectClose(det.idleSeconds(for: "com.a"), 0)
    }
    runner.test("registerIfMissingDoesNotOverwrite") {
        let clock = FixedClock()
        let det = IdleDetector(clock: clock)
        det.markActive(bundleID: "com.a")
        clock.advance(by: 60)
        det.registerIfMissing(bundleID: "com.a")
        try expectClose(det.idleSeconds(for: "com.a"), 60)
    }
    runner.test("forgetClearsApp") {
        let det = IdleDetector(clock: FixedClock())
        det.markActive(bundleID: "com.a")
        det.forget(bundleID: "com.a")
        try expectNil(det.lastActiveDate(for: "com.a"))
    }
}

runner.suite("QuitterEngine") {
    let now = Date(timeIntervalSince1970: 2_000_000)
    let engine = QuitterEngine()
    func appList() -> [RunningApp] {
        [
            RunningApp(bundleID: "com.figma.figma", name: "Figma", pid: 100),
            RunningApp(bundleID: "com.tower.app", name: "Tower", pid: 101),
            RunningApp(bundleID: "com.apple.finder", name: "Finder", pid: 102),
            RunningApp(bundleID: "com.foreground.app", name: "Front", pid: 103)
        ]
    }

    runner.test("idleQuitsAppsOverThreshold") {
        var s = CuitSettings.default
        s.idleMinutes = 60
        let idle: [String: TimeInterval] = [
            "com.figma.figma": 3700, "com.tower.app": 1200,
            "com.apple.finder": 9999, "com.foreground.app": 0
        ]
        let actions = engine.decide(runningApps: appList(), idleSeconds: idle,
                                    settings: s, now: now, foregroundBundleID: "com.foreground.app")
        try expectEqual(actions, [.quit(bundleID: "com.figma.figma")])
    }
    runner.test("whitelistedAppsNeverQuit") {
        var s = CuitSettings.default
        s.idleMinutes = 1
        let idle = ["com.apple.finder": 99999.0]
        let actions = engine.decide(runningApps: appList(), idleSeconds: idle, settings: s, now: now)
        try expect(!actions.contains(.quit(bundleID: "com.apple.finder")))
    }
    runner.test("foregroundAppNeverQuit") {
        var s = CuitSettings.default
        s.idleMinutes = 1
        let idle = ["com.foreground.app": 99999.0]
        let actions = engine.decide(runningApps: appList(), idleSeconds: idle,
                                    settings: s, now: now, foregroundBundleID: "com.foreground.app")
        try expect(!actions.contains(.quit(bundleID: "com.foreground.app")))
    }
    runner.test("idleDisabledProducesNoIdleActions") {
        var s = CuitSettings.default
        s.idleEnabled = false
        let idle = ["com.figma.figma": 99999.0]
        let actions = engine.decide(runningApps: appList(), idleSeconds: idle, settings: s, now: now)
        try expect(actions.isEmpty)
    }
    runner.test("hideActionWhenConfigured") {
        var s = CuitSettings.default
        s.idleMinutes = 1; s.idleAction = .hide; s.whitelist.removeAll()
        let idle = ["com.figma.figma": 99999.0]
        let actions = engine.decide(
            runningApps: [RunningApp(bundleID: "com.figma.figma", name: "F", pid: 1)],
            idleSeconds: idle, settings: s, now: now)
        try expectEqual(actions, [.hide(bundleID: "com.figma.figma")])
    }
    runner.test("countdownFiresAfterDuration") {
        var s = CuitSettings.default
        s.idleEnabled = false
        let started = now.addingTimeInterval(-60 * 31)
        s.countdownRules = [
            CountdownRule(bundleID: "com.tower.app", displayName: "Tower",
                          minutes: 30, action: .quit, enabled: true, startedAt: started)
        ]
        let actions = engine.decide(runningApps: appList(), idleSeconds: [:], settings: s, now: now)
        try expectEqual(actions, [.quit(bundleID: "com.tower.app")])
    }
    runner.test("countdownDoesNotFireBeforeDuration") {
        var s = CuitSettings.default
        s.idleEnabled = false
        s.countdownRules = [
            CountdownRule(bundleID: "com.tower.app", displayName: "Tower",
                          minutes: 30, action: .quit, enabled: true,
                          startedAt: now.addingTimeInterval(-60 * 10))
        ]
        let actions = engine.decide(runningApps: appList(), idleSeconds: [:], settings: s, now: now)
        try expect(actions.isEmpty)
    }
    runner.test("disabledCountdownRuleIgnored") {
        var s = CuitSettings.default
        s.idleEnabled = false
        s.countdownRules = [
            CountdownRule(bundleID: "com.tower.app", displayName: "Tower",
                          minutes: 1, action: .quit, enabled: false,
                          startedAt: now.addingTimeInterval(-60 * 60))
        ]
        let actions = engine.decide(runningApps: appList(), idleSeconds: [:], settings: s, now: now)
        try expect(actions.isEmpty)
    }
}

runner.suite("CuitController") {
    runner.test("tickQuitsIdleApp") {
        let clock = FixedClock(Date(timeIntervalSince1970: 3_000_000))
        let detector = IdleDetector(clock: clock)
        let lister = StubAppLister(apps: [
            RunningApp(bundleID: "com.figma.figma", name: "Figma", pid: 1),
            RunningApp(bundleID: "com.apple.finder", name: "Finder", pid: 2)
        ], frontmost: "com.apple.finder")
        let quitter = StubAppQuitter()
        let storage = InMemorySettingsStorage(initial: {
            var s = CuitSettings.default; s.idleMinutes = 1; return s
        }())
        let ctrl = CuitController(detector: detector, lister: lister,
                                  quitter: quitter, storage: storage, clock: clock)
        _ = ctrl.tick()
        try expect(quitter.quitCalls.isEmpty)
        clock.advance(by: 120)
        let actions = ctrl.tick()
        try expectEqual(actions, [.quit(bundleID: "com.figma.figma")])
        try expectEqual(quitter.quitCalls, ["com.figma.figma"])
    }
    runner.test("foregroundAppKeepsRefreshed") {
        let clock = FixedClock()
        let detector = IdleDetector(clock: clock)
        let lister = StubAppLister(
            apps: [RunningApp(bundleID: "com.figma.figma", name: "Figma", pid: 1)],
            frontmost: "com.figma.figma")
        let quitter = StubAppQuitter()
        let storage = InMemorySettingsStorage(initial: {
            var s = CuitSettings.default; s.idleMinutes = 1; s.whitelist.removeAll(); return s
        }())
        let ctrl = CuitController(detector: detector, lister: lister,
                                  quitter: quitter, storage: storage, clock: clock)
        for _ in 0..<5 {
            clock.advance(by: 60)
            _ = ctrl.tick()
        }
        try expect(quitter.quitCalls.isEmpty)
    }
}

runner.suite("UpdateChecker") {
    runner.test("semVerParsesPlainAndVPrefixed") {
        try expectEqual(SemVer("1.2.3"), SemVer(1, 2, 3))
        try expectEqual(SemVer("v1.2.3"), SemVer(1, 2, 3))
        try expectEqual(SemVer("0.1"), SemVer(0, 1, 0))
        try expectNil(SemVer("garbage"))
    }
    runner.test("semVerOrdering") {
        try expect(SemVer(1, 0, 0) > SemVer(0, 9, 9))
        try expect(SemVer(1, 2, 3) > SemVer(1, 2, 2))
        try expect(SemVer(1, 3, 0) > SemVer(1, 2, 99))
        try expectEqual(SemVer(1, 0, 0), SemVer(1, 0, 0))
    }
    runner.test("gitHubPayloadParse") {
        let json = #"""
        {
          "tag_name": "v0.2.0",
          "html_url": "https://github.com/sliday/cuit/releases/tag/v0.2.0",
          "published_at": "2026-05-28T12:00:00Z"
        }
        """#.data(using: .utf8)!
        let info = try GitHubReleaseFetcher.parse(data: json)
        try expectEqual(info.version, SemVer(0, 2, 0))
        try expectEqual(info.tag, "v0.2.0")
        try expectNotNil(info.publishedAt)
    }
}

struct FakeFetcher: ReleaseFetcher {
    let result: ReleaseInfo
    func fetchLatest() async throws -> ReleaseInfo { result }
}

await runner.asyncTest("UpdateChecker › updateAvailableWhenNewerExists") {
    let fake = FakeFetcher(result: ReleaseInfo(
        tag: "v0.3.0", version: SemVer(0, 3, 0),
        htmlURL: URL(string: "https://github.com/sliday/cuit/releases/tag/v0.3.0")!,
        publishedAt: nil))
    let checker = UpdateChecker(fetcher: fake, currentVersion: SemVer(0, 1, 0))
    let r = try await checker.check()
    try expect(r.isUpdateAvailable)
    try expectEqual(r.latest.tag, "v0.3.0")
}

await runner.asyncTest("UpdateChecker › noUpdateWhenSameOrOlder") {
    let fake = FakeFetcher(result: ReleaseInfo(
        tag: "v0.1.0", version: SemVer(0, 1, 0),
        htmlURL: URL(string: "https://example.com")!, publishedAt: nil))
    let checker = UpdateChecker(fetcher: fake, currentVersion: SemVer(0, 1, 0))
    let r = try await checker.check()
    try expect(!r.isUpdateAvailable)
}

exit(runner.summary())
