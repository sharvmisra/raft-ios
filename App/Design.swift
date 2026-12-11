import CoreHaptics
import CoreMotion
import SwiftUI
import UIKit

import class RiveRuntime.RiveViewModel

extension Color {
  init(hex: UInt32) {
    self.init(
      red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255,
      blue: Double(hex & 255) / 255)
  }
  private static func adaptive(_ light: UInt32, _ dark: UInt32) -> Color {
    Color(
      uiColor: UIColor { traits in
        let value = traits.userInterfaceStyle == .dark ? dark : light
        return UIColor(
          red: CGFloat(value >> 16 & 255) / 255, green: CGFloat(value >> 8 & 255) / 255,
          blue: CGFloat(value & 255) / 255, alpha: 1)
      })
  }
  static let ink = adaptive(0x163d40, 0xfff7e6)
  static let sea = adaptive(0x337a72, 0x8cd2c1)
  static let sand = adaptive(0xfff7e6, 0x182e35)
  static let coral = adaptive(0xffab8e, 0xfba88c)
  static let card = adaptive(0xffffff, 0x345157)
  static let kelp = adaptive(0x32634b, 0x9ad3a6)
  static let partnerRing = Color(hex: 0xd87558)
  static let foam = Color(hex: 0xfff7e6)
  static let deep = Color(hex: 0x163d40)
}
enum Motion {
  static let standard = Animation.spring(response: 0.40, dampingFraction: 0.75)
  static let reward = Animation.spring(response: 0.50, dampingFraction: 0.60)
  static let snappy = Animation.spring(response: 0.30, dampingFraction: 0.90)
  static let settle = Animation.spring(response: 0.55, dampingFraction: 0.62)
  static let squash = Animation.spring(response: 0.28, dampingFraction: 0.55)
  static let fade = Animation.easeOut(duration: 0.20)
}

enum Layout {
  static let rest = CGPoint(x: 0.50, y: 0.575)
  static let otterWidth = 0.68
  static let headerY = 0.068
  static let panel = CGRect(x: 0.05, y: 0.12, width: 0.90, height: 0.10)
  static let nameY = 0.745, sublineY = 0.785, pendingY = 0.812
  static let camera = CGRect(x: 0.05, y: 0.825, width: 0.90, height: 0.065)
}

struct Squish: ButtonStyle {
  @Environment(\.accessibilityReduceMotion) private var reduced
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.scaleEffect(configuration.isPressed && !reduced ? 0.94 : 1).animation(
      reduced ? Motion.fade : Motion.standard, value: configuration.isPressed)
  }
}
struct MainButton: View {
  var label: String
  var icon: String?
  var action: () -> Void
  init(_ label: String, _ icon: String? = nil, action: @escaping () -> Void) {
    self.label = label
    self.icon = icon
    self.action = action
  }
  var body: some View {
    Button(action: action) {
      HStack(spacing: 9) {
        if let icon { Image(systemName: icon) }
        Text(label).fontWeight(.bold)
      }.frame(maxWidth: .infinity).padding(.vertical, 16).background(Color.coral, in: Capsule())
        .foregroundStyle(Color.deep)
    }.buttonStyle(Squish())
  }
}
struct Wordmark: View {
  var body: some View {
    HStack(spacing: 6) {
      Image(systemName: "water.waves").font(.title2.bold())
      Text("raft").font(.system(size: 34, weight: .heavy, design: .rounded)).tracking(-2)
    }.accessibilityLabel("Raft")
  }
}
struct Ring: View {
  let value: Int, goal: Int
  var partner = false
  var size: CGFloat = 46
  var initials: String?
  var body: some View {
    ZStack {
      Circle().stroke(Color.ink.opacity(0.12), lineWidth: 4)
      Circle().trim(from: 0, to: min(1, Double(value) / Double(max(1, goal)))).stroke(
        partner ? Color.partnerRing : Color.sea,
        style: StrokeStyle(lineWidth: 4, lineCap: .round)
      ).rotationEffect(.degrees(-90))
      if let initials {
        Circle().fill((partner ? Color.coral : Color.sea).opacity(0.15)).padding(4)
        Text(initials).font(.system(size: size * 0.34, weight: .bold, design: .rounded))
      } else {
        Text("\(value)/\(goal)").font(.system(size: size * 0.28, weight: .heavy, design: .rounded))
          .monospacedDigit()
      }
    }.frame(width: size, height: size).accessibilityLabel("\(value) of \(goal) workouts")
  }
}
enum Tactile {
  static var engine: CHHapticEngine?
  static func tick() { UIImpactFeedbackGenerator(style: .soft).impactOccurred() }
  static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
  static func sequence(_ stage: Bool) {
    guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
    do {
      if engine == nil {
        engine = try CHHapticEngine()
        engine?.isAutoShutdownEnabled = true
      }
      try engine?.start()
      let times = stage ? [0.0, 0.22, 0.5, 0.85, 1.25, 1.8] : [0.0, 0.18, 0.38]
      let events = times.enumerated().map { index, time in
        CHHapticEvent(
          eventType: .hapticTransient,
          parameters: [
            .init(parameterID: .hapticIntensity, value: 0.25 + Float(index) * 0.10),
            .init(parameterID: .hapticSharpness, value: 0.35),
          ], relativeTime: time)
      }
      try engine?.makePlayer(with: CHHapticPattern(events: events, parameters: [])).start(atTime: 0)
    } catch { tick() }
  }
}
private final class Tilt: ObservableObject {
  let motion = CMMotionManager()
  @Published var offset: CGFloat = 0
  func start() {
    guard motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive else { return }
    motion.deviceMotionUpdateInterval = 0.1
    motion.startDeviceMotionUpdates(to: .main) { [weak self] sample, _ in
      self?.offset = max(-6, min(6, CGFloat(sample?.attitude.roll ?? 0) * 9))
    }
  }
  func stop() {
    motion.stopDeviceMotionUpdates()
    offset = 0
  }
}
struct WaterScene: View {
  @Environment(\.accessibilityReduceMotion) var reduced
  @Environment(\.scenePhase) var phase
  @StateObject private var tilt = Tilt()
  var forceDay = false
  var body: some View {
    TimelineView(.animation(minimumInterval: 1 / 24, paused: reduced || phase != .active)) { time in
      Canvas { ctx, s in
        let w = s.width
        let h = s.height
        let t = reduced ? 0 : time.date.timeIntervalSinceReferenceDate
        let hr = Calendar.current.component(.hour, from: time.date)
        let night = !forceDay && (hr < 6 || hr >= 21)
        let warm = !forceDay && (6...8).contains(hr) || !forceDay && (17...20).contains(hr)
        func col(_ day: UInt32, _ dark: UInt32) -> Color { Color(hex: night ? dark : day) }
        func pt(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x * w, y: y * h) }
        let sky = [
          col(warm ? 0xf3be9c : 0x9ed8d1, 0x183e50), col(warm ? 0xffdfad : 0xf1e5c5, 0x6a9794),
        ]
        ctx.fill(
          Path(CGRect(origin: .zero, size: s)),
          with: .linearGradient(.init(colors: sky), startPoint: .zero, endPoint: pt(0, 0.65)))
        let sun = CGRect(x: w * 0.69, y: h * 0.17, width: w * 0.135, height: w * 0.135)
        ctx.fill(
          Path(ellipseIn: sun.insetBy(dx: -8, dy: -8)), with: .color(Color.foam.opacity(0.14)))
        ctx.fill(Path(ellipseIn: sun), with: .color(col(0xffecc3, 0xffe4aa)))
        if night {
          for i in 0..<38 {
            let x = Double((i * 113 + 21) % 997) / 997
            let y = Double((i * 127 + 45) % 457) / 1000
            let r = CGFloat(i % 3 == 0 ? 2.5 : 1.4)
            ctx.fill(
              Path(ellipseIn: CGRect(origin: pt(x, y), size: CGSize(width: r, height: r))),
              with: .color(Color.foam.opacity(0.65)))
          }
        }
        func ridge(_ y: Double, _ a: Double, _ color: Color, _ drift: Double) {
          var p = Path()
          p.move(to: pt(-0.1, 1))
          p.addLine(to: pt(-0.1, y))
          for i in -8...110 {
            let x = Double(i) / 100
            let v =
              sin(x * 8 + drift) * 0.55 + sin(x * 16 + 0.9 + drift) * 0.27 + sin(x * 24 + drift)
              * 0.15
            p.addLine(to: pt(x, y + v * a))
          }
          p.addLine(to: pt(1.1, 1))
          p.closeSubpath()
          ctx.fill(p, with: .color(color))
        }
        ridge(0.46, 0.065, col(0xa3bdb0, 0x517c7d), 0.4)
        ridge(0.50, 0.062, col(0x719e90, 0x396564), 2.6)
        let water = CGRect(x: 0, y: h * 0.53, width: w, height: h * 0.47)
        ctx.fill(
          Path(water),
          with: .linearGradient(
            .init(colors: [
              col(0x92c7b8, 0x638e88), col(0x5ea99f, 0x3c7576), col(0x458d88, 0x315d65),
            ]), startPoint: pt(0, 0.53), endPoint: pt(0, 1)))
        for i in 0..<78 {
          let y = 0.535 + Double((i * 73) % 451) / 1000
          let x = Double((i * 109) % 1011) / 1000 + 0.01 * sin(t * 0.43 + Double(i))
          var p = Path()
          p.move(to: pt(x, y))
          p.addQuadCurve(to: pt(x + Double(2 + i % 8) / 100, y), control: pt(x + 0.02, y + 0.003))
          ctx.stroke(
            p, with: .color(Color.foam.opacity(0.22)),
            style: .init(lineWidth: i % 7 == 0 ? 2.4 : 1.2, lineCap: .round))
        }
        for side in [0, 1] {
          for i in 0..<6 {
            let x = side == 0 ? Double(i) * 0.022 - 0.04 : 1.04 - Double(i) * 0.018
            let height = 0.10 + Double(i % 4) * 0.045
            let bend = sin(t * 0.55 + Double(i)) * 0.009 + Double(tilt.offset) / Double(w)
            var blade = Path()
            blade.move(to: pt(x, 1.02))
            blade.addQuadCurve(to: pt(x + bend + 0.018, 1 - height), control: pt(x - 0.045, 0.93))
            blade.addQuadCurve(to: pt(x + 0.015, 1.02), control: pt(x + bend + 0.047, 0.93))
            blade.closeSubpath()
            ctx.fill(
              blade,
              with: .color(col(i % 2 == 0 ? 0x397d72 : 0x4e9280, i % 2 == 0 ? 0x2e5c5c : 0x39746e)))
          }
        }
      }
    }.accessibilityHidden(true).onAppear { if !reduced { tilt.start() } }.onDisappear {
      tilt.stop()
    }.onChange(of: phase) { _, next in
      if next == .active && !reduced { tilt.start() } else { tilt.stop() }
    }
  }
}
struct Companion: View {
  let species: Species
  let stage: Int
  let mood: String
  let hunger: Double
  let serial: Int
  let event: String
  var side: Double = 1
  var coat: Int = 0
  var rock: Int = 0
  @Environment(\.accessibilityReduceMotion) private var reduced
  @Environment(\.scenePhase) private var phase
  @StateObject private var model: RiveViewModel
  @State private var look = CGSize.zero
  init(
    species: Species = Species.load(), stage: Int = 1, mood: String = "happy", hunger: Double = 100,
    serial: Int = 0, event: String = "", side: Double = 1, coat: Int = 0, rock: Int = 0
  ) {
    self.species = species
    self.stage = stage
    self.mood = mood
    self.hunger = hunger
    self.serial = serial
    self.event = event
    self.side = side
    self.coat = coat
    self.rock = rock
    _model = StateObject(
      wrappedValue: RiveViewModel(
        fileName: "\(species.assetPrefix)-\(min(stage,2))", stateMachineName: "Companion",
        loadCdn: false))
  }
  var body: some View {
    ZStack {
      if mood == "celebrating" {
        Image(species.asset(stage, "happy")).resizable().scaledToFit().scaleEffect(
          x: -0.76, y: 0.76
        ).offset(x: 52, y: 32).opacity(0.36)
      }
      if reduced {
        Image(species.asset(stage, mood == "resting" ? "sleepy" : mood)).resizable().scaledToFit()
          .transition(.opacity)
      } else {
        model.view().allowsHitTesting(false).offset(look)
      }
    }.contentShape(Rectangle()).gesture(
      DragGesture(minimumDistance: 0).onChanged { v in
        if !reduced {
          model.setInput(
            "aim", value: v.translation.width < -3 ? -1.0 : v.translation.width > 3 ? 1.0 : 0.0)
          look = CGSize(
            width: max(-3, min(3, v.translation.width / 10)),
            height: max(-2, min(2, v.translation.height / 10)))
        }
      }.onEnded { _ in
        withAnimation(Motion.standard) { look = .zero }
        model.setInput("aim", value: 0.0)
        if !reduced {
          model.setInput("tapVariant", value: Double(Int.random(in: 0..<4)))
          model.triggerInput("tap")
        }
        Tactile.tick()
      }
    )
    .onAppear { sync() }.onChange(of: reduced) { _, _ in sync() }.onChange(of: mood) { _, _ in
      sync()
    }.onChange(of: hunger) { _, _ in sync() }
    .onChange(of: serial) { _, _ in
      if !reduced && ["eat", "tap", "partnerArrived", "holdPaws", "stageUp"].contains(event) {
        model.triggerInput(event)
      }
    }
    .onChange(of: phase) { _, next in if next == .active { sync() } else { model.pause() } }
    .onDisappear { model.pause() }
    .task(id: phase == .active && !reduced) {
      guard phase == .active && !reduced else { return }
      while !Task.isCancelled {
        do { try await Task.sleep(for: .seconds(Int.random(in: 8...15))) } catch { return }
        model.setInput("idleVariant", value: Double(Int.random(in: 0..<4)))
        model.triggerInput("idleBeat")
      }
    }.accessibilityElement(children: .ignore).accessibilityLabel("\(species.stage(stage)), \(mood)")
  }
  func sync() {
    model.setInput("hunger", value: hunger)
    model.setInput(
      "mode",
      value: Double(
        ["waiting": 1, "celebrating": 2, "sleepy": 3, "resting": 3, "paused": 4][mood] ?? 0))
    model.setInput("aim", value: 0.0)
    model.setInput("rock", value: Double(rock))
    model.setInput("waitingSide", value: mood == "waiting" ? side : 0)
    model.setInput("coat", value: Double(coat))
    if phase == .active && !reduced { model.play() } else { model.pause() }
  }
}
