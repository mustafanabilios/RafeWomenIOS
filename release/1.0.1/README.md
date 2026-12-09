# Rafe 1.0.1: release notes, App Store page and ASO study

Everything the 1.0.1 build needs lives in `app-store.json` next to this file. Codemagic reads it on the next push to `main` (see "How it ships").

## What's in 1.0.1

| Change | Branch |
|---|---|
| Meals open into a growing stem on Home (one leaf per item, always adds up) | `feature/meal-breakdown-stem` |
| Garden calendar: dates, one petal per meal, blooms stay in their square | `fix/garden-calendar-clarity` |
| Insights follow the theme and light/dark | `fix/insights-theme-adaptive` |
| Garden day details readable in light themes | `fix/garden-detail-light` |
| Home ring centred in Meadow | `fix/meadow-ring-alignment` |
| "Estimated by AI" badge no longer covers the meal name | `fix/estimate-badge-overlap` |
| One spelling for amounts (g, gr, grams, جرام, غرام…) in 10 languages | `feature/unit-normalization` |
| +250 / +500 water from the widget without opening the app | `feature/widget-water-intent` |

The in-app What's New sheet (`RafeWomen/App/WhatsNewContent.swift`) shows the same story to everyone who updates.

## The App Store page

| Field | Before (launch plan) | 1.0.1 | Why |
|---|---|---|---|
| Name (30) | Rafe: Calorie Tracker Women | **Rafe: Women's Calorie Tracker** (29) | Reads naturally and matches how the women's apps are named ("Women's Calorie Tracker") |
| Subtitle (30) | AI food log for every season | **AI Food Diary & Macro Counter** (29) | Adds *AI, food, diary, macro, counter*. With "Calorie" in the name, Apple can match *calorie counter*, *AI calorie tracker*, *food diary*, *macro counter* |
| Keywords (100) | counter,calories,macro,diet,… | **pregnancy,breastfeeding,postpartum,period,cycle,nutrition,diet,scanner,photo,weight,loss,meal,log** (97) | No word repeats the name or subtitle. Leans on the seasons where Rafe is genuinely different |
| Promotional text (170) | brand line | Brand line + what's new in 1.0.1 (170) | Not indexed, but it's the first thing people read; editable any time without review |
| Description | launch copy | Updated | Adds the stem, the widget that works without opening the app, 10 languages, "No ads inside Rafe", subscription terms and links. Removed "alternate app icons" (the app doesn't have them) |
| What's New | — | 6 short lines | Same story as the in-app sheet |

## ASO study (December 2026)

**What Apple indexes.** Name, subtitle and the keyword field, plus the primary category. Since June 2025 Apple also reads the text on screenshots, and custom product pages rank for their own keywords since July 2025. The description and promotional text don't affect search, only conversion. Repeating words across fields wastes space, and stuffing now hurts.

**What the leaders do.**

| App | Name | Subtitle |
|---|---|---|
| MyFitnessPal | MyFitnessPal: Calorie Counter | AI-powered nutrition tracker |
| Lose It! | Lose It! – Calorie Counter | Food Tracker for Weight Loss |
| Cal AI | Cal AI - Calorie Tracker | Food & Macro Counter |
| Lifesum | Lifesum: AI Calorie Tracker | Food Diary, Weight Loss Diet |
| Yazio | AI Calorie Tracker by Yazio | Food counter for weight loss |
| Callie | Callie: Womens Calorie Tracker | Cycle synced calorie tracking |
| CalBae | CalBae: Cycle Calorie Tracker | AI Food Scanner Diet for Women |
| Ova | Ova: Women's Calorie Tracker | Nutrition Synced To Your Cycle |
| CalGlow | CalGlow-Women Calorie Tracker | Cycle-Based Nutrition for Her |

**What this means for Rafe.**
1. Every leader puts *Calorie Counter* or *Calorie Tracker* right after the brand. Rafe does the same.
2. A new app can't win *calorie counter* on day one. It can win the women's long tail: *women's calorie tracker*, *calorie counter for women*, *pregnancy calorie tracker*, *breastfeeding calories*, *postpartum diet*. Those words now sit in the name and keywords.
3. The women's newcomers all sell "cycle-synced calories". Rafe doesn't change calories by phase, so it doesn't compete on *synced* or *hormone*. It owns *pregnancy*, *breastfeeding* and *postpartum*, where it has real guardrails.
4. *AI*, *food diary*, *scanner* and *photo* cover how people search now that photo logging is normal.

## Next ASO steps (not in this submission)

1. **Screenshot captions are indexed.** Replace screenshot 2 ("Snap it. Say it. Scan it.", too close to Lose It!'s feature names) with a caption that carries search words, for example "AI calorie counter: snap, say or write". Keep captions 1–3 keyword-aware.
2. **Custom product pages** for Pregnancy & breastfeeding, Photo & voice logging, and Calm tracking (see `strategy/08-wave-2-playbook.md` on the marketing branch). They now rank for their own keywords.
3. **Ratings.** Reply to every review. The in-app review prompt stays as it is.
4. After two weeks, compare impressions and conversion in App Store Connect › Analytics. If *pregnancy* searches convert, consider "Pregnancy" in the subtitle for 1.0.2.

## How it ships

The `Publish to App Store Connect` step in `codemagic.yaml`:

1. Uploads the build and adds the TestFlight "What to Test" notes (internal testers get it as usual).
2. Runs `release/asc_release.py 1.0.1`. If 1.0.1 isn't already submitted or live, it creates the App Store version, sets the name and subtitle, and writes the metadata files.
3. Sets the description, keywords, promo text and What's New, attaches this build, and submits it to App Review with release **after approval**.

It submits once. A later push of the same version only goes to TestFlight. To stop a submission, set `"submit_for_review": false` in `app-store.json`. If anything goes wrong before submission, the build still reaches TestFlight and the log line starting with `[release]` says why.
