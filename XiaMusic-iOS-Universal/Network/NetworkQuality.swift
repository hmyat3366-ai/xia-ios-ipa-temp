import Foundation
import Network
import BitChordShared

/// Wi-Fi vs cellular (metered), VPN detection, live throughput tracking, and
/// Myanmar/VPN network quality governance.
@MainActor
final class NetworkQuality: ObservableObject {
    static let shared = NetworkQuality()

    @Published private(set) var metered = false
    @Published private(set) var expensive = false
    @Published private(set) var constrained = false
    @Published private(set) var connected = true
    @Published private(set) var isVpn = false
    @Published private(set) var tier: NetworkTier = .moderate
    /// Bumped on every real path change, for anything that wants to retry.
    @Published private(set) var pathChanges = 0

    private let monitor = NWPathMonitor()
    private var pathSignature: String?
    private var weakBoostUntil: TimeInterval = 0
    private var highLatencyUntil: TimeInterval = 0

    private init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let isExpensive = path.isExpensive
            let isConstrained = path.isConstrained
            let isMetered = isExpensive || isConstrained
            let isSatisfied = path.status == .satisfied
            let activeInterfaces = path.availableInterfaces.filter { path.usesInterfaceType($0.type) }
            let vpnActive = activeInterfaces.contains { iface in
                let n = iface.name.lowercased()
                return n.hasPrefix("utun") || n.hasPrefix("ppp") || n.hasPrefix("ipsec") || iface.type == .other
            }
            let signature = "\(path.status)|vpn=\(vpnActive)|" + activeInterfaces
                .map { "\($0.type):\($0.name)" }.sorted().joined(separator: ",")
            Task { @MainActor [weak self] in
                guard let self else { return }
                let wasConnected = self.connected
                self.expensive = isExpensive
                self.constrained = isConstrained
                self.metered = isMetered
                self.connected = isSatisfied
                self.isVpn = vpnActive
                self.tier = self.computeRawTier(
                    connected: isSatisfied,
                    expensive: isExpensive,
                    constrained: isConstrained,
                    isVpn: vpnActive
                )
                StreamDownloadBridge.shared.networkStatus(available: self.connected)
                AppSettings.shared.setMeteredConnection(value: KotlinBoolean(bool: isMetered))
                DownloadStore.shared.networkPolicyChanged()

                if let previous = self.pathSignature, previous != signature {
                    self.pathChanges += 1
                    self.weakBoostUntil = 0
                    self.highLatencyUntil = 0
                    PlaybackBandwidthMeter.shared.reset()
                    Task { await ResilientDns.shared.clear() }
                    VideoThroughput.shared.forget(metered: isMetered)
                    if self.connected && wasConnected {
                        StreamDownloadBridge.shared.networkChanged()
                    }
                } else if self.pathSignature == nil {
                    VideoThroughput.shared.launched(metered: isMetered)
                }
                self.pathSignature = signature
            }
        }
        monitor.start(queue: DispatchQueue.global(qos: .utility))
    }

    private func computeRawTier(connected: Bool, expensive: Bool, constrained: Bool, isVpn: Bool) -> NetworkTier {
        if !connected { return .offline }
        if constrained { return .weak }
        let measured = PlaybackBandwidthMeter.shared.currentEstimateKbps()
        if isVpn {
            if (1...650).contains(measured) { return .weak }
            if measured >= 2_200 { return .strong }
            return .moderate
        }
        if expensive { return measured >= 2_500 ? .moderate : .weak }
        return .strong
    }

    func reportStallOrTimeout(duration: TimeInterval = 20) {
        let clamped = min(max(duration, 2), 60)
        weakBoostUntil = max(weakBoostUntil, CFAbsoluteTimeGetCurrent() + clamped)
    }

    func reportHighLatency(duration: TimeInterval = 20) {
        let clamped = min(max(duration, 2), 60)
        highLatencyUntil = max(highLatencyUntil, CFAbsoluteTimeGetCurrent() + clamped)
    }

    func reportHealthyPlayback() {
        weakBoostUntil = 0
        highLatencyUntil = 0
    }

    func reportTransferBytes(_ bytes: Int64, durationSeconds: TimeInterval) {
        let kbps = PlaybackBandwidthMeter.shared.recordSample(bytes: bytes, durationSeconds: durationSeconds)
        if kbps > 0 && isVpn && connected {
            tier = computeRawTier(connected: connected, expensive: expensive, constrained: constrained, isVpn: isVpn)
        }
    }

    func currentEffectiveTier() -> NetworkTier {
        if !connected { return .offline }
        let now = CFAbsoluteTimeGetCurrent()
        if now < weakBoostUntil || now < highLatencyUntil { return .weak }
        return tier
    }

    func effectiveAudioBitrateCapKbps() -> Int {
        let ceiling = Int(maxKbps)
        let now = CFAbsoluteTimeGetCurrent()
        let stalled = now < weakBoostUntil || now < highLatencyUntil
        return AdaptiveStreamingPolicy.effectiveBitrateCapKbps(
            userCeilingKbps: ceiling,
            networkTier: currentEffectiveTier(),
            measuredBandwidthKbps: PlaybackBandwidthMeter.shared.currentEstimateKbps(),
            stalledRecently: stalled
        )
    }

    func currentBufferTarget(farBufferMs: Int = 120_000) -> AudioBufferTarget {
        AudioBufferPolicy.target(tier: currentEffectiveTier(), farBufferMs: farBufferMs)
    }

    var maxKbps: Swift.Int32 {
        AppSettings.shared.effectiveAudioQuality(metered: metered).maxKbps
    }

    var canvasAllowed: Bool {
        if constrained { return false }
        if AnalysisResourceGovernor.shared.isBatterySaverActive { return false }
        if PerformanceManager.shared.profile.effectiveTier == .low { return false }
        let enabled = PlatformSettings.shared.getBoolean(key: "animated_canvas", default: true)
        if !enabled { return false }
        if metered {
            return PlatformSettings.shared.getBoolean(key: "canvas_over_cellular", default: false)
        }
        return true
    }

    var lockScreenCanvasAllowed: Bool {
        guard canvasAllowed else { return false }
        guard PerformanceManager.shared.profile.enableLockScreenCanvasPrewarm else { return false }
        guard !ProcessInfo.processInfo.isLowPowerModeEnabled else { return false }
        return PlatformSettings.shared.getBoolean(key: "lock_screen_animated_artwork", default: true)
    }

    var automaticQualityUpgradeAllowed: Bool {
        connected
            && !metered
            && !constrained
            && !ProcessInfo.processInfo.isLowPowerModeEnabled
            && !AnalysisResourceGovernor.shared.isBatterySaverActive
            && PerformanceManager.shared.profile.effectiveTier != .low
    }
}
