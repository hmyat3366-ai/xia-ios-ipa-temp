import XCTest
@testable import XiaMusic

final class NetworkResilienceTests: XCTestCase {
    func testRetryPolicySkipsPermanent4xxAndRetriesTransient5xx() {
        XCTAssertTrue(RetryPolicy.isPermanentHttpStatus(404))
        XCTAssertTrue(RetryPolicy.isPermanentHttpStatus(403))
        XCTAssertFalse(RetryPolicy.isPermanentHttpStatus(429))
        XCTAssertFalse(RetryPolicy.isPermanentHttpStatus(408))

        XCTAssertTrue(RetryPolicy.shouldRetryHttpStatus(429))
        XCTAssertTrue(RetryPolicy.shouldRetryHttpStatus(503))
        XCTAssertFalse(RetryPolicy.shouldRetryHttpStatus(404))

        let delay1 = RetryPolicy.delaySeconds(attempt: 1, baseSeconds: 0.45, maxSeconds: 8.0, jitterRatio: 0.2)
        let delay3 = RetryPolicy.delaySeconds(attempt: 3, baseSeconds: 0.45, maxSeconds: 8.0, jitterRatio: 0.2)
        XCTAssertGreaterThan(delay1, 0.3)
        XCTAssertLessThanOrEqual(delay3, 8.0)
    }

    func testRequestCoalescerDeduplicatesAndNeverCachesFailure() async throws {
        var now: TimeInterval = 100
        let coalescer = RequestCoalescer<String, String>(ttlSeconds: 10, nowProvider: { now })
        actor Counter {
            var count = 0
            func inc() -> Int { count += 1; return count }
        }
        let counter = Counter()

        async let a = coalescer.getOrFetch("k") {
            try await Task.sleep(nanoseconds: 20_000_000)
            let n = await counter.inc()
            return "val-\(n)"
        }
        async let b = coalescer.getOrFetch("k") {
            let n = await counter.inc()
            return "val-\(n)"
        }
        let (ra, rb) = try await (a, b)
        XCTAssertEqual(ra, "val-1")
        XCTAssertEqual(rb, "val-1")
        let callsAfterHit = await counter.count
        XCTAssertEqual(callsAfterHit, 1)

        // Fresh cache hit
        now += 5
        let cached = try await coalescer.getOrFetch("k") { "should-not-run" }
        XCTAssertEqual(cached, "val-1")

        // Expired -> refetches
        now += 6
        let refreshed = try await coalescer.getOrFetch("k") {
            let n = await counter.inc()
            return "val-\(n)"
        }
        XCTAssertEqual(refreshed, "val-2")

        // Failures are never cached
        do {
            _ = try await coalescer.getOrFetch("err") {
                throw URLError(.timedOut)
            }
            XCTFail("Expected timeout error")
        } catch {}

        let recovered = try await coalescer.getOrFetch("err") { "ok" }
        XCTAssertEqual(recovered, "ok")
    }

    func testAdaptiveStreamingAndBufferPolicyUnderWeakVpn() {
        let cap = AdaptiveStreamingPolicy.effectiveBitrateCapKbps(
            userCeilingKbps: 320,
            networkTier: .weak,
            measuredBandwidthKbps: 240,
            stalledRecently: true
        )
        XCTAssertEqual(cap, 96)

        let buf = AudioBufferPolicy.target(tier: .weak, farBufferMs: 120_000)
        XCTAssertEqual(buf.minMs, 45_000)
        XCTAssertGreaterThanOrEqual(buf.rebufferMs, 4_500)
    }

    func testDohJsonParserExtractsIPv4Addresses() {
        let payload = """
        {"Status":0,"Answer":[{"name":"music.youtube.com.","type":1,"TTL":120,"data":"142.250.190.78"}]}
        """
        let ips = ResilientDns.parseDohJson(Data(payload.utf8))
        XCTAssertEqual(ips, ["142.250.190.78"])
    }
}
