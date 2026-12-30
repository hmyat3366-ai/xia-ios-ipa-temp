# Xia Music iOS Universal — Feature Parity Checklist

This checklist inventories every feature from **Reference A (BitChord)** and **Reference B (Xia Music Android)** and classifies each item for **Xia Music iOS Universal** (`iOS 15.0+`, Universal iPhone & iPad, primary target iPhone 7 on `iOS 15.8.x`).

## Classifications
- **Preserved**: Original BitChord UI, interaction pattern, and core behavior kept intact.
- **Rebranded**: Visible brand identity, icons, colors, bundle identifiers, and copy updated to **Xia Music** (Aurora Prism).
- **Optimized**: Performance, memory, thermal, battery, or Myanmar/VPN network behavior upgraded without altering visual design.
- **Adapted for iOS Compatibility**: Upgraded with `iOS 15.0+` compatibility bridges and `#available` gates for iPhone 7 (`iOS 15.8.x`) + Universal iPhone/iPad layouts.
- **Not Applicable**: Platform-specific feature without iOS equivalent, with documented rationale.

---

## 1. Navigation & Shell
| Feature | Source | Status | Notes |
|---|---|---|---|
| 5-Tab Phone Shell (`Home`, `Explore`, `Radio`, `Library`, `Search`) | BitChord | Preserved + Adapted | Uses native iOS 15–17 `TabView` on iOS <18 and `.tabViewStyle(.sidebarAdaptable)` on iOS 18+, with `tabViewBottomAccessory` on iOS 26+. |
| iPad Adaptive Sidebar + Playlists Section | BitChord | Preserved + Adapted | Uses `CompatNavigationSplitView` + `IPadSidebar` on iPadOS 15–17 and `TabSection("Playlists")` on iPadOS 18+. |
| Floating Liquid Glass `PlaybackPill` | BitChord | Preserved + Optimized | Retains capsule Liquid Glass pill, swipe-to-skip, pull-up-to-open, context menu quick queue, and progress hairline; quality scales with Performance Mode. |
| Onboarding Welcome Artwork Wall | BitChord | Preserved + Rebranded | Xia Music emblem, preferred name, YouTube Music sign-in step. |
| Deep Links (`xiamusic://`) | BitChord + Xia Android | Rebranded + Adapted | Supports `xiamusic://open-player`, `xiamusic://settings/...`, party invites, track/page/search deep links. |
| macOS Window / Menu Bar Extra / Sparkle | BitChord | Not Applicable (iOS Universal target) | iOS Universal target omits macOS-only AppKit targets (`Sparkle`, `MenuBarExtra`) while preserving `#if os(macOS)` source guards cleanly where shared. |

## 2. Home, Explore, Radio & Discovery
| Feature | Source | Status | Notes |
|---|---|---|---|
| Progressive Home & Explore Feeds | BitChord | Preserved + Optimized | Uses `PageRequestCoordinator` + `RequestCoalescer` + `RetryPolicy` for slow/VPN links. |
| Moods & Genres Grid / Quick Picks / Speed Dial | BitChord | Preserved | Original shelf layouts (`CARDS`, `LIST`, `VIDEO`) preserved. |
| Radio Stations | BitChord | Preserved | Preserved in dedicated `Radio` tab and shelf actions. |
| Search & Typeahead Suggestions + Scopes + Addons | BitChord | Preserved + Optimized | Coalesced typeahead, retry on transient timeouts, offline/error recovery. |
| Detail Pages (Album, Artist, Playlist, Signatures, Artist Videos) | BitChord | Preserved + Adapted | Full-bleed/framed headers, Artist Signatures, Artist Video toggle (disabled in `LOW` Performance Mode). |
| Music Recap & Stories + Share Cards | BitChord | Preserved + Adapted | `ImageRenderer` (iOS 16+) backed by `UIGraphicsImageRenderer` / `UIHostingController` snapshot fallback on iOS 15. |

## 3. Audio Playback, Sources & DSP
| Feature | Source | Status | Notes |
|---|---|---|---|
| Rust `NativeCore` Audio Engine (Symphonia, Opus, AAC, DSD, libsoxr) | BitChord | Preserved + Adapted | Compiled for `IPHONEOS_DEPLOYMENT_TARGET=15.0` (`arm64`), UniFFI Swift bindings. |
| `AVAudioSession` Management & Interruptions | BitChord | Preserved | Async serialized activation, Bluetooth resume policy, route-sharing policy, Mix With Other Apps option. |
| Multi-Source Resolution (YouTube Music, JioSaavn, Addons, JS Modules, Local, WebDAV, SMB) | BitChord | Preserved + Optimized | Source priority, codec preference, stream verification, `SMBClient` & `WebDAV` preserved. |
| Automix (Beat/Downbeat/Vocal Analysis + Smart Sequencing + LoopMix + VisualMix) | BitChord | Preserved + Optimized | CoreML + Rust MIR; `MusicUnderstanding` weak-linked & gated `@available(iOS 27, *)`; `AnalysisResourceGovernor` respects Performance Mode + thermal/battery state. |
| Equalizer, Loudness Normalization (EBU R128), Speed/Pitch, Silence Trim, SponsorBlock Non-Music Skip | BitChord | Preserved | Full DSP chain preserved. |
| Karaoke Vocal Cut / Stem Separation | BitChord | Preserved | Rust FFT/separator + Karaoke UI sheet preserved. |
| Spatial Audio & Head Tracking | BitChord | Preserved | `HeadTracker` (`CoreMotion`) + spatial renderer preserved. |
| USB DAC Exclusive / Bit-Perfect Output / Sample Rate Matching | BitChord | Preserved | iOS route sample rate matching & DAC HUD preserved (Android-only USB OTG `exclusive_output.cpp` is N/A on iOS). |
| Cast & Connect (LAN Speaker / Jam / Listen Together) | BitChord | Preserved | Bonjour `_xiamusic._tcp` + `_googlecast._tcp`, Cast HTTP server, Listen Together party sync. |

## 4. Lyrics Engine
| Feature | Source | Status | Notes |
|---|---|---|---|
| Multi-Provider Lyrics (BetterLyrics, SimpMusic, SpicyLyrics, LrcLib, Musixmatch, Genius, KuGou, PaxSenix, YouTube, Embedded) | BitChord | Preserved + Optimized | Coalesced lyrics fetching & retry policy for high-latency VPNs. |
| Line-by-Line & Word-by-Word (Syllable) Sync | BitChord | Preserved | `LyricsPane` + `LyricSweep` + `LyricsClock` lightweight rendering. |
| On-Device Lyrics Alignment (`Speech.framework` + `LyricListener`) | BitChord | Preserved + Adapted | Paced alignment gated cleanly by Performance Mode and thermal state. |
| Lyrics Translation & Cache | BitChord | Preserved | `LyricsTranslator` + `TranslationCache` preserved. |
| Lyrics Offset Adjustment & Per-Track Provider Picker | BitChord | Preserved | `LyricsOffsetSheet` & `LyricsProviderSheet` preserved. |
| Lyric Share Card & Video Export | BitChord | Preserved + Adapted | Works on iOS 15+ via `CompatImageRenderer`. |

## 5. Xia Music Android Features Integrated
| Feature | Source | Status | Notes |
|---|---|---|---|
| Xia Music Aurora Prism Branding & Assets | Xia Android / `brand/` | Rebranded | `#38BDF8` / `#2DD4BF`, `xia_icon_1024.jpg`, `xia_mark.svg`, `xia_mono.svg`, Burmese (`my`) strings. |
| Separate **Appearance** and **Performance** Settings | Xia Android | Integrated | Dedicated `Performance` section with `LOW`, `BALANCED`, `HIGH`, `AUTO` completely separated from `Appearance`. |
| Immediate Performance Mode Application (No Restart) | Xia Android | Integrated | `PerformanceManager` immediately updates Liquid Glass, animations, `MeshBackdrop`, `ArtworkCache`, `AnalysisResourceGovernor`, and `PerformanceTuner`. |
| Myanmar VPN & Spotty Network Resilience | Xia Android (`shared/`) | Integrated | `RequestCoalescer`, `RetryPolicy`, `NetworkQualityMonitor`, `AdaptiveStreamingPolicy`, `AudioBufferPolicy`, `PlaybackBandwidthMeter`, `ResilientDns` (DoH fallback). |
| Burmese (`my`) Localization | Xia Android (`values-my`) | Integrated | Added `my` to `knownRegions` and `Localizable.xcstrings` / `InfoPlist.xcstrings`. |
| Android Auto / Wear OS / Android Lockscreen Overlay / MIUI Permissions | Xia Android | Not Applicable | Android OS-specific surfaces; iOS equivalents (`MPRemoteCommandCenter`, `MPNowPlayingInfoCenter`, CarPlay-compatible media session, `WidgetKit`) are used instead. |
