import Foundation

enum TransportCommand: String, Sendable {
    case toggle, play, pause, next, previous
}

/// Where the app plugs its player in. Empty in the widget extension, where
/// these intents are described but never performed.
@MainActor
enum TransportIntentHandler {
    static var perform: ((TransportCommand) async -> Void)?
}

#if canImport(AppIntents)
import AppIntents

@available(iOS 16.0, macOS 13.0, *)
struct WidgetTransportIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Xia Music Transport"
    static let isDiscoverable = false

    @Parameter(title: "Command")
    var command: String

    init() { command = TransportCommand.toggle.rawValue }
    init(command: String) { self.command = command }

    func perform() async throws -> some IntentResult {
        if let command = TransportCommand(rawValue: command) {
            await TransportIntentHandler.perform?(command)
        }
        return .result()
    }
}

@available(iOS 16.0, macOS 13.0, *)
struct PlayPauseControlIntent: SetValueIntent, AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Play or Pause"
    static let isDiscoverable = false

    @Parameter(title: "Playing")
    var value: Bool

    init() {}

    func perform() async throws -> some IntentResult {
        await TransportIntentHandler.perform?(value ? .play : .pause)
        return .result()
    }
}

@available(iOS 16.0, macOS 13.0, *)
struct NextTrackControlIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Next Track"
    static let isDiscoverable = false

    init() {}

    func perform() async throws -> some IntentResult {
        await TransportIntentHandler.perform?(.next)
        return .result()
    }
}
#endif
