import Foundation
import QuartzCore

/// iOS 15.0+ compatibility helpers for Swift Concurrency sleeps, locks, regex, locale, and monotonic timing.
extension Task where Success == Never, Failure == Never {
    static func compatSleep(seconds: Double) async throws {
        let ns = UInt64(max(0, seconds) * 1_000_000_000)
        try await Task.sleep(nanoseconds: ns)
    }

    static func compatSleep(milliseconds: Int) async throws {
        let ns = UInt64(max(0, milliseconds)) * 1_000_000
        try await Task.sleep(nanoseconds: ns)
    }

    static func compatSleep(milliseconds: Int64) async throws {
        let ns = UInt64(max(0, milliseconds)) * 1_000_000
        try await Task.sleep(nanoseconds: ns)
    }
}

/// Duration value compatible with iOS 15.0+ (fallback for Swift.Duration).
struct CompatDuration: Comparable, Hashable, Sendable {
    let seconds: TimeInterval

    init(seconds: TimeInterval) {
        self.seconds = seconds
    }

    static func seconds(_ value: Double) -> CompatDuration {
        CompatDuration(seconds: value)
    }

    static func seconds(_ value: Int) -> CompatDuration {
        CompatDuration(seconds: Double(value))
    }

    static func milliseconds(_ value: Int) -> CompatDuration {
        CompatDuration(seconds: Double(value) / 1000.0)
    }

    static func < (lhs: CompatDuration, rhs: CompatDuration) -> Bool {
        lhs.seconds < rhs.seconds
    }
}

/// Monotonic elapsed timer compatible with iOS 15.0+ (fallback for ContinuousClock).
struct CompatInstant: Comparable, Hashable, Sendable {
    let timestamp: CFTimeInterval

    static var now: CompatInstant {
        CompatInstant(timestamp: CACurrentMediaTime())
    }

    func elapsedDescription(to end: CompatInstant = .now) -> String {
        let ms = max(0, (end.timestamp - timestamp) * 1000.0)
        return String(format: "%.0f ms", ms)
    }

    static func < (lhs: CompatInstant, rhs: CompatInstant) -> Bool {
        lhs.timestamp < rhs.timestamp
    }

    static func + (lhs: CompatInstant, rhs: CompatDuration) -> CompatInstant {
        CompatInstant(timestamp: lhs.timestamp + rhs.seconds)
    }

    static func + (lhs: CompatInstant, rhs: DispatchTimeInterval) -> CompatInstant {
        let delta: TimeInterval
        switch rhs {
        case .seconds(let s): delta = TimeInterval(s)
        case .milliseconds(let ms): delta = TimeInterval(ms) / 1_000.0
        case .microseconds(let us): delta = TimeInterval(us) / 1_000_000.0
        case .nanoseconds(let ns): delta = TimeInterval(ns) / 1_000_000_000.0
        case .never: delta = .greatestFiniteMagnitude
        @unknown default: delta = 0
        }
        return CompatInstant(timestamp: lhs.timestamp + delta)
    }

    static func - (lhs: CompatInstant, rhs: CompatInstant) -> CompatDuration {
        CompatDuration(seconds: lhs.timestamp - rhs.timestamp)
    }
}

/// Thread-safe state lock compatible with iOS 15.0+ (replaces OSAllocatedUnfairLock / Synchronization.Mutex).
final class CompatLock<State>: @unchecked Sendable {
    private let lock = NSLock()
    private var state: State

    init(_ initialState: State) {
        self.state = initialState
    }

    init(initialState: State) {
        self.state = initialState
    }

    func withLock<R>(_ body: (inout State) throws -> R) rethrows -> R {
        lock.lock()
        defer { lock.unlock() }
        return try body(&state)
    }

    func withLockIfAvailable<R>(_ body: (inout State) throws -> R) rethrows -> R? {
        guard lock.try() else { return nil }
        defer { lock.unlock() }
        return try body(&state)
    }
}

extension Locale {
    var compatRegionCode: String? {
        if #available(iOS 16.0, *) {
            return region?.identifier
        }
        return regionCode
    }
}

enum CompatDurationFormat {
    static func units(seconds: Int, wide: Bool) -> String {
        let formatter = DateComponentsFormatter()
        formatter.allowedUnits = seconds < 3_600 ? [.minute] : [.hour, .minute]
        formatter.unitsStyle = wide ? .full : .abbreviated
        formatter.zeroFormattingBehavior = .dropAll
        let clamped = max(60, (seconds / 60) * 60)
        return formatter.string(from: TimeInterval(clamped)) ?? "\(max(1, seconds / 60)) min"
    }
}

func compatAsyncResult<T>(_ body: () async throws -> T) async -> Result<T, Error> {
    do {
        return .success(try await body())
    } catch {
        return .failure(error)
    }
}

enum CompatRegex {
    static func firstGroups(in text: String, pattern: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let ns = text as NSString
        guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else {
            return nil
        }
        return (0..<match.numberOfRanges).map { idx in
            let range = match.range(at: idx)
            guard range.location != NSNotFound else { return "" }
            return ns.substring(with: range)
        }
    }
}
