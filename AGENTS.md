# Rafe: how to change it without breaking a screen

Read this before touching any screen. It is short on purpose.

## The room

Rafe never asks which device it is on. `RafeStage` measures the window once and
every screen reads it:

```swift
@Environment(\.rafeStage) private var stage
```

| `stage` | Where |
| --- | --- |
| one page, bar at the bottom | every iPhone, an open iPhone Duo held upright, a narrow iPad window |
| one page, bar on the side | a closed iPhone Duo |
| `isBook`: two pages, bar on the side | an open iPhone Duo, iPad (an iPad mini on its side) |

There is one app and one line of branches. No Duo branch, no iPad copy of a screen.

## Making or changing a screen

1. **Build the phone screen first.** It must work alone, at any width.
2. **Then ask what she would have scrolled or tapped for.** That is the second page:

   ```swift
   RafeBookSpread(besideRail: true) {          // true only for the three tabs
       ScrollView {
           VStack {
               summary
               if !stage.isBook { details }    // on one page nothing goes missing
           }
       }
   } second: {
       ScrollView { VStack { details } }
   }
   .background(…)                              // outside, so it reaches every edge
   ```

3. **A screen with nothing for a second page** gets `.rafeCenteredContent()` and stays in
   the middle. That is always fine, and it is what happens if you do nothing.

Rules that keep it whole:

- Nothing may exist only on the second page.
- Nothing crosses the fold. `RafeBookSpread` splits on it; don't draw your own HStack of pages.
- The first page must stay the same view when `isBook` changes. Folding in the middle of
  typing must lose nothing, so keep what she is doing in `@State` of the parent.
- Sheets: `.rafePageSheet` or `.rafeSheet`, never `.sheet`. A sheet is always one page:
  with two pages it asks for the second one and takes its width (`stage.sheetPageWidth`), so it
  never lies across the fold. The system still decides where it lands. Never rely on the place,
  and design its content for 335 points of width.
- A half-height sheet is `.rafeHalfSheet()`, never `.medium`: half of a closed Duo cuts the buttons off.
- Full-screen covers: `.rafeBookContent()` on the outside if the page uses `RafeBookSpread`,
  `.rafeCenteredContent()` if not.
- Something that covers the phone but should leave her day in view (water, history):
  `.rafeOverSecondPage()`.
- The color behind a second page of a tab gets `.rafeUnderTheRail()`, so it reaches the far edge
  behind the side bar instead of ending in a line beside it.
- A page that isn't a scroll view must fit 640 points, the closed Duo's height. If it might not,
  let the question scroll and pin the button, like `OnboardingStepPage`.
- Bottom padding for the floating bar: `stage.bottomClearance(160)`. Top of a page:
  add `stage.topClearance` (the Duo has no top inset).
- Never read `UIScreen`, the device model, the orientation or the size class.
- System calls from iOS 27 on live in `DesignSystem/Stage/RafeStageSystem.swift` only.
- Cameras follow `RafeCameraRotation`.
- Tap targets at least 44 points. Respect Reduce Motion. English only in the interface.

`./ci/rules.sh` checks most of these in a second, without a Mac.

## Every update

1. Branch from the newest version (`1.0.9` → `1.0.10`), set `MARKETING_VERSION` on every target.
2. New screen, or a screen that moved? Add it to `RafeRehearsal.Screen` and to `SCREENS` in
   `ci/screens.sh`, so it gets photographed.
3. Put `[check]` in the commit message and push the version branch. GitHub Actions compiles,
   tests, and photographs every screen on an iPhone, a closed and an open iPhone Duo and an iPad,
   upright and on its side. `[check duo]` (open), `[check closed]`, `[check ipad]` or
   `[check phone]` runs only that one; `[check tests]` runs the unit tests without any screen.
   The pictures are in the run's `screens` artifact. **Look at them.** The run's log also says in
   words what each picture shows, which room Rafe measured, and marks anything written
   `ON THE FOLD`, a page that is `TOO TALL` or a sheet that is `TOO WIDE`; it names the line if Rafe stopped. Words are not design: they don't replace
   looking. A push without `[check]` runs nothing. (The same check can be started by hand in Codemagic.)
4. Then TestFlight: **Rafe iOS Release** in Codemagic, or a push whose message has `[testflight]`
   (`.github/workflows/rafe-testflight.yml`, only while the repo is public). Neither sends anything to
   App Review by itself. `release/<version>/app-store.json` holds the page.
5. The App Store page and App Review, without a Mac: a push whose message has `[review look]` (only reads),
   `[review page]` (fills in the page, sends nothing) or `[review send]` (sends it, only when Mustafa asks).
   `[review plans]` sends the subscription plans in `"send_plans"` on their own, also only when he asks.
   `"links"` in it holds the support, privacy and marketing addresses (the site of all his apps,
   `mnapp.pages.dev/rafe/…`, Arabic under `/ar`); the same two are in `RafeLegal.swift`.
   `"build"` in `app-store.json` names the build to send (`.github/workflows/rafe-review.yml`).
6. Store pictures for the Duo and iPad are made from those same captures:
   `python3 release/store-shots/build.py <captures> <version>`.

## If the two pages ever break

Turn on the PostHog flag `book-layout-off` for everyone. From their next opening the whole app is
on one page, with no App Store update. It wears off three days after the flag is turned off.

## Xcode

Pinned in `codemagic.yaml` and in both files in `.github/workflows` that use a Mac, always the same number. Moving to a new one is a change of its own: raise the number, run the
screens check, look at the pictures, then merge.

## Once and for all

- An app that has shipped on iPad can never drop it. The 13-inch iPad pictures are required.
- From April 2027 Apple requires iPhone Duo pictures for apps built with the iOS 27.1 SDK or later.
- Never open or print `RafeWomen/ENCRYPTED_KEYS.plist`. No keys in the repo.
- The Gemini key is a build secret (`GEMINI_API_KEY`). `release/gemini_key.py` tries it and puts it in
  the app during the build. Without a working key every meal silently becomes an offline estimate.
- Nothing goes to `main`, and nothing is sent to Apple, unless Mustafa asks.
