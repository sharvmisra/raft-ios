import SwiftUI

struct StageMoment: View {
  let pair: Pair
  let stage: CelebrationLedger.Stage
  let physics: OtterPhysics
  @Environment(Store.self) private var store
  @Environment(\.accessibilityReduceMotion) private var reduced
  @State private var start = Date()
  @State private var rigStage: Int?
  @State private var event = ""
  @State private var serial = 0
  @State private var reveal = false
  @State private var title = false
  @State private var subtitle = false
  @State private var row = false
  @State private var actions = false
  @State private var ready = false
  @State private var jumping = false
  @State private var marks: [WaterMark] = []
  @State private var breachOffset = 0.0
  @State private var celebrating = false

  private var species: Species { store.species }
  var body: some View {
    GeometryReader { g in
      let s = g.size
      let layout = revealLayout(s)
      ZStack {
        TimelineView(.animation(paused: ready || reduced)) { clock in
          let t = clock.date.timeIntervalSince(start)
          let swell =
            (1.0...2.2).contains(t) && !jumping && !ready && !reduced
            ? -0.02 * s.height * pow(sin((t - 1) * .pi / 1.2), 2) : 0
          ZStack {
            if !jumping && !reduced && !ready && t < 3.60 {
              let sink = min(1, max(0, (t - 3.25) / 0.35))
              OtterInWater(
                physics: physics, pair: pair, species: species, user: store.user,
                serial: serial, event: event, moodOverride: celebrating ? "celebrating" : "happy",
                rigStage: rigStage ?? stage.from,
                bodyOffset: breachOffset * s.height + sink * sink * physics.width * 0.85,
                waterRise: swell, hideUnderwater: t >= 0.85,
                bodyHidden: (1.25..<2.05).contains(t), surfaceStrength: 1 - sink
              )
            }
            if !ready && !jumping && !reduced {
              WakeField(marks: marks, time: physics.elapsed)
              bubbles(t, s)
              Color.white.opacity(max(0, 0.35 * (1 - abs(2 * (t - 3.25) / 0.12 - 1))))
            }
          }
        }
        Color.deep.opacity(reveal ? 0.30 : 0)
        portrait(s)
          .scaleEffect(reveal || reduced || jumping ? 1 : 0.6).rotationEffect(
            .degrees(reveal || reduced || jumping ? -5 : 0)
          )
          .opacity(reveal ? 1 : 0)
          .position(
            x: s.width * 0.5,
            y: reveal || reduced || jumping ? layout.portraitY : physics.contact.y)
        stageRow(s).fixedSize().position(x: s.width / 2, y: layout.rowY).modifier(
          StageArrival(shown: row, reduced: reduced || jumping))
        Text(pair.name + " is " + article + " " + species.stage(stage.to) + " now")
          .font(.system(size: 28, weight: .heavy, design: .rounded)).lineLimit(1)
          .minimumScaleFactor(0.65)
          .frame(width: s.width * 0.94).position(x: s.width / 2, y: s.height * 0.65)
          .modifier(StageArrival(shown: title, reduced: reduced || jumping))
        Text("\(pair.togetherWeeks) Together Weeks · " + stageNumber)
          .font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.foam.opacity(0.85))
          .position(x: s.width / 2, y: s.height * 0.69).modifier(
            StageArrival(shown: subtitle, reduced: reduced || jumping))
        Text("You two did this together.").font(.system(size: 15))
          .position(x: s.width / 2, y: s.height * 0.725).modifier(
            StageArrival(shown: row, reduced: reduced || jumping))
        if actions {
          Group {
            MainButton("See it in the album", "photo") { dismiss(album: true) }
              .frame(width: s.width * 0.90, height: s.height * 0.065).position(
                x: s.width / 2, y: s.height * 0.8325)
            Button("Back to the cove") { dismiss(album: false) }.font(
              .system(size: 15, weight: .bold)
            )
            .position(x: s.width / 2, y: s.height * 0.89)
          }.scaleEffect(actions || reduced || jumping ? 1 : 0.96).opacity(actions ? 1 : 0)
            .allowsHitTesting(ready).disabled(!ready).accessibilityHidden(!ready)
            .transition(
              reduced || jumping ? .opacity : .scale(scale: 0.96).combined(with: .opacity))
        }
        if !ready {
          Color.clear.contentShape(Rectangle()).gesture(
            DragGesture(minimumDistance: 0)
              .onEnded { _ in requestFinal() }
          )
          .accessibilityLabel("Skip to new portrait").accessibilityAddTraits(.isButton)
          .accessibilityAction { requestFinal() }
        }
      }.foregroundStyle(Color.foam).contentShape(Rectangle())
        .simultaneousGesture(
          DragGesture(minimumDistance: 35).onEnded { value in
            if ready && value.translation.height > 50 { dismiss(album: false) }
          })
    }.accessibilityAddTraits(.isModal)
      .task(id: store.stageFinalRequested || reduced) {
        if store.stageFinalRequested || reduced || jumping {
          await finishImmediately()
        } else {
          await run()
        }
      }
      .onDisappear { Tactile.cancelStage() }
  }
  private var stageNumber: String {
    stage.to <= species.stages.count
      ? "Stage \(stage.to) of \(species.stages.count)" : "Stage \(stage.to)"
  }
  private var article: String {
    "aeiou".contains(species.stage(stage.to).lowercased().prefix(1)) ? "an" : "a"
  }
  private func revealLayout(_ s: CGSize) -> (rowY: CGFloat, portraitY: CGFloat) {
    // Fit the padded comparison between the tilted print and the title on short phones.
    let stillHeight = s.width * 0.14 * 400 / 420
    let rowHalfHeight =
      (stillHeight + UIFont.systemFont(ofSize: 15, weight: .semibold).lineHeight + 24) / 2
    let titleHalfHeight = UIFont.systemFont(ofSize: 28, weight: .heavy).lineHeight / 2
    let rowY = min(s.height * 0.585, s.height * 0.65 - titleHalfHeight - 6 - rowHalfHeight)
    let printHeight =
      s.width * 0.48 + 21 + UIFont.preferredFont(forTextStyle: .headline).lineHeight
    let tilt: CGFloat = 5.0 * CGFloat.pi / 180
    let printHalfHeight: CGFloat = (printHeight * cos(tilt) + s.width * 0.58 * sin(tilt)) / 2
    let portraitY = min(s.height * 0.36, rowY - rowHalfHeight - 6 - printHalfHeight)
    return (rowY, portraitY)
  }

  private func portrait(_ size: CGSize) -> some View {
    VStack(spacing: 0) {
      Image(portrait: species.asset(stage.to, "happy")).resizable().scaledToFit()
        .frame(width: size.width * 0.58 - 16, height: size.width * 0.48)
        .background(Color.sea.opacity(0.18))
      Text(pair.name).font(.headline.bold()).foregroundStyle(Color.ink)
        .lineLimit(1).minimumScaleFactor(0.65)
        .frame(width: size.width * 0.58 - 16).padding(.top, 5)
    }.padding(8).background(Color.sand).shadow(color: Color.deep.opacity(0.30), radius: 6, y: 4)
  }
  private func stageRow(_ s: CGSize) -> some View {
    VStack(spacing: 0) {
      HStack {
        ForEach([stage.from, stage.to], id: \.self) { index in
          if index == stage.to { Image(systemName: "arrow.right").font(.caption.bold()) }
          Image(portrait: species.asset(index, "happy")).resizable().scaledToFit()
            .frame(width: s.width * 0.14)
        }
      }
      Text(
        stage.to > species.stages.count
          ? "Stage \(stage.from) → Stage \(stage.to)"
          : species.stage(stage.from) + " → " + species.stage(stage.to)
      ).font(.system(size: 15, weight: .semibold))
    }.foregroundStyle(Color.ink).padding(12)
      .background(Color.sand.opacity(0.92), in: RoundedRectangle(cornerRadius: 16))
  }
  private func bubbles(_ t: Double, _ s: CGSize) -> some View {
    Canvas { ctx, _ in
      for i in 0..<6 {
        let u = (t - 1.25 - Double(i) * 0.09) / 0.9
        guard (0...1).contains(u) else { continue }
        let x = physics.contact.x + sin(Double(i) * 2.4) * s.width * 0.055
        let y = physics.contact.y - (1 - pow(1 - u, 2)) * s.height * 0.12
        let d = Double(3 + i % 3)
        ctx.stroke(
          Path(ellipseIn: CGRect(x: x, y: y, width: d, height: d)),
          with: .color(.foam.opacity(1 - u)))
      }
    }.accessibilityHidden(true)
  }
  private func splash(_ drops: Int, _ height: Double, _ duration: Double) {
    let now = physics.elapsed
    marks += [
      WaterMark(
        origin: physics.p, born: now, heading: 0, life: duration + 0.15, drops: drops, apex: height,
        dropDuration: duration)
    ]
    for offset in [0.0, 0.16] {
      marks.append(
        WaterMark(
          origin: physics.p, born: now + offset, heading: 0, width: 0.15...0.60, fullRing: true))
    }
  }
  private func fire(_ name: String) {
    event = name
    serial += 1
  }
  private func requestFinal() { if !ready { store.stageFinalRequested = true } }
  private func dismiss(album: Bool) {
    guard ready else { return }
    physics.reset()
    withAnimation(.easeOut(duration: 0.25)) { store.closeStage(album: album) }
  }
  private func finishImmediately() async {
    guard !ready else { return }
    Tactile.cancelStage()
    jumping = true
    marks = []
    rigStage = stage.to
    breachOffset = 0
    physics.reset()
    withAnimation(reduced ? .easeInOut(duration: 0.30) : Motion.snappy) {
      reveal = true
      title = true
      subtitle = true
      row = true
      actions = true
    }
    do { try await Task.sleep(for: .milliseconds(reduced ? 300 : 250)) } catch { return }
    if reduced && store.ledger.stages[stage.id]?.seen == nil { Tactile.success() }
    store.ledger.seeStage(stage.id)
    ready = true
  }
  private func run() async {
    guard !ready && !jumping else { return }
    start = Date()
    physics.centerForMoment()
    func beat(_ time: TimeInterval) async throws {
      let remaining = start.addingTimeInterval(time).timeIntervalSinceNow
      if remaining > 0 { try await Task.sleep(for: .seconds(remaining)) }
      try Task.checkCancellation()
    }
    do {
      try await beat(0.25)
      fire("crouch")
      try await beat(0.85)
      fire("stageUp")
      Tactile.sequence(true)
      withAnimation(.easeIn(duration: 0.4)) { breachOffset = 0.16 }
      try await beat(0.90)
      splash(7, 0.05, 0.50)
      try await beat(1.40)
      rigStage = stage.to
      try await beat(2.05)
      fire("emerge")
      withAnimation(.easeOut(duration: 0.27)) { breachOffset = -0.06 }
      try await beat(2.10)
      splash(9, 0.07, 0.60)
      try await beat(2.32)
      withAnimation(Motion.settle) { breachOffset = 0 }
      try await beat(2.65)
      fire("holdPaws")
      celebrating = true
      try await beat(3.25)
      fire("stageUp")
      withAnimation(Motion.reward) { reveal = true }
      try await beat(3.60)
      withAnimation(Motion.standard) { title = true }
      try await beat(3.75)
      withAnimation(Motion.standard) { subtitle = true }
      try await beat(3.90)
      withAnimation(Motion.standard) { row = true }
      try await beat(4.15)
      withAnimation(Motion.reward) { actions = true }
      try await beat(4.45)
      store.ledger.seeStage(stage.id)
      ready = true
    } catch { /* A skip or a scene change owns the final layout. */  }
  }
}

private struct StageArrival: ViewModifier {
  let shown, reduced: Bool
  func body(content: Content) -> some View {
    content.opacity(shown ? 1 : 0).offset(y: shown || reduced ? 0 : 12).accessibilityHidden(!shown)
  }
}
