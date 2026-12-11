import Foundation

extension WidgetState {
  /// The server supplies the last measured hunger and priority state. WidgetKit
  /// can advance those snapshots through the day without downloading anything.
  func projected(at date: Date) -> Self {
    guard paid, let measuredAt, let baseline = measuredHunger, let source = serverMood else {
      return self
    }
    var value = self
    guard !["waiting", "celebrating", "resting", "paused"].contains(source) else { return value }
    let h = max(0, baseline - max(0, date.timeIntervalSince(measuredAt)) * 100 / (72 * 3600))
    let hour = Calendar.current.component(.hour, from: date)
    value.mood =
      hour < 6 || hour >= 22 ? "sleepy" : h <= 33.34 ? "hungry" : h <= 66.67 ? "peckish" : "happy"
    value.message =
      [
        "sleepy": "Sleeping in the cove", "hungry": "Ready for a meal",
        "peckish": "A little peckish", "happy": "Happy in the cove",
      ][value.mood] ?? message
    return value
  }
}
