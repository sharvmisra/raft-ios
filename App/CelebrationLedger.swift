import Foundation
import Observation
import UIKit

/// Per-device presentation state. The server remains authoritative for all game totals.
@Observable final class CelebrationLedger {
  enum Phase: String, Codable { case captured, fed, credited, extra, failed }
  struct Entry: Codable, Identifiable {
    let id, user, pair, day: String
    let created: Date
    var phase: Phase
    var receipt: Bool?
    var week: String?
    var countBefore: Int
    var fishBefore: Int
  }
  struct Stage: Codable, Identifiable {
    let pair: String
    let from, to: Int
    var started = false
    var seen: Date?
    var closed = false
    var unread = true
    var id: String { pair + "#" + String(to) }
  }
  private(set) var stages: [String: Stage] = [:]
  func registerStage(pair: String, from: Int, to: Int) {
    let stage = Stage(pair: pair, from: from, to: to)
    guard from < to, stages[stage.id] == nil else { return }
    stages[stage.id] = stage
    saveStages()
  }
  func latestStage(_ pair: String) -> Stage? {
    stages.values.filter { $0.pair == pair }.max { $0.to < $1.to }
  }
  func startStage(_ id: String) {
    stages[id]?.started = true
    saveStages()
  }
  func seeStage(_ id: String) {
    guard stages[id]?.seen == nil else { return }
    stages[id]?.seen = now()
    saveStages()
  }
  func closeStage(_ id: String) {
    seeStage(id)
    stages[id]?.closed = true
    saveStages()
  }
  func readStage(_ id: String) {
    stages[id]?.unread = false
    saveStages()
  }
  #if DEBUG && targetEnvironment(simulator)
    func resetPreview(_ id: String) {
      stages.removeValue(forKey: id)
      saveStages()
    }
  #endif
  private func saveStages() {
    defaults.set(try? JSONEncoder().encode(stages), forKey: "stageCelebrations.v1")
  }
  private(set) var entries: [String: Entry]
  private let defaults: UserDefaults
  private let storage = "workoutCelebrations.v1"
  private let now: () -> Date
  init(
    defaults: UserDefaults = QueuedAction.defaults ?? .standard,
    now: @escaping () -> Date = Date.init
  ) {
    self.defaults = defaults
    self.now = now
    entries =
      defaults.data(forKey: storage).flatMap {
        try? JSONDecoder().decode([String: Entry].self, from: $0)
      } ?? [:]
    stages =
      defaults.data(forKey: "stageCelebrations.v1").flatMap {
        try? JSONDecoder().decode([String: Stage].self, from: $0)
      } ?? [:]
    prune()
  }
  func prune() {
    let cutoff = now().addingTimeInterval(-48 * 3600)
    entries = entries.filter { $0.value.created > cutoff }
    save()
  }
  private func save() { defaults.set(try? JSONEncoder().encode(entries), forKey: storage) }
  func forget(_ id: String) {
    entries.removeValue(forKey: id)
    save()
  }
  func forget(user: String) {
    entries = entries.filter { $0.value.user != user }
    save()
  }
  func capture(
    id: String, user: String, pair: String, day: String, week: String?, count: Int, fish: Int,
    countedToday: Bool
  ) -> Bool {
    prune()
    if let old = entries[id] { return old.phase == .captured }
    let reserved = entries.values.contains {
      $0.user == user && $0.pair == pair && $0.day == day
        && [.captured, .fed, .credited].contains($0.phase)
    }
    let fed = !countedToday && !reserved
    entries[id] = Entry(
      id: id, user: user, pair: pair, day: day, created: now(), phase: fed ? .captured : .extra,
      week: week, countBefore: count, fishBefore: fish)
    save()
    return fed
  }
  @discardableResult func catchFish(_ id: String) -> Bool {
    guard entries[id]?.phase == .captured else { return false }
    entries[id]?.phase = .fed
    save()
    return true
  }
  @discardableResult func receive(_ id: String, counted: Bool) -> Bool {
    guard var entry = entries[id], entry.receipt == nil else { return false }
    entry.receipt = counted
    if !counted {
      entry.phase = .extra
    } else if entry.phase == .failed || entry.phase == .extra {
      entry.phase = .fed
    }
    entries[id] = entry
    save()
    return true
  }
  @discardableResult func credit(_ id: String) -> Bool {
    guard entries[id]?.phase == .fed, entries[id]?.receipt == true else { return false }
    entries[id]?.phase = .credited
    save()
    return true
  }
  func fail(_ id: String) {
    guard entries[id]?.receipt == nil else { return }
    entries[id]?.phase = .failed
    save()
  }
  func recoverCaptured() {
    for id in entries.keys where entries[id]?.phase == .captured { entries[id]?.phase = .fed }
    save()
  }
}

struct CaptureMoment: Identifiable {
  let id: String
  let photo: UIImage?
  let started: Date
  let extra: Bool
}
