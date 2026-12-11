import SwiftUI

/// A species pack may replace the procedural coastal landscape with its own
/// layered day/night background. The shared character contract stays identical.
struct Habitat: View {
  var species: Species
  var daylight = false
  @Environment(\.accessibilityReduceMotion) private var reduced
  var body: some View {
    if let scene = species.sceneArt {
      TimelineView(.periodic(from: .now, by: reduced ? 3600 : 0.1)) { clock in
        let hour = Calendar.current.component(.hour, from: clock.date)
        let night = !daylight && (hour < 6 || hour >= 21)
        ZStack {
          Image(night ? scene.night : scene.day).resizable().scaledToFill()
          if let overlay = scene.foreground {
            Image(overlay).resizable().scaledToFill().offset(
              x: reduced ? 0 : sin(clock.date.timeIntervalSinceReferenceDate / 3) * 3)
          }
        }.clipped()
      }.accessibilityHidden(true)
    } else {
      WaterScene(forceDay: daylight)
    }
  }
}
