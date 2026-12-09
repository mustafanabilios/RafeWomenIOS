"""Builds calendar.json, calendar.csv and calendar.md for the 30-day launch.

    python3 build_calendar.py                     # default launch date
    python3 build_calendar.py --launch 2027-01-12 # recompute every date

Standard library only.
"""
import csv
import datetime as dt
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
APP = "https://apps.apple.com/app/id6821346711"
TZ = "America/New_York"
DEFAULT_LAUNCH = "2027-01-05"  # a Tuesday, in the New Year intent peak. Change with --launch.

TIMES = {"instagram_story": "09:00", "x": "09:30", "linkedin": "08:30", "threads": "11:00", "instagram": "12:00",
         "facebook": "12:30", "youtube_shorts": "17:00", "instagram_reel": "18:00", "tiktok": "19:00", "pinterest": "20:00",
         "reddit": "10:00", "product_hunt": "03:01", "tiktok_2": "13:00", "instagram_story_2": "15:00"}

TAGS = {
    "core": ["#EverySeasonOfYou", "#CalorieTracker", "#CalorieCounting", "#GentleNutrition", "#WomensWellness", "#FoodJournal", "#iPhoneApps"],
    "tiktok": ["#EverySeasonOfYou", "#calorietracker", "#caloriecounting", "#iphoneapps", "#appsforwomen", "#wellnesstok"],
    "garden": ["#30DayGarden", "#RafeGarden"],
    "cycle": ["#CycleTracking", "#PeriodHealth", "#LutealPhase"],
    "preg": ["#PregnancyNutrition", "#Pregnancy", "#MomToBe"],
    "nursing": ["#Breastfeeding", "#Postpartum", "#NewMom"],
    "ai": ["#AICalorieCounter", "#FoodScanner"],
}


def link(src):
    return f"{APP}?ct={src}"


def A(*paths):
    return [f"assets/{p}" for p in paths]


def poster(pid, fmt):
    return f"posters/{pid}/{pid}_{fmt}.jpg"


def carousel(cid, n):
    return [f"carousels/{cid}/{cid}_slide-{i:02d}.jpg" for i in range(1, n + 1)]


V = {k: f"video/{k}.mp4" for k in ("v01-launch-film", "v02-snap-it", "v03-garden", "v04-every-season", "v05-coral-heart",
                                   "v06-water-widget", "v07-never-say")}

DAYS = [
    dict(theme="Launch: Lose weight. Not yourself.", pid="p01-lose-weight-not-yourself", video="v01-launch-film", tags="core",
         hook="Most calorie apps keep score. Rafe grows a garden.",
         ig="Lose weight. Not yourself. 🌿\n\nRafe is here: a calm calorie tracker for every season of you. Every day you log grows a flower. Every meal is a petal. Rest days never break your garden, and going over your goal is a coral heart, not a red alarm.\n\nFree to start on iPhone. No card. No countdown.\nLink in bio.",
         short="Most calorie apps keep score. Rafe grows a garden. 🌿 Free on iPhone.",
         x="Most calorie apps keep score.\nRafe grows a garden. 🌿\n\nEvery day you log grows a flower. Rest days never break it.\n\nLose weight. Not yourself.\n{link}",
         pin="Lose weight, not yourself: a calm calorie tracker for women",
         alt="Poster: 'Lose weight. Not yourself.' above an iPhone showing Rafe's home screen with a day ring at 57% and protein, carbs and fat bars."),
    dict(theme="Product Hunt day + how it works", cid="c01-how-rafe-works", n=7, video="v02-snap-it", tags="core",
         hook="How Rafe works, in 30 seconds.",
         ig="How Rafe works, in five calm steps 👇\n\n1. Tell Rafe what you ate: photo, voice, barcode or words\n2. Check the estimate. Every value is yours to edit\n3. Watch your day ring fill\n4. Grow your garden, one flower a day\n5. Log water from your Home Screen\n\nWe're live on Product Hunt today. A kind word there helps more women find Rafe. 🌿",
         short="How Rafe works in 30 seconds. We're on Product Hunt today 🌿",
         x="We're live on Product Hunt today 🌿\n\nRafe is the calm calorie tracker for every season of a woman: snap, say or scan your meals, grow a garden instead of a streak.\n\nWe'd love your support and honest feedback: {ph}",
         pin="How Rafe works: snap, say or scan your meals",
         alt="Carousel cover: 'How Rafe works.' with an iPhone showing the Rafe home screen."),
    dict(theme="Snap it. Say it. Scan it.", pid="p02-snap-say-scan", video="v02-snap-it", tags="ai",
         hook="I logged lunch in 4 seconds.",
         ig="Snap it. Say it. Scan it. Or just write it. 📸🎙️\n\nRafe turns a photo, a sentence or a barcode into a meal estimate. You can edit every number and tap “what's inside” to fix a single item.\n\nTracking that fits in the gap between two meetings.",
         short="I logged lunch in 4 seconds. Snap it, say it, scan it 📸",
         x="Snap your plate.\nSay “two eggs and toast”.\nScan a barcode.\nOr just write it.\n\nRafe estimates. You edit anything. 📸\n{link}",
         pin="Log meals in seconds with photo, voice or barcode",
         alt="Two iPhones: one shows a salmon rice bowl estimated at 640 kcal, the other shows Talk to log listening to 'Two eggs, sourdough toast with butter, and a flat white.'"),
    dict(theme="Things Rafe will never say", cid="c06-things-rafe-will-never-say", n=7, video="v07-never-say", tags="core",
         hook="Things Rafe will never say to you.",
         ig="Things Rafe will never say to you:\n\n✕ “You broke your 12-day streak.”\n✕ “215 kcal over. Burn it off?”\n✕ “Pregnant? Set a weight-loss goal!”\n✕ “Your free trial ends in 3 days.”\n\nWhat Rafe says instead is in the slides. Which one have you heard the most? 👇",
         short="Things Rafe will never say to you 🌿 Which one have you heard?",
         x="Things Rafe will never say to you:\n\n“You broke your streak.”\n“Burn it off?”\n“Pregnant? Set a weight-loss goal!”\n“Your trial ends in 3 days.”\n\nWhich one have you heard the most?",
         pin="Things a kind calorie tracker will never say to you",
         alt="Carousel cover: 'Things Rafe will never say to you.' with small flowers, a bud and a seed."),
    dict(theme="The garden", pid="p03-one-flower-a-day", video="v03-garden", tags="garden",
         hook="34 days of eating, drawn in flowers.",
         ig="One flower for every day you show up. 🌼\n\nIn Rafe, each logged day grows a flower and each meal is a petal. A bud is a one-meal day. A seed is a rest day. Sixty days from now, you'll be looking at a meadow you grew.\n\nIt's the first calorie tracker you might actually want to screenshot.",
         short="34 days of eating, drawn in flowers 🌼",
         x="In Rafe, every day you log grows a flower.\nEach meal is a petal.\nA rest day is a seed.\n\nSixty days later you have a meadow, not a list of “failed” days. 🌼\n{link}",
         pin="A calorie tracker that grows a flower garden as you log",
         alt="Poster: 'One flower for every day you show up.' with an iPhone showing a 60-day calendar of flowers, buds and seeds."),
    dict(theme="Rest days never break a garden", pid="p04-rest-days", quote="q02-resting-soil", tags="garden",
         hook="Rest days never break a garden.",
         ig="Rest days never break a garden. 🌱\n\nNo streak to lose. A day off shows up as a seed, not a failure. From inside Rafe: “A quiet day is resting soil. Your garden can pause and still belong to you.”\n\nEnjoy your weekend.",
         short="Rest days never break a garden 🌱",
         x="Rest days never break a garden. 🌱\n\nIn Rafe there's no streak to lose. A day off is a seed, not a failure.",
         pin="Rest days never break a garden: calorie tracking without streak guilt",
         alt="Poster: 'Rest days never break a garden.' above a week drawn as flowers, a bud and two seeds for rest days."),
    dict(theme="#30DayGarden kickoff", cid="c05-30daygarden", n=6, pid="p20-30daygarden-challenge", tags="garden",
         hook="Grow a garden in 30 days. Rest days allowed.",
         ig="Introducing #30DayGarden 🌼\n\n1. Log at least one meal a day\n2. Rest when you need to; seeds count too\n3. Share your Garden on days 7, 14 and 30\n4. Tag #30DayGarden. We'll feature 5 gardens every week\n\nFeatured gardeners get 3 months of Rafe Pro. No purchase needed. Rules in bio.",
         short="#30DayGarden starts now. Rest days allowed 🌼",
         x="Starting today: #30DayGarden 🌼\n\nLog one meal a day. Rest when you need to. Share your Garden on days 7, 14 and 30.\n\nWe feature 5 gardens a week. Rules: {rules}",
         pin="#30DayGarden: a gentle 30-day food logging challenge",
         alt="Poster: 'Grow a garden in 30 days.' with four numbered steps and a butter-yellow flower."),
    dict(theme="What's inside every meal", pid="p07-whats-inside", video="v02-snap-it", tags="ai",
         hook="Every meal, leaf by leaf.",
         ig="Every meal, leaf by leaf. 🍃\n\nTap any meal in Rafe and a stem grows: one leaf for every item, with its calories, and a bloom that holds the total. Wrong guess on the dressing? Fix that one leaf.\n\nEstimates you can see into are estimates you can trust.",
         short="Tap a meal. Watch what's inside grow 🍃",
         x="Tap any meal in Rafe and see what's inside, item by item.\n\nSalmon 280 · rice 210 · avocado 120 · dressing 30 = 640 kcal.\n\nFix any single leaf. 🍃",
         pin="See what's inside every meal, item by item",
         alt="Poster: 'Every meal, leaf by leaf.' with an iPhone showing a meal breakdown as a stem with leaves: salmon 280, sushi rice 210, avocado 120, dressing 30, total 640 kcal."),
    dict(theme="Diet apps vs Rafe", cid="c02-diet-apps-vs-rafe", n=5, video="v05-coral-heart", cmp="cmp-01-most-apps-vs-rafe", tags="core",
         hook="Same food. Different feeling.",
         ig="Same food. Different feeling.\n\nMost calorie apps: a streak that breaks, a red number when you go over, one target for every week of your life.\n\nRafe: rest days never break a garden, a coral heart instead of an alarm, guidance shaped by your season.\n\nSwipe for the full comparison →",
         short="Same food. Different feeling. Most calorie apps vs Rafe.",
         x="Most calorie apps vs Rafe:\n\nStreak that breaks → rest days never break a garden\nRed number → coral heart\nOne target forever → guidance shaped by your season\nTrial countdown → no card, no countdown\n\n{link}",
         pin="Most calorie apps vs Rafe: a side-by-side comparison",
         alt="Comparison table: most calorie apps versus Rafe across streaks, going over, targets, pregnancy goals, logging effort and trials."),
    dict(theme="Water from the Home Screen", pid="p11-water-widget", video="v06-water-widget", tags="core",
         hook="Water in one tap. Rafe stays closed.",
         ig="Water in one tap, straight from your Home Screen. 💧\n\nAdd the Rafe widget, tap +250 or +500 ml, and that's it. The widget updates on the spot and Rafe doesn't even open.\n\nSmall habits deserve small effort.",
         short="Water in one tap. The app stays closed 💧",
         x="Tap +250 on the Rafe widget.\nThat's the whole water log. 💧\n\nThe app doesn't even open.\n{link}",
         pin="Log water in one tap from your iPhone Home Screen",
         alt="Poster: 'Water in one tap. From your Home Screen.' with Rafe's medium widget showing a water bottle, +250 and +500 buttons, and a 57% calorie ring."),
    dict(theme="Every season of you", cid="c03-every-season", n=6, pid="p05-every-season", video="v04-every-season", tags="core",
         hook="Your body has seasons. Your app should too.",
         ig="Your body has seasons. Your app should too. 🌿\n\nWhen you start Rafe, you choose your season: everyday, cycle-aware, pregnant or breastfeeding. Rafe shapes its guidance around it, and you can change it whenever life does.\n\nWhich season are you in right now?",
         short="Everyday. Cycle-aware. Pregnant. Nursing. Which season are you in?",
         x="Your body has seasons. Your app should too.\n\nRafe has four: everyday, cycle-aware, pregnancy and nursing, and it changes its guidance for each. 🌿\n{link}",
         pin="A calorie tracker that adapts to every season of a woman's life",
         alt="Poster: 'Your body has seasons. Your app should too.' with an iPhone asking 'What season of life are you in?' and four options."),
    dict(theme="Cycle-aware: notes, not rules", pid="p13-notes-not-rules", tags="cycle",
         hook="Notes, not rules.",
         ig="Notes, not rules. 🌙\n\nRafe's cycle-aware mode gives you a gentle note for each phase, like: “Appetite often rises in this phase. Plan magnesium-rich snacks and complex carbs.”\n\nWe keep them as notes on purpose. The science on cycle syncing is still young, so Rafe never turns your cycle into a rulebook. Your period dates from Apple Health stay on your iPhone.",
         short="Cycle-aware notes. Not rules. 🌙",
         x="Honest take: the science on cycle syncing is still young.\n\nSo Rafe's cycle notes are exactly that: notes, not rules. Gentle ideas for each phase, never requirements.\n\nAnd your period dates never leave your iPhone. 🌙",
         pin="Cycle-aware nutrition notes for each phase, notes not rules",
         alt="Poster: 'Notes, not rules.' with an iPhone showing Rafe's cycle card on day 22 of 28, luteal phase, with chips for magnesium, complex carbs and hydration."),
    dict(theme="Pregnancy: no weight-loss goal", pid="p06-pregnancy", tags="preg",
         hook="Pregnant? Rafe will never set you a weight-loss goal.",
         ig="Pregnant? Rafe will never set you a weight-loss goal. 🤍\n\nIt's a rule in the app, not a setting. Choose the pregnancy season and the goal becomes nourishing both of you. Rafe helps you notice what you eat; your midwife or doctor guides what you need.",
         short="Pregnant? Rafe won't set you a weight-loss goal. Ever.",
         x="If you tell Rafe you're pregnant, it won't let you set a weight-loss goal.\n\nNot a toggle. A rule in the code. 🤍\n{link}",
         pin="A pregnancy-safe calorie tracker with no weight-loss goals",
         alt="Poster: 'Pregnant? Rafe will never set you a weight-loss goal.' with a card showing 'Pregnant · Week 24' and the 'Lose weight' option locked."),
    dict(theme="Nursing: energy first + week 2 check-in", pid="p14-nursing", tags="nursing",
         hook="Feeding a baby? Energy comes first.",
         ig="Feeding a baby? Your energy comes first. 🍼\n\nFor the first 8 weeks of breastfeeding, Rafe keeps you out of a calorie deficit. After that, the choice is yours and your doctor's.\n\nAlso: it's day 14 of #30DayGarden. Show us your garden, seeds and all. 🌼",
         short="Nursing? No deficit for the first 8 weeks. Energy first 🍼",
         x="Breastfeeding in the first 8 weeks? Rafe won't put you in a calorie deficit.\n\nYour energy comes first. 🍼\n\n(Also day 14 of #30DayGarden. Show us your garden!)",
         pin="Breastfeeding nutrition tracker that protects your energy",
         alt="Poster: 'Feeding a baby? Energy comes first.' with a card showing a 2,310 kcal target and 'No deficit for the first 8 weeks'."),
    dict(theme="Privacy", pid="p09-privacy", tags="cycle",
         hook="Your period dates stay on your phone.",
         ig="Your period dates stay on your phone. 🔒\n\nRafe can read them from Apple Health so you don't type them twice, and uses them only on your iPhone. They're never uploaded.\n\nMeal photos and voice only go to the AI when you choose to use them, and nutrition labels are read on your device.",
         short="Your period dates never leave your iPhone 🔒",
         x="Your period dates from Apple Health are used only on your iPhone.\nNever uploaded. 🔒\n\nThat's how a women's health app should work.",
         pin="Private cycle tracking: period dates stay on your iPhone",
         alt="Poster: 'Your period dates stay on your phone.' with a shield icon and 'On-device only. Never uploaded.' next to an iPhone showing the cycle card."),
    dict(theme="Write it your way", pid="p08-write-it-your-way", tags="ai",
         hook="200 g. 200 gr. 200 grams. 200 جم. Same rice.",
         ig="Write it your way. ✍️\n\n“200 g rice”, “200 grams of rice”, “200 gr rice”, “٢٠٠ جم رز”, “200 г риса”: Rafe reads them all the same, in 10 languages, so the estimate doesn't change because of how you spell it.",
         short="200 g, 200 gr, 200 grams, 200 جم: same rice, same estimate ✍️",
         x="200 g rice\n200 grams of rice\n200 gr rice\n٢٠٠ جم رز\n200 克米饭\n\nSame meal. Same estimate. Rafe reads amounts in 10 languages. ✍️",
         pin="Log meals in your own words and language",
         alt="Poster: 'Write it your way.' with paper chips reading '200 g rice' in several languages and scripts, all pointing to '200 g · rice'."),
    dict(theme="Coral heart, not red alarm", pid="p10-coral-heart", video="v05-coral-heart", tags="core",
         hook="You went over your calories. Here's what Rafe says.",
         ig="A coral heart. Not a red alarm. 🧡\n\nWhen you go over your target in Rafe, that day's flower gets a coral heart. That's it. No flashing number, no “burn it off”.\n\nInformation, never a grade.",
         short="Over your calories? A coral heart. Not a red alarm 🧡",
         x="Other apps: +215 OVER YOUR LIMIT 🚨\nRafe: a coral heart on today's flower. 🧡\n\nInformation, never a grade.",
         pin="A gentle calorie tracker: over your goal shows a coral heart",
         alt="Poster: 'A coral heart. Not a red alarm.' comparing a grey card reading '+215 over your limit' with a Rafe card showing a flower with a coral centre and '1,890 kcal'."),
    dict(theme="Five themes", pid="p12-five-themes", tags="core",
         hook="Five themes. One you.",
         ig="Five themes. One you. 🎨\n\nMeadow Linen, Pearl & Peony, Lavender Dusk, Ivory & Onyx and Velvet & Verdigris, each in light and dark, with matching app icons.\n\nWhich one would live on your Home Screen?",
         short="Five themes. Which one is you? 🎨",
         x="Meadow Linen\nPearl & Peony\nLavender Dusk\nIvory & Onyx\nVelvet & Verdigris\n\nWhich one is you? 🎨",
         pin="Beautiful iPhone app themes: Rafe's five looks",
         alt="Poster: 'Five themes. One you.' with five small phone screens in green, pearl, lavender, ivory and claret themes."),
    dict(theme="Levels and gifts", pid="p15-levels", tags="garden",
         hook="Keep showing up. The garden gives back.",
         ig="Keep showing up. The garden gives back. 🎁\n\nAs you log, Rafe's levels unlock gifts: new themes at Levels 4, 5 and 7, and a month of Rafe Pro at Level 6.\n\nNo leaderboard. Just your garden, growing.",
         short="Levels unlock themes and a month of Rafe Pro 🎁",
         x="Rafe has levels, but no leaderboard.\n\nLevel 4, 5, 7: new themes\nLevel 6: a month of Rafe Pro\n\nKeep showing up. The garden gives back. 🎁",
         pin="Gentle rewards for logging your meals",
         alt="Poster: 'Keep showing up. The garden gives back.' with a list of levels: Pearl & Peony, Ivory & Onyx, one month of Rafe Pro, Velvet & Verdigris."),
    dict(theme="How to read your garden", cid="c04-read-your-garden", n=7, tags="garden",
         hook="How to read your Rafe garden.",
         ig="A field guide to your garden 🌼\n\nFlower = a day you logged\nPetals = your meals\nBud = one meal\nSeed = a rest day\nColour = what led your plate\nCoral heart = over your target\n\nSave this, then show us yours with #30DayGarden.",
         short="How to read your Rafe garden 🌼 Save this.",
         x="How to read your Rafe garden:\n\n🌼 flower = a day you logged\n🌸 petals = meals\n🌱 bud = one meal\n· seed = a rest day\n🧡 coral heart = over target",
         pin="How to read your food-log garden in the Rafe app",
         alt="Carousel cover: 'How to read your garden.' with an iPhone showing the 60-day flower calendar."),
    dict(theme="#30DayGarden week 3", pid="p21-your-meadow", tags="garden", ugc=True,
         hook="Small choices, a bigger tomorrow.",
         ig="Small choices, a bigger tomorrow. 🌿\n\nWeek three of #30DayGarden. Every logged day grows a flower on your ring, and your garden grows at your pace.\n\nPost your Garden with #30DayGarden. We're featuring 5 this week.",
         short="Week 3 of #30DayGarden 🌿 Show us your meadow.",
         x="Week 3 of #30DayGarden 🌿\n\nSmall choices, a bigger tomorrow. Post your Garden with #30DayGarden and tag us.",
         pin="Your meadow: a calm food-logging habit",
         alt="Poster: 'Small choices, a bigger tomorrow.' with an iPhone showing 'Your meadow': a ring with a wreath of flowers."),
    dict(theme="Counting vs noticing", cmp="cmp-02-counting-vs-noticing", tags="core",
         hook="Same day. Two apps.",
         ig="Same day. Two apps.\n\nCounting: 1,890 / 1,675. Streak: 0. Over limit. Try harder tomorrow.\nNoticing: a full bloom day. A seed on Wednesday. A coral heart. Your garden, your pace.\n\nWhich one makes you want to open it tomorrow?",
         short="Counting vs noticing. Same day, two apps.",
         x="Counting: “1,890 / 1,675. Streak: 0. Over limit.”\nNoticing: “A full bloom day. A seed on Wednesday. A coral heart.”\n\nSame day. Which app do you open tomorrow?",
         pin="Counting calories vs noticing your days",
         alt="Split image: a grey 'Counting' column with red numbers next to a green 'Noticing' column with gentle phrases and a flower."),
    dict(theme="Talk to log", pid="p16-talk-to-log", tags="ai",
         hook="Just say it: two eggs and toast.",
         ig="Just say it. 🎙️\n\n“Two eggs, sourdough toast with butter, and a flat white.” Talk to log turns that into a meal you can check, edit and save.\n\nFor the days your hands are full.",
         short="Just say what you ate 🎙️",
         x="“Two eggs, sourdough toast with butter, and a flat white.”\n\nSay it to Rafe. Get a meal you can check and save. 🎙️\n{link}",
         pin="Log meals by voice with Talk to log",
         alt="Poster: 'Just say it. Two eggs and toast.' with an iPhone showing Talk to log: a waveform, the spoken sentence and four items adding up to 430 kcal."),
    dict(theme="Insights", pid="p17-insights", tags="core",
         hook="Your 60-day picture, gently told.",
         ig="Your 60-day picture, gently told. 📖\n\nRafe's Insights: a weekly Summary, your Garden, your Rhythm, your Macros and your Weight trend. Patterns, never verdicts.\n\n“A softer week. 5 of 7 days in bloom.”",
         short="Your 60-day picture, gently told 📖",
         x="Rafe Insights: Summary, Garden, Rhythm, Macros, Weight.\n\nPatterns, never verdicts. 📖",
         pin="Gentle nutrition insights: your 60-day picture",
         alt="Poster: 'Your 60-day picture, gently told.' with a pastel Summary card reading 'A softer week, 5 of 7 days in bloom' and an iPhone showing the Garden."),
    dict(theme="Lines from inside the app", quotes=["q01-snapshot-not-a-score", "q03-dewdrop", "q04-never-a-grade"], tags="core",
         hook="A day is a snapshot, not a score.",
         ig="A day is a snapshot, not a score.\n\nReal lines from inside Rafe, written for the moments tracking usually feels worst. Which one do you need today?",
         short="A day is a snapshot, not a score.",
         x="“A day is a snapshot, not a score.”\n\nA real line from inside Rafe.",
         pin="A day is a snapshot, not a score",
         alt="Quote card in italic serif: 'A day is a snapshot, not a score.' labelled 'From inside Rafe'."),
    dict(theme="No card. No countdown.", pid="p18-no-card-no-countdown", quote="q05-every-day-a-seed", tags="core",
         hook="No card. No countdown.",
         ig="No card. No countdown. 🌱\n\nRafe is free to start. You get 3 AI photo scans and 3 voice logs, and Rafe Pro is there when you want unlimited. No trial clock ticking in the corner.\n\nYour garden stays yours.",
         short="Free to start. No card. No countdown 🌱",
         x="Rafe is free to start.\nNo card. No countdown. 🌱\n\n3 AI photo scans and 3 voice logs included; Rafe Pro when you want more.\n{link}",
         pin="A free calorie tracker to start: no card, no trial countdown",
         alt="Poster: 'No card. No countdown.' with Rafe's welcome card: 'Maya, your plot is ready', a 'Start my garden' button and 'No card. No countdown. Your garden stays yours.'"),
    dict(theme="FAQ: Rafe, honestly", cid="c07-rafe-honestly-faq", n=7, tags="core",
         hook="Rafe, honestly: your questions answered.",
         ig="Rafe, honestly. Your top questions, answered plainly:\n\nIs it free? Is the AI accurate? Where does my data go? Do I have to lose weight? Android?\n\nSwipe through, and ask us anything else in the comments. A real person answers.",
         short="Your questions about Rafe, answered honestly.",
         x="Rafe, honestly:\n\nFree? Yes to start: no card, no countdown.\nAccurate? Estimates you can edit.\nData? Period dates stay on your iPhone.\nMust I lose weight? No: lose weight, maintain or build strength.\nAndroid? iPhone only for now.",
         pin="Rafe app FAQ: free, AI accuracy, privacy",
         alt="Carousel cover: 'Rafe, honestly.' FAQ with the Rafe logo."),
    dict(theme="Best of week 1, re-run", pid="p01-lose-weight-not-yourself", video="v01-launch-film", cmp="cmp-01-most-apps-vs-rafe", tags="core",
         hook="In case you missed it: Lose weight. Not yourself.",
         ig="In case you missed it 🌿\n\nRafe is the calm calorie tracker for every season of you. Snap it, say it, scan it. Grow a garden instead of a streak. Over your goal? A coral heart.\n\nFree on iPhone, link in bio.",
         short="In case you missed it: Lose weight. Not yourself 🌿",
         x="If you've ever quit a calorie app because it made you feel bad, this one's for you. 🌿\n\nLose weight. Not yourself.\n{link}",
         pin="Lose weight, not yourself: Rafe for iPhone",
         alt="Poster: 'Lose weight. Not yourself.' above an iPhone showing Rafe's home screen."),
    dict(theme="#30DayGarden finale", pid="p20-30daygarden-challenge", tags="garden", ugc=True,
         hook="Day 29. Show us your garden.",
         ig="Day 29 of #30DayGarden 🌼\n\nTomorrow's the last day. Post your Garden (Insights → Garden) with #30DayGarden: flowers, buds, seeds and all. Rest days were always allowed.\n\nWe'll share our favourites tomorrow.",
         short="Day 29 of #30DayGarden. Show us your garden 🌼",
         x="Day 29 of #30DayGarden 🌼\n\nShow us your Garden, seeds and all. We'll share favourites tomorrow.",
         pin="Show your 30-day food log garden",
         alt="Poster: 'Grow a garden in 30 days.' with the four challenge steps."),
    dict(theme="30 days in bloom: thank you", pid="p19-thirty-days-in-bloom", video="v01-launch-film", tags="garden",
         hook="30 days in bloom. Thank you.",
         ig="30 days in bloom. 🌸\n\nA month ago Rafe was a seed. Thank you to every woman who logged a meal, rested without guilt, shared a garden or told us what to make better.\n\nYour garden keeps going, and so do we.",
         short="30 days in bloom. Thank you 🌸",
         x="30 days ago we launched Rafe. 🌸\n\nThank you for every logged meal, every rest day, every garden you shared, and every honest note.\n\nYour garden keeps going.",
         pin="30 days in bloom: thank you from Rafe",
         alt="Poster: '30 days in bloom.' with a large '30' inside a ring wreathed with flowers."),
]

assert len(DAYS) == 30


# ---------------------------------------------------------------------------
# Wave 2 (strategy/07-competitor-study.md, strategy/08-wave-2-playbook.md):
# formats that worked for other apps, layered on top of the 30 days.
# ---------------------------------------------------------------------------

def ss(sid, n):
    return [f"wave-2/slideshows/{sid}/{sid}_{i:02d}.jpg" for i in range(1, n + 1)]


def w2ad(aid, fmt="story"):
    return [f"wave-2/ads/{aid}/{aid}_{fmt}.jpg"]


def w2v(vid):
    return f"wave-2/video/{vid}.mp4"


TT = "#calorietracker #caloriecounting #appsforwomen #foodlog #EverySeasonOfYou"
SLIDE_NOTE = "TikTok photo mode, slides in order. Soft trending sound, low volume. Reply to comments within 2 hours."

# day: list of (platform, format, slot, theme, assets, caption, alt, notes, approval)
W2 = {
    1: [("instagram", "story", "instagram_story_2", "Now on the App Store", [w2v("v10-now-on-the-app-store")],
         "Rafe is on the App Store. 🌿", "Short film: the Rafe logo, then three iPhone screens, then 'Lose weight. Not yourself.'",
         "Video story with the link sticker. Also pin the v10 Reel on the profile.", None)],
    3: [("tiktok", "photo_carousel", "tiktok_2", "Quiz: what kind of logger are you?", ss("ss01-what-kind-of-logger", 10),
         f"Which one are you? Comment your letter and we'll reply with the quickest way to log like that 👇 {TT}",
         "Slideshow quiz: five kinds of food logger, A to E, and how each one logs in Rafe.", SLIDE_NOTE, None)],
    4: [("tiktok", "photo_carousel", "tiktok_2", "Missed a day: streak vs garden", ss("ss03-missed-a-day", 2),
         f"One missed day shouldn't erase a month 🌱 {TT}",
         "Two slides: a broken '0 days' streak, then Rafe's week where the missed day is a seed.", SLIDE_NOTE, None)],
    6: [("instagram", "reel", "instagram_reel", "A real week", [w2v("v09-a-real-week"), "wave-2/video/v09-a-real-week_cover.jpg"],
         "A real week of logging food. Not a perfect one. 🌱\n\nForgot lunch on Monday. Pizza with friends on Tuesday. Didn't open the app on Wednesday. "
         "Every day still found its place in the garden.\n\nRest days never break a garden.",
         "Animated week: each day gets a bud, a flower, a coral heart or a seed. It ends 'Not a perfect week. Still a garden.'",
         "Use the cover image.", None),
        ("tiktok", "video", "tiktok_2", "A real week", [w2v("v09-a-real-week")], f"A real week. Not a perfect one. 🌱 {TT}",
         None, "Post natively. App Store link in bio.", None),
        ("youtube_shorts", "short", "youtube_shorts", "A real week", [w2v("v09-a-real-week")],
         "A real week of logging food #Shorts", None, "Title: A real week of logging food (not a perfect one)", None)],
    8: [("tiktok", "photo_carousel", "tiktok_2", "Notes app vs Rafe", ss("ss06-notes-app-vs-rafe", 2),
         f"The Notes app era was something 😅 Be honest: what's your system right now? {TT}",
         "Two slides: a messy food log in a notes app, then Rafe's calm home screen.", SLIDE_NOTE, None)],
    9: [("tiktok", "photo_carousel", "tiktok_2", "7 calm rules", ss("ss04-7-calm-rules", 10),
         f"Save this for the day you feel like quitting 🤍 Which rule do you need most? {TT}",
         "Ten slides: seven calm rules for counting calories, each shown in the Rafe app.", SLIDE_NOTE, None)],
    10: [("tiktok", "photo_carousel", "tiktok_2", "Reply to a real comment", [],
          "Reply to a real comment from the Day 3 or Day 9 slideshows.", "",
          "Add the comment to copy/real-comments.json, run `python3 source/wave2.py reviews`, post the rendered reply card.",
          "Needs a real comment and the commenter's OK. Never write or edit a comment.")],
    11: [("instagram", "story", "instagram_story_2", "Quiz: what season are you in?", w2ad("w2-quiz-season"),
          "What season of life are you in? Rafe asks this first. 🌸", "Quiz card: Normal, Cycle, Pregnant, Breastfeeding.",
          "Add a poll sticker with the four seasons, then the link sticker.", None)],
    12: [("instagram", "reel", "instagram_reel", "Make a meal", [w2v("v08-make-a-meal"), "wave-2/video/v08-make-a-meal_cover.jpg"],
          "Making a 10-minute salmon bowl after work 🥗\n\nRice from yesterday, salmon, half an avocado, greens. One photo before the first bite, "
          "one small fix, done.\n\nLunch: logged. Dishes: tomorrow.",
          "A salmon bowl is built ingredient by ingredient, snapped with Rafe, checked, and becomes a flower.", "Use the cover image.", None),
         ("tiktok", "video", "tiktok_2", "Make a meal", [w2v("v08-make-a-meal")], f"Lunch: logged. Dishes: tomorrow. 🥗 {TT}",
          None, "Post natively. App Store link in bio.", None),
         ("youtube_shorts", "short", "youtube_shorts", "Make a meal", [w2v("v08-make-a-meal")],
          "A 10-minute salmon bowl, logged in one photo #Shorts", None, "Title: A 10-minute salmon bowl, logged in one photo", None)],
    15: [("instagram", "story", "instagram_story_2", "Your cycle is your business", w2ad("w2-relief-your-cycle"),
          "Your cycle is your business. Period dates from Apple Health stay on your iPhone.", "Card: 'Your cycle is your business.' with the cycle screen.",
          "Link sticker.", None)],
    16: [("tiktok", "photo_carousel", "tiktok_2", "How to log a meal you didn't cook", ss("ss05-log-a-meal-you-didnt-cook", 10),
          f"Save this for your next dinner out 🍝 Which way would you log it? {TT}",
          "Tutorial slideshow: snap, say or write a meal you didn't cook, with real-life amounts in any language.", SLIDE_NOTE, None)],
    17: [("tiktok", "photo_carousel", "tiktok_2", "Went over: alarm vs coral heart", ss("ss08-went-over", 2),
          f"Same 215 calories. Very different feeling. {TT}",
          "Two slides: a red '+215 over your limit' card, then Rafe's coral heart card.", SLIDE_NOTE, None)],
    19: [("tiktok", "photo_carousel", "tiktok_2", "Reply to a real comment", [],
          "Reply to a real comment from the Day 16 or Day 17 slideshows.", "",
          "Add the comment to copy/real-comments.json, run `python3 source/wave2.py reviews`, post the rendered reply card.",
          "Needs a real comment and the commenter's OK. Never write or edit a comment.")],
    21: [("instagram", "story", "instagram_story_2", "Real review", [],
          "A real App Store review, word for word.", "",
          "Add the review to copy/real-reviews.json, run `python3 source/wave2.py reviews`, post the story version.",
          "Needs a real review and permission to share it. Never edit or invent a review.")],
    23: [("tiktok", "photo_carousel", "tiktok_2", "A day logged 4 ways", ss("ss07-a-day-logged-4-ways", 10),
          f"4 ways to log, zero food scales. Which would you use? 👇 {TT}",
          "Slideshow: breakfast said out loud, lunch photographed, snack scanned, dinner typed, then the day as one flower.", SLIDE_NOTE, None)],
    24: [("instagram", "story", "instagram_story_2", "A starting point, not a verdict", w2ad("w2-relief-not-a-verdict"),
          "Your number is a starting point, not a verdict. Rafe shows how it got there.", "Card: Rafe's starting number and the three things behind it.",
          "Link sticker.", None)],
    25: [("tiktok", "photo_carousel", "tiktok_2", "Re-run the best slideshow", [],
          "Re-post the best wave-2 slideshow so far with slides 1 and 2 swapped.", "",
          "Pick by saves, then shares (Days 3–17). Same caption, new first slide. Assets: assets/wave-2/slideshows/<id>/.", None)],
    26: [("instagram", "story", "instagram_story_2", "No ads between your meals", w2ad("w2-relief-no-ads"),
          "No ads between your meals. There are none inside Rafe.", "Card: 'No ads between your meals.' with the Rafe home screen.",
          "Link sticker.", None)],
    27: [("tiktok", "photo_carousel", "tiktok_2", "Re-run the second-best slideshow", [],
          "Re-post the second-best wave-2 slideshow with slides 1 and 2 swapped.", "",
          "Pick by saves, then shares. Skip it if the Day 25 re-run did worse than the original.", None)],
    28: [("instagram", "story", "instagram_story_2", "Real review", [],
          "A real App Store review, word for word.", "",
          "Same as Day 21, with a different review.", "Needs a real review and permission to share it. Never edit or invent a review.")],
    29: [("tiktok", "photo_carousel", "tiktok_2", "Day 1 vs day 30", ss("ss02-day-1-vs-day-30", 2),
          f"Day 1 vs day 30 of logging without the guilt 🌸 #30DayGarden {TT}",
          "Two slides: a garden with one flower on day 1, then a full garden on day 30 with seeds and hearts.", SLIDE_NOTE, None)],
}


def first_image(day):
    if day.get("pid"):
        return poster(day["pid"], "feed")
    if day.get("cid"):
        return carousel(day["cid"], 1)[0]
    if day.get("cmp"):
        return f"comparisons/{day['cmp']}_feed.jpg"
    return f"quotes/{day['quotes'][0]}_feed.jpg"


def entries(launch):
    out = []
    for d, day in enumerate(DAYS, 1):
        date = launch + dt.timedelta(days=d - 1)
        extra_tags = TAGS[day["tags"]] if day["tags"] != "core" else []
        n = [0]

        def add(platform, fmt, assets, caption, hashtags=None, alt=None, slot=None, approval=None, notes=None):
            n[0] += 1
            out.append(dict(
                id=f"D{d:02d}-{n[0]:02d}", day=d, date=date.isoformat(), weekday=date.strftime("%a"), time=TIMES[slot or platform],
                timezone=TZ, platform=platform, format=fmt, theme=day["theme"], assets=A(*assets) if assets else [],
                caption=caption, hashtags=hashtags or [], alt_text=day["alt"] if alt is None else alt,
                link=link(platform), requires_approval=bool(approval), approval_reason=approval or "", notes=notes or "",
                status="scheduled", wave=1))

        pid, cid, vid = day.get("pid"), day.get("cid"), day.get("video")
        ig_tags = TAGS["core"][:6] + extra_tags
        tt_tags = TAGS["tiktok"] + [t.lower() for t in extra_tags[:2]]
        xtext = day["x"].replace("{link}", link("x")).replace("{ph}", "{PRODUCT_HUNT_URL}").replace("{rules}", "{RULES_URL}")
        paras = day["ig"].split("\n\n")

        # Instagram story, every day
        story = (poster(pid, "story") if pid else (f"quotes/{day['quotes'][0]}_story.jpg" if day.get("quotes") else
                 (f"comparisons/{day['cmp']}_story.jpg" if day.get("cmp") else None)))
        if story:
            add("instagram", "story", [story], day["hook"], slot="instagram_story", notes="Add a link sticker with the App Store link.")
        if day.get("quote"):
            add("instagram", "story", [f"quotes/{day['quote']}_story.jpg"], "From inside Rafe.", slot="instagram_story",
                alt="Quote card from inside the Rafe app.", notes="Second story, three hours after the first.")
        # Instagram feed
        if cid:
            add("instagram", "carousel", carousel(cid, day["n"]), day["ig"], ig_tags)
        elif day.get("quotes"):
            add("instagram", "carousel", [f"quotes/{q}_feed.jpg" for q in day["quotes"]], day["ig"], ig_tags)
        else:
            add("instagram", "feed_post", [first_image(day)], day["ig"], ig_tags)
        # Video platforms or photo modes
        if vid:
            add("instagram", "reel", [V[vid], f"video/{vid}_cover.jpg"], day["ig"], ig_tags, slot="instagram_reel",
                notes="Use the cover image. Keep the original audio or add a trending sound at low volume.")
            add("tiktok", "video", [V[vid]], f'{day["short"]} {" ".join(tt_tags)}', slot="tiktok",
                notes="Post natively. App Store link in bio.")
            add("youtube_shorts", "short", [V[vid]], f'{day["hook"]} #Shorts', slot="youtube_shorts", notes=f'Title: {day["hook"][:90]}')
            add("facebook", "reel", [V[vid]], day["ig"], slot="facebook")
        else:
            imgs = carousel(cid, day["n"]) if cid else ([f"quotes/{q}_feed.jpg" for q in day["quotes"]] if day.get("quotes") else [first_image(day)])
            add("tiktok", "photo_carousel", imgs, f'{day["short"]} {" ".join(tt_tags)}', slot="tiktok",
                notes="TikTok photo mode. Add a soft trending sound.")
            add("facebook", "feed_post", imgs[:1] if not cid else imgs, day["ig"], slot="facebook")
        # X
        if vid and d in (1, 3, 5, 17):
            ximg = [V[vid]]
        elif day.get("cmp") and d in (9, 28):
            ximg = [f"comparisons/{day['cmp']}_square.jpg"]
        elif pid:
            ximg = [poster(pid, "square")]
        else:
            ximg = [first_image(day)]
        add("x", "post", ximg, xtext)
        # Threads
        add("threads", "post", [first_image(day)], "\n\n".join(paras[:2]))
        # Pinterest: odd days and the life-stage days
        if pid and (d % 2 == 1 or d in (6, 12, 14)):
            add("pinterest", "pin", [poster(pid, "story")], (paras[1] if len(paras) > 1 else paras[0]),
                notes=f'Pin title: {day["pin"]}. Board: Calm calorie tracking.')
        if day.get("ugc"):
            add("instagram", "ugc_repost", [], "Repost 3–5 #30DayGarden gardens with credit in the first line.", alt="",
                approval="Needs real posts and written permission from each creator (a 'yes' in DMs). Never invent or edit UGC.")

    launch_moments = [
        (1, "x", "thread", A(V["v01-launch-film"], poster("p03-one-flower-a-day", "square"), poster("p10-coral-heart", "square"),
                             carousel("c03-every-season", 1)[0]),
         "Post the 7-part launch thread from strategy/05-launch-moments.md (section 'X launch thread'). Attach the four assets in order to parts 1, 2, 4 and 5.", None),
        (1, "linkedin", "post", A(poster("p01-lose-weight-not-yourself", "feed")),
         "Today I'm launching Rafe, an iPhone calorie tracker for women that works like a garden, not a scoreboard. Rest days never break your progress, pregnancy never gets a weight-loss goal, and period dates never leave your phone. Free to start: {link}",
         "Founder voice: the founder posts this from their own account."),
        (2, "product_hunt", "launch", A("product-hunt/ph-thumbnail-240.png", *[f"product-hunt/ph-gallery-0{i}.jpg" for i in range(1, 6)], V["v01-launch-film"]),
         "Launch with the copy in strategy/05-launch-moments.md. Reply to every comment within 30 minutes.", "Must be posted by the maker's own Product Hunt account."),
        (2, "reddit", "post", [], "Founder post for r/iOSapps and r/SideProject from strategy/05-launch-moments.md.",
         "Reddit bans automated and repeated self-promotion. A human founder posts, after reading each subreddit's rules."),
        (9, "reddit", "post", [], "Feedback post only inside the weekly self-promotion thread of r/loseit or r/CICO, if the rules allow it.",
         "Human only. Check the subreddit rules first."),
        (16, "reddit", "post", [], "Ask the r/BabyBumps moderators before posting the pregnancy-goal angle.", "Human only. Ask the moderators first."),
    ]
    for d, platform, fmt, assets, caption, approval in launch_moments:
        date = launch + dt.timedelta(days=d - 1)
        k = len([e for e in out if e["day"] == d]) + 1
        out.append(dict(id=f"D{d:02d}-{k:02d}", day=d, date=date.isoformat(), weekday=date.strftime("%a"),
                        time=TIMES.get(platform, "09:00"), timezone=TZ, platform=platform, format=fmt, theme=DAYS[d - 1]["theme"],
                        assets=assets, caption=caption.replace("{link}", link(platform)), hashtags=[], alt_text="",
                        link=link(platform), requires_approval=bool(approval), approval_reason=approval or "", notes="",
                        status="scheduled", wave=1))
    for d, items in W2.items():
        date = launch + dt.timedelta(days=d - 1)
        for platform, fmt, slot, theme, assets, caption, alt, notes, approval in items:
            k = len([e for e in out if e["day"] == d]) + 1
            out.append(dict(id=f"D{d:02d}-{k:02d}", day=d, date=date.isoformat(), weekday=date.strftime("%a"), time=TIMES[slot],
                            timezone=TZ, platform=platform, format=fmt, theme=f"Wave 2 · {theme}", assets=A(*assets) if assets else [],
                            caption=caption, hashtags=[], alt_text=alt if alt is not None else "", link=link(platform),
                            requires_approval=bool(approval), approval_reason=approval or "", notes=notes or "",
                            status="scheduled", wave=2))
    out.sort(key=lambda e: (e["day"], e["time"], e["platform"]))
    return out


def main():
    launch = DEFAULT_LAUNCH
    if "--launch" in sys.argv:
        launch = sys.argv[sys.argv.index("--launch") + 1]
    items = entries(dt.date.fromisoformat(launch))
    meta = dict(campaign="Rafe launch: Lose weight. Not yourself.", launch_date=launch, timezone=TZ, app_store_url=APP,
                placeholders={"{PRODUCT_HUNT_URL}": "the Product Hunt launch page, known on Day 2",
                              "{RULES_URL}": "the link to the #30DayGarden rules page"},
                rules="Read GROK_BRIEF.md before posting. Never post an item with requires_approval=true without a human's OK.",
                posts=len(items), wave_2_posts=sum(1 for e in items if e["wave"] == 2),
                waves={"1": "The original 30-day plan.", "2": "Formats from the competitor study (strategy/07, strategy/08)."})
    with open(os.path.join(HERE, "calendar.json"), "w", encoding="utf-8") as fh:
        json.dump(dict(meta=meta, posts=items), fh, ensure_ascii=False, indent=2)
    cols = ["id", "day", "date", "weekday", "time", "timezone", "platform", "format", "theme", "assets", "caption", "hashtags",
            "alt_text", "link", "requires_approval", "approval_reason", "notes", "status", "wave"]
    with open(os.path.join(HERE, "calendar.csv"), "w", newline="", encoding="utf-8") as fh:
        w = csv.writer(fh)
        w.writerow(cols)
        for e in items:
            w.writerow([" | ".join(e[c]) if isinstance(e[c], list) else e[c] for c in cols])
    lines = [f"# 30-Day Calendar · launch {launch} · times in {TZ}", "",
             "Generated by `build_calendar.py`. To move the launch: `python3 build_calendar.py --launch YYYY-MM-DD`.", "",
             "| ID | Day | Date | Time | Platform | Format | Theme | First asset | Approval |", "|---|---|---|---|---|---|---|---|---|"]
    for e in items:
        first = e["assets"][0] if e["assets"] else ""
        more = f" (+{len(e['assets'])-1})" if len(e["assets"]) > 1 else ""
        lines.append(f"| {e['id']} | {e['day']} | {e['weekday']} {e['date']} | {e['time']} | {e['platform']} | {e['format']} | {e['theme']} | "
                     f"`{first}`{more} | {'⚠️ ' + e['approval_reason'] if e['requires_approval'] else ''} |")
    with open(os.path.join(HERE, "calendar.md"), "w", encoding="utf-8") as fh:
        fh.write("\n".join(lines) + "\n")
    print(len(items), "posts")


if __name__ == "__main__":
    main()
