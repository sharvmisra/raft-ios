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
