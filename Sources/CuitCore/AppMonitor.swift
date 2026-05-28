import Foundation
#if canImport(AppKit)
import AppKit
#endif

public protocol AppLister: Sendable {
    func list() -> [RunningApp]
    func frontmostBundleID() -> String?
}

public protocol AppQuitter: Sendable {
    func quit(bundleID: String) -> Bool
    func hide(bundleID: String) -> Bool
}

#if canImport(AppKit)
public struct WorkspaceAppLister: AppLister {
    public init() {}

    public func list() -> [RunningApp] {
        NSWorkspace.shared.runningApplications.compactMap { app in
            guard
                app.activationPolicy == .regular,
                let bid = app.bundleIdentifier
            else { return nil }
            return RunningApp(
                bundleID: bid,
                name: app.localizedName ?? bid,
                pid: app.processIdentifier,
                isHidden: app.isHidden
            )
        }
    }

    public func frontmostBundleID() -> String? {
        NSWorkspace.shared.frontmostApplication?.bundleIdentifier
    }
}

public struct WorkspaceAppQuitter: AppQuitter {
    public init() {}

    public func quit(bundleID: String) -> Bool {
        let apps = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
        guard !apps.isEmpty else { return false }
        var ok = false
        for app in apps {
            if app.terminate() { ok = true }
        }
        return ok
    }

    public func hide(bundleID: String) -> Bool {
        let apps = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
        guard !apps.isEmpty else { return false }
        var ok = false
        for app in apps {
            if app.hide() { ok = true }
        }
        return ok
    }
}
#endif

public final class StubAppLister: AppLister, @unchecked Sendable {
    public var apps: [RunningApp]
    public var frontmost: String?

    public init(apps: [RunningApp] = [], frontmost: String? = nil) {
        self.apps = apps
        self.frontmost = frontmost
    }

    public func list() -> [RunningApp] { apps }
    public func frontmostBundleID() -> String? { frontmost }
}

public final class StubAppQuitter: AppQuitter, @unchecked Sendable {
    public private(set) var quitCalls: [String] = []
    public private(set) var hideCalls: [String] = []
    private let lock = NSLock()

    public init() {}

    public func quit(bundleID: String) -> Bool {
        lock.lock(); defer { lock.unlock() }
        quitCalls.append(bundleID)
        return true
    }

    public func hide(bundleID: String) -> Bool {
        lock.lock(); defer { lock.unlock() }
        hideCalls.append(bundleID)
        return true
    }
}
