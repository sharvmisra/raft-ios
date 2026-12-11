import Foundation

struct Snapshot: Codable {
  var pair: Pair?
  var archive: [ArchivePhoto]?
  var code: String?
  var receipt: Receipt?
}
struct Receipt: Codable {
  var id: String
  var counted: Bool
  var late: Bool
}
struct ArchivePhoto: Codable, Identifiable {
  var id, path, caption: String
  var capturedAt: Date
}
struct Pair: Codable, Identifiable {
  var id, name, species, zone, status: String
  var rock, coat, dow, stage, togetherWeeks, streak, fish: Int
  var nextZone: String?
  var nextDow: Int?
  var paid, afterInvite, notifications, canNudge: Bool
  var waitingFor: String?
  var state: PetState
  var members: [Member]
  var photos: [Workout]
  var weeks: [Week]
  var pause: CovePause?
  func member(_ id: String?) -> Member? { members.first { $0.id == id } }
  func other(_ id: String?) -> Member? { members.first { $0.id != id } }
  var currentWeek: Week? { weeks.first }
  func mood(at date: Date) -> String {
    if ["celebrating", "waiting", "paused", "resting"].contains(state.mood) { return state.mood }
    let hour = Calendar.current.component(.hour, from: date)
    return hour < 6 || hour >= 22 ? "sleepy" : state.mood
  }
  func message(for user: String?) -> String {
    if state.mood == "paused" { return "Resting together" }
    if let lagging = member(waitingFor) {
      let who = lagging.id == user ? "you" : lagging.name
      return "Waiting for \(who) · \(max(0, lagging.goal - lagging.count)) to go"
    }
    if members.count == 1 { return "Waiting for a partner" }
    if currentWeek?.together == true { return "You did it together" }
    return ["hungry": "Ready for a meal", "peckish": "A little peckish"][state.mood]
      ?? "Happy in the cove"
  }
}
struct Member: Codable, Identifiable {
  var id, name: String
  var goal, count: Int
  var nextGoal: Int?
  var inviter: Bool
  var lastActive: Date
}
struct Week: Codable, Identifiable {
  var id: String
  var starts, ends: Date
  var together, paused, closed: Bool
  var reward: String?
  var portrait: Int?
  var earnedStreak: Int?
}
struct PetState: Codable {
  var mood: String
  var hunger: Double
  var lastFed: Date
}
struct CovePause: Codable, Identifiable {
  var id, requester: String
  var approved: Bool
  var starts, ends: Date
  var duration: Int
}
struct Workout: Codable, Identifiable {
  var id, author, week, path, caption, emoji, comment: String
  var capturedAt: Date
  var counted, late, catchup: Bool
}

enum Wire {
  static func decode<T: Decodable>(_ type: T.Type, _ data: Data) throws -> T {
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .custom { d in
      let s = try d.singleValueContainer().decode(String.self)
      let fmt = ISO8601DateFormatter()
      fmt.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
      if let value = fmt.date(from: s) { return value }
      fmt.formatOptions = [.withInternetDateTime]
      if let value = fmt.date(from: s) { return value }
      throw DecodingError.dataCorrupted(
        .init(codingPath: d.codingPath, debugDescription: "Unreadable date"))
    }
    return try decoder.decode(type, from: data)
  }
  static func stamp(_ date: Date) -> String {
    let f = ISO8601DateFormatter()
    f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return f.string(from: date)
  }
}
struct HabitatArt: Codable {
  var day, night: String
  var foreground: String?
}
struct Species: Codable {
  var sceneArt: HabitatArt?
  var copy: [String: String]?
  func words(_ key: String, _ fallback: String) -> String { copy?[key] ?? fallback }
  var id, home, food, assetPrefix, keepsake: String
  var stages, rocks: [String]
  static func load(_ id: String = "otter") -> Species {
    let url = Bundle.main.url(forResource: id, withExtension: "json")!
    return try! JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
  }
  func stage(_ n: Int) -> String { stages[min(max(0, n - 1), stages.count - 1)] }
  func asset(_ stage: Int, _ mood: String, silhouette: Bool = false) -> String {
    "\(assetPrefix)-\(min(stage,2))-\(mood)\(silhouette ? "-ink" : "")"
  }
}
struct WidgetState: Codable {
  var name, species, mood, message, partner: String
  var stage, mine, goal, theirs, partnerGoal: Int
  var paid: Bool
  var photoID: String?
  var measuredAt: Date?
  var measuredHunger: Double?
  var serverMood: String?
  static let sample = WidgetState(
    name: "Pip", species: "otter", mood: "happy", message: "Ready for a workout",
    partner: "Partner", stage: 1, mine: 0, goal: 3, theirs: 0, partnerGoal: 3, paid: false)
  static var container: URL? {
    guard let group = Bundle.main.object(forInfoDictionaryKey: "RaftGroup") as? String else {
      return nil
    }
    return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)
  }
  static var url: URL? { container?.appendingPathComponent("widget.json") }
  static var photoURL: URL? { container?.appendingPathComponent("latest.jpg") }
  static func load() -> Self? {
    url.flatMap { try? Data(contentsOf: $0) }.flatMap {
      try? JSONDecoder().decode(Self.self, from: $0)
    }
  }
  func write() {
    if let url = Self.url {
      try? JSONEncoder().encode(self).write(
        to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
  }
}
