import AppIntents
import Foundation

enum QueuedAction {
  static let signal = Notification.Name("RaftHandleIntent")
  static var defaults: UserDefaults? {
    (Bundle.main.object(forInfoDictionaryKey: "RaftGroup") as? String).flatMap {
      UserDefaults(suiteName: $0)
    }
  }
  static func post(_ route: String) {
    defaults?.set(route, forKey: "pendingIntent")
    NotificationCenter.default.post(name: signal, object: nil)
  }
  static func take() -> String? {
    guard let d = defaults, let v = d.string(forKey: "pendingIntent") else { return nil }
    d.removeObject(forKey: "pendingIntent")
    return v
  }
}
struct SnapWorkoutIntent: AppIntent {
  static var title: LocalizedStringResource = "Snap a workout"
  static var openAppWhenRun = true
  @MainActor func perform() async throws -> some IntentResult {
    QueuedAction.post("camera")
    return .result()
  }
}
struct NudgeIntent: AppIntent {
  static var title: LocalizedStringResource = "Nudge your partner"
  static var openAppWhenRun = true
  @MainActor func perform() async throws -> some IntentResult {
    QueuedAction.post("nudge")
    return .result()
  }
}
