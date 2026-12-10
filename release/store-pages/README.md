# Rafe store pages: 4 custom product pages, 1 In-App Event, 1 featuring nomination

Everything is driven by `pages.json` and uploaded by the Codemagic workflow
**Rafe Store Pages** (`release/store_pages.py`). Each run does the next step
and stops; run it again at each stage.

| Run | When | What happens |
|---|---|---|
| 1 | Any time (now) | Creates the event and the 4 pages as drafts with text and screenshots, and sends the featuring nomination to Apple's editorial team. |
| 2 | After 1.0.2 is on the App Store | Sends the 4 pages and the event to App Review (one submission). |
| 3 | After Apple approves them | Gives each page its search keywords and makes it visible. |

Search keywords per page (they must be in the keyword field of the approved
version, so 1.0.2 has to ship first):

| Page | Keywords | Screens |
|---|---|---|
| Pregnancy | pregnancy | `pregnancy/` |
| Breastfeeding and postpartum | breastfeeding, postpartum | `breastfeeding/` |
| Cycle syncing | period, cycle | `cycle/` |
| Barcode and label scanner | barcode, scanner | `scanner/` |

## Screenshots

Rendered at 1320 x 2868 by `marketing/launch-campaign/source/cpp.py` (branch
`mk-ss`), from real app captures. Two scanner screens are still redrawn
stand-ins of the 1.0.2 scanner: `scanner/01-barcode.jpg` and
`scanner/02-label.jpg`. Before run 2, put TestFlight captures in
`marketing/launch-campaign/store-screens/raw/` as `barcode.png` (barcode card
with the portion chips) and `label.png` (Nutrition label result card), then:

    cd marketing/launch-campaign/source
    python3 cpp.py --prep scanner

The event artwork (`event/card.jpg` 1920 x 1080, `event/details.jpg`
1080 x 1920) comes from `event_art.py` and has no words: the App Store lays the
event name and description over its lower part.
