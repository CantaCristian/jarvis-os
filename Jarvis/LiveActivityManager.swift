import Foundation
#if canImport(ActivityKit)
import ActivityKit

/// Gestisce la Live Activity di Jarvis (Dynamic Island + schermata di blocco).
/// Una sola activity alla volta: start la crea, update la aggiorna, end la chiude.
@MainActor
final class LiveActivityManager: ObservableObject {
    static let shared = LiveActivityManager()

    @Published private(set) var isActive = false
    @Published private(set) var lastError: String?

    private var activity: Activity<JarvisActivityAttributes>?

    private init() {
        // Se l'app viene riaperta mentre una activity è ancora viva, la ritroviamo.
        activity = Activity<JarvisActivityAttributes>.activities.first
        isActive = activity != nil
    }

    /// Le Live Activities sono abilitate nelle Impostazioni dell'iPhone?
    var areActivitiesEnabled: Bool {
        ActivityAuthorizationInfo().areActivitiesEnabled
    }

    func start(with state: JarvisActivityAttributes.ContentState) {
        guard areActivitiesEnabled else {
            lastError = "Live Activities disattivate: Impostazioni > Jarvis > Live Activities."
            return
        }
        if let activity {
            update(with: state)
            _ = activity
            return
        }
        do {
            let attributes = JarvisActivityAttributes()
            let content = ActivityContent(state: state, staleDate: nil)
            activity = try Activity.request(attributes: attributes, content: content)
            isActive = true
            lastError = nil
        } catch {
            lastError = "Impossibile avviare la Live Activity: \(error.localizedDescription)"
        }
    }

    func update(with state: JarvisActivityAttributes.ContentState) {
        guard let activity else {
            start(with: state)
            return
        }
        Task {
            await activity.update(ActivityContent(state: state, staleDate: nil))
        }
    }

    func end() {
        guard let activity else { return }
        let finalState = JarvisActivityAttributes.ContentState.idle()
        Task {
            await activity.end(ActivityContent(state: finalState, staleDate: nil),
                               dismissalPolicy: .immediate)
        }
        self.activity = nil
        isActive = false
    }
}
#endif
