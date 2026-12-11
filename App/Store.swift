import Network
import Observation
import SwiftData
import SwiftUI
import UserNotifications
import WidgetKit

@Model
final class CacheRecord {
  @Attribute(.unique) var owner: String
  var payload: Data
  init(_ owner: String, _ payload: Data) {
    self.owner = owner
    self.payload = payload
  }
}
enum Destination: String, CaseIterable {
  case cove = "Cove"
  case feed = "Feed"
  case album = "Album"
  case settings = "Settings"
}
enum Sheet: String, Identifiable {
  case camera, paywall, invite, archive, rest, deleteAccount, pending
  var id: String { rawValue }
}
struct InvitePreview: Codable {
  var pet, name: String
  var rock: Int
}
struct Draft: Codable {
  var goal = 3, rock = 0
  var pet = "Pip", name = "", relationship = "Partner", obstacle = "Too busy"
  var age = false
  var notificationOptIn: Bool?
}
@Observable @MainActor
final class Store {
  let api = API()
  private let stream = PairStream()
  private let reachability = NWPathMonitor()
  let ledger = CelebrationLedger()
  var activeCapture: CaptureMoment?
  private var queuedCapture: CaptureMoment?
  private var nextCapture: Task<Void, Never>?
  var creditSerial = 0
  var feedBounce = 0
  var extraSavedUntil: Date?
  var stageMoment: CelebrationLedger.Stage?
  var stageFinalRequested = false
  var albumArrival: String?
  #if DEBUG && targetEnvironment(simulator)
    private var previewPair: String?
    func previewStage() {
      guard let pair else { return }
      let key = "preview:" + pair.id
      let to = min(species.stages.count, max(2, pair.stage + 1))
      previewPair = pair.id
      ledger.resetPreview(key + "#" + String(to))
      ledger.registerStage(pair: key, from: to - 1, to: to)
      tab = .cove
      presentStage()
    }
  #endif
  var currentPortrait: CelebrationLedger.Stage? {
    guard let pair else { return nil }
    #if DEBUG && targetEnvironment(simulator)
      if previewPair == pair.id { return ledger.latestStage("preview:" + pair.id) }
    #endif
    return ledger.latestStage(pair.id)
  }
  var coveRigStage: Int? {
    if let stage = currentPortrait {
      if stage.seen == nil { return stage.from }
      #if DEBUG && targetEnvironment(simulator)
        if stage.pair.hasPrefix("preview:") { return stage.to }
      #endif
    }
    return pair?.stage
  }
  func presentStage() {
    guard activeScene, coveVisible, tab == .cove, sheet == nil, activeCapture == nil,
      stageMoment == nil, let stage = currentPortrait, !stage.closed
    else { return }
    stageFinalRequested = stage.started
    stageMoment = stage
    ledger.startStage(stage.id)
  }
  func closeStage(album: Bool) {
    guard let stageMoment else { return }
    ledger.closeStage(stageMoment.id)
    self.stageMoment = nil
    if album {
      albumArrival = stageMoment.id
      tab = .album
    }
  }
  var coveVisible = false
  var holdsCredit: CelebrationLedger.Entry? {
    guard let user, let pair else { return nil }
    return ledger.entries.values.filter { entry in
      entry.user == user && entry.pair == pair.id
        && (entry.phase == .captured || entry.phase == .fed)
        && (entry.id == activeCapture?.id || pair.photos.contains(where: { $0.id == entry.id }))
    }.min(by: { $0.created < $1.created })
  }
  var pendingSegment: Bool {
    ledger.entries.values.contains {
      $0.user == user && $0.pair == pair?.id && $0.week == pair?.currentWeek?.id && $0.phase == .fed
    }
  }
  var displayedCount: Int {
    guard let held = holdsCredit, held.week == pair?.currentWeek?.id else {
      return member?.count ?? 0
    }
    return min(member?.count ?? 0, held.countBefore)
  }
  var displayedFish: Int { min(pair?.fish ?? 0, holdsCredit?.fishBefore ?? Int.max) }
  func consumeCredits() {
    guard activeScene, coveVisible, activeCapture == nil, let pair else { return }
    for entry in ledger.entries.values
    where entry.pair == pair.id && entry.user == user && entry.receipt == true {
      if pair.photos.contains(where: { $0.id == entry.id }) && ledger.credit(entry.id) {
        creditSerial += 1
      }
    }
  }
  func endCapture(_ id: String, interrupted: Bool = false) {
    guard activeCapture?.id == id else { return }
    ledger.catchFish(id)
    activeCapture = nil
    consumeCredits()
    if queuedCapture == nil { presentStage() }
    if let next = queuedCapture {
      nextCapture?.cancel()
      if interrupted {
        ledger.catchFish(next.id)
        queuedCapture = nil
      } else {
        nextCapture = Task {
          do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
          guard queuedCapture?.id == next.id else { return }
          queuedCapture = nil
          activeCapture = CaptureMoment(
            id: next.id, photo: next.photo, started: Date(), extra: next.extra)
        }
      }
    }
  }
  func interruptCaptures() {
    nextCapture?.cancel()
    if let activeCapture { endCapture(activeCapture.id, interrupted: true) }
    if let queuedCapture {
      ledger.catchFish(queuedCapture.id)
      self.queuedCapture = nil
    }
  }
  private var retryDelay = 3.0
  private var retry: Task<Void, Never>?
  private let cache: ModelContext
  var snapshot = Snapshot()
  var tab: Destination = .cove
  var sheet: Sheet?
  var alert: String?
  var status: String?
  var busy = false
  var signedIn = false
  var pending = 0
  var uploadIssue: String?
  var event = ""
  var eventSerial = 0
  private var epoch = 0
  private var flushing = false
  private var activeScene = true
  private var heartbeat: Task<Void, Never>?
  var onboarding: Bool { !onboarded || pair == nil }
  var onboarded: Bool { didSet { UserDefaults.standard.set(onboarded, forKey: "onboarded") } }
  var step: Int { didSet { UserDefaults.standard.set(step, forKey: "step") } }
  var draft: Draft {
    didSet { UserDefaults.standard.set(try? JSONEncoder().encode(draft), forKey: "draft") }
  }
  var inviteCode: String? { didSet { UserDefaults.standard.set(inviteCode, forKey: "inviteCode") } }
  var preview: InvitePreview? {
    didSet { UserDefaults.standard.set(try? JSONEncoder().encode(preview), forKey: "preview") }
  }
  var inviteURL: URL?
  var requestedRoute: String?
  var photoURLs: [String: URL] = [:]
  private var photoDates: [String: Date] = [:]
  var pair: Pair? { snapshot.pair }
  var user: String? { api.session?.user.id.lowercased() }
  var member: Member? { pair?.member(user) }
  var partner: Member? { pair?.other(user) }
  var species: Species { Species.load(pair?.species ?? "otter") }
  var archive: [ArchivePhoto] { snapshot.archive ?? [] }
  private var opened = Date()
  init(container: ModelContainer) {
    cache = ModelContext(container)
    #if DEBUG && targetEnvironment(simulator)
      if ProcessInfo.processInfo.arguments.contains("-RaftUITestFresh") && SettingsKey.local {
        try? api.set(nil)
        for k in ["onboarded", "step", "draft", "inviteCode", "preview"] {
          UserDefaults.standard.removeObject(forKey: k)
        }
      }
    #endif
    let d = UserDefaults.standard
    onboarded = d.bool(forKey: "onboarded")
    step = d.integer(forKey: "step")
    draft =
      (d.data(forKey: "draft").flatMap { try? JSONDecoder().decode(Draft.self, from: $0) })
      ?? Draft()
    inviteCode = d.string(forKey: "inviteCode")
    preview = d.data(forKey: "preview").flatMap {
      try? JSONDecoder().decode(InvitePreview.self, from: $0)
    }
    signedIn = api.session != nil
    if let user,
      let record = try? cache.fetch(FetchDescriptor<CacheRecord>()).first(where: {
        $0.owner == user
      }),
      let cached = try? JSONDecoder().decode(Snapshot.self, from: record.payload)
    {
      snapshot = cached
    }
    ledger.recoverCaptured()
    UploadQueue.shared.completed = { [weak self] key, status, data, error in
      self?.uploadEnded(key, status, data, error)
    }
    UploadQueue.shared.wake()
    countPending()
    reachability.pathUpdateHandler = { [weak self] path in
      if path.status == .satisfied { Task { @MainActor in await self?.flush() } }
    }
    reachability.start(queue: DispatchQueue(label: "raft.connectivity"))
  }
  func track(_ name: String, _ props: [String: Any] = [:]) {
    let key = SettingsKey.value("POSTHOG_PROJECT_KEY")
    guard !key.isEmpty, let url = URL(string: SettingsKey.value("POSTHOG_HOST") + "/capture/")
    else { return }
    let d = UserDefaults.standard
    let anonymous = d.string(forKey: "anonAnalytics") ?? UUID().uuidString
    d.set(anonymous, forKey: "anonAnalytics")
    var properties = props
    properties["distinct_id"] = user ?? anonymous
    var req = URLRequest(url: url)
    req.httpMethod = "POST"
    req.setValue("application/json", forHTTPHeaderField: "Content-Type")
    req.httpBody = try? JSONSerialization.data(withJSONObject: [
      "api_key": key, "event": name, "properties": properties,
    ])
    Task { _ = try? await URLSession.shared.data(for: req) }
  }
  func act(_ action: @escaping @MainActor () async throws -> Void) {
    guard !busy else { return }
    busy = true
    Task {
      defer { busy = false }
      do { try await action() } catch is CancellationError {} catch {
        alert = error.localizedDescription
      }
    }
  }
  func trigger(_ name: String) {
    event = name
    eventSerial += 1
  }
  func apply(_ data: Snapshot) {
    let old = pair
    if let updated = data.pair, let old, old.id == updated.id, old.stage < updated.stage {
      ledger.registerStage(pair: updated.id, from: old.stage, to: updated.stage)
    }
    if old?.id != data.pair?.id {
      stageMoment = nil
      albumArrival = nil
    }
    snapshot = data
    let visible = Set((pair?.photos.map(\.id) ?? []) + archive.map(\.id))
    if let user { PhotoCache.prune(user: user, visible: visible) }
    if let old, old.id != data.pair?.id {
      interruptCaptures()
      for f in queued() where f.lastPathComponent.contains("_" + old.id + "_") { discard(f) }
    }
    photoURLs = photoURLs.filter { visible.contains($0.key) }
    photoDates = photoDates.filter { visible.contains($0.key) }
    if let user, let blob = try? JSONEncoder().encode(data) {
      if let record = try? cache.fetch(FetchDescriptor<CacheRecord>()).first(where: {
        $0.owner == user
      }) {
        record.payload = blob
      } else {
        cache.insert(CacheRecord(user, blob))
      }
      try? cache.save()
    }
    if let pair {
      if let old, old.id == pair.id {
        if old.stage < pair.stage {
          presentStage()
        } else if old.togetherWeeks < pair.togetherWeeks {
          trigger("holdPaws")
        } else if old.members.count < pair.members.count {
          if !onboarded && step == 14 { step = 15 }
          trigger("joined")
        } else if old.currentWeek?.id != pair.currentWeek?.id {
          trigger("rollover")
        } else if let recent = pair.photos.first, recent.id != old.photos.first?.id,
          recent.author != user
        {
          trigger("partnerArrived")
        }
      }
      // A background URLSession can finish across process launches without its
      // in-memory response body. Recover the receipt from the same server row
      // only after the corresponding upload file has been retired.
      let unconfirmed = pair.photos.filter { photo in
        photo.author == user
          && ledger.entries[photo.id].map { $0.pair == pair.id && $0.receipt == nil } == true
      }
      if !unconfirmed.isEmpty {
        let queuedIDs = Set(queued().compactMap { checkinID($0.lastPathComponent) })
        for photo in unconfirmed where !queuedIDs.contains(photo.id) {
          ledger.receive(photo.id, counted: photo.counted)
        }
      }
      consumeCredits()
      writeWidget(pair)
      if activeScene { stream.follow(pair.id, api: api) { [weak self] in await self?.refresh() } }
    } else {
      stream.stop()
      clearWidget()
      if old != nil {
        resetWelcome()
        sheet = .rest
      }
    }
  }
  func clearWidget() {
    for url in [WidgetState.url, WidgetState.photoURL].compactMap({ $0 }) {
      try? FileManager.default.removeItem(at: url)
    }
    WidgetCenter.shared.reloadAllTimelines()
  }
  func writeWidget(_ p: Pair) {
    let previous = WidgetState.load()
    let id = p.photos.first(where: { $0.author != user })?.id
    var w = WidgetState(
      name: p.name, species: p.species, mood: p.paid ? p.mood(at: Date()) : "waiting",
      message: p.paid ? p.message(for: user) : "Waiting", partner: partner?.name ?? "Partner",
      stage: p.stage, mine: member?.count ?? 0, goal: member?.goal ?? 3,
      theirs: partner?.count ?? 0, partnerGoal: partner?.goal ?? 3, paid: p.paid, photoID: id)
    w.measuredAt = Date()
    w.measuredHunger = p.state.hunger
    w.serverMood = p.state.mood
    var comparable = w
    comparable.measuredAt = previous?.measuredAt
    comparable.measuredHunger = previous?.measuredHunger
    guard
      (try? JSONEncoder.sorted.encode(comparable)) != (try? JSONEncoder.sorted.encode(previous))
        || (id != nil
          && WidgetState.photoURL.map { !FileManager.default.fileExists(atPath: $0.path) } == true)
    else { return }
    w.write()
    if previous?.photoID != id, let file = WidgetState.photoURL {
      try? FileManager.default.removeItem(at: file)
    }
    WidgetCenter.shared.reloadAllTimelines()
    if let id, let file = WidgetState.photoURL {
      Task {
        guard let url = try? await photo(id),
          let (data, _) = try? await URLSession.shared.data(from: url),
          let image = UIImage(data: data), WidgetState.load()?.photoID == id
        else { return }
        let thumb = image.preparingThumbnail(of: CGSize(width: 220, height: 220)) ?? image
        try? thumb.jpegData(compressionQuality: 0.7)?.write(
          to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        WidgetCenter.shared.reloadAllTimelines()
      }
    }
  }
  func photo(_ id: String) async throws -> URL {
    if let url = photoURLs[id], let date = photoDates[id], Date().timeIntervalSince(date) < 3200 {
      return url
    }
    let url = try await api.photo(id)
    photoURLs[id] = url
    photoDates[id] = Date()
    return url
  }
  @discardableResult func command(_ op: String, _ args: [String: Any] = [:]) async throws
    -> Snapshot
  {
    epoch += 1
    let generation = epoch
    let s = try await api.snapshot(op, args)
    if generation == epoch {
      epoch += 1
      apply(s)
    } else {
      await refresh()
    }
    return s
  }
  func refresh() async {
    guard signedIn else { return }
    let e = epoch
    do {
      let s = try await api.snapshot()
      if epoch == e {
        apply(s)
        status = nil
      }
    } catch let issue as AppIssue where issue.statusCode == 401 {
      stream.stop()
      clearWidget()
      try? api.set(nil)
      signedIn = false
      snapshot = Snapshot()
      onboarded = false
      step = inviteCode == nil ? 11 : 4
      status = "Sign in again to sync your cove."
    } catch is URLError { status = "Offline · showing saved progress" } catch {
      status = "Sync unavailable · " + error.localizedDescription
    }
  }
  func scene(_ active: Bool) {
    activeScene = active
    heartbeat?.cancel()
    if !active {
      if stageMoment != nil { stageFinalRequested = true }
      interruptCaptures()
      stream.stop()
      return
    }
    presentStage()
    consumeCredits()
    opened = Date()
    heartbeat = Task {
      while !Task.isCancelled {
        try? await Task.sleep(for: .seconds(45))
        if !Task.isCancelled {
          await refresh()
          await flush()
        }
      }
    }
    Task {
      await refresh()
      await flush()
      await registerToken()
      if let code = inviteCode, preview == nil { await openInvite(code) }
      routePending()
    }
  }
  func registerToken() async {
    if signedIn, let token = UserDefaults.standard.string(forKey: "pushToken") {
      _ = try? await api.call("device", ["token": token, "zone": TimeZone.current.identifier])
    }
  }
  func auth(_ token: String?, nonce: String?, authorizationCode: String? = nil) async throws {
    if !signedIn {
      try await api.authenticate(token: token, nonce: nonce)
      if !SettingsKey.local {
        do {
          guard let authorizationCode else {
            throw AppIssue("Sign in with Apple again to finish setup.")
          }
          let s = try await api.authorized()
          _ = try await api.send(
            api.request("/functions/v1/apple-grant", token: s.access_token),
            ["code": authorizationCode])
        } catch {
          try? api.set(nil)
          throw error
        }
      }
      signedIn = true
    }
    _ = try await command(
      "profile",
      [
        "name": draft.name.trimmingCharacters(in: .whitespacesAndNewlines),
        "zone": TimeZone.current.identifier, "obstacle": draft.obstacle,
      ])
    if let optIn = draft.notificationOptIn {
      _ = try await command("preferences", ["enabled": optIn])
    }
    if !SettingsKey.local { UIApplication.shared.registerForRemoteNotifications() }
    if pair == nil {
      if let code = inviteCode {
        _ = try await command("accept-invite", ["code": code, "goal": draft.goal])
        track("invite_accepted")
        inviteCode = nil
        preview = nil
        finishOnboarding()
        if pair?.paid == false { sheet = .paywall }
      } else {
        _ = try await command(
          "create",
          [
            "name": draft.pet, "rock": draft.rock, "goal": draft.goal,
            "zone": TimeZone.current.identifier,
          ])
        step = (pair?.paid == true || pair?.afterInvite == true) ? 13 : 12
      }
    } else {
      finishOnboarding()
    }
    await registerToken()
  }
  func finishOnboarding() {
    onboarded = true
    step = 0
    routePending()
  }
  func resetWelcome() {
    onboarded = false
    step = 0
    draft = Draft()
    inviteCode = nil
    preview = nil
    inviteURL = nil
    tab = .cove
  }
  func invite() async throws {
    guard let code = try await command("create-invite").code else {
      throw AppIssue("Could not create an invitation.")
    }
    let host = SettingsKey.value("RAFT_LINK_HOST")
    inviteURL = URL(
      string: SettingsKey.local ? "raft://join/" + code : "https://" + host + "/join/" + code)
  }
  func openInvite(_ code: String) async {
    guard pair == nil, code.count == 32, code.allSatisfy(\.isHexDigit) else {
      alert = "This invitation cannot be opened in your current pair."
      return
    }
    do {
      let data = try await api.send(api.request("/functions/v1/invite-preview"), ["code": code])
      preview = try JSONDecoder().decode(InvitePreview.self, from: data)
      inviteCode = code
      step = 0
      onboarded = false
      track("invite_opened")
    } catch { alert = error.localizedDescription }
  }
  func open(_ url: URL) {
    let parts = url.pathComponents.filter { $0 != "/" }
    if url.scheme == "https" {
      guard url.host == SettingsKey.value("RAFT_LINK_HOST"), parts.first == "join",
        let code = parts.last
      else { return }
      Task { await openInvite(code) }
      return
    }
    guard url.scheme == "raft" else { return }
    if url.host == "join", let code = parts.last {
      Task { await openInvite(code) }
      return
    }
    requestedRoute = url.host
    routePending()
  }
  func routePending() {
    guard !onboarding, let route = requestedRoute else { return }
    requestedRoute = nil
    if route == "camera" { sheet = pair?.paid == true ? .camera : .paywall }
    if route == "nudge" {
      act {
        _ = try await self.command("nudge")
        self.alert = "Your nudge is on its way."
      }
    }
  }
  func signOutDeleted() {
    stream.stop()
    UploadQueue.shared.cancel()
    clearWidget()
    if let user { PhotoCache.prune(user: user, visible: []) }
    interruptCaptures()
    if let user { ledger.forget(user: user) }
    for file in queued() { try? FileManager.default.removeItem(at: file) }
    try? cache.delete(model: CacheRecord.self)
    try? cache.save()
    try? api.set(nil)
    signedIn = false
    snapshot = Snapshot()
    photoURLs = [:]
    photoDates = [:]
    resetWelcome()
    sheet = nil
  }
  func queued() -> [URL] {
    guard let user else { return [] }
    return
      ((try? FileManager.default.contentsOfDirectory(
        at: UploadQueue.directory, includingPropertiesForKeys: nil)) ?? []).filter {
        $0.lastPathComponent.hasPrefix(user + "_") && $0.pathExtension == "json"
      }
  }
  func checkinID(_ key: String) -> String? {
    guard let user, let pair, key.hasPrefix(user + "_" + pair.id + "_"), key.hasSuffix(".json")
    else { return nil }
    let id = String(key.dropFirst(user.count + pair.id.count + 2).dropLast(5))
    return UUID(uuidString: id) == nil ? nil : id
  }
  func discard(_ file: URL) {
    if let id = checkinID(file.lastPathComponent) { ledger.forget(id) }
    UploadQueue.shared.cancel(key: file.lastPathComponent)
    try? FileManager.default.removeItem(at: file)
    countPending()
  }
  func countPending() { pending = queued().count }
  func submit(jpeg: Data, caption: String, date: Date, catchup: Bool, shutter: Date = Date()) throws
  {
    guard let user, let p = pair, p.paid else { throw AppIssue("An active pair plan is required.") }
    let id = UUID().uuidString.lowercased()
    let body: [String: Any] = [
      "pairID": p.id, "id": id, "capturedAt": Wire.stamp(date), "zone": TimeZone.current.identifier,
      "caption": caption, "catchup": catchup, "jpeg": jpeg.base64EncodedString(),
    ]
    let url = UploadQueue.directory.appendingPathComponent(user + "_" + p.id + "_" + id + ".json")
    try JSONSerialization.data(withJSONObject: body).write(
      to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    let calendar = Calendar.current
    let day = calendar.dateComponents([.year, .month, .day], from: date)
    let countedToday = p.photos.contains {
      $0.author == user && $0.counted && calendar.isDate($0.capturedAt, inSameDayAs: date)
    }
    let counted = ledger.capture(
      id: id, user: user, pair: p.id,
      day: "\(day.year ?? 0)-\(day.month ?? 0)-\(day.day ?? 0)", week: p.currentWeek?.id,
      count: member?.count ?? 0, fish: p.fish, countedToday: countedToday)
    let capture = CaptureMoment(
      id: id, photo: UIImage(data: jpeg)?.preparingThumbnail(of: CGSize(width: 320, height: 320)),
      started: max(shutter, Date().addingTimeInterval(-0.12)), extra: !counted)
    if activeCapture == nil && queuedCapture == nil {
      activeCapture = capture
    } else if queuedCapture == nil {
      queuedCapture = capture
    } else {
      ledger.catchFish(id)
    }
    countPending()
    track("checkin_queued", ["seconds_from_open": Int(Date().timeIntervalSince(opened))])
    sheet = nil
    tab = .cove
    trigger("shutter")
    Task { await flush() }
  }
  func flush(retryFailed: Bool = false) async {
    guard !flushing, signedIn, let pair else { return }
    flushing = true
    defer { flushing = false }
    do {
      let s = try await api.authorized()
      let active = await UploadQueue.shared.active()
      for file in queued()
      where file.lastPathComponent.contains("_" + pair.id + "_")
        && !active.contains(file.lastPathComponent)
        && (retryFailed
          || checkinID(file.lastPathComponent).flatMap { ledger.entries[$0]?.phase } != .failed)
      {
        let req = try api.request("/functions/v1/submit-checkin", token: s.access_token)
        UploadQueue.shared.submit(req, file: file, key: file.lastPathComponent)
      }
    } catch { uploadIssue = error.localizedDescription }
  }
  func uploadEnded(_ key: String, _ code: Int, _ data: Data, _ error: Error?) {
    guard let user, key.hasPrefix(user + "_") else { return }
    if (200..<300).contains(code) {
      retry?.cancel()
      retryDelay = 3.0
      uploadIssue = nil
      if let s = try? Wire.decode(Snapshot.self, data), s.pair?.id == pair?.id {
        if let receipt = s.receipt, let id = checkinID(key), id == receipt.id {
          ledger.receive(id, counted: receipt.counted)
        }
        track(
          "checkin_submitted",
          ["counted": s.receipt?.counted == true, "late": s.receipt?.late == true])
      }
      try? FileManager.default.removeItem(at: UploadQueue.directory.appendingPathComponent(key))
      Task { await refresh() }
    } else {
      let reply = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
      uploadIssue =
        reply?["error"] as? String ?? error?.localizedDescription ?? "Waiting to upload."
    }
    if (400..<500).contains(code) && ![401, 408, 429].contains(code), let id = checkinID(key) {
      ledger.fail(id)
      uploadIssue = "Couldn't upload. Tap to retry."
    }
    countPending()
    if pending > 0 && (code == 0 || code == 401 || code == 408 || code == 429 || code >= 500) {
      retry?.cancel()
      let delay = retryDelay
      retryDelay = min(300, retryDelay * 2)
      retry = Task {
        try? await Task.sleep(for: .seconds(delay))
        if !Task.isCancelled { await flush() }
      }
    }
  }
}
extension JSONEncoder {
  fileprivate static var sorted: JSONEncoder {
    let e = JSONEncoder()
    e.outputFormatting = .sortedKeys
    return e
  }
}
