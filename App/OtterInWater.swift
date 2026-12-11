import SwiftUI

struct WakeField: View {
  let marks: [WaterMark]
  let time: Double
  var body: some View {
    Canvas { ctx, s in
      for mark in marks {
        let age = time - mark.born
        guard age >= 0 && age < mark.life else { continue }
        let origin = CGPoint(x: mark.origin.x * s.width, y: mark.origin.y * s.height)
        if mark.drops > 0 {
          for i in 0..<mark.drops {
            let progress = (age - Double(i) * (mark.drops == 5 ? 0.02 : 0.015)) / mark.dropDuration
            guard (0...1).contains(progress) else { continue }
            let spread = Double(i) / Double(max(1, mark.drops - 1)) - 0.5
            let x = origin.x + spread * progress * s.width * 0.22
            let y = origin.y - 4 * progress * (1 - progress) * mark.apex * s.height
            let diameter = 2 + Double(i % 3)
            ctx.fill(
              Path(ellipseIn: CGRect(x: x, y: y, width: diameter, height: diameter)),
              with: .color(.foam.opacity(1 - progress)))
          }
        } else {
          let progress = age / mark.life
          let eased = 1 - pow(1 - progress, 2)
          let radius =
            (mark.width.lowerBound + (mark.width.upperBound - mark.width.lowerBound) * eased)
            * s.width / 2
          var arc = Path()
          for i in 0...50 {
            let fraction = Double(i) / 50
            let angle = mark.fullRing ? fraction * 2 * .pi : mark.heading + .pi * (0.50 + fraction)
            let r = radius * (1 + 0.015 * sin(angle * 5 + age))
            let pt = CGPoint(x: origin.x + cos(angle) * r, y: origin.y + sin(angle) * r * 0.22)
            if i == 0 { arc.move(to: pt) } else { arc.addLine(to: pt) }
          }
          ctx.opacity = 0.45 * (1 - progress)
          ctx.stroke(arc.offsetBy(dx: 0, dy: 1), with: .color(.deep.opacity(0.12)), lineWidth: 3)
          ctx.stroke(arc, with: .color(.foam.opacity(0.8)), lineWidth: 1.5)
          ctx.opacity = 1
        }
      }
    }.allowsHitTesting(false).accessibilityHidden(true)
  }
}

struct OtterInWater: View {
  let physics: OtterPhysics
  let pair: Pair
  let species: Species
  let user: String?
  var serial: Int, event: String
  var dip = 0.0
  var moodOverride: String?
  var hungerOverride: Double?
  var rigStage: Int?
  var bodyOffset = 0.0
  var waterRise = 0.0
  var hideUnderwater = false
  var bodyHidden = false
  var aimOverride: Double?
  @Environment(\.accessibilityReduceMotion) var reduced

  var body: some View {
    let stage = rigStage ?? pair.stage
    let mood = moodOverride ?? pair.mood(at: Date())
    let point = physics.contact
    let center = physics.transform(anchor: CGPoint(x: 0.5, y: 0.5))
    let w = physics.width
    let scale = physics.depthScale
    let waterY = point.y + waterRise
    let shadow = physics.point(physics.shadow)
    let still = Image(portrait: species.asset(stage, mood == "resting" ? "sleepy" : mood))
    let angle = Angle.degrees(physics.lean)
    let hr = Calendar.current.component(.hour, from: Date())
    let motion = reduced ? 0 : physics.elapsed
    let shear = reduced ? 0 : 2 * sin(motion * 2 * .pi / 2.4)
    let layer = still.resizable().scaledToFit().frame(width: w, height: w)
      .scaleEffect(x: scale * physics.squashX, y: scale * physics.squashY)
      .rotationEffect(angle)
    ZStack(alignment: .topLeading) {
      layer.scaleEffect(x: 1, y: -0.45)
        .transformEffect(
          CGAffineTransform(a: 1, b: 0, c: shear / max(1, w * 0.45), d: 1, tx: 0, ty: 0)
        )
        .opacity(bodyHidden ? 0 : hr < 6 || hr >= 21 ? 0.22 : 0.14)
        .position(x: center.x, y: waterY + (waterY - center.y - bodyOffset) * 0.45)
        .mask(alignment: .topLeading) { Rectangle().offset(y: waterY) }
        .accessibilityHidden(true)
      Ellipse().fill(Color.deep.opacity(0.18)).frame(
        width: 0.62 * w * scale, height: 0.05 * w * scale
      )
      .blur(radius: 8).position(x: shadow.x, y: shadow.y + 4)
      WakeField(marks: physics.wakes, time: physics.elapsed)
      Companion(
        species: species, stage: stage, mood: mood, hunger: hungerOverride ?? pair.state.hunger,
        serial: serial, event: event, side: pair.waitingFor == user ? -1 : 1,
        coat: pair.coat, rock: pair.rock, guided: true, aim: aimOverride ?? physics.aim,
        swim: min(1, physics.speed / 0.39)
      )
      .id("\(pair.id)-\(stage)").frame(width: w, height: w)
      .scaleEffect(x: scale * physics.squashX, y: scale * physics.squashY)
      .rotationEffect(angle)
      .position(x: center.x, y: center.y + dip + bodyOffset)
      .mask(alignment: .topLeading) {
        Rectangle().frame(height: hideUnderwater ? max(0, waterY) : physics.size.height)
      }.opacity(bodyHidden ? 0 : 1).accessibilityLabel(pair.name + ". " + pair.message(for: user))
      Rectangle().fill(Color(hex: 0x5ea99f).opacity(0.55))
        .frame(width: 0.62 * w * scale, height: physics.size.height * 0.07)
        .position(x: point.x, y: waterY + physics.size.height * 0.035)
        .mask { layer.position(x: center.x, y: center.y + dip + bodyOffset) }.opacity(
          bodyHidden ? 0 : 1
        )
        .accessibilityHidden(true)
      Path { path in
        let half = w * scale * 0.23 * (physics.speed > 0.04 ? 1.15 : 1)
        path.move(to: CGPoint(x: point.x - half, y: waterY))
        path.addQuadCurve(
          to: CGPoint(x: point.x + half, y: waterY),
          control: CGPoint(x: point.x, y: waterY + 4 + sin(motion * 2 * .pi / 1.8)))
      }.stroke(Color.foam.opacity(physics.speed > 0.04 ? 0.9 : 0.7), lineWidth: 2)
      WakeField(marks: physics.splashes, time: physics.elapsed)
    }.frame(width: physics.size.width, height: physics.size.height).allowsHitTesting(false)
  }
}
