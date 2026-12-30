import SwiftUI
import BitChordShared
import UniformTypeIdentifiers
#if os(iOS)
import UIKit
#else
import AppKit
#endif

struct SettingsPlaybackPersist: ViewModifier {
    var controller: PlaybackController
    @Binding var crossfade: Int
    @Binding var spatial: Bool
    @Binding var automix: Bool
    @Binding var automixSequence: Bool
    @Binding var automixPerf: String
    @Binding var skipSilence: Bool
    @Binding var playbackSpeed: Double
    @Binding var hapticFeedback: Bool
    /// Raised when Automix goes on. The models are what make Automix's timing real,
    /// so switching it on with none installed is the one moment the question is
    /// worth asking again.
    var onAutomixEnabled: () -> Void = {}

    func body(content: Content) -> some View {
        content
            .compatOnChange(of: crossfade) { _, value in
                AppSettings.shared.setCrossfadeSeconds(value: Swift.Int32(value))
                controller.updateCrossfade(seconds: value)
            }
            .compatOnChange(of: spatial) { _, value in
                AppSettings.shared.setSpatialAudio(value: value)
                controller.updateSpatial(enabled: value)
            }
            .compatOnChange(of: automix) { _, value in
                AppSettings.shared.setSmartFadeEnabled(value: value)
                controller.setAutomixEnabled(value)
                if value { onAutomixEnabled() }
            }
            .compatOnChange(of: automixSequence) { _, value in
                PlatformSettings.shared.putBoolean(key: "automix_smart_sequence", value: value)
                controller.smartSequencingPreferenceChanged()
            }
            .compatOnChange(of: automixPerf) { _, value in
                controller.setAutomixPerformanceMode(value)
            }
            .compatOnChange(of: skipSilence) { _, value in
                AppSettings.shared.setSkipSilence(value: value)
                controller.updateSkipSilence(enabled: value)
            }
            .compatOnChange(of: playbackSpeed) { _, value in
                AppSettings.shared.setPlaybackSpeed(value: Float(value))
                controller.updateSpeed(Float(value))
            }
            .compatOnChange(of: hapticFeedback) { _, value in
                PlatformSettings.shared.putBoolean(key: "haptic_feedback_enabled", value: value)
            }
    }
}

struct SettingsQualityPersist: ViewModifier {
    var controller: PlaybackController
    @Binding var wifiQuality: String
    @Binding var cellQuality: String
    @Binding var ytmCodecPreference: String
    @Binding var downloadQuality: String
    @Binding var wifiOnlyDownloads: Bool
    @Binding var outputPcm: String
    @Binding var matchSourceRate: Bool
    @Binding var bitPerfect: Bool
    @Binding var preferUsbDac: Bool
    @Binding var loudness: Bool
    @Binding var loudnessModeSelection: String

    func body(content: Content) -> some View {
        content
            .compatOnChange(of: wifiQuality) { _, value in AppSettings.shared.setAudioQualityWifi(value: value) }
            .compatOnChange(of: cellQuality) { _, value in AppSettings.shared.setAudioQualityCellular(value: value) }
            .compatOnChange(of: ytmCodecPreference) { _, value in AppSettings.shared.setYtmCodecPreference(value: value) }
            .compatOnChange(of: downloadQuality) { _, value in AppSettings.shared.setDownloadQuality(value: value) }
            .compatOnChange(of: wifiOnlyDownloads) { _, value in
                AppSettings.shared.setWifiOnlyDownloads(value: value)
                DownloadStore.shared.networkPolicyChanged()
            }
            .compatOnChange(of: outputPcm) { _, value in controller.updateOutputPcmMode(value) }
            .compatOnChange(of: matchSourceRate) { _, value in controller.updateMatchSourceSampleRate(value) }
            .compatOnChange(of: bitPerfect) { _, value in controller.updateBitPerfectOutput(value) }
            .compatOnChange(of: preferUsbDac) { _, value in controller.updatePreferUsbDac(value) }
            .compatOnChange(of: loudness) { _, value in
                controller.updateLoudnessMode(value ? loudnessModeSelection : "OFF")
            }
            .compatOnChange(of: loudnessModeSelection) { _, value in
                if loudness { controller.updateLoudnessMode(value) }
            }
    }
}

struct SettingsExperiencePersist: ViewModifier {
    var controller: PlaybackController
    var appModel: AppModel
    @Binding var nerdStats: Bool
    @Binding var canvas: Bool
    @Binding var canvasCellular: Bool
    @Binding var reduceBlur: Bool
    @Binding var reduceAnimation: Bool
    @Binding var fullBleed: Bool
    @Binding var syncedLyrics: Bool
    @Binding var convertVideo: Bool
    @Binding var swipeNext: Bool
    @Binding var dontRepeat: Bool
    @Binding var hideVolume: Bool
    @Binding var legacyMesh: Bool
    @Binding var preferMusicOnly: Bool
    @Binding var theme: String

    func body(content: Content) -> some View {
        content
            .compatOnChange(of: nerdStats) { _, value in AppSettings.shared.setShowNerdStats(value: value) }
            .compatOnChange(of: canvas) { _, value in
                AppSettings.shared.setAnimatedCanvas(value: value)
                controller.refreshCanvasLookup()
            }
            .compatOnChange(of: canvasCellular) { _, value in
                AppSettings.shared.setCanvasOverCellular(value: value)
                controller.refreshCanvasLookup()
            }
            .compatOnChange(of: reduceBlur) { _, value in AppSettings.shared.setReduceDynamicBlur(value: value) }
            .compatOnChange(of: reduceAnimation) { _, value in AppSettings.shared.setReduceAnimation(value: value) }
            .compatOnChange(of: fullBleed) { _, value in AppSettings.shared.setFullBleedArtwork(value: value) }
            .compatOnChange(of: legacyMesh) { _, value in PlatformSettings.shared.putBoolean(key: "legacy_mesh_gradient", value: value) }
            .compatOnChange(of: preferMusicOnly) { _, value in controller.updatePreferMusicOnly(value) }
            .compatOnChange(of: syncedLyrics) { _, value in AppSettings.shared.setSyncedLyrics(value: value) }
            .compatOnChange(of: convertVideo) { _, value in AppSettings.shared.setConvertVideoToAudio(value: value) }
            .compatOnChange(of: swipeNext) { _, value in AppSettings.shared.setSwipeToPlayNext(value: value) }
            .compatOnChange(of: dontRepeat) { _, value in AppSettings.shared.setDontRepeatSuggestions(value: value) }
            .compatOnChange(of: hideVolume) { _, value in
                AppSettings.shared.setHideVolumeBar(value: value)
                controller.hideVolumeBar = value
            }
            .compatOnChange(of: theme) { _, value in
                AppSettings.shared.setThemeMode(value: value)
                appModel.themeMode = value
            }
    }
}

struct SettingsExtrasPersist: ViewModifier {
    @Binding var lyricsSources: String
    @Binding var lyricsSourceOrder: String
    @Binding var stopBackground: Bool
    @Binding var syllableSync: Bool
    @Binding var language: String
    @Binding var spotifyCookie: String
    @Binding var replayGenres: Bool
    var appModel: AppModel

    func body(content: Content) -> some View {
        content
            .compatOnChange(of: lyricsSources) { _, value in AppSettings.shared.setLyricsSources(value: value) }
            .compatOnChange(of: lyricsSourceOrder) { _, value in AppSettings.shared.setLyricsSourceOrder(value: value) }
            .compatOnChange(of: stopBackground) { _, value in AppSettings.shared.setStopWhenBackgrounded(value: value) }
            .compatOnChange(of: syllableSync) { _, value in AppSettings.shared.setPrioritizeSyllableSync(value: value) }
            .compatOnChange(of: language) { _, value in
                PlatformSettings.shared.putString(key: "app_language", value: value)
                InnertubeLocaleSync.sync(appLanguage: value)
                HomePrefs.shared.languageDidChange()
                HomeLocalRowsStore.shared.clear()
                appModel.appLanguage = value
            }
            .compatOnChange(of: spotifyCookie) { _, value in AppSettings.shared.setSpotifySpdc(value: value) }
            .compatOnChange(of: replayGenres) { _, value in AppSettings.shared.setReplayGenres(value: value) }
    }
}

/// Persists the settings that live outside the classic groups: the Advanced
/// Options section, the Local Music filter, the Downloads export switch, the
/// song-status caption, and the Performance section.
struct SettingsAdvancedPersist: ViewModifier {
    var controller: PlaybackController
    @Binding var smartAlign: Bool
    @Binding var hideSongStatus: Bool
    @Binding var exportDownloads: Bool
    @Binding var filterNonMusic: Bool
    @Binding var highPerf: Bool
    @Binding var refreshRate: Int
    @Binding var reduceAnimation: Bool
    @Binding var reduceBlur: Bool

    func body(content: Content) -> some View {
        content
            .compatOnChange(of: smartAlign) { _, value in controller.setSmartVersionAlignment(value) }
            .compatOnChange(of: hideSongStatus) { _, value in controller.updateHideSongStatus(value) }
            // The read side is `DownloadStore.folder`: on, downloads land in the
            // shared Music/BitChord folder where other music apps can see them;
            // off, they stay in Xia Music's own storage.
            .compatOnChange(of: exportDownloads) { _, value in PlatformSettings.shared.putBoolean(key: "export_downloads", value: value) }
            // The read side is the local-library scan, which drops rows that
            // fail `LocalMusicEligibility` while this is on.
            .compatOnChange(of: filterNonMusic) { _, value in
                PlatformSettings.shared.putBoolean(key: "filter_non_music_audio", value: value)
                LocalLibrary.shared.rescan()
            }
            .compatOnChange(of: highPerf) { _, value in
                PlatformSettings.shared.putBoolean(key: "high_performance_mode", value: value)
                if value {
                    // Upstream's rule: a sustained high refresh rate and frozen
                    // gradients are opposites, so enabling this unfreezes both.
                    // Each write flows through its own persist above.
                    reduceAnimation = false
                    reduceBlur = false
                }
                PerformanceTuner.shared.apply(highPerformance: value, refreshRateHz: refreshRate)
            }
            .compatOnChange(of: refreshRate) { _, value in
                PlatformSettings.shared.putInt(key: "performance_refresh_rate", value: Swift.Int32(value))
                PerformanceTuner.shared.apply(highPerformance: highPerf, refreshRateHz: value)
            }
    }
}
