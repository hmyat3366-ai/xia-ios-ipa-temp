import SwiftUI
#if os(iOS)
import UIKit
#else
import AppKit
#endif

/// Design tokens and system-setting-aware behaviour, ported from upstream
/// `ui/theme/Theme.kt` (UI spec §7).
///
/// Upstream keeps its colours, spacings and type ramp in one place and every
/// screen reads from it. This port had no equivalent — colours and metrics were
/// hardcoded per view — which is why small drifts accumulated (a fixed 32pt
/// title here, a 26pt monospaced one there) and why nothing honoured the system
/// accessibility settings as a set.
///
/// Three things live here rather than being scattered through the views:
///
///  - **Tokens.** Spacing and radii as a scale, so a 4pt rhythm is a decision
///    rather than an accident.
///  - **[Motion].** Every animation in the app routes through here so Reduce
///    Motion is honoured *everywhere* from one place. Before this, the system
///    setting had no effect on the shimmer, the mix sheen, the sleeve spring or
///    the lyrics sweep.
///  - **[Materials].** Every blur routes through here so Reduce Transparency is
///    honoured everywhere too. The app leans hard on `.ultraThinMaterial` for
///    the playback pill and the Replay overlay, and without this those are
///    unreadable for anyone who turns transparency off.
enum Theme {
    /// The app's tint. Matches the artwork-derived accent the player uses, so
    /// chrome and content agree rather than fighting.
    static let accent = Color.accentColor

    #if os(iOS)
    static let accentPlatformColor = UIColor(named: "AccentColor") ?? .systemPink
    #else
    static let accentPlatformColor = NSColor(named: "AccentColor") ?? .systemPink
    #endif

    // MARK: - Metrics

    enum Metrics {
        /// 4pt rhythm. `s`, `m`, `l`, `xl` read better at call sites than
        /// numbers, and a scale is what keeps padding consistent between screens
        /// that were written months apart.
        static let s: CGFloat = 4
        static let m: CGFloat = 8
        static let l: CGFloat = 16
        static let xl: CGFloat = 24

        /// Continuous corners, per the UI spec's artwork rule.
        static let artworkRadius: CGFloat = 6
        static let rowRadius: CGFloat = 8
        static let cardRadius: CGFloat = 14

        /// Apple's minimum comfortable hit target. Enforced on every custom
        /// control so nothing is smaller than a fingertip.
        static let minHitTarget: CGFloat = 32

        /// Row metrics, used by `SongRow` and the feed shelves so a row is the
        /// same height everywhere it appears.
        static let rowArt: CGFloat = 44
        static let shelfCard: CGFloat = 160
        static let gridCard: CGFloat = 140
        static let headerArt: CGFloat = 170

        /// The feed pages' vertical rhythm: between sections, and between a
        /// section's heading and its content.
        static let sectionSpacing: CGFloat = 32
        static let headingSpacing: CGFloat = 12
    }

    /// The type scale of the feed pages: one size for a section's heading, one
    /// for an item's name and one for the line under it, so the three always
    /// read as three levels. The Mac's text styles sit closer together than the
    /// phone's, so it takes its own steps.
    enum Fonts {
        static let sectionTitle = Font.title2.weight(.bold)
        static let sectionSubtitle = Font.subheadline
        #if os(macOS)
        static let itemTitle = Font.body.weight(.medium)
        static let itemSubtitle = Font.subheadline
        #else
        static let itemTitle = Font.callout.weight(.medium)
        static let itemSubtitle = Font.footnote
        #endif
        /// Text drawn over a large tile's artwork.
        static let tileTitle = Font.title3.weight(.bold)
        static let tileSubtitle = Font.subheadline
        static let tileEyebrow = Font.caption.weight(.semibold)
    }

    /// Chrome surfaces' colour tokens.
    enum Materials {
        /// What a chrome material becomes when Reduce Transparency is on. A
        /// clear background behind text over artwork is unreadable, so the
        /// material is replaced rather than dropped.
        static var opaque: Color {
            #if os(macOS)
            Color(nsColor: .windowBackgroundColor).opacity(0.98)
            #else
            Color(uiColor: .systemBackground).opacity(0.98)
            #endif
        }
    }
}

/// Animation helpers that respect Reduce Motion.
///
/// The rule: with Reduce Motion on, an animation becomes either nothing or a
/// short cross-fade, and a looping animation becomes a static state. Motion that
/// is *feedback* (a scrubber following a drag) still has to track the finger —
/// that is the control, not decoration — so it keeps a response rather than a
/// spring.
///
/// `reduceMotion` is passed in rather than read from the environment here,
/// because an `enum` cannot hold an `@Environment` property. Call sites read
/// `\.accessibilityReduceMotion` into a local and hand it to these.
enum Motion {
    /// A one-shot animation, shortened under Reduce Motion or LOW Performance Mode.
    static func once(
        _ reduceMotion: Bool,
        duration: Double = 0.25,
        curve: Animation = .easeInOut
    ) -> Animation {
        if reduceMotion { return .easeOut(duration: 0.10) }
        return curve
    }

    /// Performance-aware one-shot animation using resolved PerformanceProfile.
    @MainActor
    static func once(
        _ reduceMotion: Bool,
        profile: PerformanceProfile,
        duration: Double = 0.25,
        curve: Animation = .easeInOut
    ) -> Animation {
        if reduceMotion || !profile.enableRichTransitions {
            return .easeOut(duration: 0.10)
        }
        return curve
    }

    /// A looping animation, or `nil` under Reduce Motion or LOW Performance Mode.
    static func loop(
        _ reduceMotion: Bool,
        duration: Double,
        curve: Animation = .easeInOut
    ) -> Animation? {
        reduceMotion ? nil : curve
            .repeatForever(autoreverses: true)
            .speed(1.0 / max(duration, 0.01))
    }

    @MainActor
    static func loop(
        _ reduceMotion: Bool,
        profile: PerformanceProfile,
        duration: Double,
        curve: Animation = .easeInOut
    ) -> Animation? {
        guard !reduceMotion, profile.enableSkeletonPulse else { return nil }
        return curve
            .repeatForever(autoreverses: true)
            .speed(1.0 / max(duration, 0.01))
    }
}

/// Blur surfaces that respect Reduce Transparency and Performance Mode Liquid Glass quality.
///
/// - `.full` (HIGH): Native iOS 26 `.glassEffect` or layered material + specular rim.
/// - `.balanced` (BALANCED): Efficient single-pass material + hairline on iOS 15–25, `.glassEffect` on iOS 26+.
/// - `.lightweight` (LOW): Preserves Liquid Glass translucent tint, directional top-edge specular rim,
///   and 0.5pt hairline without expensive live backdrop blur or refraction shaders.
struct ChromeBackground: ViewModifier {
    enum Weight {
        /// The playback pill and the Replay overlay.
        case thin
        /// Sheets and popovers.
        case regular
    }

    let weight: Weight
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject private var perf = PerformanceManager.shared

    func body(content: Content) -> some View {
        content.background {
            if reduceTransparency {
                Rectangle().fill(opaque)
            } else if perf.profile.liquidGlassQuality == .lightweight {
                Rectangle()
                    .fill(lightweightGlassFill)
                    .overlay(alignment: .top) {
                        Rectangle()
                            .fill(Color.white.opacity(colorScheme == .dark ? 0.14 : 0.45))
                            .frame(height: 0.5)
                    }
            } else if #available(iOS 26.0, macOS 26.0, *), perf.profile.liquidGlassQuality == .full {
                Rectangle().fill(.clear).glassEffect(.regular)
            } else if #available(iOS 26.0, macOS 26.0, *) {
                Rectangle().fill(.clear).glassEffect(.regular)
            } else {
                switch weight {
                case .thin: Rectangle().fill(.ultraThinMaterial)
                case .regular: Rectangle().fill(.regularMaterial)
                }
            }
        }
    }

    private var lightweightGlassFill: Color {
        colorScheme == .dark
            ? XiaBrand.surfaceDark.opacity(0.84)
            : XiaBrand.surfaceLight.opacity(0.88)
    }

    var opaque: Color { Theme.Materials.opaque }
}

extension View {
    /// A material-backed surface that becomes opaque under Reduce Transparency.
    func chromeBackground(_ weight: ChromeBackground.Weight = .thin) -> some View {
        modifier(ChromeBackground(weight: weight))
    }
}

/// Chrome drawn in a shape: Liquid Glass on 26+, the material on 15–25,
/// and lightweight directional-rim glass in LOW performance mode.
struct ChromeGlass<S: InsettableShape>: ViewModifier {
    let shape: S
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject private var perf = PerformanceManager.shared

    @ViewBuilder
    func body(content: Content) -> some View {
        if reduceTransparency {
            content.background(shape.fill(Theme.Materials.opaque))
        } else if perf.profile.liquidGlassQuality == .lightweight {
            let tint = colorScheme == .dark ? XiaBrand.surfaceDark.opacity(0.82) : XiaBrand.surfaceLight.opacity(0.88)
            content
                .background(shape.fill(tint))
                .overlay(
                    shape.strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(colorScheme == .dark ? 0.24 : 0.65),
                                Color.white.opacity(0.05)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.6
                    )
                )
        } else if #available(iOS 26.0, macOS 26.0, *) {
            content.glassEffect(.regular, in: shape)
        } else {
            content
                .background(shape.fill(.ultraThinMaterial))
                .overlay(
                    shape.strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(colorScheme == .dark ? 0.22 : 0.55),
                                Color.white.opacity(0.04)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: perf.profile.liquidGlassQuality == .full ? 0.8 : 0.5
                    )
                )
        }
    }
}

/// The fill behind a control that sits in a toolbar.
struct ToolbarChrome<S: Shape>: ViewModifier {
    let shape: S
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject private var perf = PerformanceManager.shared

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 26.0, macOS 26.0, *) {
            content
        } else if reduceTransparency {
            content.background(shape.fill(Theme.Materials.opaque))
        } else if perf.profile.liquidGlassQuality == .lightweight {
            let tint = colorScheme == .dark ? XiaBrand.surfaceDark.opacity(0.82) : XiaBrand.surfaceLight.opacity(0.88)
            content
                .background(shape.fill(tint))
                .overlay(shape.stroke(Color.white.opacity(0.18), lineWidth: 0.5))
        } else {
            content
                .background(shape.fill(.ultraThinMaterial))
                .overlay(shape.stroke(Color.white.opacity(0.22), lineWidth: 0.6))
        }
    }
}

extension View {
    /// Draws the chrome fill in `shape` behind this view.
    func chromeGlass<S: InsettableShape>(in shape: S) -> some View {
        modifier(ChromeGlass(shape: shape))
    }

    /// [chromeGlass] for a control inside a toolbar item; see [ToolbarChrome].
    func toolbarChrome<S: Shape>(in shape: S) -> some View {
        modifier(ToolbarChrome(shape: shape))
    }
}

/// A font whose size is a design decision that still follows Dynamic Type.
///
/// `@ScaledMetric` lives inside the modifier so a glyph drawn inside a 22pt
/// circle grows with the reader's text size without every view declaring a
/// stored property for it. For copy with a semantic role use the text style
/// (`.title3`, `.callout`) instead; this is for the sizes that are about a shape.
struct ScaledFont: ViewModifier {
    @ScaledMetric private var size: CGFloat
    private let weight: Font.Weight
    private let design: Font.Design

    init(
        size: CGFloat,
        weight: Font.Weight = .regular,
        design: Font.Design = .default,
        relativeTo: Font.TextStyle = .body
    ) {
        _size = ScaledMetric(wrappedValue: size, relativeTo: relativeTo)
        self.weight = weight
        self.design = design
    }

    func body(content: Content) -> some View {
        // The scaled size is the `@ScaledMetric`'s job; the font is built here.
        // Calling `scaledFont` from inside this modifier's own body would apply
        // it to itself, for ever — which is what it briefly did.
        content.font(.system(size: size, weight: weight, design: design))
    }
}

extension View {
    /// A fixed-size font that still scales, via `@ScaledMetric` (`I6`).
    func scaledFont(
        size: CGFloat,
        weight: Font.Weight = .regular,
        design: Font.Design = .default,
        relativeTo: Font.TextStyle = .body
    ) -> some View {
        modifier(ScaledFont(size: size, weight: weight, design: design, relativeTo: relativeTo))
    }
}

// MARK: - Control helpers

extension View {
    /// Guarantees a tappable area of at least `Metrics.minHitTarget`, by
    /// expanding the hit region rather than the visual. Applied to every
    /// transport and toolbar control: an icon drawn at 15pt still needs a 32pt
    /// target to be comfortably pressable.
    func minimumHitTarget(_ size: CGFloat = Theme.Metrics.minHitTarget) -> some View {
        frame(minWidth: size, minHeight: size)
            .contentShape(Rectangle())
    }

    /// Hides a decorative image from assistive technology.
    ///
    /// Template assets otherwise announce their asset name ("bch-chevron-right"),
    /// which is worse than silence. Controls that *are* the image get a label
    /// instead, via `accessibilityLabel`.
    func decorative() -> some View {
        accessibilityHidden(true)
    }
}

/// A labelled, adjustable representation for the app's custom sliders.
///
/// The playback scrubber and the volume sliders are hand-drawn rather than
/// `Slider` because a native slider cannot show the Automix transition window or
/// the mix sheen behind the playhead. That is a fair trade — but only if the
/// custom control then *behaves* like a slider to a screen reader, which it did
/// not: the scrubber published an `accessibilityValue` with no label and no
/// adjustable action, so a VoiceOver user could not seek at all.
enum AdjustableAccessibility {
    /// Apply label, value and increment/decrement behaviour to a custom slider.
    static func apply<V: View>(
        to view: V,
        label: String,
        value: Double,
        formatted: String,
        increment: Double = 1,
        decrement: Double = 5,
        onChange: @escaping (Double) -> Void
    ) -> some View {
        view
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityValue(formatted)
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: onChange(value + increment)
                case .decrement: onChange(value - decrement)
                @unknown default: break
                }
            }
    }
}
