import AppIntents
import SwiftUI
import WidgetKit

struct Entry: TimelineEntry {
  var date: Date
  var state: WidgetState?
}
struct CoveProvider: TimelineProvider {
  func placeholder(in context: Context) -> Entry { Entry(date: Date(), state: .sample) }
  func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
    completion(
      Entry(date: Date(), state: WidgetState.load() ?? (context.isPreview ? .sample : nil)))
  }
  func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
    let start = Date()
    let saved = WidgetState.load()
    let entries = (0...24).map { index in
      let date = start.addingTimeInterval(Double(index) * 3600)
      return Entry(date: date, state: saved?.projected(at: date))
    }
    completion(Timeline(entries: entries, policy: .after(start.addingTimeInterval(1800))))
  }
}
struct WidgetCove: View {
  @Environment(\.widgetFamily) var family
  let entry: Entry
  var body: some View {
    Group {
      if let w = entry.state {
        let species = Species.load(w.species)
        let simple = species.asset(w.stage, w.mood, silhouette: true)
        let art = species.asset(w.stage, w.mood)
        switch family {
        case .accessoryCircular:
          ZStack {
            AccessoryWidgetBackground()
            Gauge(value: min(1, Double(w.mine + w.theirs) / Double(max(1, w.goal + w.partnerGoal))))
            { Text(w.name) }.gaugeStyle(.accessoryCircularCapacity)
            Image(simple).resizable().scaledToFit().padding(7)
          }
        case .accessoryRectangular:
          HStack {
            Image(simple).resizable().scaledToFit().frame(maxWidth: 40)
            VStack(alignment: .leading) {
              Text(w.name).bold()
              Text(w.message).font(.caption)
              Text("You \(w.mine)/\(w.goal) · \(w.partner) \(w.theirs)/\(w.partnerGoal)").font(
                .caption2)
            }
          }
        case .accessoryInline: Text(w.name + " · " + w.message)
        default:
          HStack {
            VStack(alignment: .leading, spacing: 0) {
              Text(w.name).font(.headline.bold())
              Image(art).resizable().scaledToFit().frame(maxWidth: .infinity)
              HStack(spacing: 4) {
                mini(w.mine, w.goal, "You")
                mini(w.theirs, w.partnerGoal, w.partner)
              }
            }
            if family == .systemMedium {
              VStack {
                if w.photoID != nil, let path = WidgetState.photoURL,
                  let img = UIImage(contentsOfFile: path.path)
                {
                  Image(uiImage: img).resizable().scaledToFill().frame(width: 94, height: 65)
                    .clipped().clipShape(RoundedRectangle(cornerRadius: 8))
                }
                Button(intent: NudgeIntent()) {
                  Label("Nudge", systemImage: "hand.wave.fill").font(.caption.bold())
                }
              }
            }
          }.foregroundStyle(Color(red: 0.09, green: 0.24, blue: 0.25))
        }
      } else {
        Label("Open Raft", systemImage: "water.waves")
      }
    }
    .containerBackground(for: .widget) {
      LinearGradient(
        colors: [
          Color(red: 0.82, green: 0.91, blue: 0.83), Color(red: 0.52, green: 0.76, blue: 0.71),
        ], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    .widgetURL(URL(string: "raft://camera")).accessibilityLabel(
      entry.state.map { $0.name + ". " + $0.message } ?? "Open Raft")
  }
  func mini(_ count: Int, _ goal: Int, _ name: String) -> some View {
    HStack(spacing: 2) {
      ZStack {
        Circle().stroke(.secondary.opacity(0.3), lineWidth: 2)
        Circle().trim(from: 0, to: min(1, Double(count) / Double(max(1, goal)))).stroke(
          style: .init(lineWidth: 2, lineCap: .round)
        ).rotationEffect(.degrees(-90))
      }.frame(width: 12, height: 12)
      Text("\(count)/\(goal)").font(.caption2.bold())
    }.accessibilityLabel("\(name) \(count) of \(goal)")
  }
}
@main struct RaftWidgets: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "RaftCove", provider: CoveProvider()) { WidgetCove(entry: $0) }
      .configurationDisplayName("Your shared cove").description(
        "Weekly progress, your pup and a shortcut to the camera."
      ).supportedFamilies([
        .accessoryCircular, .accessoryRectangular, .accessoryInline, .systemSmall, .systemMedium,
      ])
  }
}
