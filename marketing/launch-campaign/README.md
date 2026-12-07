# Rafe: 30-Day Launch Campaign

> **بالعربي باختصار:** هذا مجلد حملة إطلاق Rafe لأول ٣٠ يوم، والهدف أكثر من ١٠٬٠٠٠ تنزيل. فيه الاستراتيجية وتقويم النشر (٢٢٥ منشور موزعة على ١٠ منصات)، و١٨٥ تصميم، و٧ فيديوهات موشن، ونصوص الإعلانات والردود. جروك بوت يبدأ من `GROK_BRIEF.md`، وبعدين يقرأ `calendar/calendar.json`.

**Campaign line:** Lose weight. Not yourself.
**Promise:** Your calm nutrition companion through every season of you.
**Goal:** 10,000+ downloads in 30 days · **Language:** English · **Hashtags:** #EverySeasonOfYou · #30DayGarden

## Start here

| If you are… | Read |
|---|---|
| Anyone who wants to see everything | `gallery.html` (open it in a browser: every design, film and the calendar on one page) |
| The publishing agent (Grok) | `GROK_BRIEF.md`, then `calendar/calendar.json` |
| The founder | `strategy/01-campaign-strategy.md` (pick a budget tier), then `strategy/05-launch-moments.md` |
| Running ads | `strategy/03-paid-media-playbook.md` + `assets/ads/` |
| Working with creators | `strategy/04-creators-and-ugc.md` |
| Updating the App Store page | `strategy/06-app-store-aso.md` + `assets/app-store/` |
| Answering comments | `copy/community-replies.md` |

## What's inside

```
strategy/
  01-campaign-strategy.md   big idea, audiences, 10k funnel maths, budget tiers, phases, KPIs, rules
  02-brand-kit.md           colours, type, logo, voice, facts we can say (with the code that proves each)
  03-paid-media-playbook.md Meta, TikTok, Apple Ads, Pinterest, kill/scale rules, approved ad copy
  04-creators-and-ugc.md    who to recruit, outreach templates, brief, 6 UGC scripts
  05-launch-moments.md      Product Hunt, Reddit, press pitch, X launch thread
  06-app-store-aso.md       name, subtitle, keywords, description, screenshot plan
calendar/
  calendar.json / .csv / .md   225 scheduled posts (day, time, platform, assets, caption, alt text, approvals)
  build_calendar.py            re-date the whole plan: python3 build_calendar.py --launch YYYY-MM-DD
copy/
  community-replies.md · hooks-bank.md · press-release.md · challenge-rules-template.md
assets/                     185 images + 7 films (see below)
source/                     the design system and build scripts that drew every asset
```

## Assets

| Folder | Count | Sizes | Notes |
|---|---|---|---|
| `posters/` | 21 posters × 3 | 1080×1350 feed · 1080×1920 story · 1080×1080 square | The campaign's core, numbered No. 01–30 |
| `carousels/` | 7 carousels, 45 slides | 1080×1350 | How it works · Diet apps vs Rafe · Every season · Read your garden · #30DayGarden · Things Rafe will never say · FAQ |
| `comparisons/` | 2 designs | feed, square, story | Most apps vs Rafe · Counting vs noticing |
| `quotes/` | 5 cards × 2 | feed, story | Real lines from inside the app |
| `ads/` | 8 ads × 4 | feed, story, square, 1200×628 | With a "Free on the App Store" call to action |
| `video/` | 7 films + covers | 1080×1920, 30 fps, with sound | Launch film (24 s), Snap it, Garden, Every season, Coral heart, Water widget, Never say |
| `pinterest/` | 8 pins | 1000×1500 | |
| `product-hunt/` | 5 gallery + thumbnail | 1270×760, 240×240 | |
| `app-store/` | 6 screenshots | 1290×2796 (6.9") | Upload in this order |
| `banners/` | 4 | X, LinkedIn, Facebook, YouTube | |
| `brand/` | logos, lockups, avatars | PNG + SVG | Logo traced from the app's own vector |

All app screens in the designs are redrawn from Rafe's real SwiftUI screens and theme values (Meadow Linen), with sample data for a user named "Maya".

## Rebuilding or editing the designs

Needs Python 3, Playwright (`pip install playwright`) with Chrome, and ffmpeg.

```bash
cd source
python3 build_static.py            # all images (about 1 minute)
python3 build_static.py posters    # one group
python3 films.py                   # all films (about 5 minutes)
python3 films.py v01 --stills      # key frames only
```

Copy lives next to the layouts in `source/posters.py`, `source/extras.py`, `source/films.py` and `source/build_static.py`.

## Before Day 1 (human checklist)

- [ ] Pick a budget tier and the launch date; run `calendar/build_calendar.py --launch <date>`
- [ ] App Store page updated with `strategy/06-app-store-aso.md` and `assets/app-store/`
- [ ] App Store Connect campaign links created (`?ct=instagram`, `?ct=tiktok`, …)
- [ ] #30DayGarden rules published (from `copy/challenge-rules-template.md`) and the link added to bios
- [ ] Profile images and banners uploaded (`assets/brand/`, `assets/banners/`)
- [ ] 20+ creators contacted (`strategy/04-creators-and-ugc.md`)
- [ ] Product Hunt page scheduled for Day 2
- [ ] Grok given read access to this folder and the brief
