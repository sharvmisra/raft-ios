import AuthenticationServices
import CryptoKit
import RevenueCat
import SwiftUI
import UserNotifications

struct Welcome: View {
  @Environment(Store.self) private var store
  @Environment(\.accessibilityReduceMotion) private var reduce
  @State private var nonce = ""
  @State private var holding = false
  @State private var cardBeat = 0
  @State private var holdProgress = 0.0
  @State private var inviteEntry = false
  @State private var pasted = ""
  @State private var recovery = DeferredInvite()
  @State private var accountOptions = false
  private var invited: Bool { store.inviteCode != nil }
  private var key: Int {
    invited ? [16, 4, 9, 10, 11, 15][min(store.step, 5)] : min(store.step, 15)
  }
  private var name: String {
    store.preview?.pet ?? (store.draft.pet.isEmpty ? "Pip" : store.draft.pet)
  }
  private var title: String {
    switch key {
    case 0: return "You both start strong.\nThen you both drift."
    case 1: return "Hold on to\neach other."
    case 2: return "One little ritual."
    case 3: return "Who’s beside you?"
    case 4: return "How often will\nyou show up?"
    case 5: return "What gets in\nthe way?"
    case 6: return store.species.words("meet", "Meet your companion.")
    case 7: return store.species.words("nameTitle", "Choose a name.")
    case 8: return "A " + store.species.keepsake + " to keep."
    case 9: return "A little word\nfrom " + name + "."
    case 10: return "Make a promise."
    case 11: return "Save your cove."
    case 13: return "Grab the other paw."
    case 14: return "Room for two."
    case 16: return (store.preview?.name ?? "A friend") + " wants to raise " + name + " with you."
    default: return "You’re together."
    }
  }
  private var detail: String {
    switch key {
    case 0: return "A shared companion for two people who want to keep showing up."
    case 1: return store.species.words("origin", "Raise a companion together.")
    case 3: return "Choose the person you want to work out alongside."
    case 4: return "Your partner can choose a different weekly goal."
    case 6: return "One pup for the two of you. Every check-in is a meal."
    case 7: return "You’ll both see this name on your lock screen."
    case 8: return store.species.words("keepsakeStory", "Choose a keepsake for your companion.")
    case 9: return "Hear when your partner checks in or your pup has something to celebrate."
    case 10: return "Press and hold the paw to promise to show up."
    case 13:
      return "Invite "
        + (["Partner": "your partner", "Friend": "your friend", "Sibling": "your sibling"][
          store.draft.relationship] ?? "someone close") + " to raise " + name + " with you."
    case 14: return name + " is waiting for your partner. You can start feeding your pup today."
    case 16: return "Choose your own workout goal and care for the same little companion."
    default: return ""
    }
  }
  var body: some View {
    @Bindable var store = store
    if key == 12 {
      Paywall(onContinue: { store.step = store.pair?.afterInvite == true ? 14 : 13 })
    } else {
      GeometryReader { g in
        ZStack(alignment: .top) {
          Habitat(species: store.species, daylight: true).frame(
            height: max(128, min(g.size.height * (key == 0 || key == 1 ? 0.45 : 0.36), 335)) + 95
          ).frame(maxHeight: .infinity, alignment: .top).background(Color.sand).ignoresSafeArea()
          VStack(spacing: 0) {
            HStack {
              Wordmark()
              Spacer()
              if store.step > 0 && key < 12 {
                Button {
                  store.step -= 1
                } label: {
                  Image(systemName: "chevron.left").padding(10).background(
                    .white.opacity(0.45), in: Circle())
                }.accessibilityLabel("Back")
              }
            }.foregroundStyle(Color.deep).padding(.horizontal, 24)
            Spacer()
          }
          VStack(spacing: 0) {
            let visualHeight = max(
              128, min(g.size.height * (key == 0 || key == 1 ? 0.45 : 0.36), 335))
            ZStack {
              if key == 0 || key == 1 {
                Companion().scaleEffect(0.69).offset(x: key == 0 ? -77 : -45, y: -7)
                Companion().scaleEffect(x: -0.59, y: 0.59).offset(x: key == 0 ? 79 : 43, y: 29)
              } else {
                Companion(
                  mood: key == 14 ? "waiting" : "happy", serial: store.draft.goal, event: "tap",
                  rock: store.draft.rock)
                if key == 7 {
                  Text(name).font(.headline.bold()).foregroundStyle(Color.deep)
                    .padding(.horizontal, 15).padding(.vertical, 5)
                    .background(Color.foam, in: Capsule()).rotationEffect(.degrees(-4))
                    .frame(maxHeight: .infinity, alignment: .bottom).padding(.bottom, 5)
                }
              }
            }.frame(height: visualHeight).padding(.top, 36).accessibilityHidden(true)
            ScrollView {
              VStack(alignment: .leading, spacing: 13) {
                if key > 0 {
                  ProgressView(value: Double(store.step + 1), total: invited ? 6 : 16).tint(
                    Color.sea
                  ).frame(width: 80).padding(.bottom, 4)
                }
                Text(title).font(.system(.largeTitle, design: .rounded, weight: .heavy)).tracking(
                  -1.3
                ).fixedSize(horizontal: false, vertical: true)
                if !detail.isEmpty {
                  Text(detail).font(.body).foregroundStyle(Color.ink.opacity(0.8))
                }
                controls
              }.frame(maxWidth: .infinity, alignment: .leading).padding(24)
            }
            VStack(spacing: 10) {
              if key == 11 {
                accountButton
              } else if key == 10 {
                commitButton
              } else if key == 13 {
                if let url = store.inviteURL {
                  ShareLink(
                    item: url, subject: Text("Raise " + name + " with me"),
                    message: Text("Grab a paw and join " + name + " in our cove."),
                    preview: SharePreview(name, image: Image("otter-1-happy"))
                  ) {
                    Text("Share invitation").fontWeight(.bold).frame(maxWidth: .infinity).padding()
                      .foregroundStyle(Color.deep).background(Color.coral, in: Capsule())
                  }
                  Button("Continue to the cove") {
                    store.step =
                      store.pair?.afterInvite == true && store.pair?.paid == false ? 12 : 14
                  }
                } else {
                  MainButton("Create invitation", "link") { store.act { try await store.invite() } }
                }
              } else {
                MainButton(
                  key == 0
                    ? "Get started"
                    : key == 9
                      ? "Choose notifications"
                      : key == 14 || key == 15 ? "Open the cove" : "Continue", "arrow.right"
                ) { advance() }.disabled(
                  key == 7 && store.draft.pet.trimmingCharacters(in: .whitespaces).isEmpty)
              }
              if key == 9 {
                Button("Maybe later") {
                  store.draft.notificationOptIn = false
                  store.step += 1
                }
              }
              if key == 0 {
                Button("I have an invitation") { inviteEntry = true }
                if store.signedIn { Button("My account") { accountOptions = true } }
              }
            }.padding(.horizontal, 24).padding(.bottom, 12)
          }.background(alignment: .bottom) {
            GeometryReader { box in
              Color.sand.clipShape(
                UnevenRoundedRectangle(topLeadingRadius: 32, topTrailingRadius: 32)
              ).padding(
                .top, max(128, min(g.size.height * (key == 0 || key == 1 ? 0.45 : 0.36), 335)) + 36
              ).ignoresSafeArea(edges: .bottom)
            }
          }.foregroundStyle(Color.ink)
        }
      }.animation(
        reduce ? .easeOut(duration: 0.15) : .spring(response: 0.4, dampingFraction: 0.75),
        value: key
      )
      .confirmationDialog("My account", isPresented: $accountOptions) {
        Button("My private archive") { store.sheet = .archive }
        Button("Delete my account", role: .destructive) { store.sheet = .deleteAccount }
      }
      .sheet(isPresented: $inviteEntry) {
        NavigationStack {
          Form {
            if !SettingsKey.local {
              Button("Recover invitation from Safari") {
                Task {
                  do {
                    let link = try await recovery.recover()
                    inviteEntry = false
                    store.open(link)
                  } catch { store.alert = error.localizedDescription }
                }
              }
            }
            TextField("Invitation link or code", text: $pasted).textInputAutocapitalization(.never)
              .autocorrectionDisabled()
            Button("Open invitation") {
              let code =
                pasted.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: "/").last
                .map(String.init) ?? ""
              inviteEntry = false
              Task { await store.openInvite(code) }
            }
          }.navigationTitle("Join a cove")
        }.presentationDetents([.medium])
      }
      .onChange(of: key, initial: true) { _, _ in
        store.track("onboarding_step_viewed", ["index": store.step])
        holdProgress = 0
      }
    }
  }
  @ViewBuilder var controls: some View {
    @Bindable var store = store
    switch key {
    case 2:
      VStack(alignment: .leading, spacing: 8) {
        ForEach(
          Array(
            [
              ("camera.fill", "Snap a workout"), ("fish.fill", "Feed your pup"),
              ("heart.fill", "Grow together"),
            ].enumerated()), id: \.offset
        ) { i, item in
          HStack(spacing: 12) {
            Image(systemName: item.0).frame(width: 26)
              .foregroundStyle(i == 2 ? Color.kelp : Color.sea)
              .symbolEffect(.bounce, value: reduce ? 0 : (cardBeat + 2 - i) / 3)
            Text(item.1).font(.headline)
          }.padding(.horizontal, 14).padding(.vertical, 8).frame(
            maxWidth: .infinity, alignment: .leading
          )
          .background(Color.card.opacity(0.68), in: RoundedRectangle(cornerRadius: 16))
        }
      }.task {
        guard !reduce else { return }
        while !Task.isCancelled {
          do { try await Task.sleep(for: .milliseconds(750)) } catch { return }
          cardBeat += 1
        }
      }
    case 3:
      choices(["Partner", "Friend", "Sibling", "Other"], selection: $store.draft.relationship)
    case 4:
      HStack {
        Button {
          store.draft.goal = max(2, store.draft.goal - 1)
          Tactile.tick()
        } label: {
          Image(systemName: "minus.circle.fill")
        }.accessibilityLabel("Decrease weekly goal")
        Text("\(store.draft.goal)").font(.system(size: 48, weight: .heavy, design: .rounded))
          .contentTransition(.numericText())
        Text("workouts / week").font(.subheadline)
        Spacer()
        Button {
          store.draft.goal = min(7, store.draft.goal + 1)
          Tactile.tick()
        } label: {
          Image(systemName: "plus.circle.fill")
        }.accessibilityLabel("Increase weekly goal")
      }.font(.title).padding(12).background(
        Color.card.opacity(0.6), in: RoundedRectangle(cornerRadius: 20))
    case 5:
      choices(["Too busy", "Lose motivation", "Travel", "Other"], selection: $store.draft.obstacle)
    case 7:
      TextField("Pup’s name", text: $store.draft.pet).textFieldStyle(.roundedBorder).submitLabel(
        .done
      ).onChange(of: store.draft.pet) { _, s in store.draft.pet = String(s.prefix(32)) }
    case 8:
      HStack {
        ForEach(Array(store.species.rocks.enumerated()), id: \.offset) { i, r in
          Button {
            store.draft.rock = i
            Tactile.tick()
          } label: {
            VStack {
              Image(systemName: ["oval.fill", "diamond.fill", "moon.fill"][i]).font(.title2)
              Text(r).font(.caption.bold())
            }.frame(maxWidth: .infinity).padding(.vertical, 12).background(
              store.draft.rock == i ? Color.sea.opacity(0.20) : Color.card.opacity(0.7),
              in: RoundedRectangle(cornerRadius: 18))
          }
        }
      }
    case 11:
      VStack(alignment: .leading, spacing: 12) {
        TextField("Your first name", text: $store.draft.name).textFieldStyle(.roundedBorder)
          .textContentType(.givenName)
        Toggle("I’m 13 or older", isOn: $store.draft.age).tint(Color.sea)
      }
    default: EmptyView()
    }
  }
  func choices(_ items: [String], selection: Binding<String>) -> some View {
    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
      ForEach(items, id: \.self) { s in
        Button {
          selection.wrappedValue = s
          Tactile.tick()
        } label: {
          HStack {
            Text(s).font(.subheadline.bold())
            Spacer()
            if s == selection.wrappedValue { Image(systemName: "checkmark") }
          }.padding(12).background(
            s == selection.wrappedValue ? Color.sea.opacity(0.2) : Color.card.opacity(0.75),
            in: RoundedRectangle(cornerRadius: 16))
        }
      }
    }
  }
  var commitButton: some View {
    HStack {
      Mark(kind: .paw)
      Text(holding ? "Hold on…" : "Hold my paw").bold()
    }.padding().frame(maxWidth: .infinity).foregroundStyle(Color.deep).background(
      Color.coral, in: Capsule()
    ).overlay(
      alignment: .bottom
    ) { ProgressView(value: holdProgress).tint(Color.sea).padding(.horizontal, 28) }
    .contentShape(Capsule()).accessibilityElement(children: .ignore).accessibilityAddTraits(
      .isButton
    ).accessibilityLabel("Hold my paw").accessibilityIdentifier("commit-paw").accessibilityAction {
      store.step += 1
    }.onLongPressGesture(minimumDuration: 0.85, maximumDistance: 60) {
      Tactile.success()
      store.step += 1
    } onPressingChanged: { down in
      holding = down
      Tactile.tick()
      withAnimation(.linear(duration: down ? 0.85 : 0.15)) { holdProgress = down ? 1 : 0 }
    }
  }
  @ViewBuilder var accountButton: some View {
    let valid = store.draft.age && !store.draft.name.trimmingCharacters(in: .whitespaces).isEmpty
    if SettingsKey.local || store.signedIn {
      MainButton(
        SettingsKey.local ? "Continue in local simulator" : "Continue", "person.crop.circle"
      ) { store.act { try await store.auth(nil, nonce: nil) } }.disabled(!valid)
    } else {
      SignInWithAppleButton(.continue) { req in
        nonce = UUID().uuidString + UUID().uuidString
        req.nonce = SHA256.hash(data: Data(nonce.utf8)).map { String(format: "%02x", $0) }.joined()
        req.requestedScopes = [.fullName]
      } onCompletion: { result in
        if case .success(let auth) = result,
          let c = auth.credential as? ASAuthorizationAppleIDCredential, let bytes = c.identityToken,
          let t = String(data: bytes, encoding: .utf8)
        {
          store.act {
            try await store.auth(
              t, nonce: nonce,
              authorizationCode: c.authorizationCode.flatMap { String(data: $0, encoding: .utf8) })
          }
        } else if case .failure(let e) = result,
          (e as NSError).code != ASAuthorizationError.canceled.rawValue
        {
          store.alert = e.localizedDescription
        }
      }.frame(height: 50).clipShape(Capsule()).disabled(!valid)
    }
  }
  func advance() {
    Tactile.tick()
    if key == 7 { store.track("pup_named") }
    if key == 9 {
      Task {
        let ok =
          (try? await UNUserNotificationCenter.current().requestAuthorization(options: [
            .alert, .badge, .sound,
          ])) ?? false
        store.draft.notificationOptIn = ok
        if ok { UIApplication.shared.registerForRemoteNotifications() }
        store.step += 1
      }
      return
    }
    if key == 14 || key == 15 {
      store.finishOnboarding()
      return
    }
    store.step += 1
  }
}
struct Paywall: View {
  @Environment(Store.self) var store
  @Environment(\.dismiss) var dismiss
  var onContinue: (() -> Void)?
  @State var plans: [Package] = []
  @State var annual = true
  @State var note = ""
  @State var eligible = false
  var selected: Package? { plans.first { $0.packageType == (annual ? .annual : .monthly) } }
  func done() { if let onContinue { onContinue() } else { dismiss() } }
  var body: some View {
    ScrollView {
      VStack(spacing: 15) {
        HStack {
          Wordmark()
          Spacer()
          Button {
            store.track("paywall_dismissed")
            done()
          } label: {
            Image(systemName: "xmark.circle.fill").font(.title2)
          }.accessibilityLabel("Continue with viewing only")
        }
        Companion().frame(height: 145)
        Text("Raise " + (store.pair?.name ?? store.draft.pet) + " together.").font(
          .system(.largeTitle, design: .rounded, weight: .heavy)
        ).multilineTextAlignment(.center)
        Text("One plan covers both of you. Check in, feed your pup and unlock every Together Week.")
          .multilineTextAlignment(.center)
        ForEach([true, false], id: \.self) { year in
          let product = plans.first { $0.packageType == (year ? .annual : .monthly) }?.storeProduct
          Button {
            annual = year
            Tactile.tick()
          } label: {
            HStack {
              Image(systemName: annual == year ? "checkmark.circle.fill" : "circle")
              VStack(alignment: .leading) {
                Text(year ? "Annual" : "Monthly").bold()
                if year { Text("For both of you").font(.caption) }
              }
              Spacer()
              Text(
                product?.localizedPriceString
                  ?? (SettingsKey.local ? (year ? "$39.99" : "$6.99") : "—"))
                + Text(year ? "/yr" : "/mo").font(.caption)
            }.padding().background(
              annual == year ? Color.sea.opacity(0.18) : Color.card.opacity(0.6),
              in: RoundedRectangle(cornerRadius: 22))
          }
        }
        if eligible || SettingsKey.local {
          Text("Today · Free trial     Day 5 · Reminder     Day 7 · Billing").font(.caption.bold())
            .multilineTextAlignment(.center)
        }
        if !note.isEmpty { Text(note).font(.footnote) }
        MainButton(
          SettingsKey.local
            ? "Start simulator trial" : (eligible ? "Start 7-day free trial" : "Subscribe")
        ) {
          store.act {
            try await Billing.buy(store.api, package: selected, restore: false)
            await store.refresh()
            guard store.pair?.paid == true else {
              throw AppIssue("Your plan is syncing. Try Restore Purchases in a moment.")
            }
            if eligible {
              let n = UNMutableNotificationContent()
              n.title = "Raft"
              n.body = "Your trial ends in two days."
              try? await UNUserNotificationCenter.current().add(
                .init(
                  identifier: "trial-reminder", content: n,
                  trigger: UNTimeIntervalNotificationTrigger(
                    timeInterval: 5 * 86400, repeats: false)))
            }
            store.track("paywall_purchased")
            done()
          }
        }.disabled(!SettingsKey.local && selected == nil)
        Button("Restore purchases") {
          store.act {
            try await Billing.buy(store.api, package: nil, restore: true)
            await store.refresh()
            if store.pair?.paid == true {
              done()
            } else {
              store.alert = "No active plan was found."
            }
          }
        }
        if let host = URL(string: "https://" + SettingsKey.value("RAFT_LINK_HOST") + "/privacy") {
          HStack {
            Link("Privacy", destination: host)
            Link(
              "Terms",
              destination: URL(
                string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!)
          }.font(.caption)
        }
      }.padding(24)
    }.background(Color.sand).foregroundStyle(Color.ink).task {
      store.track("paywall_viewed")
      do { plans = try await Billing.packages(store.api) } catch {
        note = error.localizedDescription
      }
    }.task(id: selected?.identifier) {
      guard let product = selected?.storeProduct else {
        eligible = false
        return
      }
      let period = product.introductoryDiscount?.subscriptionPeriod
      let eligibility = await Purchases.shared.checkTrialOrIntroDiscountEligibility(
        product: product)
      eligible =
        product.introductoryDiscount?.paymentMode == .freeTrial
        && ((period?.unit == .day && period?.value == 7)
          || (period?.unit == .week && period?.value == 1))
        && eligibility == .eligible
    }
  }
}
