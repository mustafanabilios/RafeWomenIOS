# Screenshot A/B test (product page optimization)

Three screenshot sets against the current App Store page. Each set tests one
idea about what makes a visitor tap Get.

| Treatment | Idea | First screenshot | Ground |
|---|---|---|---|
| A · Quick logging | Lead with how fast logging is, as the top calorie apps do (Cal AI, MyFitnessPal, Lose It!) | "Type it. Snap it. Rafe counts it." | Night |
| B · Kind by design | Lead with how Rafe feels; no competitor owns "calm" | "Lose weight. Not yourself." | Dawn |
| C · Every season | Lead with the niche: pregnancy, breastfeeding, cycle | "Made for every season of you." | Petal |

All three carry the same six features in a different order, so the test
measures the story, not the feature list. Eyebrows hold search words
(AI calorie counter, calorie tracker for women, food diary), which Apple reads
from screenshots. Every phone shows a real capture of the app (TestFlight,
9 Dec 2026). No ratings, awards or claims the app can't back.

## Files

- `test.json`: test name, traffic (75%, Apple's maximum with three treatments:
  25% each, the original keeps 25% plus everyone outside the test), locales, treatments.
- `A-quick-logging/`, `B-kind-by-design/`, `C-every-season/`: 6 screenshots each,
  1320 × 2868 (6.9-inch iPhone), uploaded in file-name order.
- Source: `marketing/launch-campaign/source/store.py` on the
  `marketing/launch-campaign` branch. Put real captures in
  `store-screens/raw/<shot>.png`, run `python3 store.py --prep`, copy the
  output folders here.

## Run it (Codemagic, from the phone)

Start a build of **Rafe Screenshot A/B Test** on `main`. Every run does the
next step and stops:

1. Creates the test, uploads 18 screenshots, sends it to App Review. If
   App Review is still busy with another submission (version 1.0.1), it says
   so; run it again once that review is done.
2. While Apple reviews it: reports and stops.
3. After approval: starts the test.
4. After that: reports and stops.

Results: App Store Connect > Analytics > Acquisition > Product Pages. Give it
at least 2 weeks, or until a treatment shows a clear lead, then apply the
winner from Product Page Optimization in App Store Connect.

`"locales": "all"` in `test.json` puts every App Store language in the test
(same English screenshots everywhere, more traffic, longer upload).
