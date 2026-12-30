# Xia Music iOS Universal — Performance & Network Optimization Plan

## 1. Strict Separation of Appearance & Performance
- **Settings ▸ Appearance**: Visual identity only — Theme (`System`, `Light`, `Dark`, `AMOLED`), App Icon (`Default`, `Mono`, `Midnight`, `Graphite`), Language, Liquid Glass style/toggle, Reduce Motion, Reduce Transparency. Zero CPU/GPU/RAM/FPS sliders or toggles.
- **Settings ▸ Performance**: Dedicated section controlling `PerformanceMode` (`LOW`, `BALANCED`, `HIGH`, `AUTO`), live hardware/thermal/RAM status readout, optional ProMotion frame-rate cap (hidden or disabled on 60 Hz panels like iPhone 7), Battery Saver, and Automix Analysis budget.
- **Immediate Effect**: Changing `PerformanceMode` updates `PerformanceManager.shared` (`@Published`), immediately reconfiguring Liquid Glass rendering, animations, `MeshBackdrop`, `ArtworkCache` memory caps, `AnalysisResourceGovernor`, and `PerformanceTuner` with zero app restart required.

## 2. Subsystem Matrix by Performance Mode

| Subsystem | `LOW` | `BALANCED` (Default) | `HIGH` | `AUTO` |
|---|---|---|---|---|
| **Liquid Glass** | Lightweight Glass: preserves translucent tint + directional specular highlight rim + 0.5pt hairline; skips live backdrop capture & multi-pass blur. | Standard Glass: `ultraThinMaterial` / `regularMaterial` on iOS 15–25 (or `.glassEffect` on iOS 26+) with capped blur radius. | Full Glass: full refraction/vibrancy/blur + layered specular rim & glow. | Selects tier dynamically based on device hardware, RAM, thermal state, Low Power Mode, and frame pacing. |
| **Now Playing Backdrop (`MeshBackdrop`)** | Static dominant-color wash + subtle vignette (0 offscreen canvas blur passes). | 240×240 rasterized radial-blob canvas, one-shot drift on track change. | Full 240×240 rasterized canvas + smooth Automix color-blend interpolation + rich drift. | Follows resolved tier with hysteresis. |
| **Animations & Shimmer** | `SkeletonBlock` static (no pulsing loop), shortened `0.10s` cross-fades, marquee disabled, artwork dissolve simplified. | Smooth transitions (`0.25s`), skeleton shimmer enabled, standard artwork dissolve. | Full spring physics, rich transitions, full lyric sweep & blur falloff. | Drops to `LOW` when `thermalState >= .serious` or `isLowPowerModeEnabled`. |
| **Lyrics Rendering (`LyricsPane`)** | Disables per-row Gaussian blur (`lyricsBlur = false` effective), static alpha falloff. | Moderate blur falloff on nearby lines. | Full Gaussian focus blur falloff + smooth word-by-word sweep. | Disables lyrics blur under thermal/memory pressure. |
| **Artwork Decode & RAM (`ArtworkCache`)** | Caps thumbnail decode at `<= 480px`, `NSCache` cost limit `10 MB / 80 items` (protects 2 GB RAM iPhone 7). | Caps at `<= 900px`, `16 MB` phone / `24 MB` iPad. | Caps at `<= 1200px`, `28 MB` phone / `36 MB` iPad. | Tightens automatically on `UIApplication.didReceiveMemoryWarningNotification` and 2 GB devices. |
| **Background & Analysis (`AnalysisResourceGovernor`)** | Max 1 analysis thread, 0 speculative lookahead, no speculative video preload, no lock-screen canvas prewarm. | Max 2 analysis threads, lookahead 1–2, Wi-Fi-only canvas. | Up to 4 threads (clamped by thermal/battery), full lookahead. | Hysteresis-stabilized (minimum 12 s dwell time between tier switches to prevent oscillation). |
| **Display Refresh (`PerformanceTuner`)** | `CADisplayLink` high-refresh hold OFF (60 Hz system default). | OFF by default (60 Hz / system adaptive). | Enables `CAFrameRateRange` up to chosen ProMotion Hz (60/90/120 Hz) if hardware >60 Hz & thermal nominal. | Suspends high-refresh hold when thermal >= `.serious` or Low Power Mode is active. |

## 3. Auto Mode Hysteresis & iPhone 7 Detection
`DevicePerformanceDetector` classifies hardware once at launch using `ProcessInfo.processInfo.physicalMemory`, `utsname` (`hw.machine`), `ProcessInfo.processorCount`, and `UIScreen.main.maximumFramesPerSecond`:
- Devices with `<= 2.5 GB` RAM (e.g., iPhone 7 / 7 Plus / 8 / SE 1st) or A10/older SoCs default to `LOW` in `AUTO` mode unless overridden by user.
- Mid-tier 3–4 GB devices default to `BALANCED` in `AUTO` mode.
- 6 GB+ ProMotion/modern devices default to `HIGH` (stepping down to `BALANCED`/`LOW` on `.fair`/`.serious`/`.critical` thermal state or Low Power Mode).
- **Hysteresis**: Downgrades (on critical thermal / Low Power Mode / memory warning) apply after 2 s confirmation; upgrades require at least **12 s** of sustained nominal thermal + healthy frame pacing before stepping back up.

## 4. Myanmar VPN & Spotty Network Optimization (`Network/`)
Ported and adapted from Xia Music Android (`shared/.../network/`):
1. **`RequestCoalescer`**: Actor-based in-flight deduplication + TTL cache for metadata, search, lyrics, and artwork; failed/cancelled requests are never cached; follower tasks promote cleanly if the leader cancels.
2. **`RetryPolicy`**: Exponential backoff (`450 ms` base, `8,000 ms` max, `±20%` jitter); retries `408/425/429/5xx` and transient `URLError`s (`.timedOut`, `.networkConnectionLost`, `.dnsLookupFailed`, `.notConnectedToInternet` brief recovery); never retries permanent `4xx`.
3. **`NetworkQualityMonitor`**: Combines `NWPathMonitor` (Wi-Fi / Cellular / VPN `utun` detection / Low Data Mode `isConstrained`) with `PlaybackBandwidthMeter` EWMA and transient stall/latency boost windows (`20 s` cooldown). Resets stalled sockets immediately on interface/VPN handoff.
4. **`AdaptiveStreamingPolicy` & `AudioBufferPolicy`**: Caps streaming bitrate and adjusts read-ahead buffer window per `NetworkTier` (`STRONG`, `MODERATE`, `WEAK`, `OFFLINE`) with asymmetric hysteresis.
5. **`ResilientDns`**: DoH (`1.1.1.1` / `8.8.8.8` JSON) bootstrap resolver + coalesced 60 s fresh / 5 min stale cache (cleared on network/VPN handoff) for resilient hostname lookup over unstable VPNs.
