import SwiftUI

struct Cove: View {
  @Environment(Store.self) var store
  @Environment(\.accessibilityReduceMotion) var reduce
  @Environment(\.scenePhase) var phase
  var motion: Namespace.ID
  @State private var physics = OtterPhysics()
  @State private var floating: Workout?
  @State private var dip = 0.0
  @State private var aim: Double?
  @State private var captureMood: String?
  @State private var hunger: Double?
  @State private var catchMarks: [WaterMark] = []
  @State private var tide: String?
  var showingStage: Bool { store.stageMoment != nil }
  @State private var pull = 0.0
  @State private var holdTask: Task<Void, Never>?
  @State private var touchStart: Date?
  @State private var skyTouch = false
  @State private var guided = false
  @State private var lastTap = Date.distantPast
  @State private var localSerial = 0
  @State private var localEvent = ""
  var body: some View {
    if let p = store.pair {
      GeometryReader { g in
        let s = g.size
        ZStack {
          if store.species.sceneArt == nil {
            WaterScene(foreground: false)
          } else {
            Habitat(species: store.species)
          }
          TimelineView(.animation(paused: phase != .active || reduce)) { clock in
            OtterInWater(
              physics: physics, pair: p, species: store.species, user: store.user,
              serial: localSerial, event: localEvent, dip: dip, moodOverride: captureMood,
              hungerOverride: hunger ?? (store.pendingSegment ? 100 : nil),
              rigStage: store.coveRigStage, aimOverride: aim
            )
            .opacity(showingStage ? 0 : 1)
            .onChange(of: clock.date) { _, date in
              if !reduce && phase == .active { physics.tick(date) }
            }
          }
          if store.species.sceneArt == nil {
            AmbientWaterClock { time, night, _ in
              ZStack {
                NearWater(t: time)
                ForegroundKelp(t: time, night: night)
              }
            }.allowsHitTesting(false)
          }
          if !showingStage,
            let photo = floating
              ?? (pull > 0 ? p.photos.first(where: { $0.author != store.user }) : nil)
          {
            Button {
              floating = nil
            } label: {
              Polaroid(id: photo.id, title: store.partner?.name ?? "Partner")
                .frame(width: 133, height: 158).rotationEffect(.degrees(-8))
            }.accessibilityLabel("Dismiss partner photo").position(
              x: s.width * 0.73,
              y: floating != nil ? s.height * 0.41 : s.height * 0.29 + (reduce ? 0 : pull))
          }
          hud(p, s).opacity(showingStage ? 0 : 1)
            .animation(.easeInOut(duration: 0.25), value: showingStage)
            .allowsHitTesting(!showingStage).accessibilityHidden(showingStage)
          if let capture = store.activeCapture {
            FeedingFlight(capture: capture, headBounds: { physics.feedingHeadBounds }) {
              physics.transform(anchor: OtterAnchor.paws)
            }
          }
          WakeField(marks: catchMarks, time: physics.elapsed)
          if !showingStage, let tide {
            TideMoment(kind: tide).id(store.eventSerial).frame(width: s.width * 0.85, height: 110)
              .position(physics.contact)
          }
          if let stage = store.stageMoment {
            StageMoment(pair: p, stage: stage, physics: physics).id(stage.id).zIndex(2)
          }
        }.contentShape(Rectangle()).coordinateSpace(name: "cove")
          .simultaneousGesture(gesture(s, p))
          .onChange(of: s, initial: true) { _, size in physics.size = size }
          .onChange(of: phase == .active && !reduce, initial: true) { _, active in
            physics.running(active)
          }
          .onAppear {
            store.coveVisible = true
            store.presentStage()
            store.consumeCredits()
          }
          .onChange(of: reduce) { _, enabled in
            if enabled {
              store.interruptCaptures()
              clearCapture()
            }
          }
          .onChange(of: store.sheet) { _, _ in store.presentStage() }
          .onDisappear {
            store.coveVisible = false
            store.interruptCaptures()
            holdTask?.cancel()
            physics.running(false)
          }
          .onChange(of: store.eventSerial) { _, _ in react(p) }
          .task(id: store.activeCapture?.id) {
            clearCapture()
            if let capture = store.activeCapture { await play(capture) }
          }
          .onChange(of: store.creditSerial) { _, _ in if !reduce { Tactile.success() } }
          .task(id: store.feedBounce) {
            guard let until = store.extraSavedUntil else { return }
            do { try await Task.sleep(for: .seconds(max(0, until.timeIntervalSinceNow))) } catch {
              return
            }
            store.extraSavedUntil = nil
          }
      }
    }
  }

  func hud(_ p: Pair, _ s: CGSize) -> some View {
    ZStack {
      HStack {
        Wordmark().foregroundStyle(Color.foam)
        Spacer()
        HStack(spacing: 4) {
          Mark(kind: .fish)
          Text(String(store.displayedFish)).contentTransition(reduce ? .opacity : .numericText())
            .animation(
              reduce ? .easeInOut(duration: 0.2) : Motion.standard.delay(0.1),
              value: store.displayedFish)
        }
        .font(.subheadline.bold()).padding(.horizontal, 12).padding(.vertical, 8)
        .background(Color.sand, in: Capsule()).accessibilityLabel(
          "\(store.displayedFish) lifetime fish")
      }.frame(width: s.width * 0.88).position(x: s.width / 2, y: s.height * Layout.headerY + 12)
      HStack {
        ring(store.member, label: "You", p)
        Spacer()
        VStack(spacing: 4) {
          if p.currentWeek?.together == true {
            Image(systemName: "heart.fill").foregroundStyle(Color.coral)
          }
          Text("THIS WEEK").font(.caption2.bold()).tracking(1.5)
          if let w = p.currentWeek {
            Text(
              w.starts.formatted(.dateTime.month(.abbreviated).day()) + " – "
                + w.ends.addingTimeInterval(-1).formatted(.dateTime.month(.abbreviated).day())
            )
            .font(.footnote.bold())
          }
        }
        Spacer()
        if let partner = store.partner {
          ring(partner, label: partner.name, p)
        } else {
          Button {
            store.sheet = .invite
          } label: {
            VStack {
              Image(systemName: "person.badge.plus").font(.title3)
              Text("Invite").font(.caption.bold())
            }
          }
        }
      }.padding(.horizontal, 18).frame(
        width: Layout.panel.width * s.width, height: Layout.panel.height * s.height
      )
      .background(Color.sand.opacity(0.94), in: RoundedRectangle(cornerRadius: 24))
      .position(x: s.width / 2, y: s.height * Layout.panel.midY)
      Text(p.name).font(.system(size: 34, weight: .heavy, design: .rounded))
        .foregroundStyle(Color.foam).position(x: s.width / 2, y: s.height * Layout.nameY)
      Text(subline(p)).font(.system(size: 15, weight: .semibold)).lineLimit(1).minimumScaleFactor(
        0.78
      )
      .padding(.horizontal, 10).padding(.vertical, 2)
      .background(
        p.waitingFor != nil && p.waitingFor == store.user
          ? Color.coral.opacity(0.85) : Color.sand.opacity(0.92), in: Capsule()
      )
      .position(x: s.width / 2, y: s.height * Layout.sublineY)
      if store.pending > 0 && store.activeCapture == nil {
        Button {
          store.sheet = .pending
        } label: {
          Label(
            store.uploadIssue == "Couldn't upload. Tap to retry."
              ? store.uploadIssue! : "\(store.pending) waiting to upload",
            systemImage: "icloud.and.arrow.up"
          )
          .font(.caption.bold()).foregroundStyle(Color.foam)
        }.position(x: s.width / 2, y: s.height * Layout.pendingY)
      } else if let info = store.status {
        Text(info).font(.caption).foregroundStyle(Color.foam).position(
          x: s.width / 2, y: s.height * Layout.pendingY)
      }
      MainButton("Snap a workout", "camera.fill") { store.sheet = p.paid ? .camera : .paywall }
        .frame(width: s.width * Layout.camera.width, height: s.height * Layout.camera.height)
        .position(x: s.width / 2, y: s.height * Layout.camera.midY)
    }.foregroundStyle(Color.ink)
  }
  func subline(_ p: Pair) -> String {
    if let until = store.extraSavedUntil, until > Date() { return "Saved to your feed" }
    if let seen = store.currentPortrait?.seen, Date().timeIntervalSince(seen) < 86400 {
      return "New portrait in the album"
    }
    if p.state.mood == "paused" { return "Resting this week · streak frozen" }
    if let waiting = p.member(p.waitingFor) {
      return waiting.id == store.user
        ? "\(p.name) is waiting for you · \(max(0, waiting.goal - waiting.count)) more this week"
        : "\(p.name) is waiting for \(waiting.name)"
    }
    if p.currentWeek?.together == true { return "Together Week · \(p.name) is proud of you both" }
    if p.weeks.dropFirst().first.map({ $0.closed && !$0.together && !$0.paused }) == true
      && p.members.allSatisfy({ $0.count == 0 })
    {
      return "New week, fresh start"
    }
    let mood = p.mood(at: Date())
    let words = [
      "happy": "Happy in the cove", "sleepy": "Sleepy in the cove", "hungry": "Ready for a fish",
      "peckish": "Ready for a snack",
    ]
    return store.species.stage(p.stage) + " · " + (words[mood] ?? p.message(for: store.user))
  }
  func ring(_ m: Member?, label: String, _ p: Pair) -> some View {
    let count = m?.id == store.user ? store.displayedCount : m?.count ?? 0
    return VStack(spacing: 4) {
      Ring(
        value: count, goal: m?.goal ?? 3, partner: m?.id != store.user,
        initials: m.map { String($0.name.prefix(1)).uppercased() },
        pending: m?.id == store.user && store.pendingSegment
      )
      .animation(reduce ? nil : Motion.reward, value: count)
      .background {
        if let m, m.id == p.waitingFor {
          TimelineView(.animation(minimumInterval: 1 / 24, paused: reduce || phase != .active)) {
            c in
            Circle().stroke(
              Color.coral.opacity(
                reduce ? 0.45 : 0.45 + 0.15 * sin(c.date.timeIntervalSinceReferenceDate * .pi / 1.2)
              ), lineWidth: 4
            ).padding(-3)
          }
        }
      }.matchedGeometryEffect(id: m?.id ?? label, in: motion)
      Text(label + " · " + String(count) + "/" + String(m?.goal ?? 3))
        .font(.caption.bold()).lineLimit(1).contentTransition(reduce ? .opacity : .numericText())
        .animation(reduce ? .easeInOut(duration: 0.2) : Motion.reward, value: count)
    }.opacity(p.state.mood == "paused" ? 0.4 : 1)
  }

  func gesture(_ s: CGSize, _ p: Pair) -> some Gesture {
    DragGesture(minimumDistance: 0, coordinateSpace: .named("cove"))
      .onChanged { drag in
        guard !showingStage, store.activeCapture == nil,
          drag.startLocation.y < Layout.nameY * s.height - 24
        else { return }
        if touchStart == nil {
          touchStart = Date()
          let center = physics.transform(anchor: .init(x: 0.5, y: 0.52))
          let rx = physics.width * 0.29 + 12
          let ry = physics.width * 0.32 + 12
          let inside =
            pow((drag.startLocation.x - center.x) / rx, 2)
            + pow((drag.startLocation.y - center.y) / ry, 2) < 1
          skyTouch = drag.startLocation.y < 0.45 * s.height && !inside
          if !skyTouch {
            let target = CGPoint(
              x: max(0.22, min(0.74, drag.location.x / s.width)), y: drag.location.y / s.height)
            holdTask = Task {
              do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
              if touchStart != nil && !guided && !showingStage && store.activeCapture == nil {
                guided = true
                physics.guide = target
              }
            }
          }
        }
        if skyTouch {
          if drag.translation.height > 2 * abs(drag.translation.width) {
            pull = max(0, drag.translation.height * 0.55)
          }
        } else if hypot(drag.translation.width, drag.translation.height) >= 10
          || Date().timeIntervalSince(touchStart ?? Date()) >= 0.3
        {
          guided = true
          physics.guide = CGPoint(
            x: max(0.22, min(0.74, drag.location.x / s.width)), y: drag.location.y / s.height)
        }
      }.onEnded { drag in
        defer {
          holdTask?.cancel()
          touchStart = nil
          guided = false
          physics.guide = nil
          pull = 0
        }
        guard let start = touchStart, !showingStage, store.activeCapture == nil else { return }
        if skyTouch {
          if drag.translation.height >= 60
            && drag.translation.height > 2 * abs(drag.translation.width)
          {
            withAnimation(reduce ? Motion.fade : Motion.reward) {
              floating = p.photos.first { $0.author != store.user }
            }
          }
        } else if !guided && Date().timeIntervalSince(start) < 0.3
          && Date().timeIntervalSince(lastTap) >= 2
        {
          lastTap = Date()
          fire("tap")
          Tactile.tick()
        }
      }
  }
  func clearCapture() {
    dip = 0
    aim = nil
    captureMood = nil
    hunger = nil
    catchMarks = []
  }
  func play(_ capture: CaptureMoment) async {
    func until(_ t: Double) async throws {
      let remaining = capture.started.addingTimeInterval(t).timeIntervalSinceNow
      if remaining > 0 { try await Task.sleep(for: .seconds(remaining)) }
      try Task.checkCancellation()
    }
    do {
      physics.centerForMoment()
      if reduce {
        if !capture.extra {
          withAnimation(.easeInOut(duration: 0.2)) {
            captureMood = "happy"
            hunger = 100
          }
          store.ledger.catchFish(capture.id)
          Tactile.success()
        }
        try await until(0.4)
      } else {
        try await until(0.45)
        captureMood = "happy"
        aim = min(1, max(-1, (0.5 - physics.p.x) * 5))
        try await until(0.60)
        fire("partnerArrived")
        if capture.extra {
          try await until(1.17)
          fire("holdPaws")
        } else {
          try await until(1.26)
          fire("catch")
          try await until(1.56)
          store.ledger.catchFish(capture.id)
          Tactile.catchImpact()
          catchMarks = [
            WaterMark(
              origin: physics.p, born: physics.elapsed, heading: 0, width: 0.1...0.3, life: 0.9,
              fullRing: true),
            WaterMark(
              origin: physics.p, born: physics.elapsed, heading: 0, life: 0.9, drops: 4, apex: 0.03),
          ]
          withAnimation(.easeOut(duration: 0.04)) { dip = 4 }
          try await until(1.60)
          withAnimation(Motion.squash) { dip = 0 }
          fire("eat")
          await Tactile.eatTicks()
          try await until(3.60)
          hunger = 100
        }
      }
      if capture.extra {
        store.extraSavedUntil = Date().addingTimeInterval(3)
        store.feedBounce += 1
      }
      store.endCapture(capture.id)
    } catch { /* The owning Cove completes interrupted IDs through the ledger. */  }
  }
  func fire(_ event: String) {
    localEvent = event
    localSerial += 1
  }
  func react(_ p: Pair) {
    fire(store.event)
    switch store.event {
    case "eat": Tactile.sequence(false)
    case "holdPaws", "joined":
      Tactile.success()
      tide = store.event
    case "partnerArrived":
      Tactile.tick()
      withAnimation(reduce ? Motion.fade : Motion.reward) {
        floating = p.photos.first { $0.author != store.user }
      }
    case "rollover":
      Tactile.tick()
      tide = store.event
    default: break
    }
  }
}
struct PrivatePhoto: View {
  @Environment(Store.self) var store
  let id: String
  @State var image: UIImage?
  @State var unavailable = false
  var body: some View {
    ZStack {
      Color.sea.opacity(0.12)
      if let image {
        Image(uiImage: image).resizable().scaledToFill()
      } else if unavailable {
        Image(systemName: "photo").foregroundStyle(.secondary)
      } else {
        ProgressView()
      }
    }.task(id: id) {
      image = store.user.flatMap { PhotoCache.get(id, user: $0) }
      unavailable = false
      do {
        let url = try await store.photo(id)
        let (data, _) = try await URLSession.shared.data(from: url)
        try Task.checkCancellation()
        image = UIImage(data: data)
        unavailable = image == nil
        if let image, let user = store.user,
          store.pair?.photos.contains { $0.id == id } == true
            || store.archive.contains { $0.id == id }
        {
          PhotoCache.put(image, id: id, user: user)
        }
      } catch { if !Task.isCancelled { unavailable = true } }
    }
  }
}
struct Polaroid: View {
  let id: String, title: String
  var body: some View {
    VStack(spacing: 4) {
      GeometryReader { g in
        PrivatePhoto(id: id).frame(width: g.size.width, height: g.size.height).clipped()
      }
      Text(title).font(.caption.bold()).lineLimit(1)
    }.padding(7).background(Color.sand).foregroundStyle(Color.ink).shadow(radius: 4, y: 2)
  }
}
