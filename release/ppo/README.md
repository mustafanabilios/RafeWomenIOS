# Screenshot A/B test (product page optimization)

**Every season** (8 screenshots) against the current App Store page, 50% of
visitors: half see the current page, half see the new set.

| Slide | Headline |
|---|---|
| 1 | Lose weight. Not yourself. (the four season flowers) |
| 2 | A meal logged in seconds (photo, voice or barcode) |
| 3 | Your season changes. Rafe changes too. (season picker) |
| 4 | Over your goal? A coral heart. |
| 5 | Rest days never break your garden. |
| 6 | See what's inside every bite. |
| 7 | One tap. No app to open. (water widget) |
| 8 | Your garden stays on your iPhone. |

Every phone shows a real capture of the app. Source:
`marketing/launch-campaign/source/sales.py` on branch `mk-ss`.

## Run it (Codemagic, from the phone)

Start **Rafe Screenshot A/B Test** on `rafe-1.0.3`. Each run does the next step:

1. Creates the test, uploads the screenshots, sends it to App Review. If
   App Review is busy with another submission, or another test is running,
   it says so and stops; run it again later.
2. While Apple reviews it: reports and stops.
3. After approval: starts the test.
4. After that: reports and stops. Results: App Analytics > Product Page Optimization.

When a winner is clear (Apple shows its confidence), apply it from App Store
Connect, or ship it as the main screenshots in the next version.
