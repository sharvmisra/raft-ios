import AppIntents
import SwiftData
import SwiftUI
import UserNotifications

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
  static weak var store: Store?
  func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions opts: [UIApplication.LaunchOptionsKey: Any]? = nil
  ) -> Bool {
    UNUserNotificationCenter.current().delegate = self
    return true
  }
  func application(
    _ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken data: Data
  ) {
    UserDefaults.standard.set(data.map { String(format: "%02x", $0) }.joined(), forKey: "pushToken")
    Task { @MainActor in await Self.store?.registerToken() }
  }
  func application(
    _ application: UIApplication, didReceiveRemoteNotification userInfo: [AnyHashable: Any],
    fetchCompletionHandler handler: @escaping (UIBackgroundFetchResult) -> Void
  ) {
    Task { @MainActor in
      await Self.store?.refresh()
      handler(.newData)
    }
  }
  func application(
    _ application: UIApplication, handleEventsForBackgroundURLSession identifier: String,
    completionHandler: @escaping () -> Void
  ) {
    UploadQueue.shared.backgroundFinished = completionHandler
    UploadQueue.shared.wake()
  }
  func userNotificationCenter(
    _ center: UNUserNotificationCenter, willPresent notification: UNNotification
  ) async -> UNNotificationPresentationOptions {
    await Self.store?.refresh()
    return [.banner, .sound]
  }
}
@main
struct RaftApp: App {
  @UIApplicationDelegateAdaptor(AppDelegate.self) var delegate
  @State private var store: Store
  let container: ModelContainer
  init() {
    do { container = try ModelContainer(for: CacheRecord.self) } catch {
      fatalError("Raft could not open its local cache: \(error)")
    }
    _store = State(initialValue: Store(container: container))
  }
  var body: some Scene {
    WindowGroup {
      Root().environment(store).modelContainer(container).fontDesign(.rounded).tint(Color.sea)
        .onAppear { AppDelegate.store = store }.onOpenURL { store.open($0) }.onContinueUserActivity(
          NSUserActivityTypeBrowsingWeb
        ) { if let url = $0.webpageURL { store.open(url) } }
    }
  }
}
struct RaftShortcuts: AppShortcutsProvider {
  static var appShortcuts: [AppShortcut] {
    AppShortcut(
      intent: SnapWorkoutIntent(), phrases: ["Snap a workout with \(.applicationName)"],
      shortTitle: "Snap a workout", systemImageName: "camera.fill")
  }
}
struct Root: View {
  @Environment(Store.self) var store
  @Environment(\.scenePhase) var phase
  @Environment(\.accessibilityReduceMotion) var reduced
  @State private var feedIconScale = 1.0
  @Namespace var motion
  var body: some View {
    @Bindable var store = store
    ZStack {
      Group {
        if store.onboarding {
          Welcome()
        } else {
          if store.tab == .cove {
            ZStack(alignment: .bottom) {
              Cove(motion: motion).ignoresSafeArea()
              tabBar.opacity(store.stageMoment == nil ? 1 : 0)
                .animation(.easeInOut(duration: 0.25), value: store.stageMoment?.id)
                .allowsHitTesting(store.stageMoment == nil).accessibilityHidden(
                  store.stageMoment != nil)
            }
          } else {
            VStack(spacing: 0) {
              Group {
                switch store.tab {
                case .cove: EmptyView()
                case .feed: Feed(motion: motion)
                case .album: Album()
                case .settings: Preferences()
                }
              }.frame(maxWidth: .infinity, maxHeight: .infinity)
              tabBar
            }.background(Color.sand)
          }
        }
      }
      .accessibilityHidden(store.sheet == .camera)
      if store.sheet == .camera {
        CameraScreen().background(Color.black.ignoresSafeArea())
          .accessibilityAddTraits(.isModal).transition(.opacity.animation(Motion.fade)).zIndex(1)
      }
      if store.busy {
        ProgressView().padding(16).background(.regularMaterial, in: Capsule()).accessibilityLabel(
          "Working")
      }
    }
    .task(id: store.feedBounce) {
      guard !reduced, store.feedBounce > 0 else { return }
      withAnimation(Motion.reward) { feedIconScale = 1.14 }
      do { try await Task.sleep(for: .milliseconds(140)) } catch { return }
      withAnimation(Motion.reward) { feedIconScale = 1 }
    }
    .onReceive(NotificationCenter.default.publisher(for: QueuedAction.signal)) { _ in
      if let route = QueuedAction.take() {
        store.requestedRoute = route
        store.routePending()
      }
    }
    .onChange(of: phase, initial: true) { _, p in
      if p == .active, let route = QueuedAction.take() { store.requestedRoute = route }
      store.scene(p == .active)
    }
    .alert(
      "Raft",
      isPresented: Binding(get: { store.alert != nil }, set: { if !$0 { store.alert = nil } })
    ) {
      Button("OK") { store.alert = nil }
    } message: {
      Text(store.alert ?? "")
    }
    .sheet(
      item: Binding(
        get: { store.sheet == .camera ? nil : store.sheet },
        set: { if store.sheet != .camera { store.sheet = $0 } }
      )
    ) { sheet in
      switch sheet {
      case .camera: EmptyView()
      case .paywall: Paywall()
      case .invite:
        VStack(spacing: 16) {
          Image("otter-1-happy").resizable().scaledToFit().frame(height: 140)
          Text("Grab a paw").font(.title.bold())
          if let url = store.inviteURL {
            ShareLink(
              item: url, message: Text("Raise " + (store.pair?.name ?? "Pip") + " with me.")
            ) { Label("Share invitation", systemImage: "square.and.arrow.up") }
            Text(url.lastPathComponent).font(.caption.monospaced()).textSelection(.enabled)
          } else {
            ProgressView()
          }
        }.padding().presentationDetents([.medium]).task {
          do { try await store.invite() } catch {
            store.sheet = nil
            store.alert = error.localizedDescription
          }
        }
      case .archive:
        NavigationStack {
          ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 130))]) {
              ForEach(store.archive) { a in
                VStack {
                  PrivatePhoto(id: a.id).frame(height: 140).clipped()
                  Text(a.capturedAt, format: .dateTime.month().day()).font(.caption)
                  Button("Delete", role: .destructive) {
                    store.act { _ = try await store.command("delete-photo", ["id": a.id]) }
                  }
                }
              }
            }.padding()
          }.navigationTitle("Private archive")
        }
      case .rest: Sanctuary()
      case .deleteAccount:
        VStack(spacing: 20) {
          Text("Delete your account?").font(.title.bold())
          Text(
            "This ends your pair and removes your profile and photos. Apple subscriptions can be managed in Settings."
          )
          MainButton("Delete my account") {
            store.act {
              _ = try await store.api.call("delete-account")
              store.signOutDeleted()
            }
          }
          Button("Keep account") { store.sheet = nil }
        }.padding(24).presentationDetents([.medium])
      case .pending:
        VStack(spacing: 16) {
          Text("Workout uploads").font(.title.bold())
          Text(
            store.uploadIssue
              ?? "Your photos are saved on this device and will upload when connected.")
          Button("Retry upload") { Task { await store.flush(retryFailed: true) } }
          ForEach(store.queued(), id: \.self) { file in
            Button("Discard saved upload", role: .destructive) { store.discard(file) }
          }
        }.padding().presentationDetents([.medium])
      }
    }.presentationCornerRadius(32)
  }
  var tabBar: some View {
    HStack {
      ForEach(Destination.allCases, id: \.self) { dest in
        Button {
          withAnimation(reduced ? Motion.fade : Motion.standard) { store.tab = dest }
          Tactile.tick()
        } label: {
          VStack(spacing: 3) {
            Image(systemName: symbol(dest)).scaleEffect(
              dest == .feed && !reduced ? feedIconScale : 1
            ).font(.system(size: 19, weight: .semibold))
              .overlay(alignment: .topTrailing) {
                if dest == .album && store.currentPortrait?.seen != nil
                  && store.currentPortrait?.unread == true
                {
                  Circle().fill(Color.coral).frame(width: 7, height: 7).offset(x: 5, y: -2)
                    .accessibilityHidden(true)
                }
              }
            Text(dest.rawValue).font(.caption2.bold())
          }.frame(maxWidth: .infinity).padding(.vertical, 8).foregroundStyle(
            store.tab == dest ? Color.sea : Color.ink.opacity(0.58))
        }.accessibilityAddTraits(store.tab == dest ? .isSelected : [])
          .accessibilityValue(
            dest == .album && store.currentPortrait?.seen != nil
              && store.currentPortrait?.unread == true ? "New portrait" : "")
      }
    }.padding(.horizontal, 8).background(Color.sand)
  }
  func symbol(_ dest: Destination) -> String {
    switch dest {
    case .cove: return "water.waves"
    case .feed: return "rectangle.stack"
    case .album: return "fossil.shell"
    case .settings: return "slider.horizontal.3"
    }
  }
}
struct Sanctuary: View {
  @Environment(Store.self) var store
  var body: some View {
    VStack(spacing: 16) {
      Companion(mood: "sleepy").frame(height: 170)
      Text("Resting in the sanctuary").font(.title2.bold())
      Text("Your photos are yours to keep. Your partner’s photos are private.")
        .multilineTextAlignment(.center)
      MainButton("Keep my private archive") { store.sheet = nil }
      Button("Delete my archived photos", role: .destructive) {
        store.act {
          _ = try await store.command("delete-archive")
          store.sheet = nil
        }
      }
    }.padding(24).presentationDetents([.medium, .large])
  }
}
