#if os(iOS) && canImport(ActivityKit)
import ActivityKit

/// Migration only: dismiss cards left by the previous version.
enum NowPlayingActivityController {
    static func endLegacyActivities() {
        guard #available(iOS 16.2, *) else { return }
        Task {
            for activity in Activity<NowPlayingActivityAttributes>.activities {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }
}
#else
enum NowPlayingActivityController {
    static func endLegacyActivities() {}
}
#endif
