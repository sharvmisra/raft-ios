import CoreMotion
import Observation
import SwiftUI

enum OtterAnchor {
  static let eyes = CGPoint(x: 0.43, y: 0.36)
  static let mouth = CGPoint(x: 0.43, y: 0.42)
  static let paws = CGPoint(x: 0.47, y: 0.56)
  static let contact = CGPoint(x: 0.52, y: 0.76)
  static let belly = CGPoint(x: 0.50, y: 0.70)
  static let tail = CGPoint(x: 0.85, y: 0.64)
}

struct WaterMark: Identifiable {
  let id = UUID()
  let origin: CGPoint
  let born: Double
  let heading: Double
  var width: ClosedRange<Double> = 0.12...0.45
  var life = 1.4
  var drops = 0
  var apex = 0.04
  var dropDuration = 0.45
  var fullRing = false
}

@Observable final class OtterPhysics {
  private(set) var p = Layout.rest
  private(set) var v = CGPoint.zero
  private(set) var lean = 0.0
  private(set) var squashX = 1.0
  private(set) var squashY = 1.0
  private(set) var shadow = Layout.rest
  private(set) var wakes: [WaterMark] = []
  private(set) var splashes: [WaterMark] = []
  private(set) var elapsed = 0.0
  var size = CGSize(width: 393, height: 852)
  var guide: CGPoint?
  private var idle = 0.0
  private var nextWake = 0.0
  private var leanRate = 0.0
  private var hitTime = -1.0
  private var hitVertical = false
  private var filtered = CGPoint.zero
  private var baseline: CGPoint?
  private var centering = 0.0
  @ObservationIgnored private let sensor = CMMotionManager()
  @ObservationIgnored private var previousTick: Date?
  @ObservationIgnored private var history: [(Double, CGPoint)] = []

  var depthScale: Double { 1 + (p.y - Layout.rest.y) * 2 }
  var width: Double { size.width * Layout.otterWidth }
  var speed: Double { hypot(v.x, v.y * size.height / max(1, size.width)) }
  var aim: Double { max(-1, min(1, guide.map { ($0.x - p.x) * 5 } ?? v.x / 0.2)) }
  var contact: CGPoint { point(p) }
  func point(_ normalized: CGPoint) -> CGPoint {
    CGPoint(x: normalized.x * size.width, y: normalized.y * size.height)
  }
  /// Offset in a contained 420 × 400 artboard, rotated about the water contact.
  func transform(anchor: CGPoint) -> CGPoint {
    let x = (anchor.x - OtterAnchor.contact.x) * width * depthScale * squashX
    let y = (anchor.y - OtterAnchor.contact.y) * width * 400 / 420 * depthScale * squashY
    let angle = lean * .pi / 180
    return CGPoint(
      x: contact.x + x * cos(angle) - y * sin(angle),
      y: contact.y + x * sin(angle) + y * cos(angle))
  }

  // Includes both stage silhouettes, the Float bob and the feeding Look pose.
  var feedingHeadBounds: CGRect {
    var bounds = CGRect.null
    for x in [0.18, 0.68] {
      for y in [0.12, 0.57] {
        bounds = bounds.union(CGRect(origin: transform(anchor: CGPoint(x: x, y: y)), size: .zero))
      }
    }
    return bounds
  }

  func running(_ active: Bool) {
    previousTick = nil
    if active {
      if sensor.isDeviceMotionAvailable && !sensor.isDeviceMotionActive {
        sensor.deviceMotionUpdateInterval = 1 / 60
        sensor.startDeviceMotionUpdates()
      }
    } else {
      sensor.stopDeviceMotionUpdates()
      reset()
    }
  }
  func reset() {
    p = Layout.rest
    shadow = p
    v = .zero
    guide = nil
    baseline = nil
    filtered = .zero
    lean = 0
    leanRate = 0
    squashX = 1
    squashY = 1
    hitTime = -1
    idle = 0
    centering = 0
    wakes.removeAll()
    splashes.removeAll()
    history.removeAll()
    nextWake = elapsed
    previousTick = nil
  }
  func centerForMoment() {
    guide = nil
    centering = 0.6
  }
  func tick(_ date: Date) {
    defer { previousTick = date }
    guard let previousTick else { return }
    let a = sensor.deviceMotion?.attitude
    step(
      dt: min(1 / 20, date.timeIntervalSince(previousTick)),
      roll: (a?.roll ?? 0) * 180 / .pi, pitch: (a?.pitch ?? 0) * 180 / .pi)
  }
  func step(dt: Double, roll: Double, pitch: Double) {
    guard dt > 0 else { return }
    elapsed += dt
    let input = CGPoint(x: roll, y: pitch)
    var level = baseline ?? input
    func difference(_ a: Double, _ b: Double) -> Double {
      (a - b + 540).truncatingRemainder(dividingBy: 360) - 180
    }
    let delta = CGPoint(x: difference(roll, level.x), y: difference(pitch, level.y))
    let adapt = 1 - exp(-dt / 10)
    let smooth = 1 - exp(-dt / 0.18)
    level.x += delta.x * adapt
    level.y += delta.y * adapt
    baseline = level
    filtered.x += (delta.x - filtered.x) * smooth
    filtered.y += (delta.y - filtered.y) * smooth
    func force(_ d: Double) -> Double { copysign(min(1, max(0, abs(d) - 3) / 22), d) }
    var ax = force(filtered.x) * 0.55
    var ay = force(filtered.y) * 0.03
    let engaged = guide != nil || abs(filtered.x) > 3 || abs(filtered.y) > 3
    idle = engaged ? 0 : idle + dt
    // Damping the guide spring as well as the water keeps release overshoot below 2%.
    if let guide { ax += 6 * (guide.x - p.x) - 2.6 * v.x }
    if idle >= 12 {
      ax += 1.2 * (Layout.rest.x - p.x) - 0.4 * v.x
      ay += 1.2 * (Layout.rest.y - p.y) - 0.4 * v.y
    }
    if centering > 0 {
      centering -= dt
      ax += 65 * (Layout.rest.x - p.x) - 12 * v.x
      ay += 65 * (Layout.rest.y - p.y) - 12 * v.y
    }
    func wall(_ pos: Double, _ lo: Double, _ hi: Double, _ inset: Double) -> Double {
      30 * (max(0, lo + inset - pos) - max(0, pos - hi + inset))
    }
    ax += wall(p.x, 0.22, 0.74, 0.04)
    ay += wall(p.y, 0.565, 0.595, min(0.009, 0.04 * size.width / size.height))
    v.x += (ax - 1.4 * v.x) * dt
    v.y += (ay - 1.4 * v.y) * dt
    p.x += v.x * dt
    p.y += v.y * dt
    if p.x < 0.22 || p.x > 0.74 {
      p.x = max(0.22, min(0.74, p.x))
      collide(vertical: false)
    }
    if p.y < 0.565 || p.y > 0.595 {
      p.y = max(0.565, min(0.595, p.y))
      collide(vertical: true)
    }
    let target = max(-10, min(10, -v.x / 0.39 * 10))
    let omega = 2 * Double.pi / 0.45
    leanRate += (omega * omega * (target - lean) - 2 * 0.70 * omega * leanRate) * dt
    lean = max(-10, min(10, lean + leanRate * dt))
    let recovery = max(0, elapsed - hitTime - 0.09)
    let envelope =
      hitTime < 0 ? 0 : exp(-0.55 * 2 * .pi / 0.28 * recovery) * cos(2 * .pi / 0.28 * recovery)
    squashX = 1 + (hitVertical ? 0.03 : -0.05) * envelope
    squashY = 1 + (hitVertical ? -0.05 : 0.03) * envelope
    history.append((elapsed, p))
    while history.count > 1 && history[1].0 <= elapsed - 0.04 { history.removeFirst() }
    shadow = history.first?.1 ?? p
    wakes.removeAll { elapsed - $0.born >= $0.life }
    splashes.removeAll { elapsed - $0.born >= $0.life }
    if speed > 0.04 && elapsed >= nextWake {
      let heading = atan2(v.y * size.height, v.x * size.width)
      let origin = CGPoint(
        x: p.x - 0.07 * cos(heading), y: p.y - 0.07 * size.width / size.height * sin(heading))
      wakes.append(WaterMark(origin: origin, born: elapsed, heading: heading))
      if wakes.count > 6 { wakes.removeFirst() }
      nextWake = elapsed + max(0.12, min(0.5, 0.5 * 0.08 / speed))
    }
  }
  private func collide(vertical: Bool) {
    let component = vertical ? v.y * size.height / size.width : v.x
    if abs(component) > 0.15 {
      hitTime = elapsed
      hitVertical = vertical
      splashes.append(
        WaterMark(
          origin: p, born: elapsed, heading: component < 0 ? .pi : 0,
          life: 0.55, drops: 5))
    }
    if vertical { v.y *= -0.35 } else { v.x *= -0.35 }
  }
}
