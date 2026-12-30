import Foundation
import SwiftUI
import WidgetKit
import ImageIO
#if canImport(AppIntents)
import AppIntents
#endif

struct MediaWidgetEntry: TimelineEntry {
    let date: Date
    let title: String
    let artist: String
    let playing: Bool
    let canNext: Bool
    let canPrevious: Bool
    let artwork: Data?
    let hasSession: Bool

    static let empty = MediaWidgetEntry(
        date: .now, title: "Xia Music", artist: String(localized: "Nothing queued"),
        playing: false, canNext: false, canPrevious: false,
        artwork: nil, hasSession: false
    )
}

struct MediaWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> MediaWidgetEntry { snapshot() }

    func getSnapshot(in context: Context, completion: @escaping (MediaWidgetEntry) -> Void) {
        completion(snapshot())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<MediaWidgetEntry>) -> Void) {
        completion(Timeline(entries: [snapshot()], policy: .never))
    }

    private func snapshot() -> MediaWidgetEntry {
        guard let state = WidgetSnapshot.read() else { return .empty }
        return MediaWidgetEntry(
            date: .now, title: state.title, artist: state.artist, playing: state.playing,
            canNext: state.canNext, canPrevious: state.canPrevious, artwork: state.artwork,
            hasSession: true
        )
    }
}

struct MediaWidgetView: View {
    var entry: MediaWidgetEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if !entry.hasSession {
                empty
            } else if family == .systemSmall {
                small
            } else {
                medium
            }
        }
        .widgetURL(URL(string: "xiamusic://open-player"))
        .modifier(WidgetContainerBackground(artwork: entry.hasSession ? entry.artwork : nil))
        .environment(\.colorScheme, .dark)
        .foregroundColor(.white)
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                cover(radius: 10)
                Spacer(minLength: 6)
                VStack(alignment: .trailing, spacing: 0) {
                    mark(18)
                    Spacer(minLength: 0)
                    playButton(size: 14, frame: 34)
                }
            }
            Spacer(minLength: 10)
            names(title: .system(size: 14, weight: .semibold), artist: .system(size: 12))
        }
        .padding(14)
    }

    private var medium: some View {
        HStack(spacing: 16) {
            cover(radius: 12)
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 8) {
                    names(title: .system(size: 16, weight: .semibold), artist: .system(size: 14), lines: 2)
                    Spacer(minLength: 0)
                    mark(18)
                }
                Spacer(minLength: 8)
                HStack(spacing: 0) {
                    skip("previous", "backward.fill", enabled: entry.canPrevious)
                        .accessibilityLabel("Previous")
                    playButton(size: 32, frame: 48)
                    skip("next", "forward.fill", enabled: entry.canNext)
                        .accessibilityLabel("Next")
                }
            }
        }
        .padding(14)
    }

    private var empty: some View {
        VStack(spacing: 10) {
            mark(34)
            Text("Nothing queued")
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(.white.opacity(0.75))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func names(title: Font, artist: Font, lines: Int = 1) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(entry.title)
                .font(title)
                .lineLimit(lines)
            Text(entry.artist)
                .font(artist)
                .foregroundColor(.white.opacity(0.7))
                .lineLimit(1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(entry.playing ? Text("Playing") : Text("Ready to play"))
    }

    @ViewBuilder
    private func playButton(size: CGFloat, frame: CGFloat) -> some View {
        #if canImport(AppIntents)
        if #available(iOS 17.0, *) {
            Button(intent: WidgetTransportIntent(command: "toggle")) {
                Image(systemName: entry.playing ? "pause.fill" : "play.fill")
                    .font(.system(size: size, weight: .bold))
                    .frame(width: frame, height: frame)
                    .background(Color.white.opacity(0.2))
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(entry.playing ? "Pause" : "Play")
        } else {
            Image(systemName: entry.playing ? "pause.fill" : "play.fill")
                .font(.system(size: size, weight: .bold))
                .frame(width: frame, height: frame)
                .background(Color.white.opacity(0.2))
                .clipShape(Circle())
        }
        #else
        Image(systemName: entry.playing ? "pause.fill" : "play.fill")
            .font(.system(size: size, weight: .bold))
            .frame(width: frame, height: frame)
            .background(Color.white.opacity(0.2))
            .clipShape(Circle())
        #endif
    }

    @ViewBuilder
    private func skip(_ command: String, _ symbol: String, enabled: Bool) -> some View {
        #if canImport(AppIntents)
        if #available(iOS 17.0, *) {
            Button(intent: WidgetTransportIntent(command: command)) {
                Image(systemName: symbol)
                    .font(.system(size: 21))
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .opacity(enabled ? 1 : 0.35)
            .disabled(!enabled)
        } else {
            Image(systemName: symbol)
                .font(.system(size: 21))
                .frame(maxWidth: .infinity)
                .frame(height: 48)
                .opacity(enabled ? 1 : 0.35)
        }
        #else
        Image(systemName: symbol)
            .font(.system(size: 21))
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .opacity(enabled ? 1 : 0.35)
        #endif
    }

    private func mark(_ width: CGFloat) -> some View {
        Image("widget-mark")
            .resizable()
            .scaledToFit()
            .frame(width: width)
            .foregroundColor(.white.opacity(0.85))
            .accessibilityHidden(true)
    }

    private func cover(radius: CGFloat) -> some View {
        Color.white.opacity(0.1)
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let data = entry.artwork, let image = UIImage(data: data) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    Image(systemName: "music.note")
                        .font(.system(size: 26, weight: .medium))
                        .foregroundColor(.white.opacity(0.5))
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .shadow(color: .black.opacity(0.25), radius: 5, y: 2)
            .accessibilityHidden(true)
    }
}

private struct WidgetContainerBackground: ViewModifier {
    let artwork: Data?

    func body(content: Content) -> some View {
        let tone = CoverTone(artwork)
        let grad = LinearGradient(colors: [tone.top, tone.bottom], startPoint: .top, endPoint: .bottom)
        if #available(iOS 17.0, *) {
            content.containerBackground(for: .widget) { grad }
        } else {
            content.background(grad)
        }
    }
}

struct CoverTone {
    var top = Color(red: 0.06, green: 0.11, blue: 0.18)
    var bottom = Color(red: 0.03, green: 0.04, blue: 0.07)

    init(_ cover: Data?) {
        guard let cover, let source = CGImageSourceCreateWithData(cover as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return }
        let side = 24
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
            ) else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return }
        var sum = SIMD3<Double>.zero, weights = 0.0
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let color = SIMD3(Double(pixels[i]), Double(pixels[i + 1]), Double(pixels[i + 2])) / 255
            let high = color.max(), low = color.min()
            let weight = 0.05 + (high - low) * high
            sum += color * weight
            weights += weight
        }
        let color = sum / weights
        let light = (color * SIMD3(0.2126, 0.7152, 0.0722)).sum()
        let shade = min(max(light, 0.18), 0.34) / max(light, 0.02)
        let vivid = SIMD3(repeating: light) + (color - light) * 1.35
        let base = (vivid * shade).clamped(lowerBound: .zero, upperBound: .one)
        top = Color(red: base.x, green: base.y, blue: base.z)
        let deep = base * 0.55
        bottom = Color(red: deep.x, green: deep.y, blue: deep.z)
    }
}

struct XiaMusicMediaWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetSnapshot.kind, provider: MediaWidgetProvider()) { entry in
            MediaWidgetView(entry: entry)
        }
        .configurationDisplayName("Xia Music")
        .description("Now-playing state, transport controls, and a tap back into the player.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

@main
struct XiaMusicWidgetBundle: WidgetBundle {
    var body: some Widget {
        XiaMusicMediaWidget()
        #if canImport(AppIntents)
        if #available(iOS 18.0, *) {
            XiaMusicPlaybackControl()
            XiaMusicNextControl()
        }
        #endif
    }
}

#if canImport(AppIntents)
@available(iOS 18.0, *)
struct PlaybackControlValue {
    let isPlaying: Bool
    let canNext: Bool
    let hasSession: Bool
}

@available(iOS 18.0, *)
struct PlaybackControlProvider: ControlValueProvider {
    var previewValue: PlaybackControlValue {
        PlaybackControlValue(isPlaying: false, canNext: false, hasSession: false)
    }

    func currentValue() async throws -> PlaybackControlValue {
        let state = WidgetSnapshot.read()
        return PlaybackControlValue(
            isPlaying: state?.playing ?? false, canNext: state?.canNext ?? false, hasSession: state != nil
        )
    }
}

@available(iOS 18.0, *)
struct XiaMusicPlaybackControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "XiaMusicPlaybackControl", provider: PlaybackControlProvider()) { value in
            ControlWidgetToggle(
                isOn: value.isPlaying,
                action: PlayPauseControlIntent()
            ) {
                Label(value.isPlaying ? "Pause" : "Play", systemImage: value.isPlaying ? "pause.fill" : "play.fill")
            }
            .tint(value.isPlaying ? Color.accentColor : nil)
            .disabled(!value.hasSession)
        }
        .displayName("Play or Pause")
        .description("Play or pause what Xia Music is playing.")
    }
}

@available(iOS 18.0, *)
struct XiaMusicNextControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "XiaMusicNextControl", provider: PlaybackControlProvider()) { value in
            ControlWidgetButton(action: NextTrackControlIntent()) {
                Label("Next", systemImage: "forward.fill")
            }
            .disabled(!value.canNext || !value.hasSession)
        }
        .displayName("Next Track")
        .description("Skip to the next song in Xia Music.")
    }
}
#endif
