import Foundation
import BitChordShared

/// Native HTTP client with credential-boundary enforcement, transient exponential
/// backoff with jitter (`RetryPolicy`), DoH DNS warmup on lookup failures, and
/// live bandwidth reporting for Myanmar/VPN resilience.
final class GuardedHTTP: NSObject, @unchecked Sendable {
    static let shared = GuardedHTTP()

    func data(for request: URLRequest, maxAttempts: Int = 3) async throws -> Data {
        var lastError: Error = URLError(.badServerResponse)
        for attempt in 0..<max(1, maxAttempts) {
            try Task.checkCancellation()
            let started = CFAbsoluteTimeGetCurrent()
            do {
                let (data, http) = try await response(to: request)
                let elapsed = CFAbsoluteTimeGetCurrent() - started
                if (200..<300).contains(http.statusCode) {
                    if elapsed > 3.5 {
                        await MainActor.run { NetworkQuality.shared.reportHighLatency() }
                    } else {
                        await MainActor.run { NetworkQuality.shared.reportTransferBytes(Int64(data.count), durationSeconds: elapsed) }
                    }
                    return data
                }
                if RetryPolicy.isPermanentHttpStatus(http.statusCode) || !RetryPolicy.shouldRetryHttpStatus(http.statusCode) {
                    throw URLError(.badServerResponse)
                }
                lastError = URLError(.badServerResponse)
            } catch {
                if error is CancellationError { throw error }
                lastError = error
                let ns = error as NSError
                if ns.domain == NSURLErrorDomain,
                   ns.code == URLError.cannotFindHost.rawValue || ns.code == URLError.dnsLookupFailed.rawValue,
                   let host = request.url?.host {
                    _ = await ResilientDns.shared.warmHostIfNeeded(host)
                }
                if !RetryPolicy.shouldRetryError(error) { throw error }
            }

            if attempt + 1 < maxAttempts {
                await MainActor.run { NetworkQuality.shared.reportStallOrTimeout() }
                let delay = RetryPolicy.delaySeconds(attempt: attempt + 1)
                let ns = UInt64((delay * 1_000_000_000).rounded())
                try await Task.sleep(nanoseconds: ns)
            }
        }
        throw lastError
    }

    /// The first answer that isn't a redirect, whatever its status.
    func response(to request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        guard let endpoint = request.url, ["http", "https"].contains(endpoint.scheme ?? ""),
              endpoint.user == nil, endpoint.password == nil else { throw URLError(.unsupportedURL) }
        var current = request
        for hop in 0...5 {
            guard let from = current.url, let session = ProxyTransport.shared.session(for: from)
            else { throw URLError(.badServerResponse) }
            let (data, response) = try await session.data(for: current)
            guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
            guard [301, 302, 303, 307, 308].contains(http.statusCode) else { return (data, http) }
            guard ["GET", "HEAD"].contains(current.httpMethod ?? "GET"),
                  let location = http.value(forHTTPHeaderField: "Location"),
                  let to = URL(string: location, relativeTo: from)?.absoluteURL
            else { throw URLError(.badServerResponse) }
            guard hop < 5 else { throw URLError(.httpTooManyRedirects) }
            let sensitive = (current.allHTTPHeaderFields ?? [:]).keys.contains {
                ["authorization", "cookie", "proxy-authorization", "x-api-key"].contains($0.lowercased())
                    || $0.lowercased().hasPrefix("x-goog-")
            }
            guard CredentialPolicy.shared.mayRedirect(from: from.absoluteString, to: to.absoluteString,
                                                       carriesCredentials: sensitive)
            else { throw URLError(.redirectToNonExistentLocation) }
            if !Self.sameOrigin(from, to) {
                for key in ["Origin", "X-Origin", "Referer", "Host"] {
                    current.setValue(nil, forHTTPHeaderField: key)
                }
            }
            current.url = to
        }
        throw URLError(.httpTooManyRedirects)
    }

    static func sameOrigin(_ first: URL, _ second: URL) -> Bool {
        let port: (URL) -> Int? = { $0.port ?? ($0.scheme == "https" ? 443 : $0.scheme == "http" ? 80 : nil) }
        return first.scheme?.lowercased() == second.scheme?.lowercased() &&
            first.host?.lowercased() == second.host?.lowercased() && port(first) == port(second)
    }
}
