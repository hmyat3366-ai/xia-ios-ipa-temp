import Foundation
import QuartzCore

/// iOS 15.0+ compatibility helpers for Swift Concurrency sleeps and monotonic timing.
extension Task where Success == Never, Failure == Never {
    static func compatSleep(seconds: Double) async throws {
        let ns = UInt64(max(0, seconds) * 1_000_000_000)
        try await Task.sleep(nanoseconds: ns)
    }

    static func compatSleep(milliseconds: Int) async throws {
        let ns = UInt64(max(0, milliseconds)) * 1_000_000
        try await Task.sleep(nanoseconds: ns)
    }
}

/// Monotonic elapsed timer compatible with iOS 15.0+ (fallback for ContinuousClock).
struct CompatInstant: Sendable {
    let timestamp: CFTimeInterval

    static var now: CompatInstant {
        CompatInstant(timestamp: CACurrentMediaTime())
    }

    func elapsedDescription(to end: CompatInstant = .now) -> String {
        let ms = max(0, (end.timestamp - timestamp) * 1000.0)
        return String(format: "%.0f ms", ms)
    }
}
