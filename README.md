# Raft

Raft is a native iPhone app for two people raising one sea otter. Each counted workout feeds the pup. Both partners reaching their individual weekly goals earns a Together Week, a keepsake and progress toward the next stage.

## Design review

Start with the [design handoff](output/pdf/Raft%20Design%20Handoff.pdf) for simulator screenshots, otter artwork, the current palette and the full product spec.

The [Cove](App/Cove.swift) is the home screen. Its camera button opens the [workout check-in](App/Camera.swift). [Design.swift](App/Design.swift) defines shared colors, buttons, progress rings and character rendering. The [otter stills](Shared/Stills) are available as individual PNGs for mockups.

<img src="output/design/Cove.png" width="230" alt="Clover in the paired Cove with both partners’ weekly progress and the Snap a workout button">

## Run on this Mac

1. Start the local service in a terminal from the repository root with `./scripts/dev-server.sh`. It starts a private PostgreSQL cluster on a Unix socket and listens on `127.0.0.1:55431`. It preserves data between runs. The script needs PostgreSQL 17, Deno and Homebrew, or an explicit `RAFT_PG_BIN`.
2. Open `Raft.xcodeproj`. Select the **Raft** scheme and an iPhone simulator. Press **Run**. The project targets iOS 17 or later and was built with Xcode 26.3.
3. Follow onboarding, hold the paw, enter a first name, confirm the age gate, and choose **Continue in local simulator** and **Start simulator trial**. The debug simulator uses a separate local identity and a seven-day test entitlement. Its shutter produces a clearly labelled sample capture.
4. Create an invitation. On a second simulator running the same build, use **I have an invitation** to paste the code, or run `xcrun simctl openurl <second-device-id> 'raft://join/<code>'`. Both simulator accounts use the same Postgres rules and private photo service.

A configured simulator or device uses Sign in with Apple, the real camera when available, RevenueCat and Supabase. Release builds always use the configured services. Local simulator identities and purchases are confined to the loopback development server. The source Xcode project is checked in. Run `xcodegen generate` after changing target membership in `project.yml`.

## Product implementation

- **Cove** shows both weekly counts, the current mood, the named waiting partner and a camera shortcut. Pull down to see the latest partner photo. The original Rive pup and paddler react to touch, meals, joint progress and pauses. The cove follows local daylight, Reduce Motion and device tilt.
- **Camera** uses AVFoundation and compresses photos to a maximum dimension of 1,600 pixels. Re-encoding discards location metadata. Each capture gets a persistent identifier and a protected upload file before the camera closes. Background uploads retain the capture time across retries and app restarts. Extra same-day photos appear in the feed.
- **Feed and Album** show private week-grouped photos, a partner reaction and comment, catch-up badges, stage portraits and Together Week treasures.
- **Settings** supports independent next-week goals, pair calendar changes, a mutually agreed pause, one preset nudge per day, subscription management, blocking, unpairing, archiving and account deletion.
- **Widgets** include inline, circular, rectangular, small and medium families. A shared App Group contains the snapshot and latest partner thumbnail. Home widgets offer a camera shortcut and the medium widget can nudge. An App Shortcut supports the Action Button. WidgetKit schedules actual refreshes.
- **Privacy** is enforced on the server. Workout media lives in a private bucket. Photo links expire after one hour and recheck the viewer’s current access on every request. Removing a photo keeps its workout count. Ending a pair removes access to the former partner’s photos, including through previously issued links.
- **Progression** includes cumulative Together Weeks, a streak, stage thresholds at 2, 5, 9 and 14 weeks, further elder milestones and forward-looking coat rewards. V1 includes the first two bespoke rigs. Later stages use the paddler artwork until their gated art release. Den decorating, sound design, Control Center controls, additional species and an exit discount are later-scope items in the product spec.

## Server and account setup for a device or TestFlight

The Raft beta uses the Free-plan [Raft Supabase project](https://supabase.com/dashboard/project/ljxqqskbiqxlgbjorjvl). All eight migrations and eleven Edge Functions are deployed. The scheduled worker is connected through Vault. The native Apple provider accepts `app.raft.pair`. A two-account test against the hosted services verified joining, the subscription gate, a private photo upload and immediate revocation of its URL after unpairing.

The [invitation host](https://raft-invitations.sharvil-misra.chatgpt.site) serves the routes in `web/invitation.ts`. The Sites deployment uses `web/build-worker.ts`, and local development uses `web/server.ts`. Apple and invitees need anonymous access to this host for Universal Links. The iPhone build uses the hosted settings in the ignored `Config/Local.xcconfig`. The simulator keeps its loopback configuration.

On this Mac, the login keychain contains the project's Postgres password under **Raft TestFlight database**. The deployment token under **Raft TestFlight deploy** expires after 24 hours and is scoped to this project's Edge Functions and their secrets. Server-generated secret values are stored in the private `~/.config/raft/testflight-secrets.env` file and in the hosted function settings. Preserve the encryption key when adding the Apple and RevenueCat credentials.

The app needs accounts and signing material belonging to its publisher. A simulator trial uses no real purchase.

1. Register the main bundle ID and its `.widgets` and `.notifications` extensions. Configure the App Group for the app and widget. Enable Apple sign-in, Associated Domains, Push Notifications and the remote-notification background mode for the app. Configure development or distribution signing for all targets. Copy `Config/Local.example.xcconfig` to the ignored `Config/Local.xcconfig` and set the actual public values. Xcconfig URLs use `https:/$()/` so the URL survives comment parsing.
2. Create a Supabase project, enable native Sign in with Apple for the configured bundle ID, link the project with the Supabase CLI, then run `supabase db push` and `supabase functions deploy`. The migrations create the private storage bucket, RLS policies, Realtime publication entry, transactional rules and scheduled jobs. Use a PostgreSQL environment with Supabase Vault, pg_cron and pg_net for the hosted scheduler.
3. Configure the functions’ environment. Supabase supplies `SUPABASE_URL`, `SUPABASE_ANON_KEY` and `SUPABASE_SERVICE_ROLE_KEY`. Add `RAFT_PUBLIC_URL` if the client-facing URL differs from the internal URL. Set `APPLE_CLIENT_ID`, `APPLE_CLIENT_SECRET` and `APPLE_TOKEN_ENCRYPTION_KEY` (32 random bytes, Base64). Apple authorization codes are exchanged server-side and the encrypted revocation token is retained until account deletion. Rotate Apple client secrets before expiry and preserve the encryption key for existing grants.
4. Set `APNS_KEY_ID`, `APNS_PRIVATE_KEY`, `APPLE_TEAM_ID` and `APNS_SANDBOX` on the functions. Set `RAFT_WORKER_SECRET` to a random secret. Add two Vault entries named `raft_project_url` and `raft_worker_secret`. The 15-minute database job reconciles weeks and schedules notifications. The minute job delivers pending work, removes deleted storage objects and completes auth-account deletion. Inspect `cron.job_run_details` and function logs during provisioning.
5. In App Store Connect, configure monthly and annual auto-renewable products in one subscription group. The starting US prices in the spec are $6.99/month and $39.99/year with a seven-day trial. In RevenueCat, attach both products to `raft_pair`, and add annual and monthly packages to the current offering. Set the public Apple SDK key in the app. Set `RC_SECRET_KEY`, `RC_WEBHOOK_SECRET` and optionally `RC_ENTITLEMENT` in Edge Functions. Point the RevenueCat webhook at `/functions/v1/revenuecat-webhook` with the exact authorization value `Bearer <RC_WEBHOOK_SECRET>`. The app uses storefront prices and checks offer eligibility. The server refreshes subscriber state after a purchase, restore or webhook.
6. Host `web/server.ts` behind HTTPS at `RAFT_LINK_HOST`. Set its `SUPABASE_URL`, `APPLE_TEAM_ID`, `APPLE_CLIENT_ID`, `APP_STORE_URL` (or TestFlight invitation URL) and `PRIVACY_CONTACT`. Launch from the repository root with `deno run --allow-net --allow-env --allow-read=Shared/Stills web/server.ts`. It serves the AASA file, named invite page, privacy notice and invitation recovery. An install-in-progress invitation is stored in a first-party cookie for seven days. On the new installation, the user can recover it in Safari or paste the code from the original link.
7. If using product analytics, set the public PostHog project key and host. Private workout photos, captions, names and Apple tokens are excluded from analytics payloads. Review App Store privacy disclosures, age rating, the subscription presentation and the placeholder **Raft** name under the publisher’s account.

Apple’s device signing, notification credentials, live transactions, physical camera performance and distribution must be tested on real accounts and hardware before distributing. [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) · [WidgetKit refresh behavior](https://developer.apple.com/documentation/widgetkit/keeping-a-widget-up-to-date)

## Verification

Run from the repository root.

```sh
./scripts/test-rules.sh
python3 Dev/pair_e2e.py
deno check supabase/functions/*/index.ts Dev/server.ts web/server.ts
xcodebuild -scheme Raft -destination 'platform=iOS Simulator,name=iPhone 16e' -parallel-testing-enabled NO test
```

The SQL suite creates and removes its own database cluster. The HTTP and iOS suites use the running loopback service. Use a dedicated simulator for UI tests because they create test accounts and reset that app’s local onboarding state. The XCTest suite covers capture sanitization, bundled character rigs and widget states. It exercises both onboarding paths, a paid pair, a camera check-in, archive access and a queued upload surviving an app restart during an outage. The HTTP test uses three independent users and sends parallel copies of the same upload. It verifies both the database result and retrieval of actual JPEG bytes.

For a device compile without a signing identity:

```sh
xcodebuild -scheme Raft -configuration Release -destination 'generic/platform=iOS' -archivePath build/Raft.xcarchive CODE_SIGNING_ALLOWED=NO archive
```

For distribution, open Xcode’s Organizer after archiving with the publisher’s signing configuration and production settings. The unsigned archive cannot be installed from TestFlight.

For a personal TestFlight build, sign in to the publisher’s Apple Developer team in Xcode and configure the hosted services above. Create the app record in App Store Connect with the same bundle ID. The following commands create a signed device archive and upload it for internal testing only.

```sh
xcodebuild -project Raft.xcodeproj -scheme Raft -configuration Release \
  -destination 'generic/platform=iOS' -allowProvisioningUpdates \
  -archivePath build/Raft-TestFlight.xcarchive archive
xcodebuild -exportArchive -allowProvisioningUpdates \
  -archivePath build/Raft-TestFlight.xcarchive \
  -exportOptionsPlist Config/TestFlightExport.plist -exportPath build/TestFlight
```

After Apple processes the build, add it to an internal testing group with your account and open the invitation on your iPhone. [Apple’s internal testing guide](https://developer.apple.com/help/app-store-connect/test-a-beta-version/add-internal-testers/)

## Rules and experiments

The database serializes pair mutations and snapshots weekly goals in the pair’s calendar. Counted workouts use the user’s local capture day. Offline submissions can complete the preceding week for six more hours. A calendar edit begins at the existing rollover and the first week on the new calendar ends at its next selected weekday. Pause requests begin at the next rollover. Rest weeks preserve the streak and reduce hunger drain to one quarter.

The default experiment allocation is zero percent for each alternative. A server operator can set `raft.experiments.percent` for `both_must_feed`, `invite_first` or `waiting_push_off`. Allocation is deterministic and fixed at pair creation. Private aggregate views include `raft.retention_cohorts`, `raft.waiting_response`, `raft.invite_completion`, `raft.together_rate` and `raft.subscription_conversion`. The `checkin_queued.seconds_from_open` analytics property measures open-to-submit latency. Cohort targets in the spec require real participants.

## Artwork

`Art/pup.svg` is the original vector drawing. `Art/Pup/scene.rml` contains its editable Rive shapes. `Art/export.py` uses the Rive CLI’s property schema to build the original stage rigs and their shared state-machine contract. The compact runtime files and full-colour and silhouette widget stills ship in the project. A pinned Rive runtime plays the rigs on device. Its legacy state-machine input API emits a deprecation warning. When upgrading the runtime, migrate the character bindings and re-run the animation tests before changing the pin.
