import Foundation

public struct CuitSettings: Codable, Equatable, Sendable {
    public var idleEnabled: Bool
    public var idleMinutes: Int
    public var idleAction: QuitAction
    public var whitelist: Set<String>
    public var countdownRules: [CountdownRule]
    public var closeToQuitEnabled: Bool
    public var closeToQuitBundleIDs: Set<String>
    public var dailyResetEnabled: Bool
    public var dailyResetHour: Int
    public var launchAtLogin: Bool

    public static let `default` = CuitSettings(
        idleEnabled: true,
        idleMinutes: 60,
        idleAction: .quit,
        whitelist: [
            "com.apple.finder",
            "com.apple.systempreferences",
            "com.apple.dock"
        ],
        countdownRules: [],
        closeToQuitEnabled: false,
        closeToQuitBundleIDs: [],
        dailyResetEnabled: false,
        dailyResetHour: 4,
        launchAtLogin: false
    )

    public init(
        idleEnabled: Bool,
        idleMinutes: Int,
        idleAction: QuitAction,
        whitelist: Set<String>,
        countdownRules: [CountdownRule],
        closeToQuitEnabled: Bool,
        closeToQuitBundleIDs: Set<String>,
        dailyResetEnabled: Bool,
        dailyResetHour: Int,
        launchAtLogin: Bool
    ) {
        self.idleEnabled = idleEnabled
        self.idleMinutes = idleMinutes
        self.idleAction = idleAction
        self.whitelist = whitelist
        self.countdownRules = countdownRules
        self.closeToQuitEnabled = closeToQuitEnabled
        self.closeToQuitBundleIDs = closeToQuitBundleIDs
        self.dailyResetEnabled = dailyResetEnabled
        self.dailyResetHour = dailyResetHour
        self.launchAtLogin = launchAtLogin
    }
}

public protocol SettingsStorage: Sendable {
    func load() -> CuitSettings
    func save(_ settings: CuitSettings)
}

public final class UserDefaultsSettingsStorage: SettingsStorage, @unchecked Sendable {
    private static let key = "cuit.settings.v1"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func load() -> CuitSettings {
        guard let data = defaults.data(forKey: Self.key) else { return .default }
        return (try? JSONDecoder().decode(CuitSettings.self, from: data)) ?? .default
    }

    public func save(_ settings: CuitSettings) {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        defaults.set(data, forKey: Self.key)
    }
}

public final class InMemorySettingsStorage: SettingsStorage, @unchecked Sendable {
    private var current: CuitSettings
    private let lock = NSLock()

    public init(initial: CuitSettings = .default) {
        self.current = initial
    }

    public func load() -> CuitSettings {
        lock.lock(); defer { lock.unlock() }
        return current
    }

    public func save(_ settings: CuitSettings) {
        lock.lock(); defer { lock.unlock() }
        current = settings
    }
}
