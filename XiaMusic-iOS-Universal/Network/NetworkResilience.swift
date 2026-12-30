import Foundation

/// Live connectivity tier used for adaptive streaming, buffer targets, and
/// Myanmar/VPN high-latency resilience (adapted from Xia Music Android shared/).
enum NetworkTier: String, Sendable, Equatable {
    case strong = "STRONG"
    case moderate = "MODERATE"
    case weak = "WEAK"
    case offline = "OFFLINE"
}

/// Shared retry mathematics for HTTP and streaming load failures.
/// Permanent 4xx responses are never retried; transient 408/425/429/5xx and
/// transient socket/DNS errors use exponential backoff with jitter.
enum RetryPolicy {
    static let transientClientStatuses: Set<Int> = [408, 425, 429]

    static func isPermanentHttpStatus(_ statusCode: Int) -> Bool {
        (400..<500).contains(statusCode) && !transientClientStatuses.contains(statusCode)
    }

    static func shouldRetryHttpStatus(_ statusCode: Int) -> Bool {
        transientClientStatuses.contains(statusCode) || (500..<600).contains(statusCode)
    }

    static func shouldRetryError(_ error: Error) -> Bool {
        if error is CancellationError { return false }
        let ns = error as NSError
        if ns.domain == NSURLErrorDomain {
            switch URLError.Code(rawValue: ns.code) {
            case .timedOut,
                 .networkConnectionLost,
                 .cannotConnectToHost,
                 .cannotFindHost,
                 .dnsLookupFailed,
                 .notConnectedToInternet,
                 .resourceUnavailable,
                 .secureConnectionFailed:
                return true
            default:
                return false
            }
        }
        return false
    }

    static func delaySeconds(
        attempt: Int,
        baseSeconds: Double = 0.45,
        maxSeconds: Double = 8.0,
        jitterRatio: Double = 0.2
    ) -> Double {
        guard attempt > 0 else { return 0 }
        let safeBase = max(0.01, baseSeconds)
        let exponent = min(attempt - 1, 10)
        let raw = safeBase * pow(2.0, Double(exponent))
        let capped = min(raw, maxSeconds)
        let ratio = min(max(jitterRatio, 0.0), 0.9)
        let delta = capped * ratio * (Double.random(in: -1.0...1.0))
        return min(max(0, capped + delta), maxSeconds)
    }
}

/// Sliding-window EWMA throughput estimator (kbps) fed by audio/HTTP transfers.
final class PlaybackBandwidthMeter: @unchecked Sendable {
    static let shared = PlaybackBandwidthMeter()

    private let lock = NSLock()
    private var ewmaKbps: Int = 0
    private var lastSampleAt: TimeInterval = 0
    private let staleSeconds: TimeInterval = 90
    private let minSampleBytes: Int64 = 16_384

    @discardableResult
    func recordSample(bytes: Int64, durationSeconds: TimeInterval, now: TimeInterval = CFAbsoluteTimeGetCurrent()) -> Int {
        guard bytes >= minSampleBytes, durationSeconds > 0 else {
            return currentEstimateKbps(now: now)
        }
        let durationMs = durationSeconds * 1000.0
        let kbps = min(500_000, max(1, Int((Double(bytes) * 8.0) / durationMs)))
        lock.lock()
        defer { lock.unlock() }
        let stale = (now - lastSampleAt) > staleSeconds
        if ewmaKbps <= 0 || stale {
            ewmaKbps = kbps
        } else {
            ewmaKbps = max(1, (ewmaKbps * 7 + kbps * 3) / 10)
        }
        lastSampleAt = now
        return ewmaKbps
    }

    func currentEstimateKbps(now: TimeInterval = CFAbsoluteTimeGetCurrent()) -> Int {
        lock.lock()
        defer { lock.unlock() }
        if ewmaKbps > 0 && (now - lastSampleAt) <= staleSeconds {
            return ewmaKbps
        }
        return 0
    }

    func reset() {
        lock.lock()
        ewmaKbps = 0
        lastSampleAt = 0
        lock.unlock()
    }
}

/// Dynamic playout buffer targets tuned per NetworkTier for slow/VPN links.
struct AudioBufferTarget: Equatable, Sendable {
    let minMs: Int
    let maxMs: Int
    let startMs: Int
    let rebufferMs: Int
}

enum AudioBufferPolicy {
    static func target(
        tier: NetworkTier,
        farBufferMs: Int = 120_000,
        startPlaybackMs: Int = 800,
        resumePlaybackMs: Int = 2_000
    ) -> AudioBufferTarget {
        switch tier {
        case .strong:
            return AudioBufferTarget(
                minMs: 20_000,
                maxMs: farBufferMs,
                startMs: startPlaybackMs,
                rebufferMs: resumePlaybackMs
            )
        case .moderate:
            return AudioBufferTarget(
                minMs: 30_000,
                maxMs: farBufferMs,
                startMs: max(startPlaybackMs, 1_200),
                rebufferMs: max(resumePlaybackMs, 3_000)
            )
        case .weak:
            return AudioBufferTarget(
                minMs: 45_000,
                maxMs: farBufferMs,
                startMs: max(startPlaybackMs, 1_600),
                rebufferMs: max(resumePlaybackMs, 4_500)
            )
        case .offline:
            return AudioBufferTarget(
                minMs: 15_000,
                maxMs: farBufferMs,
                startMs: startPlaybackMs,
                rebufferMs: resumePlaybackMs
            )
        }
    }
}

/// Adaptive bitrate ceiling combining user ceiling, live NetworkTier,
/// measured EWMA throughput, and recent stall status.
enum AdaptiveStreamingPolicy {
    static func effectiveBitrateCapKbps(
        userCeilingKbps: Int,
        networkTier: NetworkTier,
        measuredBandwidthKbps: Int,
        stalledRecently: Bool
    ) -> Int {
        guard userCeilingKbps > 0 else { return userCeilingKbps }
        if userCeilingKbps <= 96 { return userCeilingKbps }
        let measured = max(0, measuredBandwidthKbps)
        let budget = measured > 0 ? max(1, (measured * 5) / 6) : Int.max

        if userCeilingKbps <= 160 {
            if stalledRecently && networkTier == .weak { return min(userCeilingKbps, 96) }
            if networkTier == .weak { return min(userCeilingKbps, min(budget, 128)) }
            return userCeilingKbps
        }

        if stalledRecently && networkTier == .weak {
            return min(userCeilingKbps, 96)
        }
        if stalledRecently {
            return min(userCeilingKbps, 160)
        }
        if networkTier == .weak {
            return min(userCeilingKbps, min(budget, 160))
        }
        if (1...250).contains(measured) {
            return min(userCeilingKbps, budget)
        }
        return userCeilingKbps
    }
}

/// Coalesces concurrent identical async requests and optionally caches
/// successful results for `ttlSeconds`. Failures and cancellations are never cached.
actor RequestCoalescer<Key: Hashable & Sendable, Value: Sendable> {
    private struct CachedEntry {
        let value: Value
        let expiresAt: TimeInterval
    }

    private let ttlSeconds: TimeInterval
    private let maxEntries: Int
    private let nowProvider: @Sendable () -> TimeInterval
    private var cache: [Key: CachedEntry] = [:]
    private var inFlight: [Key: Task<Value, Error>] = [:]

    init(
        ttlSeconds: TimeInterval,
        maxEntries: Int = 128,
        nowProvider: @escaping @Sendable () -> TimeInterval = { CFAbsoluteTimeGetCurrent() }
    ) {
        self.ttlSeconds = ttlSeconds
        self.maxEntries = maxEntries
        self.nowProvider = nowProvider
    }

    func getIfFresh(_ key: Key) -> Value? {
        guard ttlSeconds > 0, let entry = cache[key] else { return nil }
        if nowProvider() < entry.expiresAt { return entry.value }
        cache.removeValue(forKey: key)
        return nil
    }

    func getOrFetch(
        _ key: Key,
        allowCacheRead: Bool = true,
        allowCacheWrite: Bool = true,
        fetch: @escaping @Sendable () async throws -> Value
    ) async throws -> Value {
        while true {
            try Task.checkCancellation()
            if allowCacheRead, let hit = getIfFresh(key) {
                return hit
            }
            if let existing = inFlight[key] {
                do {
                    return try await existing.value
                } catch is CancellationError {
                    // Only rethrow if the waiter itself was cancelled; otherwise promote and retry.
                    try Task.checkCancellation()
                    continue
                }
            }
            let task = Task<Value, Error> {
                try await fetch()
            }
            inFlight[key] = task
            do {
                let result = try await task.value
                if inFlight[key] != nil { inFlight.removeValue(forKey: key) }
                if allowCacheWrite && ttlSeconds > 0 {
                    put(key, value: result)
                }
                return result
            } catch {
                inFlight.removeValue(forKey: key)
                throw error
            }
        }
    }

    func put(_ key: Key, value: Value) {
        guard ttlSeconds > 0 else { return }
        let now = nowProvider()
        if cache.count >= maxEntries {
            cache = cache.filter { now < $0.value.expiresAt }
            while cache.count >= maxEntries, let oldest = cache.min(by: { $0.value.expiresAt < $1.value.expiresAt }) {
                cache.removeValue(forKey: oldest.key)
            }
        }
        cache[key] = CachedEntry(value: value, expiresAt: now + ttlSeconds)
    }

    func invalidate(where predicate: (Key) -> Bool) {
        for key in cache.keys where predicate(key) {
            cache.removeValue(forKey: key)
        }
    }

    func clear() {
        cache.removeAll()
        for task in inFlight.values { task.cancel() }
        inFlight.removeAll()
    }

    var cacheCount: Int { cache.count }
}

/// Coalescing DoH (1.1.1.1 / 8.8.8.8) bootstrap pre-resolver for unstable/VPN DNS.
actor ResilientDns {
    static let shared = ResilientDns()

    private struct CacheEntry {
        let addresses: [String]
        let resolvedAt: TimeInterval
    }

    private var cache: [String: CacheEntry] = [:]
    private var inFlight: [String: Task<[String], Never>] = [:]
    private let freshTTL: TimeInterval = 60
    private let staleTTL: TimeInterval = 300

    private lazy var dohSession: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 2.5
        config.timeoutIntervalForResource = 2.5
        return URLSession(configuration: config)
    }()

    func clear() {
        cache.removeAll()
    }

    func warmHostIfNeeded(_ host: String) async -> [String] {
        let key = host.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !key.isEmpty, !Self.isLocalHost(key), !Self.isIPLiteral(key) else { return [] }
        let now = CFAbsoluteTimeGetCurrent()
        if let entry = cache[key], now - entry.resolvedAt <= freshTTL {
            return entry.addresses
        }
        if let existing = inFlight[key] {
            return await existing.value
        }
        let task = Task<[String], Never> { [weak self] in
            guard let self else { return [] }
            let resolved = await self.queryDoh(host: key)
            return resolved
        }
        inFlight[key] = task
        let result = await task.value
        inFlight.removeValue(forKey: key)
        if !result.isEmpty {
            cache[key] = CacheEntry(addresses: result, resolvedAt: CFAbsoluteTimeGetCurrent())
            return result
        }
        if let stale = cache[key], CFAbsoluteTimeGetCurrent() - stale.resolvedAt <= staleTTL {
            return stale.addresses
        }
        return []
    }

    private func queryDoh(host: String) async -> [String] {
        guard let encoded = host.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else { return [] }
        let endpoints = [
            "https://1.1.1.1/dns-query?name=\(encoded)&type=A",
            "https://8.8.8.8/resolve?name=\(encoded)&type=A",
        ]
        for raw in endpoints {
            guard let url = URL(string: raw) else { continue }
            var req = URLRequest(url: url)
            req.setValue("application/dns-json", forHTTPHeaderField: "Accept")
            if let (data, resp) = try? await dohSession.data(for: req),
               let http = resp as? HTTPURLResponse,
               (200..<300).contains(http.statusCode) {
                let parsed = Self.parseDohJson(data)
                if !parsed.isEmpty { return parsed }
            }
        }
        return []
    }

    static func parseDohJson(_ data: Data) -> [String] {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              (json["Status"] as? Int ?? 0) == 0,
              let answers = json["Answer"] as? [[String: Any]] else { return [] }
        return answers.compactMap { row in
            guard let type = row["type"] as? Int, (type == 1 || type == 28),
                  let addr = (row["data"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  isIPLiteral(addr) else { return nil }
            return addr
        }
    }

    static func isIPLiteral(_ host: String) -> Bool {
        var sin = in_addr()
        if host.withCString({ inet_pton(AF_INET, $0, &sin) }) == 1 { return true }
        var sin6 = in6_addr()
        return host.withCString({ inet_pton(AF_INET6, $0, &sin6) }) == 1
    }

    static func isLocalHost(_ host: String) -> Bool {
        host == "localhost" || !host.contains(".") || host.hasSuffix(".local") || host.hasSuffix(".lan")
    }
}
