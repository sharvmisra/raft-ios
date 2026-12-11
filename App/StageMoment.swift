import SwiftUI

struct StageMoment: View {
  let pair: Pair
  var openAlbum: () -> Void
  var close: () -> Void
  @Environment(\.accessibilityReduceMotion) var reduced
  @State private var risen = false
  @State private var reveal = false
  var body: some View {
    ZStack {
      Habitat(species: Species.load(pair.species)).ignoresSafeArea()
      VStack(spacing: 14) {
        Spacer()
        if reveal {
          VStack(spacing: 0) {
            Image(portrait: Species.load(pair.species).asset(pair.stage, "happy")).resizable().scaledToFit()
              .frame(height: 178)
            Text(pair.name).foregroundStyle(Color.ink).font(.headline).padding(.bottom, 8)
          }
          .padding(8).background(Color.sand).rotationEffect(.degrees(-5)).shadow(radius: 6, y: 4)
          .transition(reduced ? .opacity : .move(edge: .top).combined(with: .opacity))
          Text("A new chapter for " + pair.name).font(.title.bold())
          Text(
            Species.load(pair.species).stage(pair.stage) + " · " + String(pair.togetherWeeks)
              + " Together Weeks"
          ).font(.subheadline.bold())
        } else {
          Companion(
            species: Species.load(pair.species), stage: max(1, pair.stage - 1), mood: "happy",
            serial: 1, event: "stageUp"
          ).frame(height: 205).offset(y: risen && !reduced ? 85 : 0).opacity(risen ? 0 : 1)
        }
        Spacer()
        if reveal {
          MainButton("See the portrait", "photo") { openAlbum() }
          Button("Back to the cove") { close() }.font(.subheadline.bold())
        }
      }.multilineTextAlignment(.center).padding(24).foregroundStyle(Color.foam)
    }.task {
      try? await Task.sleep(for: .milliseconds(80))
      withAnimation(.easeIn(duration: reduced ? 0.2 : 0.65)) { risen = true }
      try? await Task.sleep(for: .milliseconds(reduced ? 200 : 720))
      withAnimation(reduced ? Motion.fade : Motion.reward) { reveal = true }
    }
  }
}
