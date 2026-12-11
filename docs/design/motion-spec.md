# Raft: design and motion spec for four moments

**Scope:** the Cove at rest, the otter in the water, check-in to feeding, and stage-up.
**Built against:** `reference/video-notes` @ `25cfda4`. Its `App/` folder matches `main`.
**Audience:** the SwiftUI engineer (layout, physics, choreography) and the character animator (Rive rig).
**For Codex:** section 7 is the step-by-step implementation plan. Read it first, then work through the steps in order.

---

## 0. How to read this spec

### 0.1 What I inspected

I opened every frame sequence requested, tiled into strips, and compared the images with the notes in `docs/reference/video-notes.md`:

| Sequence | Frames viewed |
|---|---|
| Original leap | `08-38-first-reminder-a…d`, `08-39-change-notice-b` |
| Revised leap and return leap | `15-40-revised-leap-a` to `15-41-…-e`, `15-42-return-leap-a` to `15-43-…-e` |
| Cup returning home | `07-02-fold-cup-a…e`, `07-03-record-fill-b`, `07-04-record-fill-e` |
| Staggered card reveal | `09-17-compare-cards-a` to `09-18-…-e` |
| Pool responding to pointer and tilt | `16-31…16-37` pointer and wake, `20-14…20-18` tilt, `20-18…20-21` edge |

I also read `Design.swift`, `Cove.swift`, `Moments.swift` and `StageMoment.swift` in full, plus the parts of `Store.swift` that create check-in events and handle upload retries. I read the rig layout in `Art/pup.svg` and `Art/Pup/scene.rml`, and the state-machine contract in `Art/export.py`.

**What the frames add beyond the notes:**

- **Debris at launch and landing.** In the revised leap, small green leaves fly up from the bushes when the capybara takes off and when it drops back (`15-40-revised-leap-b`, `15-41-…-c/d`, `15-42-return-leap-b`, `15-43-…-c`). The notes don't mention this. It's the cue that sells contact with the bushes, and Raft's version of it is splash droplets.
- **The cup tilts as it lands.** In `07-02-fold-cup-d` the returning cup arrives rotated about 15°, partly emptied, over the silhouette. The fill then appears where it lands (`-e`, `07-03-record-fill-b`). The notes describe a shrink and crossfade. The frames show a pour: the vessel hands its contents to the destination.
- **The cards overlap.** In `09-18-compare-cards-e` the right card sits on top of the tilted left card, and the arrow badge straddles the seam. The CTA appears only in the last frame.

**Conclusions that rest on the notes alone:**

- Every duration in milliseconds attributed to the source. Stills spaced 100–500 ms apart can't settle timing, so the notes' frame-stepped estimates are used.
- The pool-physics values from the creator's prompt: 3° dead zone, 10 s re-levelling, 5% squash, 30° lean. The notes quote them from 19:22–19:48.
- The counter-roll values, the goal-row wiggle (16:00) and the welcome sip loop (15:33).

### 0.2 Labels

- **Source (mm:ss):** something seen in the reference video, or reported by the notes with that timestamp.
- **Proposed for Raft:** a design decision where the footage leaves a gap. Each comes with a starting value to tune on a real device.
- Everything not labelled Source is Raft's own design.

### 0.3 Coordinates

- **Screen coordinates `(x, y)`.** Both are normalized 0–1 from the top left of the full screen, including the safe areas, because `Habitat` ignores them. The reference device is iPhone 15/16 (393 × 852 pt). W and H are screen width and height.
- **Character coordinates `(u, v)`.** Normalized 0–1 within the otter's 420 × 400 artboard (`pup.svg` viewBox). Anchors measured from `scene.rml` and `pup.svg`:

| Anchor | (u, v) | Derived from |
|---|---|---|
| `A.eyes` | (0.43, 0.36) | Eye ellipses at (147,151) and (215,141) |
| `A.mouth` | (0.43, 0.42) | Muzzle path at (183,169) |
| `A.paws` (catch point) | (0.47, 0.56) | `Paws` shapes at (168,227) and (230,218); `Meal` at (198,224) |
| `A.belly` | (0.50, 0.70) | Cream belly centre |
| `A.contact` (waterline and pivot) | (0.52, 0.76) | Proposed for Raft: waterline crosses the lower belly |
| `A.tail` | (0.85, 0.64) | Tail tip at (355,254) |

`A.contact` serves as the waterline, the lean pivot and the origin of foam and wake. Convert any anchor to screen space with the otter's current transform: position, depth scale and lean. Section 2.2 defines that transform.

### 0.4 Motion tokens

Proposed for Raft. Add them to `Design.swift` as `enum Motion`. The first three match the original product spec.

| Token | SwiftUI | Use |
|---|---|---|
| `Motion.standard` | `.spring(response: 0.40, dampingFraction: 0.75)` | Layout and most UI |
| `Motion.reward` | `.spring(response: 0.50, dampingFraction: 0.60)` | Positive arrivals, with about 8% overshoot |
| `Motion.snappy` | `.spring(response: 0.30, dampingFraction: 0.90)` | Dismissals and skips |
| `Motion.settle` | `.spring(response: 0.55, dampingFraction: 0.62)` | Otter re-entering the water |
| `Motion.squash` | `.spring(response: 0.28, dampingFraction: 0.55)` | Recovery after an edge hit: one visible wobble |
| `Motion.fade` | `.easeOut(duration: 0.20)` | Reduce Motion substitutes |

The code currently uses three different press springs: `0.3/0.72` in `Squish`, the default `.spring`, and `0.5/0.65` in `StageMoment`. Replace all three with these tokens.

---

## 1. The Cove at rest

### 1.1 Emotional intent

A quiet place that belongs to two people. Within one second you should know three things: how the otter feels, where each of you stands this week, and how to show up next. The world moves gently. The information never moves.

This is a fix to the current build, where the otter sits upright on the horizon line. Nothing anchors it to the water: no float line, no foam, no reflection. That makes it look pasted on (`output/design/Cove.png`). The Source evidence for the fix is the pool at rest, 16:39–16:42. The float barely moves (under 0.3% W). It still reads as afloat because the water underneath keeps moving and a shadow and a contact rim tie it to the surface.

### 1.2 Layout, back to front

| Layer | Position `(x, y, w, h)` | Moves at rest? | Notes |
|---|---|---|---|
| Sky gradient | full screen, to y 0.47 | Colour only, by time of day | Keep the existing `WaterScene` colours |
| Sun or moon | centre (0.18, 0.30), diameter 0.12W | No | **Proposed for Raft.** Moved from (0.69, 0.17) so it never sits behind the partner ring, which happens in the current screenshots. Rule: celestial bodies stay in the band y 0.24–0.40. |
| Stars (night) | y 0.06–0.40 | Twinkle: opacity 0.4–0.8, period 3–6 s each | Never inside the progress panel's area |
| Far ridges | y 0.40–0.47 | No | Existing `ridge()` calls; move the baselines to 0.42 and 0.45 |
| Far water | y 0.47–1.0 | Ripple marks drift ±1% W, 14 s period | Existing marks |
| **Otter reflection** | Below `A.contact`, mirrored, y-scale 0.45 | Follows the otter | **Proposed for Raft.** Opacity 0.14 by day, 0.22 at night. Horizontal sine shear ±2 pt, 2.4 s period. |
| **Contact shadow** | Ellipse centred 4 pt below `A.contact`, width 0.62 × otter frame, height 0.05 × frame | Follows the otter | **Proposed for Raft.** `Color.deep` at 18%, blur 8 pt |
| **Otter (Rive)** | Frame 0.68W square. Rest contact point at (0.50, 0.575). | Rive idle only (`Float` loop) | **Proposed for Raft.** Smaller than today's 0.83W, which leaves room to drift and clears the bottom third. Frame spans y ≈ 0.35–0.65. |
| **Near-water overlay** | From the waterline at `A.contact` y down 0.07H, across 0.62 of frame width, masked to the otter's silhouette | Moves with the otter | **Proposed for Raft.** Tints the submerged belly and feet with `0x5ea99f` at 55%. The rig's own `Float` bob (`Pup.y` ±3) now reads as the otter rising and sinking through the surface, with no new animation. |
| **Contact foam** | Arc along the waterline, width 0.46 × frame, 2 pt stroke, `Color.foam` 70% | Wobbles ±1 pt, 1.8 s | Source: thin pale rim where the float meets the water (16:33, 16:34) |
| Near glints | 5–7 short highlights in y 0.60–0.80 | Drift ±3% W, 11 s period, opacity ≤ 0.25 | **Proposed for Raft.** Raft's version of the caustics that make the pool feel alive at rest (Source: 16:39–16:42) |
| Kelp, foreground | x < 0.08 and x > 0.92, tips no higher than y 0.80 | Sway, 11 s period, ±0.9% W | Existing blades. Tilt offset is removed from kelp; tilt now moves the otter. |
| Header | Wordmark (0.06, 0.068); fish chip right-aligned at x 0.94 | Never | |
| **Progress panel** | (0.05, 0.12, 0.90, 0.10); sand 94%, radius 24 | Never, except the waiting halo (1.4) | You ring left, partner ring right, "THIS WEEK" and dates centred |
| **Name block** | Name at (0.50, 0.745); subline at (0.50, 0.785) | Never | **Proposed for Raft.** Name: 34 pt heavy rounded, `foam`. One subline merges stage and mood: 15 pt semibold, e.g. "Pup · Happy in the cove". It replaces today's three stacked items (stage label, 42 pt name, mood pill). |
| Pending upload chip | Below the subline, (0.50, 0.812) | Never | Only when `store.pending > 0` |
| **Camera button** | (0.05, 0.825, 0.90, 0.065) | Never; press squish only | `MainButton`, coral |
| Tab bar | y 0.90–1.0 | Never | |

**What stays still:** the header, progress panel, name block, chip, camera button and tab bar never translate, scale or respond to tilt. The only exceptions are a press squish and the waiting halo in section 1.4.

**What moves:** sky, water and otter. They live behind a band of static UI. The otter's travel area (section 2) is kept clear of the panel and the name block.

### 1.3 Motion at rest

| # | Trigger | Element | Start → end | Duration | Easing | Stagger | If interrupted | Reduce Motion |
|---|---|---|---|---|---|---|---|---|
| R1 | Cove appears | Otter | Already at rest pose | n/a | n/a | n/a | n/a | Static still for the current mood |
| R2 | Loop | Rive `Float` idle | `Pup.y` ±3 rig units | 36 s cycle, existing | Rig keys | Idle beat every 8–15 s, existing | A tap overrides via the `tap` trigger | Off |
| R3 | Loop | Near-water overlay and foam | Fixed to `A.contact`; the otter's bob passes through them | Continuous | n/a | n/a | n/a | Overlay static; foam static |
| R4 | Loop | Reflection shear | ±2 pt | 2400 ms period | Sine | n/a | n/a | Static, opacity unchanged |
| R5 | Loop | Glints | ±3% W drift, opacity 0.10–0.25 | 11,000 ms period, randomized phase | Sine | Phase offset 0.3–1.7 s each | n/a | Static at 0.15 |
| R6 | Loop | Kelp | ±0.9% W | 11,000 ms | Sine | Phase by index | n/a | Static |
| R7 | Loop, day only | Far ripple marks | ±1% W | 14,000 ms | Sine | Existing | n/a | Static |
| R8 | App to background | All loops | Pause | Immediate | n/a | n/a | Resume on return with no catch-up animation | n/a |

### 1.4 How the rest layout varies by state

The other states reuse this layout.

| State | Subline copy (examples) | Panel | Otter |
|---|---|---|---|
| Normal | "Pup · Happy in the cove" | Static | `mode` 0 |
| Waiting for you | "Clover is waiting for you · 1 more this week" (coral-tinted capsule behind the subline) | Your ring gets a soft halo: opacity 0.3 → 0.6, 2400 ms, ease-in-out. **Proposed for Raft:** a halo instead of today's 1.045 scale pulse, so the numbers never move. | `mode` 1, faces your ring via `waitingSide` |
| Waiting for partner | "Clover is waiting for Sam" | Partner ring halo | `mode` 1, faces partner ring |
| Both done | "Together Week · Clover is proud of you both" | Both rings full, heart glyph | `mode` 2 |
| Paused | "Resting this week · streak frozen" | Rings at 40% opacity | `mode` 4 (scarf) |
| Missed week (after rollover) | "New week, fresh start" | Rings empty | `mode` 0, never sad |

A missed workout must feel recoverable. No state uses red, an alarm haptic, or an otter that looks upset with you. Hungry means slumped and droopy-whiskered, never thin or unwell.

---

## 2. The otter in the water

### 2.1 Emotional intent

The otter is alive and slightly playful, and it lives in this water. Tilting the phone is like rocking its world. Touching it is like reaching into the cove. It never runs from you, never spins, and always comes back to the middle where the information is easy to read.

Raft's camera angle is a side view at the waterline. The reference pool is a top-down view. That means two of the source's values need translating:

- **Tilt moves the otter mostly along the waterline**, with only a shallow depth range. The Source pool travels in two dimensions (20:14–20:21).
- **Lean is a roll about the contact point, capped at 10°.** The Source asked for up to 30° and measured about ±27° on the handset (20:18–20:21). On a side-view otter, 30° reads as falling over. *Proposed for Raft.*

### 2.2 The otter's transform

The physics state lives in one observable model, `OtterPhysics`, stepped at display rate:

- `p = (px, py)`: screen position of `A.contact`
- `v = (vx, vy)`: velocity
- `lean`: degrees, positive leaning right
- `depthScale = 1 + (py − 0.575) × 2.0`: lower on screen means slightly closer and larger
- `squashX` and `squashY`

The Rive view is positioned so that `A.contact` sits at `p`. It is rotated by `lean` and scaled by `depthScale` around `A.contact`. **Every overlay** (reflection, shadow, near-water mask, foam, wake origin, feeding target) computes its anchor through this same transform. That's what makes the fish meet the paws while the otter drifts.

### 2.3 Travel bounds

**Proposed for Raft:**

- `px` stays within [0.22, 0.74]. This keeps the whole body and the tail tip (`A.tail` = +0.23W from contact) on screen.
- `py` stays within [0.565, 0.595]. A shallow depth band; `depthScale` therefore ranges about 0.98–1.04.
- Rest point: (0.50, 0.575).
- At the edges of these bounds, the otter's head stays below the panel (y > 0.24) and its reflection stays above the name (y < 0.72).

### 2.4 Physics values

| Parameter | Value | Label |
|---|---|---|
| Tilt input | Roll and pitch from `CMDeviceMotion.attitude`, relative to a baseline captured when the Cove appears | Source prompt (19:22–19:48) |
| Baseline re-levelling | Baseline drifts toward the current attitude with a time constant of 10 s | Source prompt value, 10 s |
| Dead zone | ±3° | Source prompt value |
| Input smoothing | Low-pass filter, τ = 180 ms | Proposed for Raft |
| Acceleration from roll | `ax = clamp((roll − 3°) / 22°, −1, 1) × 0.55 W/s²` | Proposed for Raft |
| Acceleration from pitch | `ay = clamp((pitch − 3°) / 22°, −1, 1) × 0.03 H/s²` | Proposed for Raft |
| Water drag | `v' = a − 1.4 × v` | Proposed for Raft. Top speed is about 0.39 W/s, in line with the 11–31% W/s measured on the handset (Source 20:14–20:18). |
| Rest bob | Rive `Float` only; no extra SwiftUI bob | Raft rig |
| Coming home | After 12 s with no tilt or touch, a spring (k = 1.2 s⁻²) pulls `p` back to the rest point; it arrives in about 4 s | **Proposed for Raft.** The Source never drifts on its own (16:39–16:42). Raft needs the rest composition to come back so the progress stays easy to read. |
| Soft walls | Within 0.04W of a bound, an extra spring of k = 30 s⁻² pushes inward | Proposed for Raft |
| Hard hit | If the speed into a bound exceeds 0.15 W/s: reflect with restitution 0.35; squash 5% along the hit axis (`squashX = 0.95`, `squashY = 1.03`) for 90 ms, then recover with `Motion.squash` | Squash amount: Source prompt target 5%. Restitution and threshold: Proposed for Raft. |
| Lean | Target `−(vx / 0.39) × 10°`, followed by a spring (response 0.45, damping 0.70) so it lags behind changes in velocity; capped at ±10° | Lag: Source, lean trails velocity (16:31–16:33, 20:18–20:21). The 10° cap is Proposed for Raft. |
| Lean direction | The head leads into the direction of travel, like a swimmer | Proposed for Raft |
| Gaze | `aim` input = `clamp(vx / 0.2, −1, 1)` while moving; follows the finger while touched (2.6) | Raft rig. A continuous `aim` input is proposed in section 5.2. |

### 2.5 Wake, foam and shadow

| Element | Rule | Label |
|---|---|---|
| Wake emission | Only while `|v| > 0.04 W/s`. Interval between rings: `clamp(0.5 s × 0.08 / |v|, 120 ms, 500 ms)`. Faster means more rings. | Source: rings only while moving, none at rest (16:34–16:42; prompt) |
| Wake origin | `A.contact` minus 0.07W along the direction of travel, i.e. behind the otter | **Source:** the ring centre stays behind the swimmer (16:31–16:33). This is the key acceptance item. |
| Wake shape | Flattened half-ellipse, aspect 0.22 (side-view perspective), opening behind | Proposed for Raft |
| Wake life | Width 0.12W → 0.45W over 1400 ms, ease-out (fast, then slow). Opacity 0.45 → 0. | Source: rings expand quickly, then slow and fade (16:34–16:37; prompt) |
| Wake styling | 1.5 pt `foam` edge at 80%, with a 3 pt `deep` band at 12% just inside it. Edge wobbles by ±1.5% of radius. | Source prompt: bright edge, darker band inside, not radar-like |
| Wake anchoring | **Fixed in the world.** Once emitted, a ring doesn't follow the otter. | Source: rings stay where they were dropped while the float moves on (16:34–16:37) |
| Wake cap | At most 6 alive at once; the oldest is removed first | Proposed for Raft |
| Foam while moving | Arc widens 15% and its leading edge brightens to 90% | Proposed for Raft |
| Shadow while moving | Lags the otter by 40 ms of position history | Proposed for Raft. It gives the eye a stationary reference, as the Source shadow does. |

### 2.6 Touch, and how it shares the screen with the photo pull-down

Today the otter has a `DragGesture(minimumDistance: 0)`, and the whole Cove has a `simultaneousGesture(DragGesture(minimumDistance: 38))` that opens the partner photo after 45 pt down. Dragging down on the otter can fire both. **Proposed for Raft**, decided by where the touch starts:

| Touch starts in | Gesture | Result |
|---|---|---|
| Sky band (y < 0.45) or the progress panel | Vertical drag (`|dy| > 2|dx|`), 60 pt down | **Partner photo pull-down.** The polaroid follows the finger with rubber-banding (0.55×) and drops into place on release (`Motion.reward`). |
| Otter hit area (its silhouette padded by 12 pt) or water (y ≥ 0.45) | Tap: under 10 pt of movement, under 300 ms | **Tap reaction.** `tapVariant` plus `tap` (existing), soft tick |
| Same | Press or drag of 10 pt or more | **Guide.** A spring toward the finger's x (k = 6 s⁻², still with water drag) moves the otter; it reaches the finger in about 1.2 s with under 2% overshoot. Gaze follows the finger (`aim`); `look` offset ±3 pt (existing). Wake rules apply. |
| Same, after release | n/a | Coasts with drag, then the coming-home rule after 12 s |
| Anywhere during a feeding or stage-up moment | n/a | The otter ignores touch until the moment ends; the photo pull-down is disabled |

The Source shows the finger as an attractor that the float turns toward while still moving (16:31–16:33, 20:26–20:29). Tilt and finger forces add together.

### 2.7 Motion table

| # | Trigger | Element | Start → end | Duration | Easing / spring | Stagger | If interrupted | Reduce Motion |
|---|---|---|---|---|---|---|---|---|
| W1 | Tilt beyond dead zone | Otter position | Rest → toward the low side, within bounds | Continuous | Physics, 2.4 | n/a | A new tilt or touch just changes the force | No travel; otter stays at rest; `aim` glances left or right only |
| W2 | Moving | Lean | 0 → ±10° about `A.contact` | Continuous | Spring 0.45 / 0.70 | Lags velocity | Continuous | 0° |
| W3 | `|v|` above threshold | Wake ring | 0.12W → 0.45W, opacity 0.45 → 0 | 1400 | Ease-out | Interval 120–500 ms | Existing rings finish | None |
| W4 | Hard edge hit | Squash | 1.0 → 0.95/1.03 → 1.0 | 90 hold + spring | `Motion.squash` | n/a | A new hit restarts the squash from its current value | None |
| W5 | Hard edge hit | Splash | 5 droplets from the contact point on the wall side, up 0.04H, then falling | 450 | Ballistic, gravity 0.4 H/s² | 20 ms between droplets | Finish | None |
| W6 | Tap on otter | Rive `tap` | Existing reactions | Rig (about 2 s) | Rig | n/a | A second tap during a reaction is ignored | Crossfade to the same mood still, 200 ms |
| W7 | Guide drag | Position | Toward the finger's x | About 1200 to arrive | Spring k 6 + drag | n/a | Retargets in flight (Source 20:26–20:29) | No travel; gaze follows the finger |
| W8 | 12 s idle away from rest | Position | Current → rest | About 4000 | Spring k 1.2 | n/a | Any input cancels it | n/a |
| W9 | App to background, or Reduce Motion turned on | Physics | Freeze, then snap to rest without animation on return | Immediate | n/a | n/a | n/a | Motion updates stopped |

---

## 3. Check-in to feeding

### 3.1 Emotional intent

"I showed up, and it mattered right away." The photo you just took becomes a meal that your otter catches. Your progress moves only when it's real, so the app never says something it might have to take back. The partner who's behind should feel invited, not judged.

**Two things in the current build that this fixes:**

1. `FeedingFlight` flies to a fixed point that doesn't follow the otter. The `eat` reaction fires later, when the upload completes (`Store.uploadEnded` → `trigger("eat")`). On a slow network these play as two disconnected moments, seconds apart.
2. Nothing stops a retry or relaunch from celebrating the same check-in twice.

### 3.2 Model: one ledger entry per check-in

**Proposed for Raft.** Every capture already has a persistent ID: `Store.submit` writes the file `user_pair_<id>.json`. Add a `CelebrationLedger` in the App Group, keyed by that ID and kept for 48 h:

| State | Entered when | What plays |
|---|---|---|
| `captured` | `submit()` writes the file | Nothing yet |
| `fed` | Flight and catch finish (3.4, F9) | The fish flight and eating, **once**. Only if the client predicts the workout counts, i.e. this member hasn't counted one today in their own time zone. |
| `credited` | The server receipt arrives with `counted == true` (parse the ID from `key` in `uploadEnded`) | Ring and fish counter advance, **once** |
| `extra` | The client predicts "already counted today", or the receipt has `counted == false` | Photo-to-Feed flight (3.5); no fish |
| `failed` | Upload error that won't be retried (4xx other than 401/408/429) | Pending segment fades out; "Couldn't upload. Tap to retry." |

**Rules:**

- `trigger("eat")` from `uploadEnded` no longer plays eating by itself. If the ledger already says `fed`, it only advances to `credited`.
- If the app relaunches while an entry is `fed` but not `credited`, the ring shows the pending segment (3.3) and nothing replays.
- If the server disagrees with the prediction (`counted == false` after an optimistic feed), nothing is undone on screen. The fish counter and rings simply reflect the server's numbers on the next refresh.
- A Realtime echo of your own check-in never triggers `partnerArrived`.

### 3.3 Honest pending progress

While an entry is `fed` but not yet `credited`, your ring shows the **next segment as a dotted arc** (`lineWidth` 4, dash 2–4, at 40% opacity) with a 10 pt `icloud.and.arrow.up` glyph under the ring. The count label doesn't change until credit arrives.

If the upload is still pending after the feeding moment ends, the existing "1 waiting to upload" chip appears under the subline. This is **Proposed for Raft**. The Source reference shows the same order: the counter animates only after the vessel arrives (07:03, values 254 → 350 ml). Raft shows the credit last, and only when it's true.

### 3.4 Beats

Times are from the shutter tap (T0). The flight target is **live**: it's recomputed every frame as `A.paws` through the otter's current transform (2.2).

| # | Time (ms) | Element | Start → end | Duration | Easing / spring | Stagger | If interrupted | Reduce Motion |
|---|---|---|---|---|---|---|---|---|
| F0 | 0 | Shutter | Light haptic; white flash, opacity 0 → 0.6 → 0 | 120 | Linear in and out | n/a | n/a | Haptic only |
| F1 | 120 | Camera cover | Fades out while the captured photo stays, as a polaroid at (0.50, 0.42), width 0.56W, −4° | 250 | `Motion.fade` | n/a | n/a | Cover fades; no polaroid |
| F2 | 120 | Otter physics | Glides to the rest point if away from it; touch disabled | ≤ 600 | `Motion.standard` | n/a | n/a | Already at rest |
| F3 | 420 | Polaroid | Width 0.56W → 0.22W; moves up to (0.50, 0.30) as an anticipation lift | 300 | `Motion.reward` | n/a | Backgrounding skips to F9 | n/a |
| F4 | 450 | Otter eyes | `aim` toward the polaroid's x | Rig, 100 ms blend | Rig | 30 ms after F3 | n/a | n/a |
| F5 | 600 | Otter head | Rive `Look` (head up 8 units) | Rig, about 2000 total | Rig | n/a | n/a | n/a |
| F6 | 720 | Polaroid | Flips around the y-axis, 0 → 90° | 180 | Ease-in | n/a | n/a | n/a |
| F7 | 900 | Fish | Appears edge-on, 90° → 0°, length 0.14W, coral | 160 | Ease-out | n/a | n/a | n/a |
| F8 | 1060 | Fish | Arcs from (0.50, 0.30) to the live `A.paws`. Quadratic path whose control point is 0.08H above the midpoint. Rotates along the path, nose first. Scales 1.0 → 0.7. | 500 | Ease-in-out on path progress | n/a | If the otter moves, the end point follows it | n/a |
| F8a | 1260 | Otter paws | New Rive `catch` trigger: paws rise and open (5.2) | 300 to open | Rig | 300 ms before arrival | n/a | n/a |
| F9 | 1560 | **Catch** | The last 60 ms lock the fish exactly onto `A.paws`. SwiftUI fish hidden; the rig's `Meal` layer becomes visible in the same frame. Ledger → `fed`. | 60 | Ease-out | n/a | n/a | n/a |
| F9a | 1560 | Haptic | Soft impact, intensity 0.6 | n/a | n/a | Same frame as the catch | n/a | Success haptic once |
| F9b | 1560 | Otter body | Dips 4 pt under the weight, then rebounds | About 350 | `Motion.squash` | n/a | n/a | n/a |
| F9c | 1560 | Water | Catch splash: one ring from `A.contact` (2.5 rules, width 0.10 → 0.30W) plus 4 droplets up 0.03H | 900 | Ease-out | n/a | n/a | n/a |
| F10 | 1600 | Rive `eat` | Existing `Eat` animation: 60 frames at 30 fps = 2000 ms | 2000 | Rig | n/a | Backgrounding: rig pauses, the moment completes on return without replaying | n/a |
| F10a | 1933, 2600, 3267 | Haptic ticks | Three soft taps synced to the rig's paw dips at frames 10, 30 and 50 | n/a | n/a | 667 ms apart | n/a | n/a |
| F11 | 3600 | Otter | Back to the mood idle; `hunger` set to 100 | Rig blend 150 | Rig | n/a | n/a | n/a |
| F12 | max(3600, credit) | Your ring | Pending dotted segment becomes solid. Trim animates with `Motion.reward`; the count label rolls (`.contentTransition(.numericText())`). Ledger → `credited`. | 600 | `Motion.reward` | n/a | If credit arrives with the app closed, it plays on the next Cove visit, only once | Number crossfades in 200 ms; ring trim set directly |
| F12a | Same frame | Fish chip | Count rolls +1 | 400 | `Motion.standard` | 100 ms after F12 | n/a | Crossfade |
| F12b | Same frame | Haptic | Success | n/a | n/a | n/a | n/a | Already played at F9a |
| F13 | 3600 | Touch | Otter touch and photo pull-down re-enabled | n/a | n/a | n/a | n/a | n/a |

**Reduce Motion summary.** The cover fades. In the same 200 ms crossfade, the otter switches to its "happy" still with a static fish glyph at `A.paws`. One success haptic. The ring and count update by crossfade when credit arrives. The whole thing lasts about 400 ms, and nothing flies.

### 3.5 Extra photos (not counted)

The polaroid leaves F3 heading for the **Feed tab icon** at (0.375, 0.95). It shrinks to 0.06W over 450 ms on `Motion.standard`, then the Feed icon bounces with `Motion.reward`. The otter plays `Look` toward it, then the `Paws` wave. The subline reads "Saved to your feed" for 3 s. There's no fish and the ring doesn't change.

**Source** for the pattern: the cup shrinking back toward its own place in the rail with a crossfade (07:02). **Proposed for Raft:** using it as the destination for extra photos.

### 3.6 Queued check-ins

A second capture during F0–F13 is queued; at most one is held. Its flight starts 300 ms after the first F11. If two captures go up offline, only the first entry predicted to count plays the fish; the second plays the extra path.

---

## 4. Stage-up

### 4.1 Emotional intent

Pride and continuity: it's the same otter, grown, and you grew it together. The moment is staged like a reveal, but the result is spelled out in plain words so nobody misses it. Like the Source's revised leap (15:40–15:43), the otter disappears behind its world and changes pose before it returns. Here the waterline does what the bushes did.

**Source evidence that shaped the beats:**

- **Revised leap (15:40–15:43).** The foreground hides the takeoff and landing, which gives the arc depth. The limbs spread at the top. Leaves kick up at launch (seen in the frames). The vertical arc slows near the apex, and there's no elastic bounce on landing.
- **Staggered compare cards (09:17–09:18).** Panels arrive about 300 ms apart and slow on arrival. The CTA comes last, about 900–1100 ms after the start.

### 4.2 Layout of the final state

The final state is what anyone who skips sees, so it must make sense on its own:

| Element | Position | Spec |
|---|---|---|
| Scene | Full Cove habitat, dimmed with a `deep` scrim at 30% | |
| Portrait polaroid | Centre (0.50, 0.36), width 0.58W, rotated −5° | Still image of the new stage in "happy", with the pair's name on the polaroid strip; sand frame with an 8 pt border |
| Stage change row | (0.50, 0.585) | **Proposed for Raft:** a small old-stage still (0.14W), an arrow, a new-stage still (0.14W), captioned "Pup → Paddler". It makes the change readable without the motion. |
| Title | (0.50, 0.65) | "Clover is a Paddler now", 28 pt heavy rounded, `foam` |
| Subtitle | (0.50, 0.69) | "2 Together Weeks · Stage 2 of 5", 15 pt semibold, `foam` at 85% |
| Line | (0.50, 0.725) | "You two did this together.", 15 pt regular |
| Primary action | (0.05, 0.80, 0.90, 0.065) | `MainButton("See it in the album", "photo")` |
| Secondary action | (0.50, 0.89) | "Back to the cove", 15 pt bold |

### 4.3 Beats

T0 is when `apply()` sees `old.stage < pair.stage`. The moment presents over the Cove. The old stage's rig is still loaded.

| # | Time (ms) | Element | Start → end | Duration | Easing / spring | Stagger | If interrupted | Reduce Motion |
|---|---|---|---|---|---|---|---|---|
| S0 | 0 | Cove UI (panel, name block, button, tab bar) | Opacity 1 → 0 | 250 | `Motion.fade` | n/a | Any tap or swipe from here to S8: jump to S9 | Crossfade straight to the S9 layout, 300 ms |
| S0a | 0 | Otter physics | Glides to the rest point | ≤ 600 | `Motion.standard` | n/a | n/a | n/a |
| S1 | 250 | Otter | Rive `Look` up, then a crouch: `Pup.y` +6, paws together (new `crouch` pose, 5.2) | 600 | Rig | n/a | n/a | n/a |
| S2 | 850 | Otter | Rive `Dive` (existing: `Pup.y` → +88, below the waterline; the near-water overlay hides it) | 400 | Rig | n/a | n/a | n/a |
| S2a | 850 | Haptic | Existing `Tactile.sequence(true)`, events at 0, 220, 500, 850, 1250 and 1800 ms, so its strongest event lands at the breach (S5) | 1800 | n/a | n/a | n/a | One success haptic at S9 |
| S2b | 900 | Splash | 7 droplets from `A.contact`, up 0.05H, falling | 500 | Ballistic | 15 ms apart | n/a | n/a |
| S2c | 900 | Wake | 2 rings centred on `A.contact`, 0.15 → 0.60W | 1400 | Ease-out | 160 ms apart | n/a | n/a |
| S3 | 1000 | Water band | The waterline swells up 0.02H, then settles | 1200 | Ease-in-out, there and back | n/a | n/a | n/a |
| S4 | 1250 | Bubbles | 6 bubbles rise from `A.contact` 0.12H and fade | 900 each | Ease-out | 90 ms apart | n/a | n/a |
| S4a | 1400 | Rig swap | Load `otter-<newStage>` (hidden underwater); set new-stage inputs | n/a | n/a | n/a | n/a | n/a |
| S5 | 2050 | New otter | Rises from below the waterline to 0.06H above rest (breach), then settles to rest | 600 | `Motion.settle` | n/a | n/a | n/a |
| S5a | 2050 | Rive | New `emerge` trigger: breach pose with arms spread at the top. **Source:** the spread at the apex in 15:40–15:41. | Rig, about 600 | Rig | n/a | n/a | n/a |
| S5b | 2100 | Splash | 9 droplets up 0.07H; 2 wake rings | 600 | Ballistic / ease-out | 15 ms / 160 ms | n/a | n/a |
| S6 | 2650 | Otter | `holdPaws` then `Celebrating` (existing), so it holds paws with its reflection | Rig, about 1000 | Rig | n/a | n/a | n/a |
| S7 | 3250 | Portrait | White flash at 0.35 opacity, 120 ms. A polaroid prints from the otter's frame (scale 0.6, at the otter) and flies to (0.50, 0.36), width 0.58W, −5°. The scrim rises to 30%. | 500 | `Motion.reward` | n/a | n/a | n/a |
| S8 | 3600 | Title | Opacity 0 → 1, rises 12 pt | 300 | `Motion.standard` | n/a | n/a | n/a |
| S8a | 3750 | Subtitle | Same | 300 | Same | +150 ms | n/a | n/a |
| S8b | 3900 | Stage row and line | Same | 300 | Same | +150 ms | n/a | n/a |
| S8c | 4150 | Actions | Opacity 0 → 1, scale 0.96 → 1 | 300 | `Motion.reward` | +250 ms, last (Source: CTA last, 09:18) | n/a | n/a |
| S9 | About 4450 | Final state | Everything in 4.2 is visible; the ledger marks the stage as seen | n/a | n/a | n/a | n/a | Reached directly |

### 4.4 Dismissing early, and leaving

- **First tap or swipe down before S9:** skip to the S9 layout in 250 ms (`Motion.snappy`). The new rig is loaded right away and the portrait appears in place. Actions don't respond until S9 is visible, so the skip tap can't accidentally press a button.
- **Swipe down or "Back to the cove" at S9:** return to the Cove (S0 reversed, 250 ms). The new-stage otter is at rest. For 24 h the subline reads "New portrait in the album", and the Album tab shows a dot until it's opened.
- **"See it in the album":** go to the Album tab with the new portrait first in the grid. The portrait scales 1.04 → 1.0 with `Motion.reward` as it appears.
- **App backgrounded mid-moment:** on return, show S9. Don't replay.
- **Plays once per device**, per pair and stage, via the ledger. The partner's device plays its own copy when it sees the new stage.

### 4.5 Reduce Motion version

Cove → S9 layout in one 300 ms crossfade, with one success haptic. The **stage change row** (old still → arrow → new still) carries the "it grew" story without any motion. All the copy and actions are the same as the full version.

---

## 5. Mapping to the code

### 5.1 SwiftUI changes

| Area | File / view | Change |
|---|---|---|
| Tokens | `Design.swift` | Add `Motion` (0.4) and `Layout` (the normalized positions in 1.2). Replace inline springs. Move the partner ring colour `0xd87558` into the palette. |
| Scene layers | `Design.swift` → `WaterScene` | Split into `SkyAndFarWater` (the existing Canvas without kelp tilt), `NearWater` (glints, drawn above the otter's reflection and below the UI) and `ForegroundKelp`. Move the sun or moon (1.2). |
| Physics | New `OtterPhysics` (`@Observable`), replacing the private `Tilt` | Device-motion attitude, baseline re-levelling, dead zone, forces, drag, walls, squash, lean, coming home, guide target. Stepped from `TimelineView(.animation)` at display rate. Paused when inactive or with Reduce Motion. Exposes `transform(anchor:) -> CGPoint`. |
| Water contact | New `OtterInWater` view wrapping `Companion` | Draws the reflection, contact shadow, `Companion`, near-water mask overlay and foam, all positioned through `OtterPhysics`. Replaces the fixed `.position(x: 0.50, y: 0.49)` in `Cove`. |
| Wake | New `WakeField` | World-anchored rings with the rules in 2.5; fed by `OtterPhysics` |
| Gestures | `Cove.swift` | Decide by start region (2.6). The otter's tap and guide replace `Companion`'s internal `DragGesture`. The pull-down only starts in the sky or panel. |
| Cove layout | `Cove.swift` | Single name and subline block. Waiting halo instead of scale pulse. Dotted pending segment on `Ring` (a new `pending: Bool` parameter on `Ring`). |
| Feeding | `Moments.swift` → `FeedingFlight` | Rebuild per 3.4 with a live target closure `() -> CGPoint` from `OtterPhysics.transform(A.paws)`. Add the catch splash. Add the extra-photo path to the Feed tab. |
| Feeding events | `Store.swift` | Add `CelebrationLedger` (App Group, 48 h). Parse the ID from the queue `key` in `uploadEnded`. `trigger("eat")` becomes "credit if already fed". Predict counted versus extra at `submit()`. |
| Stage-up | `StageMoment.swift` | Rebuild per 4.3. Skip handling. Final layout with the stage change row. Seen flag in the ledger. |
| Haptics | `Design.swift` → `Tactile` | Keep `sequence(true)` and start it at S2. Add `eatTicks()` at 1933, 2600 and 3267 ms. |
| Reduce Motion | All of the above | Each row's Reduce Motion column. Listen for `accessibilityReduceMotion` changes mid-moment and jump to the end state. |

### 5.2 Rive changes (character animator)

**Existing inputs:** `hunger`, `mode`, `waitingSide`, `coat`, `eat`, `tap`, `partnerArrived`, `holdPaws`, `stageUp`, `tapVariant`, `aim`, `rock`, `idleBeat`, `idleVariant`.

| Change | Type | Purpose | Notes for the animator |
|---|---|---|---|
| `aim` becomes continuous | Number −1…1 (a 1D blend instead of three discrete states) | Eyes and head follow travel and the finger smoothly | Eyes ±2.4 units (as now), head turn ±3 units at the extremes |
| `catch` | Trigger (new) | F8a–F9: paws rise and open over 300 ms, close on the contact frame (300 ms), then hand over to `Eat` | Draw distinct poses for open and closed. Keep the paws' centre at `A.paws` when closed so the SwiftUI fish meets it exactly. |
| `Eat` (refine) | Existing trigger | Three cracks on the belly, plus a small chew on the head | Keep the paw dips at frames 10, 30 and 50; the haptics are synced to them |
| `crouch` | New pose within `stageUp` | S1: anticipation before the dive | Paws together, head down 4, body down 6 |
| `emerge` | Trigger (new) | S5a: breach | Arms spread at the top, then fold; inspired by the spread-limb apex in 15:40–15:41. Hold the readable silhouette for at least 120 ms. |
| `swim` | Number 0…1 (new, optional for v1) | Tail flick and visible paddling while moving | Driven by `|v| / 0.39`. Mostly below the waterline, so a tail flick at `A.tail` is enough. |
| Lean, position, depth scale | None (handled in SwiftUI) | Keeps the rig simple and the anchors exact | The rig must not translate the whole `Pup` group, except in `Float`, `Dive` and `Emerge`, where vertical translation is intended |

**Art direction for every new pose (from the revised-leap Source):** change the silhouette, not just the position. The first build looked stiff because the arms swung as rigid pieces while the torso kept its outline (08:38). The revised build reads as alive because the limbs change from hanging to spread before the descent (15:40–15:43).

---

## 6. Acceptance criteria (check on an iPhone)

Test on an iPhone 15 or 16 in light mode, dark mode, and with Reduce Motion on.

**Cove at rest**

- [ ] With the phone level and untouched for 10 s, the otter's contact point stays within 1% W of (0.50, 0.575). Only the rig's bob and the ambient water move.
- [ ] Nothing in the header, panel, name block, button or tab bar moves when you tilt the phone or touch the water.
- [ ] Across times of day, the sun or moon never overlaps the progress panel.
- [ ] The otter's lower belly is visibly in the water: tinted below the waterline, a foam line at the surface, a reflection below. With the device still, it rises and falls through the surface.
- [ ] Both counts and the camera button can be read in under a second at arm's length. Ask someone new to try it.

**Otter in the water**

- [ ] Tilting less than 3° doesn't move the otter. Holding 15° moves it steadily toward the low side, reaching x ≥ 0.70 within 2 s, with no jitter.
- [ ] Lean never exceeds 10° and always pivots at the waterline: the foam line stays on the surface while the otter leans.
- [ ] **The wake stays behind the otter.** Record the screen while swinging the otter left then right. In every frame, new rings appear on the trailing side, and rings already emitted stay where they were dropped.
- [ ] No wake rings appear while the otter is still.
- [ ] A hard hit against a bound shows one squash and one wobble, then settles. The tail never leaves the screen.
- [ ] The otter is back at rest within 16 s of idling after you stop touching or tilting.
- [ ] A downward swipe starting on the otter or the water never opens the partner photo. One starting in the sky or panel always does.
- [ ] A tap on the otter plays a reaction. A drag on the water guides the otter toward your finger.

**Check-in to feeding**

- [ ] **The fish meets the paws while the otter is drifting.** Tilt the phone during the flight so the otter is moving at catch time. In a screen recording stepped frame by frame, the fish's centre is within 4 pt of the closed paws in the catch frame, and the `Meal` layer appears in that same frame.
- [ ] The first eat haptic lands together with the first visible paw dip, within one frame.
- [ ] On a slow or offline connection, the ring shows the dotted pending segment and the count doesn't change. When the upload succeeds, the ring solidifies once and no second eating animation plays.
- [ ] Kill the app after the catch but before the upload finishes, then relaunch. No eating replay. The ring shows pending, then credits once.
- [ ] Force a retry (airplane mode, capture, back online, wait for the retry). Exactly one celebration and one count increase.
- [ ] A second photo on the same day flies to the Feed tab, plays no fish and leaves the ring unchanged.
- [ ] Reduce Motion: no flight; a crossfade to the happy still with a fish; one haptic; correct final numbers.

**Stage-up**

- [ ] The full sequence plays once on each device, and never again after relaunch.
- [ ] Tapping at any beat before the final state jumps to it within 250 ms. No button activates from that tap.
- [ ] **With Reduce Motion, the stage-up remains understandable.** Someone who has never seen the app can say, without help, what changed (from the stage row: "Pup → Paddler") and what to do next (from the album button).
- [ ] After closing, the Cove shows the new stage at rest, the subline mentions the new portrait, and the Album tab has a dot.
- [ ] The strongest haptic lands at the breach, within 100 ms.
- [ ] The portrait in the Album matches the polaroid shown in the moment.

**General**

- [ ] With the app backgrounded mid-moment and reopened, every moment resumes at its end state. Nothing replays and nothing gets stuck.
- [ ] Copy is never shaming. In every state screen, read the subline aloud and check it sounds hopeful or neutral.

---

## 7. Implementation plan for Codex

Work through the steps below **in order**, in a single run. Finish, build and commit each step before starting the next. Smaller, verified steps give much better results than implementing the whole spec in one pass.

### 7.1 Ground rules

- Work on a new branch: `design/motion-spec`. Never push to `main`.
- Do not change the backend (`supabase/`, `web/`, `Dev/`), the game rules or the analytics. This is a design and motion change only.
- Keep the existing behaviour that this spec doesn't mention: onboarding, Feed, Album, Settings, paywall, widgets.
- Every new animation must honour `accessibilityReduceMotion`, using the Reduce Motion column of its table.
- Where this spec says **Proposed for Raft**, use the starting value given. Don't invent different numbers.
- When something is ambiguous or doesn't fit the existing code, choose the option closest to the spec's intent, keep going, and record the decision in `docs/design/implementation-notes.md` (create it): what was unclear, what you chose and why.
- After every step:
  1. Build: `xcodebuild -scheme Raft -destination 'platform=iOS Simulator,name=iPhone 16e' build`
  2. Run the existing tests (the `xcodebuild … test` command in the README). Fix anything you broke before moving on.
  3. Take simulator screenshots of the screens you changed and save them to `docs/design/screens/step-N-*.png`.
  4. Commit with a message naming the step, e.g. `Step 2: Cove layout and otter in the water`.
- If a step is truly blocked, record why in `implementation-notes.md`, commit what works, and continue with the next step that doesn't depend on it.

### 7.2 Steps

**Step 1: Tokens.** Section 0.4 and the Tokens row of 5.1.
- Add `enum Motion` and `enum Layout` to `Design.swift`.
- Replace the inline springs in `Squish`, `Cove`, `Moments` and `StageMoment` with the tokens.
- Move the partner ring colour into the palette.
- No visible behaviour change except spring feel.

**Step 2: Cove at rest and otter in the water.** Sections 1, 2, 2.6, and the Scene layers, Physics, Water contact, Wake, Gestures and Cove layout rows of 5.1.
- Build `OtterPhysics`, `OtterInWater` and `WakeField`.
- Rework `Cove` to the layout in 1.2 and the state variants in 1.4.
- Implement the gesture arbitration in 2.6.
- Add unit tests for `OtterPhysics`:
  - The dead zone produces no movement.
  - Position stays inside the bounds under maximum tilt.
  - Lean never exceeds 10°.
  - Wake rings are only emitted above 0.04 W/s, and their origin is behind the direction of travel.
  - The otter returns to rest after 12 s idle.
  - `transform(anchor:)` maps `A.contact` to `p`.
- In the simulator (no motion sensor), the finger guide in 2.6 is the way to test movement.

**Step 3: Check-in to feeding.** Sections 3.1–3.6, plus the Feeding, Feeding events and Haptics rows of 5.1.
- Rebuild `FeedingFlight` with the live paw target.
- Add `CelebrationLedger` and the dotted pending segment on `Ring`.
- Change `Store.submit` and `Store.uploadEnded` so each check-in ID celebrates once.
- Add the extra-photo path to the Feed tab.
- Add unit tests for `CelebrationLedger`:
  - `captured → fed → credited` plays eating once and credit once.
  - A duplicate `uploadEnded` for the same ID does nothing.
  - A relaunch with a `fed` entry doesn't replay.
  - A `counted == false` receipt goes to `extra`.
  - Entries expire after 48 h.

**Step 4: Stage-up.** Section 4 and the Stage-up row of 5.1.
- Rebuild `StageMoment` with the beats in 4.3, the final layout in 4.2, skip and dismiss handling in 4.4, and the Reduce Motion version in 4.5.
- Store the seen flag in the ledger.
- Add a debug-only way to trigger a stage-up in the simulator (e.g. a hidden Settings row in DEBUG builds) so it can be reviewed.

**Step 5: Rive inputs (placeholder poses).** Section 5.2.
- In `Art/export.py`, add the new inputs (`catch`, `emerge`, `swim`), the `crouch` pose and the continuous `aim` blend, with simple placeholder animations built the same way as the existing ones.
- Regenerate `App/Resources/otter-1.riv` and `otter-2.riv`, plus the stills if their export changes.
- Make sure every input that Steps 2–4 fire exists in the rig.
- Note in `implementation-notes.md` that these poses are placeholders for a character animator.
- If the Rive CLI isn't available, skip regeneration, keep the SwiftUI side calling the inputs (calls to missing inputs must be harmless), and record that in the notes.

**Step 6: Self-check and pull request.**
- Go through section 6. For each item that can be checked in the simulator, check it and mark it in `implementation-notes.md` as passed, failed (with what you saw), or "needs a real iPhone" (tilt, haptics, real camera).
- Push the branch and open a pull request into `main` titled "Design and motion: Cove, otter in water, feeding, stage-up".
- In the description, list the steps completed, the screenshots, and the acceptance items still needing a device check.
