import Foundation
import RevenueCat
import Security

struct AppIssue: LocalizedError {
  let message: String
  let statusCode: Int?
  var errorDescription: String? { message }
  init(_ message: String, status: Int? = nil) {
    self.message = message
    self.statusCode = status
  }
}
struct Session: Codable {
  var access_token, refresh_token: String
  var expires_in: Int
  var user: Identity
  var storedAt: Date?
  struct Identity: Codable { var id: String }
}
enum SettingsKey {
  static func value(_ key: String) -> String {
    Bundle.main.object(forInfoDictionaryKey: key) as? String ?? ""
  }
  static var local: Bool {
    #if DEBUG && targetEnvironment(simulator)
      return value("SUPABASE_URL").isEmpty
    #else
      return false
    #endif
  }
  static var base: String { local ? "http://127.0.0.1:55431" : value("SUPABASE_URL") }
  static var anon: String { local ? "raft-local" : value("SUPABASE_ANON_KEY") }
}
private enum Vault {
  static var query: [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: Bundle.main.bundleIdentifier! + ".session",
      kSecAttrAccount as String: "current",
    ]
  }
  static func read() -> Session? {
    var q = query
    q[kSecReturnData as String] = true
    var value: CFTypeRef?
    guard SecItemCopyMatching(q as CFDictionary, &value) == errSecSuccess, let data = value as? Data
    else { return nil }
    return try? JSONDecoder().decode(Session.self, from: data)
  }
  static func save(_ s: Session?) throws {
    guard let s else {
      SecItemDelete(query as CFDictionary)
      return
    }
    let data = try JSONEncoder().encode(s)
    let update = SecItemUpdate(
      query as CFDictionary, [kSecValueData as String: data] as CFDictionary)
    if update == errSecItemNotFound {
      var q = query
      q[kSecValueData as String] = data
      q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
      guard SecItemAdd(q as CFDictionary, nil) == errSecSuccess else {
        throw AppIssue("Could not save sign-in.")
      }
      return
    }
    guard update == errSecSuccess else { throw AppIssue("Could not update sign-in.") }
  }
}
@MainActor
final class API {
  var session = Vault.read()
  private var refreshing: Task<Session, Error>?
  func set(_ s: Session?) throws {
    var next = s
    next?.storedAt = Date()
    try Vault.save(next)
    session = next
  }
  func request(_ path: String, token: String? = nil) throws -> URLRequest {
    guard !SettingsKey.base.isEmpty, let url = URL(string: SettingsKey.base + path) else {
      throw AppIssue("This build needs a Supabase project URL.")
    }
    var r = URLRequest(url: url)
    r.httpMethod = "POST"
    r.timeoutInterval = 20
    r.setValue("application/json", forHTTPHeaderField: "Content-Type")
    r.setValue(SettingsKey.anon, forHTTPHeaderField: "apikey")
    r.setValue("Bearer " + (token ?? SettingsKey.anon), forHTTPHeaderField: "Authorization")
    return r
  }
  func send(_ r: URLRequest, _ body: [String: Any]) async throws -> Data {
    var req = r
    req.httpBody = try JSONSerialization.data(withJSONObject: body)
    let (data, res) = try await URLSession.shared.data(for: req)
    guard let http = res as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
      let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
      let code = (res as? HTTPURLResponse)?.statusCode
      let authExpired = code == 400 && req.url?.query?.contains("refresh_token") == true
      throw AppIssue(
        (json?["error"] as? String) ?? (json?["msg"] as? String)
          ?? "Could not complete the request.",
        status: authExpired ? 401 : code)
    }
    return data
  }
  func authenticate(token: String?, nonce: String?) async throws {
    let path = SettingsKey.local ? "/dev/signin" : "/auth/v1/token?grant_type=id_token"
    let data = try await send(
      request(path), ["provider": "apple", "id_token": token ?? "", "nonce": nonce ?? ""])
    try set(JSONDecoder().decode(Session.self, from: data))
  }
  func authorized() async throws -> Session {
    guard let s = session else { throw AppIssue("Sign in to continue.") }
    if (s.storedAt ?? .distantPast).addingTimeInterval(Double(s.expires_in) - 90) > Date() {
      return s
    }
    if let refreshing { return try await refreshing.value }
    let task = Task {
      let data = try await self.send(
        self.request("/auth/v1/token?grant_type=refresh_token"), ["refresh_token": s.refresh_token])
      let next = try JSONDecoder().decode(Session.self, from: data)
      try self.set(next)
      return next
    }
    refreshing = task
    defer { refreshing = nil }
    return try await task.value
  }
  func call(_ op: String, _ args: [String: Any] = [:]) async throws -> Data {
    let s = try await authorized()
    let dedicated = ["create-invite", "accept-invite", "request-pause", "nudge", "submit-checkin"]
      .contains(op)
    return try await send(
      request("/functions/v1/" + (dedicated ? op : "pair"), token: s.access_token),
      dedicated ? args : ["command": op, "args": args])
  }
  func snapshot(_ op: String = "state", _ args: [String: Any] = [:]) async throws -> Snapshot {
    try Wire.decode(Snapshot.self, await call(op, args))
  }
  func photo(_ id: String) async throws -> URL {
    struct Signed: Decodable { let url: URL }
    return try JSONDecoder().decode(Signed.self, from: await call("photo", ["id": id])).url
  }
}
@MainActor
enum Billing {
  static func prepare(_ id: String) async throws {
    guard !SettingsKey.local else { return }
    let key = SettingsKey.value("REVENUECAT_PUBLIC_KEY")
    guard !key.isEmpty else { throw AppIssue("Purchases are unavailable in this build.") }
    if !Purchases.isConfigured {
      Purchases.configure(withAPIKey: key, appUserID: id)
    } else if Purchases.shared.appUserID != id {
      _ = try await Purchases.shared.logIn(id)
    }
  }
  static func packages(_ api: API) async throws -> [Package] {
    guard let id = api.session?.user.id else { return [] }
    try await prepare(id)
    if SettingsKey.local { return [] }
    return try await Purchases.shared.offerings().current?.availablePackages ?? []
  }
  static func buy(_ api: API, package: Package?, restore: Bool) async throws {
    let s = try await api.authorized()
    if SettingsKey.local {
      guard !restore else { throw AppIssue("There is no App Store purchase in simulator mode.") }
      _ = try await api.send(api.request("/dev/trial", token: s.access_token), [:])
      return
    }
    try await prepare(s.user.id)
    if restore {
      _ = try await Purchases.shared.restorePurchases()
    } else if let package {
      let result = try await Purchases.shared.purchase(package: package)
      if result.userCancelled { throw CancellationError() }
    } else {
      throw AppIssue("The selected plan is unavailable.")
    }
    _ = try await api.call("sync-subscription")
  }
}
