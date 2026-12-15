@preconcurrency import ActivityKit
import Foundation

/// Starts, updates and ends the listening Live Activity.
final class ListeningActivityController {
    private var activity: Activity<ListeningActivityAttributes>?
    private var latest: ListeningActivityAttributes.ContentState?
    private var updateTask: Task<Void, Never>?

    var areActivitiesEnabled: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }

    func start(languageName: String, rewindSeconds: Int, startedAt: Date) {
        endAllStale()
        guard areActivitiesEnabled else {
            Log.audio.notice("Live Activities disabled; listening indicator limited to the system mic indicator")
            return
        }
        let state = ListeningActivityAttributes.ContentState(status: .listening, rewindSeconds: rewindSeconds, startedAt: startedAt)
        do {
            latest = state
            activity = try Activity.request(
                attributes: ListeningActivityAttributes(languageName: languageName),
                content: ActivityContent(state: state, staleDate: nil)
            )
        } catch {
            Log.audio.error("Live Activity request failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    func update(status: ListeningActivityAttributes.Status, rewindSeconds: Int? = nil) {
        guard let activity, var state = latest else { return }
        state.status = status
        if let rewindSeconds { state.rewindSeconds = rewindSeconds }
        latest = state
        let previous = updateTask
        updateTask = Task {
            await previous?.value
            guard !Task.isCancelled else { return }
            await activity.update(ActivityContent(state: state, staleDate: nil))
        }
    }

    func end() {
        guard let activity else { return }
        self.activity = nil
        latest = nil
        updateTask?.cancel()
        updateTask = nil
        Task { await activity.end(nil, dismissalPolicy: .immediate) }
    }

    /// Ends activities left over from a previous process (e.g. after a crash),
    /// so a stale "Listening" indicator is never shown.
    func endAllStale() {
        for stale in Activity<ListeningActivityAttributes>.activities where stale.id != activity?.id {
            Task { await stale.end(nil, dismissalPolicy: .immediate) }
        }
    }
}
