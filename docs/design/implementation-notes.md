# Motion implementation notes

## Step 1 · Tokens

The press and gaze-return springs use the standard token. Portrait and partner-photo arrivals use the reward token. The existing tide rings use a timed fade with a stagger, so their timing remains independent of the spring tokens. Button presses keep their footprint under Reduce Motion.

The iPhone 16e build and all five existing tests passed. The paired Cove and first-workout captures are in `screens/step-1-*.png`.

## Step 2 · Cove and water

The framing uses the whole screen behind the tab bar. The shared transform accounts for the 420 × 400 artboard being aspect-fitted inside a square. The reflection uses the bundled pose still, so it does not require a second running Rive state machine. The contact mask and foam stay at the water surface. The smaller depth interval gets a narrower soft wall to leave the specified rest point neutral.

The motion table starts the home spring **after** twelve idle seconds and allows about four seconds to settle. The acceptance checklist also says “back at rest” at twelve seconds. The implementation follows the motion table and tests the delay and settlement separately. Signed dead zones subtract the threshold from the magnitude in either direction. The guide, speed, wake spacing and anchor tests use the same integrator as Core Motion.

In the simulator, SwiftUI’s named asset lookup failed for the loose PNGs. The unit test successfully loaded the same files with UIKit. The Cove mask, reduced-motion character, Album and stage portrait now use that same successful bundle lookup. It restores the art and allows the water tint to follow its alpha.

Build and eight tests passed on the iPhone 16e simulator. The final paired-Cove screenshot shows the translucent submerged belly, foam line, and mirrored head below the water. Both step screenshots come from the normal onboarding and check-in flows.

## Step 3 · Check-in and feeding

The receipt and the visual catch are independent events. The App Group ledger records both against the upload UUID, so an early receipt waits for the end of eating and a late receipt can credit the next visible Cove. Leaving during a flight consumes the catch. Relaunch recovery treats a saved capture as fed, since replaying an uncertain catch would risk celebrating twice. Entries expire after 48 hours. Only the server snapshot supplies the final fish and workout totals.

The last 60 ms of the flight sample the transformed paw position directly. A slow camera callback leaves a full readable polaroid sequence after the image is ready. Extra photos reserve the existing Feed tab as their destination. A permanent upload failure remains available for manual retry, while transient failures keep their existing retry schedule.

The iPhone 16e build and ten tests passed. The simulator captures show the shutter transition, the dotted pending ring, and the paired Cove after a retry. The unit tests exercise a moving target throughout the final 60 ms and reopen the ledger before crediting.

## Step 4 · Stage-up

Stage history lives alongside the workout ledger under a separate App Group key. It keeps the old and new stage, whether presentation began, when the final layout appeared, dismissal, and Album unread state. A started but undismissed ceremony reopens at the final layout. A dismissed stage stays dismissed after the workout ledger expires.

The existing two rigs and portrait families supply the art for the species’ five named stages. The compare row identifies both stages in words. Settings → Preview stage-up is available only in a debug simulator build. It uses a separate presentation record so a preview can be repeated without changing the pair’s server progress or suppressing a future earned stage. The haptic pattern starts at the dive. Its strongest transient is scheduled 50 ms after the visual breach.

The server can keep awarding numbered stages after Elder. For those portraits the row shows the actual stage numbers and the subtitle omits the denominator, avoiding “Stage 6 of 5” while preserving the server’s stage.

The final iPhone 16e build and eleven tests passed. The stage action test waits until the reveal has actually enabled the controls, opens Album, and verifies Paddler appears first. Screenshots show the underwater transition, final compare row, and matching Album portrait.

## Step 5 · Rive placeholder poses

Both runtime rigs were regenerated from the editable vector source and the public Rive schema. Catch, Crouch and Emerge are **placeholder poses for a character animator**. Each paw now has its own pivot. Catch closes around the existing Meal at artboard (198, 224). Eat begins with Meal visible and cracks on frames 10, 30 and 50. Crouch includes the look up before the head and body lower. Emerge holds its spread silhouette for five frames at 30 fps. Two numeric blend layers drive continuous gaze and the tail paddle.

The neutral drawing and both stage silhouettes retain their original geometry. A canvas runtime comparison of the previous and regenerated files found identical neutral alpha bounds for both stages. The still portraits retain their existing exports. Both files loaded offline in the canvas runtime and reported transitions through Catch, Eat, Crouch, Dive and Emerge. The iOS runtime test independently checks all eighteen input names and types.

The iPhone 16e build and twelve tests passed. The simulator screenshots capture the caught Meal in the paws during an offline check-in and the stage transition with the regenerated rigs.

## Step 6 · Acceptance review

Tests use the iPhone 16e simulator, the normal camera and Cove entry points, and the existing loopback service with real upload files, retries and receipts. Hardware senses and first-time comprehension require separate observation. The unit tests step the production integrator at 60 Hz. Screenshots illustrate individual states. Timing claims below identify their other evidence.

### Cove at rest

| Section 6 check | Result | Evidence |
| --- | --- | --- |
| Ten seconds level | Passed in simulator | After ten seconds inside the dead zone the contact point remains exactly at (0.50, 0.575). |
| Fixed HUD under movement | Passed in simulator | The guided-Cove recording keeps the header, panel, name, button and tabs fixed. The gesture test also compares the camera button’s frame before and after the guide. |
| Sun or moon clears the panel | Passed | Both lighting paths draw the body at the same (0.18, 0.30) location. The panel ends at 0.22H. |
| Belly, foam and reflection | Passed in simulator | The Cove screenshots show all three. The live character bobs through a surface held at the contact height. |
| Read both counts and camera within one second at arm’s length | Needs a real iPhone | A first-time reader and physical viewing distance are needed to time this. |

### Otter in the water

| Section 6 check | Result | Evidence |
| --- | --- | --- |
| Sub-3° dead zone and 15° travel within two seconds | Failed for the literal hard bound. Needs a real iPhone for sensor feel | At 2.9° the model stayed still. At 15° the specified forces reached x = 0.7219 after two seconds, inside the soft wall that begins at 0.70. The hard clamp is 0.74. Kept the section 2.4 starting values. |
| Lean limit and pivot | Passed in simulator | Maximum positive and negative tilt preserve the contact transform and cap lean at 10°. |
| Trailing, stationary wakes on reversal | Passed in simulator | The test follows each emitted ring by ID over reversed travel and checks its world position every tick. The guide recording shows the otter moving past the emitted foam. |
| No wakes at rest | Passed in simulator | No ring accumulated in the ten-second rest test. |
| One squash, a wobble, tail on screen | Passed in simulator | A hard impact reaches 0.95 horizontal scale, rebounds above 1 and settles within 0.001. The test checks the transformed tail against the screen edge. |
| Back at rest at twelve seconds | Failed for the literal deadline | The section 2.4 spring starts at twelve seconds. The test verifies the delay and subsequent return. See the Step 2 decision. |
| Photo gesture by start region | Passed in simulator | The test posts a real partner photo. Downward drags from the otter and water keep it closed. Drags from the sky and progress panel each open it. |
| Tap reaction and guide | Passed in simulator | The gesture test taps the otter, then holds and guides it across the Cove. The rig runtime exposes the tap trigger and variants. |

### Check-in to feeding

| Section 6 check | Result | Evidence |
| --- | --- | --- |
| Moving catch within 4 pt, Meal on the contact frame | Needs a real iPhone for tilt during capture | The simulator unit test moved the target on every sampled frame of the 60 ms lock, with zero mathematical endpoint error. The on-screen recording shows the fish reaching the character and the Meal in its paws. The Rive catch keys switch Meal visibility on frame 9. A handheld recording is needed to measure the combined renderer and sensor latency. |
| First haptic within one visible paw-dip frame | Needs a real iPhone | The first tap is scheduled 333 ms into the 30 fps Eat pose, at its tenth frame. The simulator cannot measure tactile onset. |
| Offline dotted progress and single credit | Passed in simulator | During the offline check-in the ring showed the cloud/dashed segment and held its count. The real upload later produced one fish. |
| Kill after catch, then relaunch offline | Passed in simulator | The UI test waits for the post-eat pending chip, terminates the process, relaunches and sees the chip again before restoring the connection. The ledger test rejects a second catch on that ID. |
| Retry produces one celebration and one count | Passed in simulator | The integration test switches the local service offline and back and verifies a single server fish. A duplicate receipt and a second credit attempt both return false in the ledger test. |
| Second same-day photo | Passed in simulator | The simulator recording shows a shrinking polaroid heading toward Feed. The UI test sees “Saved to your feed”, the same 1/3 label and a separate “Extra photo” in Feed. |
| Reduce Motion feeding | Passed in simulator for visuals and totals. Needs a real iPhone for haptics | With system Reduce Motion enabled, the same capture, extra-photo and retry tests reached their expected counts. An iOS render test samples the glyph at 150 and 300 ms, checks that every colored pixel is within the paw target, and finds an empty frame at 420 ms. It requests one success haptic for the counted photo. |

### Stage-up

| Section 6 check | Result | Evidence |
| --- | --- | --- |
| Once per device and persistence after relaunch | Passed for local persistence. Needs two real iPhones for the paired-device observation | Both complete-stage and interrupted-stage paths run in the simulator. Reopening the same defaults store preserves a dismissed stage, and registering the same pair/stage cannot reopen it. A second isolated device store still sees the same pair/stage as a first presentation. |
| Tap before final reveals the result without activating a button | Passed in simulator | The UI test taps the future Album action’s screen position during the opening beat. It stays on the final Cove overlay until a separate action. All timed beats share this skip path. Controls unlock after the 250 ms skip interval. |
| Growth is understandable with Reduce Motion | Passed for the static layout. Needs a real iPhone and first-time reviewer for comprehension | The reduced screenshot shows the two named stages, arrow, new portrait and Album action. The simulator test reads the row and follows the action. |
| Closing returns home with portrait subline and dot | Passed in simulator | The test dismisses to the Cove, reads the new-portrait subline, checks the Album tab’s unread value, opens Album and checks it clears. The dot and its accessibility value have the same condition. |
| Strongest haptic within 100 ms of breach | Needs a real iPhone | The pattern places its strongest transient at 2.10 s from the start, 50 ms after the 2.05 s breach. Device latency is unmeasured. |
| Album portrait matches reveal | Passed in simulator | The final stage screenshot and Album screenshot show the same stage-specific happy still. The new portrait is first. |

### General

| Section 6 check | Result | Evidence |
| --- | --- | --- |
| Background and reopen mid-moment | Passed in simulator | The stage test goes Home during the reveal and returns to the final state. The feeding test terminates offline after catch, relaunches with pending progress, then credits once. |
| Hopeful or neutral copy | Passed in copy review | Reviewed the normal, sleepy, hungry, waiting, resting, missed-week, extra-photo and portrait lines, including a speech rendering. A missed week says “New week, fresh start.” |

The gesture system approximates the visible otter with a padded ellipse in artboard coordinates. This keeps the hit test stable during small pose changes and leaves the surrounding sky available for the partner-photo pull.

The simulator review exposed an overly wide polaroid border and an early accessibility action during the stage reveal. The border now tracks the photo’s animated width, and the stage action is enabled only when the final layout is ready. Under Reduce Motion, the still keeps its position during a guide and only the gaze region shifts. The reduced shutter defers to the single success haptic in the section 3.4 summary. A completed background upload whose response body was lost can recover its counted flag from the same authenticated server photo after the upload file has been retired.

The final iPhone 16e build succeeded. All fourteen automated tests passed, including the reduced fish rendering test and both end-to-end UI scenarios. The light, dark and system Reduce Motion captures are in [screens](screens/). The [feeding recording](screens/step-6-feeding.mp4) covers shutter through credit, and the [guide recording](screens/step-6-wake.mp4) shows the character moving through the wake.
