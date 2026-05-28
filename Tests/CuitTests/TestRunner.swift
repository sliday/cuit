import Foundation

public final class TestRunner {
    public private(set) var passed = 0
    public private(set) var failed = 0
    public private(set) var failures: [String] = []
    private var currentSuite = ""
    private var currentTest = ""

    public init() {}

    public func suite(_ name: String, _ body: () throws -> Void) {
        currentSuite = name
        print("\u{001B}[1m\(name)\u{001B}[0m")
        do { try body() }
        catch {
            failed += 1
            failures.append("\(name) crashed: \(error)")
        }
    }

    public func test(_ name: String, _ body: () throws -> Void) {
        currentTest = name
        do {
            try body()
            passed += 1
            print("  \u{001B}[32m✓\u{001B}[0m \(name)")
        } catch {
            failed += 1
            let msg = "\(currentSuite) › \(name): \(error)"
            failures.append(msg)
            print("  \u{001B}[31m✗\u{001B}[0m \(name) — \(error)")
        }
    }

    public func asyncTest(_ name: String, _ body: () async throws -> Void) async {
        currentTest = name
        do {
            try await body()
            passed += 1
            print("  \u{001B}[32m✓\u{001B}[0m \(name)")
        } catch {
            failed += 1
            let msg = "\(currentSuite) › \(name): \(error)"
            failures.append(msg)
            print("  \u{001B}[31m✗\u{001B}[0m \(name) — \(error)")
        }
    }

    public func summary() -> Int32 {
        print("")
        if failed == 0 {
            print("\u{001B}[32m\(passed) passed\u{001B}[0m")
            return 0
        } else {
            print("\u{001B}[31m\(failed) failed\u{001B}[0m, \(passed) passed")
            return 1
        }
    }
}

public struct AssertError: Error, CustomStringConvertible {
    public let message: String
    public init(_ message: String) { self.message = message }
    public var description: String { message }
}

public func expect(_ condition: @autoclosure () -> Bool, _ message: String = "expectation failed",
                   file: String = #file, line: Int = #line) throws {
    if !condition() {
        throw AssertError("\(message) at \((file as NSString).lastPathComponent):\(line)")
    }
}

public func expectEqual<T: Equatable>(_ a: T, _ b: T, _ message: String = "",
                                       file: String = #file, line: Int = #line) throws {
    if a != b {
        let detail = message.isEmpty ? "\(a) != \(b)" : "\(message): \(a) != \(b)"
        throw AssertError("\(detail) at \((file as NSString).lastPathComponent):\(line)")
    }
}

public func expectClose(_ a: Double, _ b: Double, _ tolerance: Double = 0.001,
                        file: String = #file, line: Int = #line) throws {
    if abs(a - b) > tolerance {
        throw AssertError("\(a) not close to \(b) (±\(tolerance)) at \((file as NSString).lastPathComponent):\(line)")
    }
}

public func expectNil<T>(_ value: T?, file: String = #file, line: Int = #line) throws {
    if value != nil {
        throw AssertError("expected nil at \((file as NSString).lastPathComponent):\(line)")
    }
}

public func expectNotNil<T>(_ value: T?, file: String = #file, line: Int = #line) throws {
    if value == nil {
        throw AssertError("expected non-nil at \((file as NSString).lastPathComponent):\(line)")
    }
}
