"""Carousels, comparisons, quote cards, landscape ads, banners, Product Hunt and App Store screenshots."""
from kit import (C, phone, screen_home, screen_result, screen_stem, screen_talk, screen_garden, screen_meadow, screen_cycle,
                 screen_stages, widget_medium, insights_summary_card, theme_mini, THEMES, flower, bud, seed, icon, logo_svg,
                 lockup, wordmark, apple_glyphless_pill, scaled, ring, garden_grid, garden_legend, meadow_wreath)
from layouts import F, GROUNDS, text_css, slide_shell, slide_text, compare_rows, quote_card, place, poster, chrome
import posters as P


# ---------------------------------------------------------------------------
# Carousels
# ---------------------------------------------------------------------------

def _cover(f, g, eb, hl, sub, vis, hs=120):
    u = f.u
    return slide_text(f, g, eb, hl, sub, vis, hl=hs, top=200)


def _ui(f, g, eb, hl, body, screen, hs=86, w=560):
    u = f.u
    vis = place(phone(screen, w * u), f"left:50%;transform:translateX(-50%);bottom:{-w*u*0.95:.0f}px;z-index:10")
    fade = (f'<div style="position:absolute;left:0;right:0;bottom:0;height:{230*u:.0f}px;z-index:26;'
            f'background:linear-gradient(to top,{GROUNDS[g]["fade"]} 30%,{GROUNDS[g]["fade"]}00)"></div>')
    return slide_text(f, g, eb, hl, body, vis + fade, hl=hs, top=200)


def _cta(f, g, hl, sub, extra=""):
    u = f.u
    gr = GROUNDS[g]
    inner = (f'<div style="position:absolute;left:0;right:0;top:{300*u:.0f}px;display:flex;flex-direction:column;align-items:center;text-align:center;padding:0 {80*u:.0f}px">'
             f'{logo_svg(170*u, gr["dark"])}<div class="hl" style="font-size:{104*u:.0f}px;margin-top:{40*u:.0f}px">{hl}</div>'
             f'<div class="sub" style="margin-top:{30*u:.0f}px;max-width:{760*u:.0f}px">{sub}</div>'
             f'<div style="margin-top:{56*u:.0f}px">{apple_glyphless_pill("Free on the App Store", 92*u, gr["dark"])}</div>'
             f'<div style="margin-top:{26*u:.0f}px;font:500 {22*u:.0f}px Inter;color:{gr["soft"]}">iPhone · No card · No countdown</div>{extra}</div>')
    return inner


def _never(f, g, said, says):
    u = f.u
    gr = GROUNDS[g]
    return (f'<div style="position:absolute;left:{64*u:.0f}px;right:{64*u:.0f}px;top:{240*u:.0f}px">'
            f'<div class="eb">Other apps say</div>'
            f'<div style="font:600 {78*u:.0f}px/1.08 Inter;letter-spacing:-.03em;color:{gr["soft"]};margin-top:{24*u:.0f}px;'
            f'text-decoration:line-through;text-decoration-color:{C["coral"]};text-decoration-thickness:{6*u:.0f}px;opacity:.75">{said}</div>'
            f'<div style="display:flex;align-items:center;gap:{16*u:.0f}px;margin-top:{110*u:.0f}px">{logo_svg(64*u, gr["dark"])}'
            f'<span class="eb" style="color:{gr["acc"]}">Rafe says</span></div>'
            f'<div class="hl" style="font-size:{104*u:.0f}px;margin-top:{24*u:.0f}px">{says}</div></div>')


def _faq(f, g, q, a):
    u = f.u
    return (f'<div style="position:absolute;left:{64*u:.0f}px;right:{80*u:.0f}px;top:{260*u:.0f}px">'
            f'<div class="eb">Rafe, honestly</div><div class="hl" style="font-size:{92*u:.0f}px;margin-top:{26*u:.0f}px">{q}</div>'
            f'<div class="sub" style="margin-top:{44*u:.0f}px;font-size:{36*u:.0f}px;max-width:{880*u:.0f}px">{a}</div></div>'
            + place(flower(6, 300 * u, C["butter"]), f"right:{-60*u:.0f}px;bottom:{120*u:.0f}px;opacity:.9;transform:rotate(14deg)"))


def _legend_slide(f, g, eb, hl, body, mark, hs=110):
    u = f.u
    vis = place(mark, f"left:0;right:0;top:{760*u:.0f}px;display:flex;justify-content:center;z-index:10")
    return slide_text(f, g, eb, hl, body, vis, hl=hs, top=220)


def carousels():
    f = F("feed")
    u = f.u
    petals_row = "".join(f'<div style="display:flex;flex-direction:column;align-items:center;gap:{18*u:.0f}px">{flower(n, 120*u, C["butter"])}'
                         f'<span style="font:600 {22*u:.0f}px Inter;color:{C["ink2"]}">{n} meals</span></div>' for n in (2, 3, 4, 5, 6))
    colours_row = "".join(f'<div style="display:flex;flex-direction:column;align-items:center;gap:{18*u:.0f}px">{flower(5, 150*u, col)}'
                          f'<span style="font:600 {24*u:.0f}px Inter;color:{C["sage"]}">{t}</span></div>'
                          for col, t in ((C["mint"], "Protein led"), (C["butter"], "Carbs led"), (C["peri"], "Fat led")))
    sets = {
        "c01-how-rafe-works": ("night", [
            _cover(f, "night", "A 30-second tour", "How Rafe <em>works.</em>", "Five steps, one calm habit.",
                   place(phone(screen_home(), 560 * u), f"left:50%;transform:translateX(-50%);bottom:{-520*u:.0f}px")),
            _ui(f, "night", "01 · Tell Rafe what you ate", "Photo, voice, barcode or <em>your own words.</em>", "", screen_result()),
            _ui(f, "night", "02 · Check the estimate", "Every value is <em>yours to edit.</em>", "", screen_stem()),
            _ui(f, "night", "03 · Watch your day fill", "A ring, <em>not a scoreboard.</em>", "", screen_home()),
            _ui(f, "night", "04 · Grow your garden", "Each day you log <em>grows a flower.</em>", "", screen_garden()),
            slide_text(f, "night", "05 · Live with it", "Water from your <em>Home Screen.</em>", "+250 or +500 ml in one tap from the widget. Rafe stays closed.",
                       place(widget_medium(scale=2.4 * u), f"left:50%;transform:translateX(-50%);top:{760*u:.0f}px"), hl=92, top=220),
            _cta(f, "night", "Your garden <em>starts today.</em>", "Lose weight. Not yourself."),
        ]),
        "c02-diet-apps-vs-rafe": ("linen", [
            _cover(f, "linen", "A comparison", "Same food. <em>Different feeling.</em>", "What most calorie apps do, and what Rafe does instead.",
                   place(P.week_strip(u, 1.0), f"left:{64*u:.0f}px;right:{64*u:.0f}px;top:{880*u:.0f}px")),
            slide_text(f, "linen", "The streak", "Rest is <em>not failure.</em>", "", compare_rows(f, "linen", [("A streak that breaks when you rest", "Rest days never break a garden"),
                                      ("A red number when you go over", "A coral heart. Information, never a grade")], top=560, size=44), hl=100, top=220),
            slide_text(f, "linen", "The target", "Your life isn't <em>one season.</em>", "", compare_rows(f, "linen", [("One target for every week of your life", "Guidance shaped by your season"),
                                      ("Weight-loss goals for anyone, even if pregnant", "No weight-loss goal during pregnancy")], top=560, size=44), hl=100, top=220),
            slide_text(f, "linen", "The effort", "Tracking, <em>minus the grind.</em>", "", compare_rows(f, "linen", [("Weigh and type every gram", "Snap it, say it, scan it, or write it"),
                                      ("A trial countdown on day one", "No card. No countdown.")], top=560, size=44), hl=100, top=220),
            _cta(f, "linen", "Lose weight. <em>Not yourself.</em>", "Rafe: the calm calorie tracker for every season of you."),
        ]),
        "c03-every-season": ("night", [
            _cover(f, "night", "Every season of you", "One app. <em>Four seasons.</em>", "Rafe shapes its guidance around the stage of life you're in.",
                   place(phone(screen_stages(1), 540 * u), f"left:50%;transform:translateX(-50%);bottom:{-560*u:.0f}px")),
            slide_text(f, "night", "Season 01 · Everyday", "Balance, <em>tuned to you.</em>", "Targets from your body, activity and goal: lose weight, maintain or build strength.",
                       place(phone(screen_home(), 520 * u), f"left:50%;transform:translateX(-50%);bottom:{-600*u:.0f}px"), hl=104, top=220),
            slide_text(f, "petal", "Season 02 · Cycle-aware", "Notes, <em>not rules.</em>", "A gentle note for each phase. Period dates from Apple Health stay on your iPhone.",
                       place(phone(screen_cycle(), 520 * u), f"left:50%;transform:translateX(-50%);bottom:{-600*u:.0f}px"), hl=110, top=220),
            slide_text(f, "petal", "Season 03 · Pregnancy", "Nourish <em>both of you.</em>", "Rafe never sets a weight‑loss goal while you're pregnant. Your midwife guides the rest.",
                       place(P.preg_card(u * 0.92), f"left:{100*u:.0f}px;right:{100*u:.0f}px;top:{720*u:.0f}px"), hl=104, top=220),
            slide_text(f, "dawn", "Season 04 · Nursing", "Energy <em>comes first.</em>", "No calorie deficit for the first 8 weeks of breastfeeding.",
                       place(P.nursing_card(u * 0.92), f"left:{90*u:.0f}px;right:{90*u:.0f}px;top:{720*u:.0f}px"), hl=104, top=220),
            _cta(f, "night", "Every season <em>of you.</em>", "Pick yours when you start. Change it whenever life does."),
        ]),
        "c04-read-your-garden": ("linen", [
            _cover(f, "night", "A field guide", "How to read <em>your garden.</em>", "Sixty days, drawn in flowers.",
                   place(phone(screen_garden(), 560 * u), f"left:50%;transform:translateX(-50%);bottom:{-520*u:.0f}px")),
            _legend_slide(f, "linen", "A flower", "Each flower is <em>a day you logged.</em>", "Not a perfect day. Just a day you showed up.",
                          flower(5, 360 * u, C["butter"])),
            _legend_slide(f, "linen", "Petals", "Count the petals: <em>that's your meals.</em>", "One petal for every meal you logged, up to six.",
                          f'<div style="display:flex;gap:{36*u:.0f}px;align-items:flex-end">{petals_row}</div>', hs=100),
            _legend_slide(f, "linen", "Buds and seeds", "A bud is one meal. <em>A seed is rest.</em>",
                          "A quiet day is resting soil. Your garden can pause and still belong to you.",
                          f'<div style="display:flex;gap:{140*u:.0f}px;align-items:center">{bud(200*u, C["pine"])}{seed(int(60*u), "rgba(31,58,52,.3)")}</div>', hs=100),
            _legend_slide(f, "night", "Colour", "The colour is <em>what led your plate.</em>", "Mint for protein, butter for carbs, periwinkle for fat.",
                          f'<div style="display:flex;gap:{70*u:.0f}px">{colours_row}</div>', hs=100),
            _legend_slide(f, "linen", "The heart", "Over your goal? <em>A coral heart.</em>", "Information, never a grade.",
                          flower(6, 360 * u, C["butter"], over=True), hs=104),
            _cta(f, "linen", "Show us <em>your garden.</em>", "Share it on day 7, 14 and 30 with #30DayGarden."),
        ]),
        "c05-30daygarden": ("linen", [
            _cover(f, "linen", "#30DayGarden", "Grow a garden <em>in 30 days.</em>", "A challenge where rest days are allowed. That's the whole point.",
                   place(P.week_strip(u, 1.0), f"left:{64*u:.0f}px;right:{64*u:.0f}px;top:{900*u:.0f}px")),
            slide_text(f, "linen", "Step 01", "Log at least <em>one meal a day.</em>", "Photo, voice, barcode or words. It counts the second you save it.",
                       place(flower(3, 260 * u, C["butter"]), f"right:{90*u:.0f}px;bottom:{170*u:.0f}px"), hl=110, top=240),
            slide_text(f, "linen", "Step 02", "Rest <em>when you need to.</em>", "A rest day is a seed. Seeds count too. Nothing breaks.",
                       place(f'<div style="display:flex;align-items:center;gap:{40*u:.0f}px">{flower(4,150*u,C["butter"])}{seed(int(64*u), "rgba(31,58,52,.3)")}{flower(5,150*u,C["peri"])}</div>', f"left:{64*u:.0f}px;bottom:{200*u:.0f}px"), hl=110, top=240),
            slide_text(f, "night", "Step 03", "Share your Garden on <em>days 7, 14 and 30.</em>", "Insights → Garden. Screenshot. Post with #30DayGarden and tag us.",
                       place(phone(screen_garden(), 470 * u), f"left:50%;transform:translateX(-50%);bottom:{-560*u:.0f}px"), hl=92, top=220),
            slide_text(f, "dawn", "Step 04", "We feature <em>5 gardens a week.</em>", "Featured gardeners get 3 months of Rafe Pro. No purchase needed. Rules in bio.",
                       place(meadow_wreath(int(520 * u), 14), f"left:50%;transform:translateX(-50%);top:{720*u:.0f}px"), hl=100, top=220),
            _cta(f, "linen", "Your first flower <em>is today.</em>", "#30DayGarden · Rest days allowed."),
        ]),
        "c06-things-rafe-will-never-say": ("night", [
            _cover(f, "night", "A short list", "Things Rafe will <em>never</em> say to you.", "",
                   place(f'<div style="display:flex;gap:{30*u:.0f}px;align-items:center">{flower(6,140*u,C["butter"])}{bud(90*u)}{seed(int(24*u),"rgba(242,238,230,.35)")}{flower(4,110*u,C["petal"])}</div>',
                         f"left:{64*u:.0f}px;top:{820*u:.0f}px"), hs=118),
            _never(f, "night", "You broke your 12-day streak.", "Rest days never <em>break a garden.</em>"),
            _never(f, "night", "You're 215 kcal over. Burn it off?", "A coral heart. <em>Never a grade.</em>"),
            _never(f, "petal", "Pregnant? Set a weight‑loss goal!", "Weight‑loss goals are <em>off in pregnancy.</em>"),
            _never(f, "night", "Weigh every single gram.", "Snap it. Say it. <em>Edit anything.</em>"),
            _never(f, "linen", "Your free trial ends in 3 days.", "No card. <em>No countdown.</em>"),
            _cta(f, "night", "Lose weight. <em>Not yourself.</em>", "Rafe: the calm calorie tracker for every season of you."),
        ]),
        "c07-rafe-honestly-faq": ("linen", [
            _cover(f, "linen", "FAQ", "Rafe, <em>honestly.</em>", "The questions you asked us, answered plainly.",
                   place(logo_svg(320 * u, False), f"right:{80*u:.0f}px;bottom:{160*u:.0f}px")),
            _faq(f, "linen", "Is it free?", "Free to start: no card, no countdown. You get 3 AI photo scans and 3 voice logs. Rafe Pro unlocks unlimited, weekly, monthly or yearly. Prices are in the App Store for your country."),
            _faq(f, "linen", "Is the AI accurate?", "It gives an <b>estimate</b>, and you can edit every number. Tap “what's inside” to fix a single item. Barcodes and nutrition labels give you the printed values."),
            _faq(f, "night", "Where does my data go?", "Period dates from Apple Health stay on your iPhone. Meal photos and voice go to Google's Gemini only when you choose to use them; voice isn't stored. Nutrition labels are read on your device."),
            _faq(f, "linen", "Do I have to lose weight?", "No. Choose lose weight, maintain or build strength. If you're pregnant, weight loss isn't offered at all, and for the first 8 weeks of nursing there's no deficit."),
            _faq(f, "petal", "Android?", "iPhone only for now. It's built with the newest iOS features: Home Screen and Lock Screen widgets, Control Center, Apple Health."),
            _cta(f, "linen", "Any other <em>questions?</em>", "Ask in the comments. A real person answers."),
        ]),
    }
    out = {}
    for name, (g0, slides) in sets.items():
        grounds = []
        for i, s in enumerate(slides):
            g = g0
            # slides that set their own ground carry it in their first eyebrow style; detect by builder
            grounds.append(g)
        out[name] = slides
    return out, sets


# ground per slide (kept explicit so text colours match the background)
SLIDE_GROUNDS = {
    "c01-how-rafe-works": ["night"] * 7,
    "c02-diet-apps-vs-rafe": ["linen"] * 5,
    "c03-every-season": ["night", "night", "petal", "petal", "dawn", "night"],
    "c04-read-your-garden": ["night", "linen", "linen", "linen", "night", "linen", "linen"],
    "c05-30daygarden": ["linen", "linen", "linen", "night", "dawn", "linen"],
    "c06-things-rafe-will-never-say": ["night", "night", "night", "petal", "night", "linen", "night"],
    "c07-rafe-honestly-faq": ["linen", "linen", "linen", "night", "linen", "petal", "linen"],
}


# ---------------------------------------------------------------------------
# Comparison singles
# ---------------------------------------------------------------------------

COMPARE_ROWS = [("A streak that breaks when you rest", "Rest days never break a garden"),
                ("A red number when you go over", "A coral heart: information, never a grade"),
                ("One target all month, every month", "Guidance shaped by your season"),
                ("Weight-loss goals even in pregnancy", "No weight-loss goal while pregnant"),
                ("Weigh and type every gram", "Snap, say, scan or write it"),
                ("A trial countdown on day one", "No card. No countdown.")]


def comparison(fmt):
    f = F(fmt)
    u = f.u
    g = "linen"
    gr = GROUNDS[g]
    top = {"feed": 480, "square": 360, "story": 720}[fmt]
    rows = COMPARE_ROWS if fmt != "square" else COMPARE_ROWS[:5]
    head = (f'<div style="position:absolute;left:{64*u:.0f}px;right:{64*u:.0f}px;top:{(170 if fmt!="story" else 330)*u:.0f}px">'
            f'<div class="eb">Side by side</div><div class="hl" style="font-size:{(84 if fmt!="square" else 68)*u:.0f}px;margin-top:{22*u:.0f}px">'
            f'Most calorie apps <em>vs Rafe.</em></div></div>')
    body = head + compare_rows(f, g, rows, top=top, size=(31 if fmt != "square" else 27))
    return (f'<style>{text_css(gr, f)}</style><div class="grain" style="position:absolute;inset:0;background:{gr["bg"]}">{body}'
            f'{chrome(gr, f, "SIDE BY SIDE", "brand")}</div>')


def counting_vs_noticing(fmt="feed"):
    f = F(fmt)
    u = f.u
    left = [("Counting", None), ("1,890 / 1,675", "#D0453A"), ("Streak: 0", "#9A948C"), ("Over limit", "#D0453A"), ("Try harder tomorrow", "#9A948C")]
    right = [("Noticing", None), ("A full bloom day", C["mint"]), ("A seed on Wednesday", C["cream"]), ("A coral heart", C["coralL"]), ("Your garden, your pace", C["butter"])]
    H = f.H
    def col(items, dark, bg, fam):
        rows = []
        for i, (t, c) in enumerate(items):
            if i == 0:
                rows.append(f'<div style="font:{"800" if fam=="Inter" else "500"} {64*u:.0f}px {fam};color:{C["ink"] if not dark else C["cream"]};margin-bottom:{40*u:.0f}px;'
                            f'{"font-style:italic;" if fam=="CormI" else ""}letter-spacing:-.02em">{t}</div>')
            else:
                rows.append(f'<div style="font:{"700" if fam=="Inter" else "500"} {40*u:.0f}px {"Inter" if fam=="Inter" else "Playfair"};color:{c};padding:{26*u:.0f}px 0;'
                            f'border-top:1.5px solid {"rgba(0,0,0,.1)" if not dark else "rgba(242,238,230,.14)"}">{t}</div>')
        return f'<div style="flex:1;background:{bg};padding:{(300 if fmt!="story" else 420)*u:.0f}px {50*u:.0f}px {60*u:.0f}px">{"".join(rows)}</div>'
    body = (f'<div style="position:absolute;inset:0;display:flex">{col(left, False, "#E9E6E1", "Inter")}'
            f'{col(right, True, GROUNDS["night"]["bg"], "CormI")}</div>'
            f'<div style="position:absolute;left:0;right:0;top:{(150 if fmt!="story" else 290)*u:.0f}px;text-align:center;z-index:5">'
            f'<span style="display:inline-block;background:{C["petal"]};color:{C["plum"]};border-radius:40px;padding:{12*u:.0f}px {30*u:.0f}px;font:600 {24*u:.0f}px Inter;letter-spacing:.12em">SAME DAY. TWO APPS.</span></div>'
            f'<div style="position:absolute;right:{50*u:.0f}px;bottom:{(70 if fmt!="story" else 250)*u:.0f}px;display:flex;align-items:center;gap:{10*u:.0f}px;z-index:5">'
            f'{logo_svg(50*u, True)}<span style="font:700 {28*u:.0f}px Playfair;color:{C["cream"]}">Rafe</span></div>'
            f'<div style="position:absolute;right:{50*u:.0f}px;top:{(380 if fmt!="story" else 500)*u:.0f}px;z-index:5">{flower(6, 130*u, C["butter"])}</div>')
    return f'<style>{text_css(GROUNDS["night"], f)}</style><div class="grain" style="position:absolute;inset:0">{body}</div>'


QUOTES = [
    ("q01-snapshot-not-a-score", "linen", "A day is a snapshot, not a score."),
    ("q02-resting-soil", "night", "A quiet day is resting soil. Your garden can pause and still belong to you."),
    ("q03-dewdrop", "dusk", "Water logged today leaves a dewdrop on the flower. It is a small note, not a rule."),
    ("q04-never-a-grade", "dawn", "The size shows how today's calories compare with your target. It is information, never a grade."),
    ("q05-every-day-a-seed", "petal", "Every day in Rafe starts as a seed. You plant it by telling Rafe what you ate."),
]


# ---------------------------------------------------------------------------
# Landscape (ads 1200x628, Product Hunt 1270x760)
# ---------------------------------------------------------------------------

def landscape(fmt, g, eb, hl, sub, visual_kind, cta=True, hs=74):
    f = F(fmt)
    u = f.H / 628
    gr = GROUNDS[g]
    W, H = f.W, f.H
    text = (f'<div style="position:absolute;left:{56*u:.0f}px;top:{110*u:.0f}px;width:{W*0.5:.0f}px;z-index:30">'
            f'<div style="font:600 {15*u:.0f}px Inter;letter-spacing:.26em;text-transform:uppercase;color:{gr["acc"]}">{eb}</div>'
            f'<div class="hl" style="font-size:{hs*u:.0f}px;margin-top:{16*u:.0f}px">{hl}</div>'
            f'<div style="font:400 {21*u:.0f}px/1.45 Inter;color:{gr["soft"]};margin-top:{18*u:.0f}px;max-width:{W*0.44:.0f}px">{sub}</div>'
            + (f'<div style="margin-top:{28*u:.0f}px">{apple_glyphless_pill("Free on the App Store", 54*u, gr["dark"])}</div>' if cta else "") + '</div>')
    top = (f'<div style="position:absolute;left:{56*u:.0f}px;top:{38*u:.0f}px;display:flex;align-items:center;gap:{8*u:.0f}px;z-index:30">'
           f'{logo_svg(38*u, gr["dark"])}<span style="font:700 {21*u:.0f}px Playfair;color:{gr["ink"]}">Rafe</span></div>')
    vis_w = 330 * u
    screens = {"home": screen_home(), "result": screen_result(), "garden": screen_garden(), "stages": screen_stages(1),
               "talk": screen_talk(), "stem": screen_stem(), "cycle": screen_cycle(), "meadow": screen_meadow()}
    if visual_kind in screens:
        vis = place(phone(screens[visual_kind], vis_w, tilt=4), f"right:{90*u:.0f}px;top:{70*u:.0f}px;z-index:20")
    elif visual_kind == "widget":
        vis = place(widget_medium(scale=1.42 * u), f"right:{50*u:.0f}px;top:{220*u:.0f}px;z-index:20")
    elif visual_kind == "preg":
        vis = place(P.preg_card(0.62 * u), f"right:{50*u:.0f}px;top:{110*u:.0f}px;width:{500*u:.0f}px;z-index:20")
    elif visual_kind == "seed":
        vis = place(P.seed_card(0.6 * u), f"right:{90*u:.0f}px;top:{90*u:.0f}px;width:{440*u:.0f}px;z-index:20")
    elif visual_kind == "rest":
        vis = place(P.week_strip(0.5 * u, 1.0), f"right:{50*u:.0f}px;top:{270*u:.0f}px;width:{500*u:.0f}px;z-index:20")
    elif visual_kind == "coral":
        vis = place(f'<div style="background:#fff;border-radius:{30*u:.0f}px;padding:{34*u:.0f}px;display:flex;gap:{24*u:.0f}px;align-items:center;'
                    f'box-shadow:0 30px 60px -25px rgba(31,58,52,.35)">{flower(6, 130*u, C["butter"], over=True)}<div>'
                    f'<div style="font:500 {36*u:.0f}px Playfair;color:{C["ink"]}">1,890 kcal</div>'
                    f'<div style="font:500 {18*u:.0f}px/1.4 Inter;color:{C["ink2"]}">A little over your target.<br>Information, never a grade.</div></div></div>',
                    f"right:{60*u:.0f}px;top:{220*u:.0f}px;z-index:20")
    elif visual_kind == "themes":
        vis = place(f'<div style="display:flex">{"".join(f"<div style=\'margin:0 {-10*u:.0f}px;transform:rotate({(i-2)*4}deg) translateY({abs(i-2)*20*u:.0f}px)\'>{theme_mini(t, 110*u)}</div>" for i,t in enumerate(THEMES))}</div>',
                    f"right:{40*u:.0f}px;top:{130*u:.0f}px;z-index:20")
    else:
        vis = ""
    fade = (f'<div style="position:absolute;left:0;right:0;bottom:0;height:{90*u:.0f}px;z-index:25;'
            f'background:linear-gradient(to top,{gr["fade"]} 15%,{gr["fade"]}00)"></div>')
    return (f'<style>{text_css(gr, f)}</style><div class="grain {"dark" if gr["dark"] else ""}" style="position:absolute;inset:0;background:{gr["bg"]};overflow:hidden">'
            f'{vis}{fade}{text}{top}</div>')


# ---------------------------------------------------------------------------
# Banners and profile images
# ---------------------------------------------------------------------------

def banner(W, H, safe=None):
    u = H / 500
    gr = GROUNDS["night"]
    sx = (W - (safe[0] if safe else W)) / 2
    sy = (H - (safe[1] if safe else H)) / 2
    su = (safe[1] / 500) if safe else u
    SW = safe[0] if safe else W
    flowers = "".join(place(flower(n, s * su, col), f"left:{sx + SW*fx - s*su/2:.0f}px;top:{sy + fy*su:.0f}px;transform:rotate({r}deg);opacity:{o}")
                      for n, s, col, fx, fy, r, o in (
                          (6, 130, C["butter"], 0.86, 70, 8, 1), (5, 84, C["petal"], 0.80, 300, -10, .95),
                          (4, 100, C["peri"], 0.93, 230, 14, .95), (3, 64, C["mint"], 0.97, 400, 0, .9), (6, 58, C["butter"], 0.96, 40, 20, .85)))
    text = (f'<div style="position:absolute;left:{sx + 70*su:.0f}px;top:{sy + 120*su:.0f}px;z-index:20">'
            f'<div class="hl" style="font-size:{(96 if not safe else 104)*su:.0f}px;line-height:1">Lose weight. <em>Not yourself.</em></div>'
            f'<div style="font:500 {28*su:.0f}px Inter;color:{C["sage"]};margin-top:{22*su:.0f}px">The calm calorie tracker for every season of you · Free on iPhone</div></div>')
    return (f'<style>{text_css(gr, F("feed"))}</style><div class="grain dark" style="position:absolute;inset:0;background:{gr["bg"]};overflow:hidden">'
            f'{flowers}{text}</div>')


def avatar(dark=True, W=1080):
    bg = GROUNDS["night"]["bg"] if dark else GROUNDS["linen"]["bg"]
    return (f'<div class="grain {"dark" if dark else ""}" style="position:absolute;inset:0;background:{bg};display:flex;align-items:center;justify-content:center">'
            f'{logo_svg(W*0.66, dark)}</div>')


# ---------------------------------------------------------------------------
# App Store screenshots (1290 x 2796)
# ---------------------------------------------------------------------------

APPSTORE = [
    ("as-01-lose-weight-not-yourself", "night", "Lose weight.<br><em>Not yourself.</em>", "The calm calorie tracker for every season of you.", "home"),
    ("as-02-snap-say-scan", "linen", "Snap it. Say it.<br><em>Scan it.</em>", "Photo, voice, barcode or your own words. Edit anything.", "result"),
    ("as-03-whats-inside", "night", "See what's inside<br><em>every meal.</em>", "A leaf for every item. Fix any single value.", "stem"),
    ("as-04-rest-days", "dawn", "Rest days never<br><em>break a garden.</em>", "Each logged day grows a flower. Each meal is a petal.", "garden"),
    ("as-05-every-season", "petal", "Shaped around<br><em>your season.</em>", "Everyday, cycle-aware, pregnancy and nursing.", "cycle"),
    ("as-06-water-widget", "dusk", "Water in one tap,<br><em>from your Home Screen.</em>", "Widgets, Control Center and five themes.", "widget"),
]


def appstore(g, hl, sub, kind):
    W, H = 1290, 2796
    u = W / 1080
    gr = GROUNDS[g]
    f = F("feed")
    screens = {"home": screen_home(), "result": screen_result(), "stem": screen_stem(), "garden": screen_garden(), "cycle": screen_cycle()}
    if kind == "widget":
        vis = (place(phone(screen_home(), 860 * u), f"left:50%;transform:translateX(-50%);top:{1060*u:.0f}px;z-index:10;opacity:.95")
               + place(widget_medium(scale=2.75 * u), f"left:50%;transform:translateX(-50%);top:{820*u:.0f}px;z-index:20"))
    else:
        vis = place(phone(screens[kind], 860 * u), f"left:50%;transform:translateX(-50%);top:{760*u:.0f}px;z-index:10")
    text = (f'<div style="position:absolute;left:{80*u:.0f}px;right:{80*u:.0f}px;top:{230*u:.0f}px;text-align:center;z-index:20">'
            f'<div class="hl" style="font-size:{118*u:.0f}px">{hl}</div>'
            f'<div style="font:400 {36*u:.0f}px/1.4 Inter;color:{gr["soft"]};margin-top:{30*u:.0f}px">{sub}</div></div>')
    return (f'<style>{text_css(gr, f)}</style><div class="grain {"dark" if gr["dark"] else ""}" style="position:absolute;inset:0;background:{gr["bg"]};overflow:hidden">'
            f'{vis}{text}</div>')
