import Foundation
import CryptoKit

/// Request identity contains no credentials.
struct PageContext: Sendable, Equatable {
    let identity: String
    let generation: Int64
    let locale: String
    let region: String

    var partition: String {
        PageRequestCoordinator.digest([identity, locale, region].joined(separator: "\u{0}"))
    }
}

/// Coalesces in-flight page requests and provides short-TTL resilience for slow/VPN links.
actor PageRequestCoordinator {
    static let shared = PageRequestCoordinator()
    private struct Flight { let id: UUID; let task: Task<any Sendable, Error> }
    private struct CachedPage { let value: any Sendable; let expiresAt: TimeInterval }
    private var flights: [String: Flight] = [:]
    private var shortCache: [String: CachedPage] = [:]
    private let shortTTL: TimeInterval = 45
    private var revision: UInt64 = 0

    nonisolated static func digest(_ value: String) -> String {
        SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    func fetch<T: Sendable>(_ name: String, context: PageContext, force: Bool = false,
               currentGeneration: @escaping @Sendable () -> Int64,
               network: @escaping @Sendable () async throws -> T) async throws -> T {
        guard currentGeneration() == context.generation else { throw CancellationError() }
        let key = context.partition + ":\(context.generation):" + name + ":" + String(reflecting: T.self)
        let now = CFAbsoluteTimeGetCurrent()
        if !force, let cached = shortCache[key], now < cached.expiresAt, let typed = cached.value as? T {
            return typed
        }
        let version = revision
        let flight: Flight
        if let existing = flights[key] { flight = existing }
        else {
            flight = Flight(id: UUID(), task: Task {
                var lastErr: Error = CancellationError()
                for attempt in 0..<2 {
                    do {
                        return try await network()
                    } catch {
                        if error is CancellationError { throw error }
                        lastErr = error
                        if attempt == 0 {
                            let delay = RetryPolicy.delaySeconds(attempt: 1, baseSeconds: 0.4, maxSeconds: 2.0)
                            try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
                        }
                    }
                }
                throw lastErr
            })
            flights[key] = flight
        }
        defer { if flights[key]?.id == flight.id { flights.removeValue(forKey: key) } }
        let data = try await flight.task.value
        try Task.checkCancellation()
        guard currentGeneration() == context.generation, version == revision else { throw CancellationError() }
        guard let value = data as? T else { throw URLError(.cannotDecodeContentData) }
        shortCache[key] = CachedPage(value: value, expiresAt: CFAbsoluteTimeGetCurrent() + shortTTL)
        if shortCache.count > 48 {
            let t = CFAbsoluteTimeGetCurrent()
            shortCache = shortCache.filter { t < $0.value.expiresAt }
        }
        return value
    }

    func invalidate(partition: String? = nil) {
        revision &+= 1
        shortCache.removeAll()
        flights.values.forEach { $0.task.cancel() }; flights.removeAll()
    }
    /// One-time removal of the retired page cache, outside the main actor.
    func removeLegacyCache() {
        let folder = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Xia Music/pages-v1", isDirectory: true)
        try? FileManager.default.removeItem(at: folder)
    }
}
