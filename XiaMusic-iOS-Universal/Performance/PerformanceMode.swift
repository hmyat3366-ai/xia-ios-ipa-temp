import Foundation
import Combine
#if canImport(UIKit)
import UIKit
#endif

/// Dedicated Performance Mode preference, strictly separated from Appearance settings.
/// Controls actual rendering, animation, caching, and analysis resource budgets.
enum PerformanceModePreference: String, CaseIterable, Identifiable, Codable, Sendable {
    case low = "LOW"
    case balanced = "BALANCED"
    case high = "HIGH"
    case auto = "AUTO"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .low: return String(localized: "Low")
        case .balanced: return String(localized: "Balanced")
        case .high: return String(localized: "High")
        case .auto: return String(localized: "Auto")
        }
    }

    var subtitle: String {
        switch self {
        case .low:
            return String(localized: "Minimizes blur, animations, decode size, and background work for older devices like iPhone 7.")
        case .balanced:
            return String(localized: "Recommended balance of Liquid Glass fidelity, smooth scrolling, and battery efficiency.")
        case .high:
            return String(localized: "Maximum rendering quality, rich transitions, and high refresh rate where supported.")
        case .auto:
            return String(localized: "Adapts conservatively using device RAM, thermal state, Low Power Mode, and frame pacing.")
        }
    }
}

enum ResolvedPerformanceTier: String, CaseIterable, Codable, Sendable {
    case low = "LOW"
    case balanced = "BALANCED"
    case high = "HIGH"

    var shortLabel: String {
        switch self {
        case .low: return String(localized: "Low · Fast UI")
        case .balanced: return String(localized: "Balanced")
        case .high: return String(localized: "High · Full Visuals")
        }
    }
}

enum LiquidGlassQuality: String, Sendable, Equatable {
    /// Preserves Liquid Glass translucent tint, directional specular rim, and hairline,
    /// while skipping multi-pass backdrop capture and heavy blur on constrained GPUs.
    case lightweight
    /// Standard Liquid Glass material/blur without excessive shader passes.
    case balanced
    /// Full Liquid Glass fidelity (native iOS 26 .glassEffect or layered material + rim + vibrancy).
    case full
}

struct PerformanceSignals: Equatable, Sendable {
    var osVersion: String
    var machineIdentifier: String
    var physicalMemoryMB: UInt64
    var processorCount: Int
    var maxScreenFPS: Int
    var thermalState: ProcessInfo.ThermalState
    var isLowPowerMode: Bool
    var batteryLevel: Float
    var isCharging: Bool
    var isMemoryConstrained: Bool
    var recentFrameDropRatio: Double

    static func collectCurrent(isMemoryConstrained: Bool = false, recentFrameDropRatio: Double = 0) -> PerformanceSignals {
        let info = ProcessInfo.processInfo
        let memMB = max(512, info.physicalMemory / (1024 * 1024))
        let osVer = "\(info.operatingSystemVersion.majorVersion).\(info.operatingSystemVersion.minorVersion)"
        var maxFPS = 60
        var battery: Float = -1
        var charging = true
        #if canImport(UIKit)
        if Thread.isMainThread {
            maxFPS = MainActor.assumeIsolated { UIScreen.main.maximumFramesPerSecond }
            let dev = MainActor.assumeIsolated { UIDevice.current }
            if MainActor.assumeIsolated({ !dev.isBatteryMonitoringEnabled }) {
                MainActor.assumeIsolated { dev.isBatteryMonitoringEnabled = true }
            }
            battery = MainActor.assumeIsolated { dev.batteryLevel }
            let state = MainActor.assumeIsolated { dev.batteryState }
            charging = (state == .charging || state == .full || state == .unknown)
        }
        #endif
        return PerformanceSignals(
            osVersion: osVer,
            machineIdentifier: DeviceHardwareInfo.machineIdentifier(),
            physicalMemoryMB: memMB,
            processorCount: info.processorCount,
            maxScreenFPS: maxFPS,
            thermalState: info.thermalState,
            isLowPowerMode: info.isLowPowerModeEnabled,
            batteryLevel: battery,
            isCharging: charging,
            isMemoryConstrained: isMemoryConstrained,
            recentFrameDropRatio: recentFrameDropRatio
        )
    }
}

enum DeviceHardwareInfo {
    static func machineIdentifier() -> String {
        var sys = utsname()
        uname(&sys)
        return withUnsafePointer(to: &sys.machine) {
            $0.withMemoryRebound(to: CChar.self, capacity: 1) {
                String(cString: $0)
            }
        }
    }
}

struct PerformanceProfile: Equatable, Sendable {
    let preference: PerformanceModePreference
    let effectiveTier: ResolvedPerformanceTier
    let detectedHardwareTier: ResolvedPerformanceTier
    let liquidGlassQuality: LiquidGlassQuality
    let enableRichTransitions: Bool
    let enableMeshBackdrop: Bool
    let enableMeshDrift: Bool
    let enableSkeletonPulse: Bool
    let enableLyricsBlur: Bool
    let enableArtworkDissolve: Bool
    let enableSpeculativeVideoPreload: Bool
    let enableLockScreenCanvasPrewarm: Bool
    let maxArtworkDecodePixels: Int
    let artworkMemoryLimitBytes: Int
    let artworkMemoryCountLimit: Int
    let maxAnalysisThreads: Int
    let allowProMotionBoost: Bool
    let summaryLabel: String
}

enum DevicePerformanceDetector {
    /// Conservative hardware + live-signal tier detection (mirrors Xia Music Android
    /// DevicePerformanceDetector adapted for Apple SoCs, iPhone 7 2 GB RAM, and thermal APIs).
    static func detectAutoTier(signals: PerformanceSignals) -> ResolvedPerformanceTier {
        if signals.isLowPowerMode ||
            signals.isMemoryConstrained ||
            signals.thermalState == .critical ||
            signals.thermalState == .serious ||
            signals.physicalMemoryMB <= 2_600
        {
            return .low
        }

        var tier: ResolvedPerformanceTier
        if signals.physicalMemoryMB >= 5_500 && signals.maxScreenFPS >= 120 {
            tier = .high
        } else if signals.physicalMemoryMB >= 5_500 && signals.processorCount >= 6 {
            tier = .high
        } else if signals.physicalMemoryMB >= 3_000 {
            tier = .balanced
        } else {
            tier = .low
        }

        if signals.thermalState == .fair || signals.recentFrameDropRatio > 0.25 {
            if tier == .high { tier = .balanced }
        }
        if signals.batteryLevel >= 0 && signals.batteryLevel < 0.20 && !signals.isCharging {
            tier = (tier == .high) ? .balanced : .low
        }
        return tier
    }

    static func buildProfile(
        preference: PerformanceModePreference,
        signals: PerformanceSignals,
        autoOverrideTier: ResolvedPerformanceTier? = nil
    ) -> PerformanceProfile {
        let detected = detectAutoTier(signals: signals)
        let effective: ResolvedPerformanceTier
        switch preference {
        case .low: effective = .low
        case .balanced: effective = .balanced
        case .high: effective = .high
        case .auto: effective = autoOverrideTier ?? detected
        }

        let ramGB = max(1, Int((signals.physicalMemoryMB + 512) / 1024))
        let thermalText: String
        switch signals.thermalState {
        case .nominal: thermalText = String(localized: "Nominal")
        case .fair: thermalText = String(localized: "Warm")
        case .serious: thermalText = String(localized: "Hot")
        case .critical: thermalText = String(localized: "Critical")
        @unknown default: thermalText = String(localized: "Nominal")
        }
        let summary = "\(effective.shortLabel) · iOS \(signals.osVersion) · \(ramGB) GB · \(thermalText)"

        switch effective {
        case .low:
            return PerformanceProfile(
                preference: preference,
                effectiveTier: .low,
                detectedHardwareTier: detected,
                liquidGlassQuality: .lightweight,
                enableRichTransitions: false,
                enableMeshBackdrop: false,
                enableMeshDrift: false,
                enableSkeletonPulse: false,
                enableLyricsBlur: false,
                enableArtworkDissolve: false,
                enableSpeculativeVideoPreload: false,
                enableLockScreenCanvasPrewarm: false,
                maxArtworkDecodePixels: 480,
                artworkMemoryLimitBytes: 10 * 1024 * 1024,
                artworkMemoryCountLimit: 80,
                maxAnalysisThreads: 1,
                allowProMotionBoost: false,
                summaryLabel: summary
            )
        case .balanced:
            return PerformanceProfile(
                preference: preference,
                effectiveTier: .balanced,
                detectedHardwareTier: detected,
                liquidGlassQuality: .balanced,
                enableRichTransitions: true,
                enableMeshBackdrop: true,
                enableMeshDrift: false,
                enableSkeletonPulse: true,
                enableLyricsBlur: true,
                enableArtworkDissolve: true,
                enableSpeculativeVideoPreload: signals.physicalMemoryMB > 2_600,
                enableLockScreenCanvasPrewarm: true,
                maxArtworkDecodePixels: signals.physicalMemoryMB <= 2_600 ? 640 : 900,
                artworkMemoryLimitBytes: signals.physicalMemoryMB <= 2_600 ? 12 * 1024 * 1024 : 18 * 1024 * 1024,
                artworkMemoryCountLimit: signals.physicalMemoryMB <= 2_600 ? 100 : 150,
                maxAnalysisThreads: 2,
                allowProMotionBoost: false,
                summaryLabel: summary
            )
        case .high:
            return PerformanceProfile(
                preference: preference,
                effectiveTier: .high,
                detectedHardwareTier: detected,
                liquidGlassQuality: .full,
                enableRichTransitions: true,
                enableMeshBackdrop: true,
                enableMeshDrift: true,
                enableSkeletonPulse: true,
                enableLyricsBlur: true,
                enableArtworkDissolve: true,
                enableSpeculativeVideoPreload: true,
                enableLockScreenCanvasPrewarm: true,
                maxArtworkDecodePixels: 1200,
                artworkMemoryLimitBytes: 28 * 1024 * 1024,
                artworkMemoryCountLimit: 240,
                maxAnalysisThreads: 4,
                allowProMotionBoost: signals.maxScreenFPS > 60 && !signals.isLowPowerMode && signals.thermalState.rawValue < ProcessInfo.ThermalState.serious.rawValue,
                summaryLabel: summary
            )
        }
    }
}

extension Notification.Name {
    static let xiaPerformanceProfileChanged = Notification.Name("app.xiamusic.performanceProfileChanged")
}

/// Centralized, immediately-reactive Performance Mode manager.
/// Persists selection across launches, applies changes immediately without restart,
/// and applies conservative hysteresis in AUTO mode to prevent oscillation.
@MainActor
final class PerformanceManager: ObservableObject {
    static let shared = PerformanceManager()
    static let defaultsKey = "xia_performance_mode"

    @Published var preference: PerformanceModePreference {
        didSet {
            guard preference != oldValue else { return }
            UserDefaults.standard.set(preference.rawValue, forKey: Self.defaultsKey)
            lastAutoTransitionAt = .distantPast
            recomputeProfile(forceImmediate: true)
        }
    }

    @Published private(set) var profile: PerformanceProfile

    private var lastAutoTier: ResolvedPerformanceTier?
    private var lastAutoTransitionAt: Date = .distantPast
    private var memoryWarningUntil: Date = .distantPast
    private var observers: [NSObjectProtocol] = []

    /// Minimum dwell time before AUTO mode promotes upward (prevents oscillation).
    private let upgradeDwellSeconds: TimeInterval = 12.0
    /// Minimum dwell time before non-critical thermal downgrades.
    private let downgradeDwellSeconds: TimeInterval = 2.0

    private init() {
        let savedRaw = UserDefaults.standard.string(forKey: Self.defaultsKey)
        let initialPref = savedRaw.flatMap(PerformanceModePreference.init(rawValue:)) ?? .balanced
        self.preference = initialPref
        let signals = PerformanceSignals.collectCurrent()
        let initial = DevicePerformanceDetector.buildProfile(preference: initialPref, signals: signals)
        self.profile = initial
        self.lastAutoTier = initial.detectedHardwareTier
        installObservers()
    }

    private func installObservers() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in self?.recomputeProfile(forceImmediate: false) }
        })
        observers.append(center.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in self?.recomputeProfile(forceImmediate: true) }
        })
        #if canImport(UIKit)
        observers.append(center.addObserver(forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.memoryWarningUntil = Date().addingTimeInterval(45)
                self.recomputeProfile(forceImmediate: true)
            }
        })
        observers.append(center.addObserver(forName: UIDevice.batteryLevelDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in self?.recomputeProfile(forceImmediate: false) }
        })
        observers.append(center.addObserver(forName: UIDevice.batteryStateDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in self?.recomputeProfile(forceImmediate: false) }
        })
        #endif
    }

    func recomputeProfile(forceImmediate: Bool) {
        let now = Date()
        let memConstrained = now < memoryWarningUntil
        let signals = PerformanceSignals.collectCurrent(isMemoryConstrained: memConstrained)
        let candidateAuto = DevicePerformanceDetector.detectAutoTier(signals: signals)

        var resolvedAuto = candidateAuto
        if preference == .auto, !forceImmediate, let current = lastAutoTier, candidateAuto != current {
            let elapsed = now.timeIntervalSince(lastAutoTransitionAt)
            let isUrgentSafetyDrop = signals.isLowPowerMode || memConstrained || signals.thermalState == .critical
            if !isUrgentSafetyDrop {
                let upgrading = rank(candidateAuto) > rank(current)
                let requiredDwell = upgrading ? upgradeDwellSeconds : downgradeDwellSeconds
                if elapsed < requiredDwell {
                    resolvedAuto = current
                }
            }
        }

        if resolvedAuto != lastAutoTier {
            lastAutoTier = resolvedAuto
            lastAutoTransitionAt = now
        }

        let next = DevicePerformanceDetector.buildProfile(
            preference: preference,
            signals: signals,
            autoOverrideTier: preference == .auto ? resolvedAuto : nil
        )
        guard next != profile else { return }
        profile = next
        NotificationCenter.default.post(name: .xiaPerformanceProfileChanged, object: next)
    }

    private func rank(_ tier: ResolvedPerformanceTier) -> Int {
        switch tier {
        case .low: return 0
        case .balanced: return 1
        case .high: return 2
        }
    }
}
