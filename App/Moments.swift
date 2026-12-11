import SwiftUI

struct FeedingFlight: View {
  let start: Date
  let photo: UIImage?
  @Environment(\.accessibilityReduceMotion) private var reduced
  var body: some View {
    GeometryReader { g in
      TimelineView(.animation(minimumInterval: 1 / 45)) { clock in
        let t = min(1, max(0, clock.date.timeIntervalSince(start) / 0.95))
        let curve = sin(.pi * t)
        ZStack {
          if reduced {
            Image(systemName: "fish.fill").font(.title).foregroundStyle(Color.coral).opacity(curve)
          } else if t < 0.48 {
            VStack(spacing: 2) {
              if let photo {
                Image(uiImage: photo).resizable().scaledToFill().frame(width: 55, height: 56)
                  .clipped()
              }
              Color.clear.frame(height: 4)
            }.padding(4).background(Color.sand).rotationEffect(.degrees(-12 + 18 * t))
              .rotation3DEffect(
                .degrees(t > 0.28 ? min(90, (t - 0.28) * 450) : 0), axis: (x: 0, y: 1, z: 0))
          } else {
            Mark(kind: .fish, size: 38).foregroundStyle(Color.coral).rotationEffect(
              .degrees(-25 + 75 * t)
            ).scaleEffect(max(0.25, 1 - (t - 0.65)))
          }
        }.position(
          x: g.size.width * (reduced ? 0.5 : 0.48 + 0.20 * curve),
          y: g.size.height * (reduced ? 0.5 : 0.85 - 0.35 * t - 0.19 * curve)
        ).opacity(t < 1 ? 1 : 0)
      }
    }.allowsHitTesting(false).accessibilityHidden(true)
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
