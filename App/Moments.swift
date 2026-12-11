import SwiftUI

struct FeedingFlight: View {
  let capture: CaptureMoment
  let headBounds: () -> CGRect
  let paws: () -> CGPoint
  @Environment(\.accessibilityReduceMotion) private var reduced
  static func progress(_ t: Double, _ start: Double, _ duration: Double) -> Double {
    max(0, min(1, (t - start) / duration))
  }
  static func smooth(_ value: Double) -> Double { value * value * (3 - 2 * value) }
  // Sample the same spring as SwiftUI while meeting the flip and tab handoff times exactly.
  static func spring(_ curve: Spring, elapsed: Double, duration: Double) -> Double {
    guard elapsed > 0 else { return 0 }
    guard elapsed < duration else { return 1 }
    return curve.value(target: 1.0, time: elapsed) / curve.value(target: 1.0, time: duration)
  }
  static func flightPoint(from: CGPoint, to: CGPoint, height: Double, t: Double) -> CGPoint {
    // Reach the moving target at the beginning of the final 60 ms and stay on it.
    let u = smooth(progress(t, 1.06, 0.44))
    let a = 1 - u
    let control = CGPoint(x: (from.x + to.x) / 2, y: (from.y + to.y) / 2 - height * 0.08)
    return CGPoint(
      x: a * a * from.x + 2 * a * u * control.x + u * u * to.x,
      y: a * a * from.y + 2 * a * u * control.y + u * u * to.y)
  }
  static func cardLayout(size s: CGSize, head: CGRect, lift: Double, extra: Double)
    -> (center: CGPoint, width: CGFloat)
  {
    let liftedY = (0.24 - 0.04 * lift) * s.height
    // A rotated card (including its borders and strip) fits within ±0.56 of its width.
    let extent = 0.56
    let gap = 4.0
    let liftedWidth = min(
      (0.56 - 0.34 * lift) * s.width, max(0, head.minY - gap - liftedY) / extent)
    let u = max(0, min(1, extra))
    let travelWidth = liftedWidth * (1 - u) + 0.06 * s.width * u
    // Bank to the right before descending, then turn in toward the Feed tab below the head.
    let bank = smooth(progress(u, 0, 0.30))
    let descent = smooth(progress(u, 0.30, 0.42))
    let arrival = smooth(progress(u, 0.72, 0.28))
    let corridorWidth = max(0, s.width - head.maxX - 2 * gap) / (2 * extent)
    let width = travelWidth + (min(travelWidth, corridorWidth) - travelWidth) * bank * (1 - arrival)
    let lane = min(
      s.width - gap - width * extent,
      max(0.82 * s.width, head.maxX + gap + width * extent))
    let x = s.width * 0.5 + bank * (lane - s.width * 0.5) + arrival * (s.width * 0.375 - lane)
    return (CGPoint(x: x, y: liftedY + descent * (s.height * 0.95 - liftedY)), width)
  }

  var body: some View {
    GeometryReader { geometry in
      TimelineView(.animation) { frame in
        artwork(
          at: max(0, frame.date.timeIntervalSince(capture.started)), size: geometry.size,
          reduced: reduced)
      }
    }.allowsHitTesting(false).accessibilityHidden(true)
  }
  @ViewBuilder func artwork(at t: Double, size s: CGSize, reduced: Bool) -> some View {
    let lift = Self.spring(Motion.rewardSpring, elapsed: t - 0.42, duration: 0.30)
    let start = CGPoint(x: s.width * 0.50, y: s.height * 0.20)
    let target = paws()
    if reduced {
      if !capture.extra && t < 0.40 {
        Mark(kind: .fish, size: s.width * 0.10).foregroundStyle(Color.coral)
          .opacity(1 - Self.progress(t, 0.2, 0.2)).position(target)
      }
    } else if capture.extra || t < 0.90 {
      let extra =
        capture.extra
        ? Self.spring(Motion.standardSpring, elapsed: t - 0.72, duration: 0.45) : 0
      let card = Self.cardLayout(size: s, head: headBounds(), lift: lift, extra: extra)
      let w = card.width
      if t >= 0.12 && (!capture.extra || t < 1.17) {
        VStack(spacing: 0) {
          if let image = capture.photo {
            Image(uiImage: image).resizable().scaledToFill().frame(
              width: w * 0.91, height: w * 0.87
            ).clipped()
          }
          Color.clear.frame(width: w * 0.91, height: w * 0.09)
        }.padding(w * 0.045).background(Color.sand).rotationEffect(.degrees(-4))
          .rotation3DEffect(
            .degrees(capture.extra ? 0 : 90 * pow(Self.progress(t, 0.72, 0.18), 2)),
            axis: (0, 1, 0)
          )
          .position(card.center)
      }
    } else if t < 1.56 {
      let pos = Self.flightPoint(from: start, to: target, height: s.height, t: t)
      let u = Self.smooth(Self.progress(t, 1.06, 0.44))
      let angle = atan2(target.y - start.y + (2 * u - 1) * 0.16 * s.height, target.x - start.x)
      Mark(kind: .fish, size: s.width * 0.14).foregroundStyle(Color.coral)
        .scaleEffect(1 - 0.3 * u)
        .rotationEffect(.radians(angle + .pi))
        .rotation3DEffect(
          .degrees(90 * pow(1 - Self.progress(t, 0.90, 0.16), 2)), axis: (0, 1, 0)
        )
        .position(pos)
    }
  }
}
struct TideMoment: View {
  var kind: String
  @Environment(\.accessibilityReduceMotion) var reduce
  @State private var expand = false
  var body: some View {
    ZStack {
      ForEach(0..<3) { i in
        Group {
          if kind == "holdPaws" {
            Image(systemName: "heart").resizable().aspectRatio(contentMode: .fit)
          } else {
            Ellipse().stroke(lineWidth: 2)
          }
        }.foregroundStyle(Color.foam.opacity(0.65)).scaleEffect(
          reduce ? 0.7 : (expand ? 1.2 : 0.12)
        ).opacity(expand ? 0 : 0.85).animation(
          .easeOut(duration: 1.1).delay(Double(i) * 0.16), value: expand)
      }
    }.onAppear { expand = true }.accessibilityHidden(true).allowsHitTesting(false)
  }
}
