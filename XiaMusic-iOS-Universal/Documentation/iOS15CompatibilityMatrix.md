# iPhone 7 (iOS 15.8.x) & Universal iOS 15.0+ Compatibility Matrix

## Target Floor
- **Primary Compatibility Target**: iPhone 7 (Apple A10 Fusion, 2 GB RAM, 60 Hz LCD, iOS 15.8.x)
- **Minimum Deployment Target**: `iOS 15.0` (Universal: iPhone & iPad)
- **Progressive Enhancement Tiers**: iOS 16, iOS 17, iOS 18, iOS 26, iOS 27 (all gated via `#available` and weak framework linking where applicable).

## API Compatibility Audit & Fallbacks

| Upstream BitChord API | Min OS | Occurrences | iOS 15.0+ Compatibility Solution |
|---|---|---|---|
| `@Observable` / `@Bindable` / `Observation` | iOS 17.0 | 58 | `Core/Compatibility/CompatObservation.swift` + migration to `ObservableObject` / `@Published` / `@StateObject` / `@ObservedObject` / `@EnvironmentObject` (or conditional `CompatObservable`), preserving fine-grained row updates (`PlayingMarks.Mark: ObservableObject`). |
| `NavigationStack` / `navigationDestination` | iOS 16.0 | 61 | `CompatNavigationStack` in `Core/Compatibility/CompatNavigation.swift`: uses `NavigationStack` on iOS 16+, `NavigationView { ... }.navigationViewStyle(.stack)` on iOS 15. |
| `NavigationSplitView` | iOS 16.0 | 7 | `CompatNavigationSplitView`: uses `NavigationSplitView` on iOS 16+, `NavigationView` `.columns` style on iPadOS 15. |
| `Tab`, `TabSection`, `.sidebarAdaptable`, `Tab(role: .search)` | iOS 18.0 | 6 | `Navigation/UniversalTabShell.swift`: native `TabView` (5 tabs on iPhone) + adaptive Split Sidebar (`CompatNavigationSplitView`) on iPadOS 15–17; `.tabViewStyle(.sidebarAdaptable)` on `#available(iOS 18.0, *)`. |
| `.glassEffect(.regular, in:)` / `.tabViewBottomAccessory` | iOS 26.0 | 10 | `Components/LiquidGlassChrome.swift`: uses `.glassEffect` on iOS 26+, and multi-layer Liquid Glass (`UltraThinMaterial` / `Blur` + directional specular highlight rim + inner border + translucent tint) on iOS 15–25, scaled by `PerformanceMode`. |
| `ContentUnavailableView` | iOS 17.0 | 8 | `CompatContentUnavailableView` using SF Symbol + Title + Description on iOS 15–16, native `ContentUnavailableView` on iOS 17+. |
| `LabeledContent` | iOS 16.0 | 51 | `CompatLabeledContent` using `HStack` layout on iOS 15, native `LabeledContent` on iOS 16+. |
| `.onChange(of:) { old, new in }` (2-param) | iOS 17.0 | 208 | `.compatOnChange(of:)` ViewModifier storing `previous` in `@State` on iOS 15–16 and delegating to native 2-param `onChange` on iOS 17+. |
| `Task.sleep(for:)` / `ContinuousClock` / `Duration` | iOS 16.0 | 193 | `Task.compatSleep(seconds:)` / `Task.compatSleep(milliseconds:)` wrapping `Task.sleep(nanoseconds:)` + `CompatClock` using `CACurrentMediaTime()`. |
| `ImageRenderer` | iOS 16.0 | 16 | `CompatImageRenderer` using `UIHostingController` + `UIGraphicsImageRenderer` on iOS 15 and `ImageRenderer` on iOS 16+. |
| `.presentationDetents` / `.presentationDragIndicator` | iOS 16.0 | 21 | `.compatPresentationDetents(...)` no-op sheet fallback on iOS 15, native detents on iOS 16+. |
| `.formStyle(.grouped)` | iOS 16.0 | 35 | `.compatGroupedForm()` applying `.formStyle(.grouped)` on iOS 16+, default grouped `Form` on iOS 15. |
| `.scrollClipDisabled` / `.scrollBounceBehavior` / `.scrollDismissesKeyboard` | iOS 16–17 | 4 | `.compatScrollClipDisabled()`, `.compatScrollBounceBasedOnSize()`, `.compatScrollDismissesKeyboardInteractively()`. |
| `.symbolEffect` / `.contentTransition` | iOS 17.0 | 21 | `.compatSymbolReplaceTransition()` / `.compatNumericTextTransition()`. |
| `AppIntents` framework | iOS 16.0 | 3 | Weak-linked `AppIntents.framework` + `@available(iOS 16.0, *)` + `#if canImport(AppIntents)` gating. |
| `ActivityKit` framework | iOS 16.1 | 2 | Weak-linked `ActivityKit.framework` + `@available(iOS 16.1, *)`. |
| `NowPlaying` / `MusicUnderstanding` | iOS 27.0 | 2 | Weak-linked + `@available(iOS 27.0, *)` with `MPNowPlayingInfoCenter` / Rust MIR fallbacks on iOS 15–26. |
| `PreferredFrameRateRange` (`CADisplayLink`) | iOS 15.0 | 1 | `CAFrameRateRange` is iOS 15.0+; clamped safely to 60 Hz on iPhone 7. |
| Rust `NativeCore` & KMP `BitChordShared` | iOS 15.0 | — | Build scripts updated to `IPHONEOS_DEPLOYMENT_TARGET=15.0` and `IPHONESIMULATOR_DEPLOYMENT_TARGET=15.0`. |
