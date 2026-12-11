import SwiftUI

struct Cove: View {
  @Environment(Store.self) var store
  @Environment(\.accessibilityReduceMotion) var reduce
  var motion: Namespace.ID
  @State private var floating: Workout?
  @State private var flightDate: Date?
  @State private var tide: String?
  @State private var showingStage = false
  var body: some View {
    if let p = store.pair {
      GeometryReader { g in
        ZStack {
          Habitat(species: store.species).ignoresSafeArea()
          VStack(spacing: 0) {
            HStack {
              Wordmark().foregroundStyle(Color.foam)
              Spacer()
              HStack(spacing: 4) {
                Mark(kind: .fish)
                Text("\(p.fish)")
              }.font(.subheadline.bold()).padding(.horizontal, 12).padding(.vertical, 8).background(
                Color.sand, in: Capsule()
              ).accessibilityLabel("\(p.fish) lifetime fish")
            }
            HStack {
              ring(store.member, label: "You")
              Spacer()
              VStack(spacing: 4) {
                Text("THIS WEEK").font(.caption2.bold()).tracking(1.5)
                if let w = p.currentWeek {
                  Text(
                    w.starts.formatted(.dateTime.month(.abbreviated).day()) + " – "
                      + w.ends.addingTimeInterval(-1).formatted(.dateTime.day())
                  ).font(.footnote.bold())
                }
              }
              Spacer()
              if let partner = store.partner {
                ring(partner, label: partner.name)
              } else {
                Button {
                  store.sheet = .invite
                } label: {
                  VStack {
                    Image(systemName: "person.badge.plus").font(.title3)
                    Text("Invite").font(.caption.bold())
                  }
                }
              }
            }.padding(.horizontal, 18).padding(.vertical, 11).background(
              Color.sand.opacity(0.94), in: RoundedRectangle(cornerRadius: 24)
            ).padding(.top, 10)
            Spacer()
            VStack(spacing: 7) {
              HStack(spacing: 6) {
                Image(systemName: p.currentWeek?.together == true ? "heart.fill" : "water.waves")
                Text(store.species.stage(p.stage) + " · Stage " + String(p.stage))
              }.font(.caption.bold()).foregroundStyle(Color.foam)
              Text(p.name).font(.system(size: 42, weight: .heavy, design: .rounded)).tracking(-1.6)
                .foregroundStyle(Color.foam)
              Text(p.message(for: store.user)).font(.subheadline.bold()).foregroundStyle(Color.ink)
                .padding(.horizontal, 14).padding(.vertical, 8).background(
                  Color.sand.opacity(0.94), in: Capsule())
              if store.pending > 0 {
                Button {
                  store.sheet = .pending
                } label: {
                  Label("\(store.pending) waiting to upload", systemImage: "icloud.and.arrow.up")
                    .font(.caption.bold())
                }.foregroundStyle(.white)
              }
              if let info = store.status { Text(info).font(.caption).foregroundStyle(.white) }
              MainButton("Snap a workout", "camera.fill") {
                store.sheet = p.paid ? .camera : .paywall
              }.padding(.top, 6)
            }.padding(.bottom, 14)
          }.padding(.horizontal, 20).foregroundStyle(Color.ink)
          let size = min(g.size.width * 0.83, g.size.height * 0.48)
          VStack(spacing: 0) {
            Companion(
              species: store.species, stage: p.stage, mood: p.mood(at: Date()),
              hunger: p.state.hunger, serial: store.eventSerial, event: store.event,
              side: p.waitingFor == store.user ? -1 : 1, coat: p.coat, rock: p.rock
            ).id(p.id + "-" + String(p.stage)).frame(width: size, height: size)
              .accessibilityLabel(p.name + ". " + p.message(for: store.user))
          }.position(x: g.size.width * 0.50, y: g.size.height * 0.49)
          if let photo = floating {
            Button {
              floating = nil
            } label: {
              Polaroid(id: photo.id, title: store.partner?.name ?? "Partner").frame(
                width: 133, height: 158
              ).rotationEffect(.degrees(-8))
            }.position(x: g.size.width * 0.73, y: g.size.height * 0.41).transition(
              reduce ? .opacity : .move(edge: .top).combined(with: .opacity))
          }
          if let start = flightDate { FeedingFlight(start: start, photo: store.lastCapture) }
          if let tide {
            TideMoment(kind: tide).id(store.eventSerial).frame(
              width: g.size.width * 0.85, height: 110
            ).position(x: g.size.width * 0.5, y: g.size.height * 0.61)
          }
          if showingStage {
            StageMoment(
              pair: p,
              openAlbum: {
                showingStage = false
                store.tab = .album
              }, close: { showingStage = false })
          }
        }.simultaneousGesture(
          DragGesture(minimumDistance: 38).onEnded { v in
            if v.translation.height > 45 {
              withAnimation(reduce ? Motion.fade : Motion.reward) { floating = p.photos.first { $0.author != store.user } }
            }
          }
        )
        .task(id: store.eventSerial) { await react(p) }
        .task(id: store.captureSerial) {
          if store.captureSerial > 0 {
            flightDate = Date()
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled { flightDate = nil }
          }
        }
      }
    }
  }
  func ring(_ m: Member?, label: String) -> some View {
    VStack(spacing: 4) {
      Ring(
        value: m?.count ?? 0, goal: m?.goal ?? 3, partner: m?.id != store.user,
        initials: m.map { String($0.name.prefix(1)).uppercased() }
      )
      .matchedGeometryEffect(id: m?.id ?? label, in: motion)
      .phaseAnimator([false, true]) { view, lift in
        view.scaleEffect(
          !reduce && m?.id != nil && m?.id == store.pair?.waitingFor && lift ? 1.045 : 1)
      } animation: { _ in
        .easeInOut(duration: 1.3)
      }
      Text(label + " · " + String(m?.count ?? 0) + "/" + String(m?.goal ?? 3)).font(.caption.bold())
        .lineLimit(1)
    }
  }
  func react(_ p: Pair) async {
    switch store.event {
    case "eat": Tactile.sequence(false)
    case "stageUp":
      Tactile.sequence(true)
      showingStage = true
    case "holdPaws", "joined":
      Tactile.success()
      tide = store.event
    case "partnerArrived":
      Tactile.tick()
      withAnimation(reduce ? Motion.fade : Motion.reward) { floating = p.photos.first { $0.author != store.user } }
    case "rollover":
      Tactile.tick()
      tide = store.event
    default: break
    }
  }
}
struct PrivatePhoto: View {
  @Environment(Store.self) var store
  let id: String
  @State var image: UIImage?
  @State var unavailable = false
  var body: some View {
    ZStack {
      Color.sea.opacity(0.12)
      if let image {
        Image(uiImage: image).resizable().scaledToFill()
      } else if unavailable {
        Image(systemName: "photo").foregroundStyle(.secondary)
      } else {
        ProgressView()
      }
    }.task(id: id) {
      image = store.user.flatMap { PhotoCache.get(id, user: $0) }
      unavailable = false
      do {
        let url = try await store.photo(id)
        let (data, _) = try await URLSession.shared.data(from: url)
        try Task.checkCancellation()
        image = UIImage(data: data)
        unavailable = image == nil
        if let image, let user = store.user,
          store.pair?.photos.contains { $0.id == id } == true
            || store.archive.contains { $0.id == id }
        {
          PhotoCache.put(image, id: id, user: user)
        }
      } catch { if !Task.isCancelled { unavailable = true } }
    }
  }
}
struct Polaroid: View {
  let id: String, title: String
  var body: some View {
    VStack(spacing: 4) {
      GeometryReader { g in
        PrivatePhoto(id: id).frame(width: g.size.width, height: g.size.height).clipped()
      }
      Text(title).font(.caption.bold()).lineLimit(1)
    }.padding(7).background(Color.sand).foregroundStyle(Color.ink).shadow(radius: 4, y: 2)
  }
}
