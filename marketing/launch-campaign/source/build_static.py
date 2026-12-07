"""Render every static asset of the launch campaign into ../assets.

    python3 build_static.py            # everything
    python3 build_static.py posters    # one group: posters, carousels, comparisons, quotes, ads, banners, pinterest, ph, appstore, brand
"""
import os
import sys

import render
import posters as P
import extras as X
from layouts import F, slide_shell
from kit import logo_svg, C, lockup

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "assets"))
SIZES = {"feed": (1080, 1350), "story": (1080, 1920), "square": (1080, 1080), "landscape": (1200, 628), "pin": (1000, 1500), "ph": (1270, 760)}

ADS = [
    # id, poster id, ground, eyebrow, headline (landscape), sub (landscape), landscape visual
    ("ad-01-lose-weight-not-yourself", "p01-lose-weight-not-yourself", "night", "The calm calorie tracker", "Lose weight.<br><em>Not yourself.</em>",
     "Every logged day grows a flower. Rest days never break your garden.", "home"),
    ("ad-02-snap-say-scan", "p02-snap-say-scan", "linen", "Logging, in seconds", "Snap it. Say it.<br><em>Scan it.</em>",
     "Photo, voice, barcode or your own words. Rafe estimates; you edit anything.", "result"),
    ("ad-03-rest-days", "p04-rest-days", "linen", "No streak to lose", "Rest days never<br><em>break a garden.</em>",
     "A day off is a seed, not a failure. Calm calorie tracking for women.", "rest"),
    ("ad-04-coral-heart", "p10-coral-heart", "linen", "Over your goal", "A coral heart.<br><em>Not a red alarm.</em>",
     "Going over is information, never a grade.", "coral"),
    ("ad-05-every-season", "p05-every-season", "night", "Everyday · Cycle · Pregnancy · Nursing", "Every season<br><em>of you.</em>",
     "Everyday, cycle-aware, pregnancy and nursing.", "stages"),
    ("ad-06-pregnancy", "p06-pregnancy", "petal", "Pregnancy", "Nourish <em>both of you.</em>",
     "Rafe never sets a weight‑loss goal while you're pregnant.", "preg"),
    ("ad-07-water-widget", "p11-water-widget", "dusk", "From your Home Screen", "Water in<br><em>one tap.</em>",
     "+250 or +500 ml from the widget, without opening the app.", "widget"),
    ("ad-08-no-card", "p18-no-card-no-countdown", "linen", "Free to start", "No card.<br><em>No countdown.</em>",
     "3 photo scans and 3 voice logs free. Rafe Pro when you want more.", "seed"),
]

PINS = ["p01-lose-weight-not-yourself", "p03-one-flower-a-day", "p04-rest-days", "p05-every-season", "p13-notes-not-rules",
        "p20-30daygarden-challenge", "p06-pregnancy", "p08-write-it-your-way"]

PH = [
    ("ph-gallery-01", "night", "Introducing Rafe", "Lose weight.<br><em>Not yourself.</em>", "The calm calorie tracker for every season of a woman.", "home"),
    ("ph-gallery-02", "linen", "Logging", "Snap it. Say it.<br><em>Scan it.</em>", "Photo AI, voice, barcode, nutrition labels or your own words, in 10 languages.", "result"),
    ("ph-gallery-03", "night", "The garden", "Rest days never<br><em>break a garden.</em>", "Every logged day grows a flower. Each meal is a petal.", "garden"),
    ("ph-gallery-04", "petal", "Life stages", "Notes, <em>not rules.</em>", "Cycle-aware, pregnancy and nursing modes, with guardrails built into the code.", "cycle"),
    ("ph-gallery-05", "dusk", "Made to live with", "Water in<br><em>one tap.</em>", "Widgets, Control Center, Apple Health and five themes.", "widget"),
]


def out(*parts):
    return os.path.join(ROOT, *parts)


def run(groups):
    r = render.Renderer()
    n = 0

    def png(body, size, path, bg="#000"):
        nonlocal n
        w, h = size
        r.png(body, w, h, path, bg=bg)
        n += 1

    if "posters" in groups:
        for s in P.POSTERS:
            for fmt in ("feed", "story", "square"):
                png(P.build(s, fmt, F), SIZES[fmt], out("posters", s["id"], f"{s['id']}_{fmt}.jpg"))

    if "carousels" in groups:
        _, sets = X.carousels()
        f = F("feed")
        for name, (_, slides) in sets.items():
            grounds = X.SLIDE_GROUNDS[name]
            for i, inner in enumerate(slides):
                body = slide_shell(f, grounds[i], inner, i + 1, len(slides), swipe=i + 1 < len(slides))
                png(body, SIZES["feed"], out("carousels", name, f"{name}_slide-{i+1:02d}.jpg"))

    if "comparisons" in groups:
        for fmt in ("feed", "square", "story"):
            png(X.comparison(fmt), SIZES[fmt], out("comparisons", f"cmp-01-most-apps-vs-rafe_{fmt}.jpg"))
        for fmt in ("feed", "story"):
            png(X.counting_vs_noticing(fmt), SIZES[fmt], out("comparisons", f"cmp-02-counting-vs-noticing_{fmt}.jpg"))

    if "quotes" in groups:
        from layouts import quote_card
        for qid, g, line in X.QUOTES:
            for fmt in ("feed", "story"):
                png(quote_card(F(fmt), g, line, number="FROM INSIDE RAFE"), SIZES[fmt], out("quotes", f"{qid}_{fmt}.jpg"))

    if "ads" in groups:
        by_id = {s["id"]: s for s in P.POSTERS}
        for aid, pid, g, eb, hl, sub, kind in ADS:
            s = by_id[pid]
            for fmt in ("feed", "story", "square"):
                png(P.build(s, fmt, F, ad=True), SIZES[fmt], out("ads", aid, f"{aid}_{fmt}.jpg"))
            png(X.landscape("landscape", g, eb, hl, sub, kind), SIZES["landscape"], out("ads", aid, f"{aid}_landscape.jpg"))

    if "pinterest" in groups:
        by_id = {s["id"]: s for s in P.POSTERS}
        for i, pid in enumerate(PINS, 1):
            png(P.build(by_id[pid], "pin", F), SIZES["pin"], out("pinterest", f"pin-{i:02d}-{pid[4:]}.jpg"))

    if "ph" in groups:
        for pid, g, eb, hl, sub, kind in PH:
            png(X.landscape("ph", g, eb, hl, sub, kind, cta=False, hs=70), SIZES["ph"], out("product-hunt", f"{pid}.jpg"))
        png(X.avatar(True, 240), (240, 240), out("product-hunt", "ph-thumbnail-240.png"))

    if "banners" in groups:
        png(X.banner(1500, 500), (1500, 500), out("banners", "x-header-1500x500.jpg"))
        png(X.banner(1584, 396), (1584, 396), out("banners", "linkedin-cover-1584x396.jpg"))
        png(X.banner(1640, 624), (1640, 624), out("banners", "facebook-cover-1640x624.jpg"))
        png(X.banner(2560, 1440, safe=(1546, 423)), (2560, 1440), out("banners", "youtube-channel-2560x1440.jpg"))

    if "brand" in groups:
        png(X.avatar(True), (1080, 1080), out("brand", "rafe-avatar-night-1080.png"))
        png(X.avatar(False), (1080, 1080), out("brand", "rafe-avatar-linen-1080.png"))
        png(f'<div style="position:absolute;inset:0;display:flex;align-items:center;justify-content:center">{logo_svg(900, False)}</div>',
            (1000, 1000), out("brand", "rafe-logo-color-on-light.png"), bg="transparent")
        png(f'<div style="position:absolute;inset:0;display:flex;align-items:center;justify-content:center">{logo_svg(900, True)}</div>',
            (1000, 1000), out("brand", "rafe-logo-color-on-dark.png"), bg="transparent")
        png(f'<div style="position:absolute;inset:0;display:flex;align-items:center;justify-content:center;background:{C["linen"]}">{lockup(150, False)}</div>',
            (1400, 600), out("brand", "rafe-lockup-light.png"))
        png(f'<div style="position:absolute;inset:0;display:flex;align-items:center;justify-content:center;background:{C["night"]}">{lockup(150, True)}</div>',
            (1400, 600), out("brand", "rafe-lockup-dark.png"))
        os.makedirs(out("brand"), exist_ok=True)
        for dark, name in ((False, "rafe-logo-on-light.svg"), (True, "rafe-logo-on-dark.svg")):
            with open(out("brand", name), "w") as fh:
                fh.write(logo_svg(1000, dark).replace("<svg ", '<svg xmlns="http://www.w3.org/2000/svg" ', 1))

    if "appstore" in groups:
        for aid, g, hl, sub, kind in X.APPSTORE:
            png(X.appstore(g, hl, sub, kind), (1290, 2796), out("app-store", f"{aid}.jpg"))

    r.close()
    return n


if __name__ == "__main__":
    allg = ["posters", "carousels", "comparisons", "quotes", "ads", "pinterest", "ph", "banners", "brand", "appstore"]
    groups = sys.argv[1:] or allg
    print(run(groups), "files")
