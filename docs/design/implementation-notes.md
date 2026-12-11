# Motion implementation notes

## Step 1 · Tokens

The press and gaze-return springs use the standard token. Portrait and partner-photo arrivals use the reward token. The existing tide rings use a timed fade with a stagger, so their timing remains independent of the spring tokens. Button presses keep their footprint under Reduce Motion.

The iPhone 16e build and all five existing tests passed. The paired Cove and first-workout captures are in `screens/step-1-*.png`.

## Step 2 · Cove and water

The framing uses the whole screen behind the tab bar. The shared transform accounts for the 420 × 400 artboard being aspect-fitted inside a square. The reflection uses the bundled pose still, so it does not require a second running Rive state machine. The contact mask and foam stay at the water surface. The smaller depth interval gets a narrower soft wall to leave the specified rest point neutral.

The motion table starts the home spring **after** twelve idle seconds and allows about four seconds to settle. The acceptance checklist also says “back at rest” at twelve seconds. The implementation follows the motion table and tests the delay and settlement separately. Signed dead zones subtract the threshold from the magnitude in either direction. The guide, speed, wake spacing and anchor tests use the same integrator as Core Motion.

Simulator inspection exposed a pre-existing still-image issue: SwiftUI’s named asset lookup logged an error for the loose PNGs even though the unit test could load them with UIKit. The Cove mask, reduced-motion character, Album and stage portrait now use that same successful bundle lookup. It restores the art and allows the water tint to follow its alpha.

Build and eight tests passed on the iPhone 16e simulator. The final paired-Cove screenshot shows the translucent submerged belly, foam line, and mirrored head below the water. Both step screenshots come from the normal onboarding and check-in flows.

## Step 3 · Check-in and feeding

The receipt and the visual catch are independent events. The App Group ledger records both against the upload UUID, so an early receipt waits for the end of eating and a late receipt can credit the next visible Cove. Leaving during a flight consumes the catch. Relaunch recovery treats a saved capture as fed, since replaying an uncertain catch would risk celebrating twice. Entries expire after 48 hours. Only the server snapshot supplies the final fish and workout totals.

The last 60 ms of the flight sample the transformed paw position directly. A slow camera callback leaves a full readable polaroid sequence after the image is ready. Extra photos reserve the existing Feed tab as their destination. A permanent upload failure remains available for manual retry, while transient failures keep their existing retry schedule.

The iPhone 16e build and ten tests passed. The simulator captures show the shutter transition, the dotted pending ring, and the paired Cove after a retry. The unit tests exercise a moving target throughout the final 60 ms and reopen the ledger before crediting.

## Step 4 · Stage-up

Stage history lives alongside the workout ledger under a separate App Group key. It keeps the old and new stage, whether presentation began, when the final layout appeared, dismissal, and Album unread state. A started but undismissed ceremony reopens at the final layout. A dismissed stage stays dismissed after the workout ledger expires.

The existing two rigs and portrait families supply the art for the species’ five named stages. The compare row identifies both stages in words. Settings → Preview stage-up is available only in a debug simulator build. It uses a separate presentation record so a preview can be repeated without changing the pair’s server progress or suppressing a future earned stage. The haptic pattern starts at the dive; its strongest transient is scheduled 50 ms after the visual breach.

The server can keep awarding numbered stages after Elder. For those portraits the row shows the actual stage numbers and the subtitle omits the denominator, avoiding “Stage 6 of 5” while preserving the server’s stage.

The final iPhone 16e build and eleven tests passed. The stage action test waits until the reveal has actually enabled the controls, opens Album, and verifies Paddler appears first. Screenshots show the underwater transition, final compare row, and matching Album portrait.

## Step 5 · Rive placeholder poses

Both runtime rigs were regenerated from the editable vector source and the public Rive schema. Catch, Crouch and Emerge are **placeholder poses for a character animator**. Each paw now has its own pivot. Catch closes around the existing Meal at artboard (198, 224); Eat begins with Meal visible and cracks on frames 10, 30 and 50. Crouch includes the look up before the head and body lower. Emerge holds its spread silhouette for five frames at 30 fps. Two numeric blend layers drive continuous gaze and the tail paddle.

The neutral drawing and both stage silhouettes retain their original geometry. A canvas runtime comparison of the previous and regenerated files found identical neutral alpha bounds for both stages. The still portraits retain their existing exports. Both files loaded offline in the canvas runtime and reported transitions through Catch, Eat, Crouch, Dive and Emerge; the iOS runtime test independently checks all eighteen input names and types.

The iPhone 16e build and twelve tests passed. The simulator screenshots capture the caught Meal in the paws during an offline check-in and the stage transition with the regenerated rigs.
