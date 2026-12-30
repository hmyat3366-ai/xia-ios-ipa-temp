import SwiftUI
import BitChordShared
#if os(iOS)
import UIKit
#endif

/// Dedicated Performance settings — strictly separated from Appearance.
/// Selecting Low, Balanced, High, or Auto immediately updates Liquid Glass
/// fidelity, animations, backdrop rendering, artwork decode/RAM budgets,
/// background analysis concurrency, and ProMotion refresh rate without restart.
extension SettingsView {
    func buildPerformanceRows(_ rows: inout SettingsRows) {
        let profile = performanceManager.profile

        rows.group(
            "Performance Mode",
            footer: "Takes effect immediately without restarting Xia Music. Auto adapts conservatively with hysteresis using device RAM, thermal state, and Low Power Mode."
        )
        rows.row("Performance Mode", "low", "balanced", "high", "auto", "fps", "cpu", "gpu", "ram", "battery", "heat") {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Performance Mode")
                            .font(.body)
                        Text(profile.summaryLabel)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                Picker("Performance Mode", selection: Binding(
                    get: { performanceManager.preference },
                    set: { newMode in
                        performanceManager.preference = newMode
                        applyImmediatePerformanceSideEffects()
                    }
                )) {
                    ForEach(PerformanceModePreference.allCases) { mode in
                        Text(LocalizedStringKey(mode.title)).tag(mode)
                    }
                }
                .pickerStyle(.segmented)

                Text(LocalizedStringKey(performanceManager.preference.subtitle))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
        }

        rows.group("Active Optimization Profile")
        rows.row("Liquid Glass Rendering", "glass", "blur", "gpu") {
            CompatLabeledContent("Liquid Glass") {
                Text(glassQualityLabel(profile.liquidGlassQuality))
                    .foregroundStyle(.secondary)
            }
        }
        rows.row("Backdrop & Animations", "mesh", "motion", "shimmer") {
            CompatLabeledContent("Backdrop & Motion") {
                Text(profile.enableMeshBackdrop
                     ? (profile.enableMeshDrift ? String(localized: "Full Mesh & Drift") : String(localized: "Balanced Wash"))
                     : String(localized: "Static Low-Power Wash"))
                    .foregroundStyle(.secondary)
            }
        }
        rows.row("Artwork Memory Budget", "ram", "cache", "decode") {
            CompatLabeledContent("Artwork Budget") {
                let mb = profile.artworkMemoryLimitBytes / (1024 * 1024)
                Text("\(profile.maxArtworkDecodePixels) px · \(mb) MB")
                    .foregroundStyle(.secondary)
            }
        }
        rows.row("Audio Analysis Threads", "automix", "cpu", "threads") {
            CompatLabeledContent("Analysis Threads") {
                Text(profile.maxAnalysisThreads == 1
                     ? String(localized: "1 thread")
                     : String(localized: "\(profile.maxAnalysisThreads) threads"))
                    .foregroundStyle(.secondary)
            }
        }

        #if os(iOS)
        let maxPanelFPS = UIScreen.main.maximumFramesPerSecond
        if maxPanelFPS > 60 {
            rows.group("Display Refresh", footer: highPerf ? "Requests sustained ProMotion refresh rates when High mode is active and thermal state is nominal." : nil)
            rows.row("High Refresh Rate", "promotion", "hz", "frame rate", "smooth") {
                Toggle("High Refresh Rate", isOn: $highPerf.animation())
            }
            rows.row("Target Refresh Rate", "hz", "60", "90", "120", when: highPerf) {
                SettingsPicker("Target Refresh Rate", selection: $refreshRate) {
                    ForEach(PerformanceTuner.supportedRates.filter { $0 <= maxPanelFPS }, id: \.self) {
                        Text("\($0) Hz").tag($0)
                    }
                }
            }
        }
        #endif

        rows.group("Power & Thermal Governance", footer: "Auto pauses speculative upgrades, video preloads, and heavy analysis when Low Power Mode is on, battery is below 20%, or device temperature rises.")
        rows.row("Battery Saver", "power", "battery", "heat", "energy") {
            SettingsPicker("Battery Saver", selection: $batterySaverMode) {
                Text("Auto").tag(BatterySaverMode.auto.rawValue)
                Text("On").tag(BatterySaverMode.on.rawValue)
                Text("Off").tag(BatterySaverMode.off.rawValue)
            }
        }
        rows.row("Background Analysis", "automix", "background", "cached", "cpu") {
            SettingsPicker("Background Analysis", selection: $backgroundAnalysisMode) {
                Text("Cached Only").tag(BackgroundAnalysisMode.cachedOnly.rawValue)
                Text("Paced").tag(BackgroundAnalysisMode.paced.rawValue)
            }
        }
    }

    private func glassQualityLabel(_ q: LiquidGlassQuality) -> String {
        switch q {
        case .lightweight: return String(localized: "Lightweight (Rim + Tint)")
        case .balanced: return String(localized: "Balanced Glass")
        case .full: return String(localized: "Full Liquid Glass")
        }
    }

    private func applyImmediatePerformanceSideEffects() {
        let profile = performanceManager.profile
        ArtworkCache.shared.applyPerformanceProfile(profile)
        AnalysisResourceGovernor.shared.applyPerformanceProfile(profile)
        PerformanceTuner.shared.applyPerformanceProfile(profile, refreshRateHz: refreshRate)
    }
}
