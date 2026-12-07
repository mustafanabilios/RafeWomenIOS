# Rafe — Campaign Brand Kit

Everything here is taken from the app itself (the Meadow Linen theme, the logo vector and the in-app copy), so ads and app feel like one product.

## Name and lines

- **App name:** Rafe (App Store display name). Brand lockup: **Rafe** + small tracked **W O M E N** underneath.
- **Promise (official, from onboarding):** *Your calm nutrition companion through every season of you.*
- **Campaign line:** *Lose weight. Not yourself.*
- **Support lines:** *Rest days never break a garden.* · *Snap it. Say it. Scan it.* · *Notes, not rules.* · *A day is a snapshot, not a score.* · *No card. No countdown.*
- **Always write:** "Rafe" (not "RAFE app", not "Rafe AI"). "Rafe Pro" for the subscription.

## Colour

Meadow Linen is the hero theme. These are the app's exact values.

| Role | Name | Light | Dark |
|---|---|---|---|
| Background | Linen / Night Pine | `#F6F1EA` | `#0F1F1C` |
| Surface | Oat / Deep Moss | `#EBE2D6` | `#1B2B27` |
| Inset | Oat Light / Moss Inset | `#F1EAE1` | `#22332E` |
| Text | Pine Ink / Cream | `#1F3A34` | `#F2EEE6` |
| Secondary text | Sage Ink / Soft Sage | `#506259` | `#A9BDB5` |
| Accent | Pine / Mint Glow | `#2F6B5A` | `#8FD6BA` |
| Petal (CTA, highlight) | Petal | `#E8A3AE` | `#E8A3AE` |
| Carbs | Butter | `#F2D78C` | `#F2D78C` |
| Water | Aqua Mist | `#9DD4DB` | `#9DD4DB` |
| Fat | Periwinkle | `#A9B7E8` | `#A9B7E8` |
| Over goal (heart) | Coral Clay | `#C96B5B` | `#E5A17C` |
| Warm accent | Terracotta | `#C47A56` | `#E2A47E` |

Logo colours: R plum `#3E2130` (cream `#F2EEE6` on dark), leaf sage `#A9BBA0`, crescent coral `#E4695E`, wave oat `#E7DCCD` (moss `#24342E` on dark).

**Other themes (for the "Five themes" content only):**
Pearl & Peony · Lavender Dusk `#F5F2FA` / `#211D2B` / `#75658F` · Ivory & Onyx `#FBF8F4` / `#151113` · Velvet & Verdigris `#FAF1EC` / `#7D1F40` / `#2F7A66`.

**Ratio on any asset:** roughly 60% ground (Night Pine or Linen), 25% surface/UI, 15% accents. Never more than two accent colours fighting for attention in one frame.

## Type

| Use | Font | Notes |
|---|---|---|
| Headlines | **Playfair Display** (Meadow's serif), 500–700 | Tight leading (0.95–1.05), slight negative tracking on big sizes |
| Whispers, quotes, italic accents | **Cormorant Garamond Italic** | The "gardener's note" voice |
| UI, captions, body | **Inter**, 400–700 | Eyebrows: 600, all caps, tracking 0.18–0.28em |
| Big numbers | **Fraunces** | Calories, percentages, day counts |

All four are open-source (OFL) and included in `source/fonts/`.

## Logo

`assets/brand/rafe-logo-*.png|svg`: the R with leaf, coral crescent and wave, traced from the app's logo vector. Clear space equals the height of the leaf. Never recolour the crescent, stretch it, add shadows or put it on busy photos.

## Graphic language

- **The flower system:** a flower is a day, a petal is a meal, a bud is a one-meal day, a seed is a rest day. Use it as a pattern, a progress bar, a bullet or a divider.
- **The ring:** the day ring (Meadow) and the meadow wreath (flowers around a circle). Use it for any "progress" idea.
- **The stem:** a thin stem with leaves, for "what's inside" breakdowns.
- **Eyebrows:** `AT A GLANCE`, `YOUR · LAST 60 DAYS`, `NO. 03 — THE GARDEN`. Magazine numbering ties the 30 days together.
- **Texture:** a very light paper grain on Linen; a soft vignette on Night Pine. No glassmorphism and no glossy 3D.

## Voice

| We sound | We don't sound |
|---|---|
| Calm, specific, kind | Hype, urgency, "🔥🔥🔥" |
| "A day is a snapshot, not a score." | "Crush your goals!" |
| "Over your goal? A coral heart. That's it." | "Cheat day", "burn it off", "earn your dinner" |
| "Talk to your midwife about your needs." | Medical advice or promises |
| Second person, short sentences | Exclamation marks (max one per post) |

**Words we use:** tend, grow, bloom, season, gentle, notice, petal, garden, calm, real food, estimate, your pace.
**Words we never use:** cheat, guilt, sinful, clean eating, detox, burn off, skinny, bikini body, flat tummy, "fix", "bad food", "lose X kg fast", "free forever".

## Facts we can say (verified in the app's code)

| Claim | Where it lives in the app |
|---|---|
| Log by photo (AI estimate), voice ("Talk to log"), barcode, nutrition-label photo, saved meals, plain words, or manual entry | `Features/AddMeal`, `Features/TalkToLog`, `Features/Barcode` |
| Every AI value is an editable estimate; the meal breakdown shows what's inside each item | `Domain/Meal.swift`, `Features/Home/MealStemView.swift` |
| Write amounts your way: "200 g", "200 grams", "200 جم", "200 gr" all read the same, across 10 languages | `Meals/FoodUnitNormalizer.swift` |
| Each logged day grows a flower; one petal per meal; rest days never break a garden; a 60-day Garden | `Meadow/*`, `Features/InsightsDeck/GardenCardSheet.swift` |
| Over goal shows a coral heart | Garden legend |
| Life stages: everyday, cycle-aware, pregnancy, breastfeeding | `Domain/LifeStage*`, `Features/LifeStage` |
| No weight-loss goal during pregnancy; no deficit in the first 8 weeks of nursing | `Services/DailyTargetService.swift` (`RafeGoalPolicy`) |
| Cycle phase notes (menstrual, follicular, mid-cycle, luteal) are gentle suggestions | `Domain/LifeStageClinicalConfig.swift` |
| Period dates can come from Apple Health and are used only on the device, never uploaded | `Info.plist` Health usage text |
| Meal photos and voice go to Google's Gemini only when she chooses those methods; voice isn't stored; nutrition labels are read on the device | `Info.plist` camera and microphone text |
| Water tracking with one-tap +250 / +500 ml from the Home Screen widget; Control Center controls | `RafeWidget/*` |
| Insights: Summary, Garden, Rhythm, Macros, Weight | `Features/InsightsDeck` |
| Five themes (Meadow Linen, Pearl & Peony, Lavender Dusk, Ivory & Onyx, Velvet & Verdigris), light and dark, alternate app icons | `Features/Design/ThemeStore.swift`, `Features/You/AppIconFeature.swift` |
| Levels unlock gifts: themes at Levels 4, 5 and 7, and one month of Rafe Pro at Level 6 | `Features/Levels/LevelsFeature.swift` |
| Free start: no card, no countdown. 3 free photo scans and 3 free voice logs, then Rafe Pro | `Premium/SeedCeremony.swift`, `Premium/Gatekeeper.swift` |
| Rafe's first Pro note waits until 3 meals are logged, never in the first session | `Features/Paywall/FirstPaywallPolicy.swift` |
| Export a PDF of your meals ("Your meals, thoughtfully gathered.") | `Features/You/MealReportPDF.swift` |
| iPhone only | Project settings |

If a claim isn't in this table, check the app before posting it.

## Real lines from inside the app (safe to quote, label as "from inside Rafe")

- "A day is a snapshot, not a score."
- "A quiet day is resting soil. Your garden can pause and still belong to you."
- "One logged day grows a flower. Each petal stands for a meal you chose to record."
- "The size shows how today's calories compare with your target. It is information, never a grade."
- "Water logged today leaves a dewdrop on the flower. It is a small note, not a rule."
- "Every day in Rafe starts as a seed. You plant it by telling Rafe what you ate."
- "Rest days never break a garden."
- "No card. No countdown. Your garden stays yours."
- "Small choices, a bigger tomorrow. Your garden grows at your pace."
- "Appetite often rises in this phase. Plan magnesium-rich snacks and complex carbs." (luteal note)

## Links

- **App Store:** https://apps.apple.com/app/id6821346711 (live once the app is released; add UTM-style campaign tokens with `?ct=` or `?pt=` from App Store Connect → Campaigns)
- **Link in bio:** use one page that links to the App Store and to the #30DayGarden rules.
