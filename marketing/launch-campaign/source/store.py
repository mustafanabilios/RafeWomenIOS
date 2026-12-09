"""App Store screenshots for Rafe's product page optimization test.

    python3 store.py                 # every treatment
    python3 store.py A               # one treatment
    python3 store.py --prep          # prepare real captures in ../store-screens/captures/

Canvas: 1320 x 2868 (6.9-inch iPhone). Output: ../assets/app-store-test/<treatment>/NN-<slug>.jpg

Phones show REAL app captures when ../store-screens/captures/<shot>.png exists
(see SHOTS); otherwise a redrawn stand-in of the same screen, marked in the log.
"""
import json
import os
import sys

from kit import (C, phone, status_bar, scr_wrap, screen_home, screen_result, screen_stem, screen_talk, screen_garden,
                 screen_stages, widget_medium, flower, bud, seed, icon)
from layouts import GROUNDS
import posters as P
import render

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, ".."))
CAPS = os.path.join(ROOT, "store-screens", "captures")
RAW = os.path.join(ROOT, "store-screens", "raw")
OUT = os.path.join(ROOT, "assets", "app-store-test")
W, H = 1320, 2868

# Real captures, 828x1792 (iPhone, 390:844). raw/ stays out of git: the widget
# capture is a personal Home Screen; only the cropped widget is kept.
SHOTS = {
    "write": "Add meal, typed meal, Camera/Barcode/Talk",
    "result": "Review your meal: What's inside",
    "home-stem": "Home, Breakfast stem open",
    "home": "Home top: ring, macros",
    "garden": "Insights > Garden, top",
    "garden-day": "Garden scrolled: a day over goal selected",
    "seasons": "Profile: Which season are you in?",
    "widget-screen": "Home Screen with the medium widget (cropped to the widget)",
}

# Status bar areas to clear before drawing a clean 9:41 bar: (x0, y0, x1, y1, source row)
# Columns are copied down from the source row, which keeps vertical edges intact.
CLEAR = {
    "write": [(0, 0, 828, 92, 92)],          # sheet: grey backdrop above it
    "result": [(0, 0, 828, 92, 92)],
    "default": [(40, 18, 165, 78, 80), (630, 18, 812, 78, 80)],
}
# Pieces of captures reused at slide scale: name -> (shot, box, corner radius)
CROPS = {
    "widget": ("widget-screen", (58, 960, 768, 1293), 44),
    "row-pregnant": ("seasons", (60, 1337, 768, 1446), 26),
    "row-breastfeeding": ("seasons", (60, 1466, 768, 1575), 26),
    "day-23": ("garden-day", (258, 282, 366, 392), 22),
}


def _rounded(im, r):
    from PIL import Image, ImageDraw
    big = 4
    m = Image.new("L", (im.width * big, im.height * big), 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, m.width - 1, m.height - 1), r * big, fill=255)
    im = im.convert("RGBA")
    im.putalpha(m.resize(im.size, Image.LANCZOS))
    return im


def prep_captures():
    """raw/<shot>.png -> captures/<shot>.png with the status bar cleared, plus crops."""
    from PIL import Image
    os.makedirs(CAPS, exist_ok=True)
    meta = {}
    for key in SHOTS:
        src = os.path.join(RAW, key + ".png")
        if not os.path.exists(src):
            continue
        im = Image.open(src).convert("RGB")
        w, h = im.size
        want = 844 / 390
        if abs(h / w - want) > .01:
            nh = round(w * want)
            im = im.crop((0, 0, w, nh)) if h > nh else im
        sx = im.width / 828
        for x0, y0, x1, y1, row in CLEAR.get(key, CLEAR["default"]):
            x0, y0, x1, y1, row = (round(v * sx) for v in (x0, y0, x1, y1, row))
            for x in range(x0, x1):
                c = im.getpixel((x, row))
                for y in range(y0, y1):
                    im.putpixel((x, y), c)
        px = im.getpixel((20, round(100 * sx)))
        lum = (0.2126 * px[0] + 0.7152 * px[1] + 0.0722 * px[2]) / 255
        meta[key] = {"dark": lum < 0.5}
        if key != "widget-screen":
            im.save(os.path.join(CAPS, key + ".png"))
        print("prepared", key, im.size, "dark" if lum < .5 else "light")
    for name, (key, box, r) in CROPS.items():
        src = os.path.join(RAW, key + ".png")
        if os.path.exists(src):
            _rounded(Image.open(src).convert("RGB").crop(box), r).save(os.path.join(CAPS, name + ".png"))
            print("cropped", name)
    with open(os.path.join(CAPS, "meta.json"), "w") as fh:
        json.dump(meta, fh, indent=1)


def _meta():
    p = os.path.join(CAPS, "meta.json")
    return json.load(open(p)) if os.path.exists(p) else {}


def cap(name):
    return f"file://{os.path.join(CAPS, name + '.png')}"


USED_STANDINS = []


def shot(key):
    """Screen HTML at 390x844: the real capture, else a redrawn stand-in."""
    if key == "widget":
        return widget_screen()
    p = os.path.join(CAPS, key + ".png")
    if os.path.exists(p):
        dark = _meta().get(key, {}).get("dark", False)
        return (f'<div style="position:absolute;inset:0;background:#000">'
                f'<img src="file://{p}" style="position:absolute;inset:0;width:390px;height:844px">'
                f'{status_bar(dark)}</div>')
    USED_STANDINS.append(key)
    return STANDINS[key]()


def widget_screen():
    """A plain Home Screen (no real apps) holding the real Rafe widget."""
    tiles = "".join(f'<div style="width:62px;height:62px;border-radius:15px;background:rgba(255,255,255,{a})"></div>'
                    for a in (.30, .24, .28, .22, .26, .3, .24, .28))
    have = os.path.exists(os.path.join(CAPS, "widget.png"))
    wid = (f'<img src="{cap("widget")}" style="width:338px;display:block">' if have
           else widget_medium(scale=338 / 364))
    if not have:
        USED_STANDINS.append("widget")
    return (f'<div style="position:absolute;inset:0;overflow:hidden">'
            f'<div style="position:absolute;inset:0;background:radial-gradient(120% 70% at 20% 0%,#F4DCC4 0%,#D9AEB4 42%,#7E8F8A 78%,#3F5650 100%)"></div>'
            f'<div style="position:absolute;top:76px;left:26px;right:26px;display:grid;grid-template-columns:repeat(4,62px);justify-content:space-between;row-gap:28px">{tiles}</div>'
            f'<div style="position:absolute;top:290px;left:26px">{wid}</div>'
            f'<div style="position:absolute;left:12px;right:12px;bottom:12px;height:88px;border-radius:34px;background:rgba(255,255,255,.22)"></div>'
            f'{status_bar(True)}</div>')


def _write_standin():
    return screen_talk()


STANDINS = {
    "write": _write_standin,
    "result": lambda: screen_result(),
    "home": lambda: screen_home(),
    "home-stem": lambda: screen_stem(),
    "garden": lambda: screen_garden(),
    "garden-day": lambda: screen_garden(),
    "seasons": lambda: screen_stages(2),
}


# ---------------------------------------------------------------------------
# Callouts: at most one per slide, built from pieces of the real captures
# ---------------------------------------------------------------------------

CARD = "border-radius:48px;background:#FFFDF9;box-shadow:0 60px 100px -36px rgba(15,31,28,.6),0 2px 0 rgba(255,255,255,.6) inset"


def callout_heart():
    """A sheet rising from the bottom: the real Nov 23 cell, and what the coral heart means."""
    return (f'<div style="position:absolute;inset:0;border-radius:72px 72px 0 0;background:#FFFDF9;'
            f'box-shadow:0 -40px 90px -30px rgba(15,31,28,.45);padding:0 84px 40px;display:flex;gap:56px;align-items:center">'
            f'<img src="{cap("day-23")}" style="width:330px;height:335px;flex:none">'
            f'<div style="padding-top:6px"><div style="font:700 26px Inter;letter-spacing:.16em;color:{C["coral"]}">CORAL HEART · OVER YOUR GOAL</div>'
            f'<div style="font:600 66px/1.08 Playfair;color:{C["ink"]};margin-top:18px">1,817 of 1,675 kcal</div>'
            f'<div style="font:500 42px/1.4 Inter;color:{C["ink2"]};margin-top:16px">A little over. Information,<br>never a grade.</div></div></div>')


def callout_widget():
    return (f'<div style="filter:drop-shadow(0 60px 70px rgba(15,31,28,.42))">'
            f'<img src="{cap("widget")}" style="width:1120px;display:block"></div>')


# ---------------------------------------------------------------------------
# Treatments
# ---------------------------------------------------------------------------
# Each slide: (slug, eyebrow, headline, shot, callout, callout_css)
# Headlines use <em> for the brand italic. Eyebrows carry search words
# (Apple reads screenshot text). Every phone shows a real capture.

S = {
    "log": ("log", "AI calorie counter", "Type it. Snap it.<br><em>Rafe counts it.</em>", "write", None, None),
    "inside": ("inside", "Calorie & macro counter", "See what's inside<br><em>every bite.</em>", "result", None, None),
    "stem": ("stem", "Your food diary", "Every meal grows<br><em>leaf by leaf.</em>", "home-stem", None, None),
    "day": ("day", "Calories, protein, carbs, fat", "Your whole day<br><em>at a glance.</em>", "home", None, None),
    "garden": ("garden", "A garden, not a streak", "Rest days never<br><em>break your garden.</em>", "garden", None, None),
    "seasons": ("seasons", "Calorie tracker for women", "Made for every<br><em>season of you.</em>", "seasons", None, None),
    "promise": ("promise", "The calm calorie tracker", "Lose weight.<br><em>Not yourself.</em>", "home", None, None),
    "heart": ("heart", "No red alarms", "Over your goal?<br><em>A coral heart.</em>", "garden-day", callout_heart,
              "left:0;right:0;top:2085px;bottom:0"),
    "garden-b": ("garden", "Rest days count", "Your garden<br><em>never breaks.</em>", "garden", None, None),
    "care": ("care", "Pregnancy & breastfeeding", "Gentle targets<br><em>when it matters.</em>", None, None, None),
    "water": ("water", "Water from your Home Screen", "One tap.<br><em>No app to open.</em>", "widget", callout_widget,
              "left:0;right:0;top:1640px;display:flex;justify-content:center"),
}

TREATMENTS = {
    # A: the category's proven formula. Lead with how fast logging is.
    "A": dict(name="Quick logging", ground="night",
              slides=[S[k] for k in ("log", "inside", "stem", "day", "garden", "seasons")]),
    # B: Rafe's own promise. Lead with how it feels.
    "B": dict(name="Kind by design", ground="dawn",
              slides=[S[k] for k in ("promise", "heart", "garden-b", "log", "stem", "seasons")]),
    # C: the niche Rafe can own. Lead with life stages.
    "C": dict(name="Every season", ground="petal",
              slides=[S[k] for k in ("seasons", "care", "log", "garden", "stem", "water")]),
}


def vine(i, g):
    """A stem that runs across slides 1-3, so the first three read as one picture in search."""
    gr = GROUNDS[g]
    col = gr["acc"]
    leaf = C["sage"] if gr["dark"] else "#9DB8A8"
    d = ("M -60 2560 C 300 2440, 520 2760, 860 2620 S 1240 2360, 1500 2480 S 1980 2760, 2300 2600 "
         "S 2760 2380, 3020 2470 S 3560 2700, 4040 2540")
    leaves = ""
    for x, y, a in ((120, 2500, -30), (1230, 2420, 20), (1420, 2470, -150), (2560, 2470, 30), (2740, 2420, -140),
                    (3860, 2600, 25)):
        leaves += (f'<path d="M0 0 C 30 -34 80 -30 104 0 C 80 30 30 34 0 0Z" fill="{leaf}" opacity=".85" '
                   f'transform="translate({x} {y}) rotate({a})"/>')
    return (f'<svg width="{3*W}" height="{H}" style="position:absolute;left:{-i*W}px;top:0;z-index:4;overflow:visible">'
            f'<path d="{d}" fill="none" stroke="{col}" stroke-width="7" stroke-linecap="round" opacity=".8"/>{leaves}</svg>'
            f'<div style="position:absolute;left:{-i*W}px;top:0;width:{3*W}px;height:{H}px;z-index:4">'
            f'<div style="position:absolute;left:1236px;top:2290px">{flower(5, 150, C["butter"])}</div>'
            f'<div style="position:absolute;left:2560px;top:2320px">{flower(6, 130, C["petal"] if g != "petal" else C["butter"])}</div></div>')


def care_board(g):
    """C2: the Pregnant and Breastfeeding rows from the app's season picker, and what each one changes."""
    gr = GROUNDS[g]

    def card(row, line, tilt):
        return (f'<div style="{CARD};padding:40px 40px 50px;transform:rotate({tilt}deg)">'
                f'<img src="{cap(row)}" style="width:1000px;display:block">'
                f'<div style="font:600 54px/1.25 Playfair;color:{C["ink"]};margin:38px 14px 0">{line}</div></div>')
    return (f'<div style="position:absolute;left:84px;right:84px;top:960px;z-index:10;display:flex;flex-direction:column;gap:120px">'
            + card("row-pregnant", "No weight-loss goal while you\'re pregnant.", -1.5)
            + card("row-breastfeeding", "No calorie deficit in the first 8 weeks after birth.", 1.2)
            + '</div>'
            f'<div style="position:absolute;left:0;right:0;bottom:-40px;height:520px;z-index:5;display:flex;justify-content:center;align-items:flex-end;gap:36px;opacity:.95">'
            f'{flower(5, 230, C["butter"])}{bud(120, C["pine"])}{flower(6, 300, "#F2C4CC")}{bud(100, C["pine"])}{flower(5, 210, C["butter"])}</div>')


def slide(t, i, s):
    tr = TREATMENTS[t]
    g = tr["ground"]
    gr = GROUNDS[g]
    slug, eyebrow, head, key, call, css = s
    sub = None
    css_text = f"""
*{{box-sizing:border-box;margin:0;padding:0}}
.eb{{font:700 36px Inter;letter-spacing:.17em;text-transform:uppercase;color:{gr['acc']}}}
.hl{{font-family:Playfair;font-weight:600;font-size:132px;line-height:1.03;letter-spacing:-.022em;color:{gr['ink']}}}
.hl em{{font-family:CormI;font-style:italic;font-weight:600;font-size:1.12em;letter-spacing:-.01em;color:{gr['acc']}}}
.sub{{font:500 44px/1.3 Inter;color:{gr['soft']};margin-top:30px}}
"""
    text = (f'<div style="position:absolute;left:90px;right:90px;top:210px;text-align:center;z-index:20">'
            f'<div class="eb">{eyebrow}</div><div class="hl" style="margin-top:34px">{head}</div>'
            f'{f"<div class=sub>{sub}</div>" if sub else ""}</div>')
    top = 900 if sub else 820
    body = ""
    if key:
        glow = "rgba(143,214,186,.22)" if gr["dark"] else None
        body += f'<div style="position:absolute;left:0;right:0;top:{top}px;display:flex;justify-content:center;z-index:10">{phone(shot(key), 1060, glow=glow)}</div>'
    else:
        body += care_board(g)
    if call:
        body += f'<div style="position:absolute;{css};z-index:25">{call()}</div>'
    if i < 3:
        body += vine(i, g)
    bg = gr["bg"]
    return (f'<style>{css_text}</style><div style="position:absolute;inset:0;background:{bg};overflow:hidden">'
            f'<div style="position:absolute;inset:0;background-image:url(&quot;data:image/svg+xml;utf8,'
            f'<svg xmlns=\'http://www.w3.org/2000/svg\' width=\'240\' height=\'240\'><filter id=\'n\'><feTurbulence type=\'fractalNoise\' '
            f'baseFrequency=\'.8\' numOctaves=\'3\'/><feColorMatrix values=\'0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 .5 0\'/></filter>'
            f'<rect width=\'100%25\' height=\'100%25\' filter=\'url(%23n)\'/></svg>&quot;);opacity:{.10 if gr["dark"] else .07};mix-blend-mode:overlay"></div>'
            f'{text}{body}</div>')


def run(which):
    r = render.Renderer()
    n = 0
    for t in which:
        for i, s in enumerate(TREATMENTS[t]["slides"]):
            out = os.path.join(OUT, f"{t}-{TREATMENTS[t]['name'].lower().replace(' ', '-')}", f"{i+1:02d}-{s[0]}.jpg")
            os.makedirs(os.path.dirname(out), exist_ok=True)
            r.png(slide(t, i, s), W, H, out, bg="#000")
            n += 1
    r.close()
    if USED_STANDINS:
        print("stand-ins (no real capture yet):", sorted(set(USED_STANDINS)))
    return n


if __name__ == "__main__":
    args = sys.argv[1:]
    if "--prep" in args:
        prep_captures()
        args = [a for a in args if a != "--prep"]
    print(run(args or list(TREATMENTS)), "screenshots")
