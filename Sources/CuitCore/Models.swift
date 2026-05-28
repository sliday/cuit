import Foundation

public struct RunningApp: Equatable, Hashable, Sendable {
    public let bundleID: String
    public let name: String
    public let pid: Int32
    public let isHidden: Bool

    public init(bundleID: String, name: String, pid: Int32, isHidden: Bool = false) {
        self.bundleID = bundleID
        self.name = name
        self.pid = pid
        self.isHidden = isHidden
    }
}

public enum QuitAction: String, Codable, Equatable, Sendable, CaseIterable {
    case quit
    case hide
}

public enum CuitAction: Equatable, Sendable {
    case quit(bundleID: String)
    case hide(bundleID: String)
}

public struct CountdownRule: Codable, Equatable, Hashable, Sendable, Identifiable {
    public var id: String { bundleID }
    public let bundleID: String
    public var displayName: String
    public var minutes: Int
    public var action: QuitAction
    public var enabled: Bool
    public var startedAt: Date?

    public init(
        bundleID: String,
        displayName: String,
        minutes: Int,
        action: QuitAction = .quit,
        enabled: Bool = false,
        startedAt: Date? = nil
    ) {
        self.bundleID = bundleID
        self.displayName = displayName
        self.minutes = minutes
        self.action = action
        self.enabled = enabled
        self.startedAt = startedAt
    }
}
