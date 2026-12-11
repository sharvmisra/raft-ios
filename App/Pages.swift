import StoreKit
import SwiftUI

struct Feed: View {
  @Environment(Store.self) var store
  var motion: Namespace.ID
  @State var edit: Workout?
  @State var block: Workout?
  var body: some View {
    ScrollView {
      LazyVStack(alignment: .leading, spacing: 18) {
        Text("Feed").font(.largeTitle.bold())
        if let p = store.pair {
          HStack {
            ForEach(p.members) { m in
              Ring(value: m.count, goal: m.goal, partner: m.id != store.user, size: 34)
                .matchedGeometryEffect(id: m.id, in: motion)
              Text(m.id == store.user ? "You" : m.name).font(.footnote.bold())
              Spacer()
            }
          }
          if p.photos.isEmpty {
            ContentUnavailableView(
              "Your first photo goes here", systemImage: "photo.on.rectangle",
              description: Text("Snap a workout to share it with your partner."))
          }
          ForEach(p.weeks) { week in
            let photos = p.photos.filter { $0.week == week.id }
            if !photos.isEmpty || week.together {
              VStack(alignment: .leading, spacing: 3) {
                Text("Week of " + week.starts.formatted(.dateTime.month(.abbreviated).day())).font(
                  .title3.bold())
                Text(
                  week.together
                    ? "Together Week · " + String(week.earnedStreak ?? 1) + " in a row · "
                      + (week.reward ?? "Treasure")
                    : (week.paused ? "Paused" : week.closed ? "Week complete" : "In progress")
                ).font(.subheadline).foregroundStyle(Color.sea)
              }
              ForEach(photos) { photo in
                VStack(alignment: .leading, spacing: 8) {
                  HStack {
                    Text(p.member(photo.author)?.name ?? "Partner").font(.headline)
                    Spacer()
                    Text(photo.capturedAt, format: .dateTime.weekday(.abbreviated).hour().minute())
                      .font(.caption)
                    Menu {
                      if photo.author == store.user {
                        Button("Delete my photo", role: .destructive) { edit = photo }
                      } else {
                        Button("Report photo") {
                          store.act {
                            _ = try await store.command("report", ["id": photo.id])
                            store.alert = "Report received."
                          }
                        }
                        Button("Block and unpair", role: .destructive) { block = photo }
                      }
                    } label: {
                      Image(systemName: "ellipsis.circle").padding(5)
                    }.accessibilityLabel("Photo options")
                  }
                  GeometryReader { g in
                    PrivatePhoto(id: photo.id).frame(width: g.size.width, height: g.size.height)
                      .clipped()
                  }.aspectRatio(1.24, contentMode: .fit).clipShape(
                    RoundedRectangle(cornerRadius: 14))
                  if !photo.caption.isEmpty { Text(photo.caption) }
                  HStack {
                    Label(
                      photo.catchup ? "Catch-up" : photo.counted ? "Fed the pup" : "Extra photo",
                      systemImage: photo.counted ? "fish.fill" : "photo.stack"
                    ).font(.caption.bold()).foregroundStyle(photo.counted ? Color.kelp : Color.ink)
                    if photo.late { Text("Late upload").font(.caption) }
                    Spacer()
                    if photo.author != store.user {
                      Button {
                        edit = photo
                      } label: {
                        Text(photo.emoji.isEmpty ? "React" : photo.emoji).font(.subheadline.bold())
                      }
                    } else if !photo.emoji.isEmpty {
                      Text(photo.emoji)
                    }
                  }
                  if !photo.comment.isEmpty { Text(photo.comment).font(.subheadline).italic() }
                }.padding(14).background(
                  Color.card.opacity(0.7), in: RoundedRectangle(cornerRadius: 24))
              }
            }
          }
        }
      }.padding(20)
    }.refreshable { await store.refresh() }.background(Color.sand).foregroundStyle(Color.ink)
      .sheet(item: $edit) { p in PhotoAction(photo: p).presentationDetents([.medium]) }
      .alert(
        "Block and unpair?",
        isPresented: Binding(get: { block != nil }, set: { if !$0 { block = nil } })
      ) {
        Button("Cancel", role: .cancel) {}
        Button("Block and unpair", role: .destructive) {
          store.act { _ = try await store.command("block") }
        }
      } message: {
        Text("Your partner’s photos will leave your feed immediately.")
      }
  }
}
struct PhotoAction: View {
  @Environment(Store.self) var store
  @Environment(\.dismiss) var dismiss
  let photo: Workout
  @State var emoji = ""
  @State var comment = ""
  var body: some View {
    VStack(alignment: .leading, spacing: 18) {
      if photo.author == store.user {
        Text("Delete this photo?").font(.title.bold())
        Text("Your workout still counts toward this week.")
        MainButton("Delete my photo") {
          store.act {
            _ = try await store.command("delete-photo", ["id": photo.id])
            dismiss()
          }
        }
      } else {
        Text("Cheer them on").font(.title.bold())
        HStack {
          ForEach(["🦦", "💪", "❤️", "👏", "🐟"], id: \.self) { e in
            Button {
              emoji = emoji == e ? "" : e
            } label: {
              Text(e).font(.title).padding(5).background(
                emoji == e ? Color.coral : .clear, in: Circle())
            }
          }
        }
        TextField("One short comment", text: $comment).textFieldStyle(.roundedBorder)
        MainButton("Save reaction") {
          store.act {
            _ = try await store.command(
              "react", ["id": photo.id, "emoji": emoji, "comment": String(comment.prefix(120))])
            dismiss()
          }
        }
      }
      Button("Cancel") { dismiss() }
    }.padding(24).onAppear {
      emoji = photo.emoji
      comment = photo.comment
    }
  }
}
struct Album: View {
  @Environment(\.accessibilityReduceMotion) var reduced
  @State private var portraitScale = 1.0
  func stages(_ p: Pair) -> [Int] {
    let prior = [1] + p.weeks.reversed().compactMap(\.portrait)
    guard let stage = store.currentPortrait, stage.seen != nil else { return prior }
    return [stage.to] + prior.filter { $0 != stage.to }
  }
  @Environment(Store.self) var store
  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 20) {
        Text("Album").font(.largeTitle.bold())
        if let p = store.pair {
          Text(p.name + "’s portraits").font(.title3.bold())
          ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 14) {
              ForEach(stages(p), id: \.self) { n in
                VStack {
                  Image(portrait: store.species.asset(n, "happy")).resizable().scaledToFit().frame(
                    width: 130, height: 115
                  ).background(Color.sea.opacity(0.2))
                  Text(store.species.stage(n)).font(.caption.bold())
                }.padding(8).background(Color.card).rotationEffect(.degrees(n % 2 == 0 ? 2 : -3))
                  .padding(4).scaleEffect(n == store.currentPortrait?.to ? portraitScale : 1)
              }
            }
          }
          Text("Cove treasures").font(.title3.bold())
          let items = p.weeks.filter { $0.reward != nil }
          if items.isEmpty {
            Text("Finish a Together Week to find your first treasure.").foregroundStyle(.secondary)
          }
          LazyVGrid(columns: [GridItem(.adaptive(minimum: 110))]) {
            ForEach(items) { w in
              VStack(spacing: 7) {
                Mark(
                  kind: w.reward == "Shell" ? .shell : w.reward == "Starfish" ? .starfish : .kelp,
                  size: 36
                ).foregroundStyle(Color.sea)
                Text(w.reward!).font(.headline)
                Text(w.starts, format: .dateTime.month(.abbreviated).day()).font(.caption)
              }.padding().frame(maxWidth: .infinity).background(
                Color.card.opacity(0.7), in: RoundedRectangle(cornerRadius: 22))
            }
          }
          Label(
            "\(p.togetherWeeks) Together Weeks · \(p.streak) in a row", systemImage: "heart.fill"
          ).font(.subheadline.bold())
        }
        if !store.archive.isEmpty { Button("View my private archive") { store.sheet = .archive } }
      }.frame(maxWidth: .infinity, alignment: .leading).padding(20)
    }.background(Color.sand).foregroundStyle(Color.ink)
      .task {
        guard let stage = store.currentPortrait, stage.seen != nil else { return }
        store.ledger.readStage(stage.id)
        guard store.albumArrival == stage.id else { return }
        store.albumArrival = nil
        if !reduced {
          portraitScale = 1.04
          try? await Task.sleep(for: .milliseconds(16))
          withAnimation(Motion.reward) { portraitScale = 1 }
        }
      }
  }
}
struct Preferences: View {
  @Environment(Store.self) var store
  @State private var goal = 3
  @State private var day = 1
  @State private var duration = 1
  @State private var zone = TimeZone.current.identifier
  @State private var confirm = false
  @State private var manage = false
  var body: some View {
    NavigationStack {
      Form {
        if let p = store.pair {
          #if DEBUG && targetEnvironment(simulator)
            Section { Button("Preview stage-up") { store.previewStage() } }
          #endif
          Section("Weekly goal") {
            Stepper("\(goal) workouts", value: $goal, in: 2...7)
            Button("Save for next week") {
              store.act {
                _ = try await store.command("goal", ["goal": goal])
                store.alert = "Your goal changes next week."
              }
            }
          }
          Section("Pair calendar") {
            Picker("Week starts", selection: $day) {
              ForEach(0..<7, id: \.self) { Text(Calendar.current.weekdaySymbols[$0]).tag($0) }
            }
            Picker("Time zone", selection: $zone) {
              ForEach(TimeZone.knownTimeZoneIdentifiers, id: \.self) { Text($0).tag($0) }
            }.pickerStyle(.navigationLink)
            Button("Apply at next rollover") {
              store.act {
                _ = try await store.command("calendar", ["zone": zone, "dow": day])
                store.alert = "Calendar changes saved."
              }
            }
          }
          Section("Partner") {
            if let other = store.partner {
              Text(other.name)
              Button("Send a nudge") {
                store.act {
                  _ = try await store.command("nudge")
                  store.alert = "Nudge sent."
                }
              }.disabled(!p.canNudge)
              if Date().timeIntervalSince(other.lastActive) > 21 * 86400 {
                Button("Let " + p.name + " rest") { confirm = true }
              }
            } else {
              Button("Invite a partner") { store.sheet = .invite }
            }
          }
          Section("Rest weeks") {
            if let pause = p.pause {
              Text(
                "\(pause.duration) week pause · "
                  + (pause.approved ? "Approved" : "Awaiting approval"))
              Text(pause.starts, format: .dateTime.month().day()).font(.caption)
              if !pause.approved && pause.requester != store.user {
                HStack {
                  Button("Accept") { respond(pause, true) }
                  Spacer()
                  Button("Decline") { respond(pause, false) }
                }
              }
            } else {
              Picker("Pause length", selection: $duration) {
                Text("1 week").tag(1)
                Text("2 weeks").tag(2)
              }
              Button("Request a pause") {
                store.act { _ = try await store.command("request-pause", ["duration": duration]) }
              }.disabled(store.partner == nil)
              Text("Starts next week when your partner agrees. Your streak freezes.").font(
                .footnote)
            }
          }
          Section("Notifications") {
            Toggle(
              "Cove updates",
              isOn: Binding(
                get: { p.notifications },
                set: { value in
                  store.act {
                    if value {
                      let ok = try await UNUserNotificationCenter.current().requestAuthorization(
                        options: [.sound, .alert, .badge])
                      if ok {
                        UIApplication.shared.registerForRemoteNotifications()
                      } else {
                        throw AppIssue("Enable notifications in iPhone Settings first.")
                      }
                    }
                    _ = try await store.command("preferences", ["enabled": value])
                  }
                }))
          }
          Section("Pair plan") {
            Text(p.paid ? "One active plan covers both of you" : "Viewing only")
            if !p.paid { Button("See plans") { store.sheet = .paywall } }
            Button("Manage subscription") { manage = true }
          }
          Section("Privacy") {
            if !store.archive.isEmpty { Button("My private archive") { store.sheet = .archive } }
            Button("Let " + p.name + " rest", role: .destructive) { confirm = true }
            Button("Delete my account", role: .destructive) { store.sheet = .deleteAccount }
          }
        }
      }.navigationTitle("Settings").scrollContentBackground(.hidden).background(Color.sand).onAppear
      {
        goal = store.member?.nextGoal ?? store.member?.goal ?? 3
        day = store.pair?.nextDow ?? store.pair?.dow ?? 1
        zone = store.pair?.nextZone ?? store.pair?.zone ?? zone
      }
      .alert("Let your pup rest?", isPresented: $confirm) {
        Button("Cancel", role: .cancel) {}
        Button("Unpair", role: .destructive) { store.act { _ = try await store.command("unpair") } }
      } message: {
        Text("You’ll each keep access to your own photos. Your subscription is managed separately.")
      }
      .manageSubscriptionsSheet(isPresented: $manage)
    }
  }
  func respond(_ pause: CovePause, _ yes: Bool) {
    store.act { _ = try await store.command("respond-pause", ["id": pause.id, "accept": yes]) }
  }
}
