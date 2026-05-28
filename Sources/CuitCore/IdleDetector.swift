import Foundation

public protocol Clock: Sendable {
    func now() -> Date
}

public struct SystemClock: Clock {
    public init() {}
    public func now() -> Date { Date() }
}

public final class FixedClock: Clock, @unchecked Sendable {
    public var current: Date
    private let lock = NSLock()

    public init(_ start: Date = Date()) { self.current = start }

    public func now() -> Date {
        lock.lock(); defer { lock.unlock() }
        return current
    }

    public func advance(by seconds: TimeInterval) {
        lock.lock(); defer { lock.unlock() }
        current = current.addingTimeInterval(seconds)
    }
}

public final class IdleDetector: @unchecked Sendable {
    private var lastActive: [String: Date] = [:]
    private let clock: Clock
    private let lock = NSLock()

    public init(clock: Clock = SystemClock()) {
        self.clock = clock
    }

    public func markActive(bundleID: String) {
        lock.lock(); defer { lock.unlock() }
        lastActive[bundleID] = clock.now()
    }

    public func registerIfMissing(bundleID: String) {
        lock.lock(); defer { lock.unlock() }
        if lastActive[bundleID] == nil {
            lastActive[bundleID] = clock.now()
        }
    }

    public func idleSeconds(for bundleID: String) -> TimeInterval {
        lock.lock(); defer { lock.unlock() }
        guard let last = lastActive[bundleID] else { return 0 }
        return max(0, clock.now().timeIntervalSince(last))
    }

    public func lastActiveDate(for bundleID: String) -> Date? {
        lock.lock(); defer { lock.unlock() }
        return lastActive[bundleID]
    }

    public func forget(bundleID: String) {
        lock.lock(); defer { lock.unlock() }
        lastActive.removeValue(forKey: bundleID)
    }

    public func snapshot() -> [String: Date] {
        lock.lock(); defer { lock.unlock() }
        return lastActive
    }
}
