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

# Shot list (keys = capture file names the user sends, renamed)
SHOTS = {
    "photo-result": "Photo of a meal, AI result before saving",
    "home": "Home with 3-4 meals, ring part-filled",
    "home-stem": "Home with a meal's stem open",
    "talk": "Talk to log after speaking",
    "write": "Write it your way with the estimate",
    "garden": "Insights > Garden card",
    "seasons": "Season of life picker",
    "widget": "iPhone Home Screen with the medium Rafe widget",
    "heart": "A day over target: coral heart",
}


# ---------------------------------------------------------------------------
# Real captures
# ---------------------------------------------------------------------------

def prep_captures():
    """raw/<shot>.(png|jpg) -> captures/<shot>.png at the 390:844 screen ratio, status bar band cleared."""
    from PIL import Image
    os.makedirs(CAPS, exist_ok=True)
    meta = {}
    for name in sorted(os.listdir(RAW)) if os.path.isdir(RAW) else []:
        key, ext = os.path.splitext(name)
        if key not in SHOTS or ext.lower() not in (".png", ".jpg", ".jpeg", ".heic"):
            continue
        im = Image.open(os.path.join(RAW, name)).convert("RGB")
        w, h = im.size
        want = 844 / 390
        if h / w > want:            # taller than the frame: keep the top
            im = im.crop((0, 0, w, round(w * want)))
        elif h / w < want:          # wider: trim the sides
            nw = round(h / want)
            im = im.crop(((w - nw) // 2, 0, (w - nw) // 2 + nw, h))
        w, h = im.size
        band = round(h * 54 / 844)  # status bar height in the 390x844 frame
        px = im.getpixel((6, band + 4))
        im.paste(px, (0, 0, w, band))
        lum = (0.2126 * px[0] + 0.7152 * px[1] + 0.0722 * px[2]) / 255
        meta[key] = {"dark": lum < 0.5}
        im.save(os.path.join(CAPS, key + ".png"))
        print("prepared", key, im.size)
    with open(os.path.join(CAPS, "meta.json"), "w") as fh:
        json.dump(meta, fh, indent=1)


def _meta():
    p = os.path.join(CAPS, "meta.json")
    return json.load(open(p)) if os.path.exists(p) else {}


USED_STANDINS = []


def shot(key):
    """Screen HTML at 390x844: the real capture if we have it, else a redrawn stand-in."""
    p = os.path.join(CAPS, key + ".png")
    if os.path.exists(p):
        dark = _meta().get(key, {}).get("dark", False)
        return (f'<div style="position:absolute;inset:0;background:#000">'
                f'<img src="file://{p}" style="position:absolute;inset:0;width:390px;height:844px;object-fit:cover;object-position:top">'
                f'{status_bar(dark)}</div>')
    USED_STANDINS.append(key)
    return STANDINS[key]()


def _write_standin():
    inner = (f'<div style="position:absolute;top:70px;left:20px;right:20px">'
             f'<div style="font:600 12px Inter;letter-spacing:.2em;color:{C["sage"]}">WRITE IT YOUR WAY</div>'
             f'<div style="font:500 30px Playfair;color:{C["cream"]};margin-top:10px">What did you eat?</div>'
             f'<div style="margin-top:22px;border-radius:22px;background:{C["inset"]};padding:18px;font:500 17px/1.45 Inter;color:{C["cream"]};min-height:120px">'
             f'2 ladles of lentil soup and a piece of bread<span style="display:inline-block;width:2px;height:20px;background:{C["mint"]};vertical-align:-4px;margin-left:3px"></span></div>'
             f'<div style="margin-top:22px;border-radius:22px;background:{C["moss"]};padding:16px 18px">'
             + "".join(f'<div style="display:flex;justify-content:space-between;padding:9px 0;border-bottom:1px solid rgba(242,238,230,.08);font:500 15px Inter;color:{C["cream"]}">'
                       f'<span>{n}</span><span style="color:{C["sage"]}">{k} kcal</span></div>' for n, k in (("Lentil soup · 2 ladles", 300), ("Bread · 1 piece", 120)))
             + f'<div style="display:flex;justify-content:space-between;padding-top:12px;font:600 18px Inter;color:{C["cream"]}"><span>Estimate</span><span>420 kcal</span></div></div>'
             f'<div style="margin-top:18px;height:52px;border-radius:26px;background:{C["mint"]};color:{C["night"]};display:flex;align-items:center;justify-content:center;font:700 16px Inter">Save meal</div></div>')
    return scr_wrap(inner)


def _widget_standin():
    icons = "".join(f'<div style="width:62px;height:62px;border-radius:15px;background:rgba(255,255,255,{a})"></div>'
                    for a in (.34, .28, .3, .26, .24, .3, .28, .32))
    inner = (f'<div style="position:absolute;inset:0;background:linear-gradient(170deg,#E9C9B6 0%,#C9A3A6 45%,#6E7F88 100%)"></div>'
             f'<div style="position:absolute;top:74px;left:20px;right:20px">{widget_medium(scale=1.0)}</div>'
             f'<div style="position:absolute;top:290px;left:28px;right:28px;display:grid;grid-template-columns:repeat(4,62px);justify-content:space-between;row-gap:30px">{icons}</div>')
    return f'<div style="position:absolute;inset:0;overflow:hidden">{inner}{status_bar(True)}</div>'


STANDINS = {
    "photo-result": lambda: screen_result(),
    "home": lambda: screen_home(),
    "home-stem": lambda: screen_stem(),
    "talk": lambda: screen_talk(),
    "write": _write_standin,
    "garden": lambda: screen_garden(),
    "seasons": lambda: screen_stages(2),
    "widget": _widget_standin,
    "heart": lambda: screen_home(logged=1890, target=1675, frac=1.0),
}


# ---------------------------------------------------------------------------
# Callouts: one per slide at most, drawn at slide scale
# ---------------------------------------------------------------------------

def _chip(text, bg, fg, size=34):
    return (f'<span style="display:inline-flex;align-items:center;border-radius:999px;background:{bg};color:{fg};'
            f'padding:{size*.5:.0f}px {size*.9:.0f}px;font:700 {size}px Inter;letter-spacing:-.005em">{text}</span>')


def callout_kcal(title="Salmon rice bowl", kcal=640, macros=(("Protein", "34 g"), ("Carbs", "72 g"), ("Fat", "22 g"))):
    m = "".join(f'<div style="flex:1;border-radius:24px;background:{bg};padding:18px 20px">'
                f'<div style="font:600 22px Inter;color:{C["ink2"]}">{n}</div><div style="font:700 34px Inter;color:{C["ink"]};margin-top:4px">{v}</div></div>'
                for (n, v), bg in zip(macros, ("#E4EFEA", "#F8EFD3", "#E8ECF9")))
    return (f'<div style="width:620px;border-radius:44px;background:#FFFDF9;padding:34px 36px;box-shadow:0 50px 90px -30px rgba(15,31,28,.55)">'
            f'<div style="display:flex;align-items:center;gap:12px;font:700 21px Inter;letter-spacing:.16em;color:{C["pine"]}">'
            f'{icon("sparkle", 26, C["pine"], 2.2)}ESTIMATED BY AI · EDITABLE</div>'
            f'<div style="font:500 40px Playfair;color:{C["ink"]};margin-top:14px">{title}</div>'
            f'<div style="display:flex;align-items:baseline;gap:12px;margin-top:6px"><span style="font:600 96px Playfair;color:{C["ink"]};line-height:1">{kcal}</span>'
            f'<span style="font:600 30px Inter;color:{C["ink2"]}">kcal</span></div>'
            f'<div style="display:flex;gap:12px;margin-top:22px">{m}</div></div>')


def callout_flower():
    return (f'<div style="width:560px;border-radius:44px;background:#FFFDF9;padding:34px 36px;box-shadow:0 50px 90px -30px rgba(15,31,28,.55)">'
            f'<div style="display:flex;align-items:flex-end;gap:26px">{flower(5, 150, C["butter"])}{bud(70, C["pine"])}'
            f'{seed(18, "rgba(31,58,52,.35)")}{flower(6, 150, C["butter"], over=True)}</div>'
            f'<div style="font:600 30px/1.35 Inter;color:{C["ink"]};margin-top:24px">A flower for each day.<br>'
            f'<span style="color:{C["ink2"]};font-weight:500">Rest days are seeds. Nothing breaks.</span></div></div>')


def callout_heart():
    return (f'<div style="width:600px;border-radius:44px;background:#FFFDF9;padding:34px 36px;box-shadow:0 50px 90px -30px rgba(15,31,28,.55);display:flex;gap:28px;align-items:center">'
            f'{flower(6, 190, C["butter"], over=True)}<div><div style="font:500 52px Playfair;color:{C["ink"]}">1,890 kcal</div>'
            f'<div style="font:500 28px/1.4 Inter;color:{C["ink2"]};margin-top:8px">A little over your target.<br>Information, never a grade.</div></div></div>')


def callout_seasons():
    rows = (("Everyday", "#E4EFEA", C["pine"]), ("Cycle-aware", "#F3DDE1", C["plum"]), ("Pregnant", "#F8EFD3", "#7A5A12"),
            ("Breastfeeding", "#E8ECF9", "#2C3A73"))
    return ('<div style="display:flex;flex-wrap:wrap;gap:16px;width:640px;justify-content:center">'
            + "".join(_chip(t, bg, fg, 34) for t, bg, fg in rows) + '</div>')


def callout_lang():
    words = ("200 g", "200 gr", "200 grams", "200 gramos", "200 غرام", "200 克")
    chips = "".join(_chip(t, C["oatL"], C["ink"], 30) for t in words)
    return (f'<div style="width:940px;border-radius:44px;background:#FFFDF9;padding:34px 38px;box-shadow:0 50px 90px -30px rgba(15,31,28,.55)">'
            f'<div style="font:700 21px Inter;letter-spacing:.16em;color:{C["pine"]}">SAME MEAL, ANY SPELLING · 10 LANGUAGES</div>'
            f'<div style="display:flex;flex-wrap:wrap;gap:12px;margin-top:20px">{chips}</div></div>')


def callout_widget():
    return (f'<div style="filter:drop-shadow(0 60px 80px rgba(15,31,28,.45))">{widget_medium(scale=3.0)}</div>')


def callout_water():
    return (f'<div style="display:flex;gap:16px">{_chip("+250 ml", C["mint"], C["night"], 40)}{_chip("+500 ml", "#FFFDF9", C["ink"], 40)}</div>')


# ---------------------------------------------------------------------------
# Treatments
# ---------------------------------------------------------------------------
# Each slide: (slug, eyebrow, headline, sub, shot, callout, callout_css)
# Headlines use <em> for the brand italic. Eyebrows carry search words
# (Apple reads screenshot text).

TREATMENTS = {
    # A: the category's proven formula. Lead with the fastest thing Rafe does.
    "A": dict(name="Snap first", ground="linen", slides=[
        ("snap", "AI calorie counter", "Snap a meal.<br><em>See the calories.</em>", None, "photo-result",
         callout_kcal, "right:36px;top:1120px"),
        ("say", "Food diary by voice", "Say what you ate.<br><em>Rafe writes it down.</em>", None, "talk", None, None),
        ("write", "Any amount, any language", "Write it<br><em>your way.</em>", "“2 ladles of lentil soup” just works.", "write",
         callout_lang, "left:0;right:0;top:2260px;display:flex;justify-content:center"),
        ("inside", "What's in every meal", "Every item,<br><em>leaf by leaf.</em>", None, "home-stem", None, None),
        ("garden", "A garden, not a scoreboard", "Rest days never<br><em>break your garden.</em>", None, "garden",
         callout_flower, "right:36px;top:1840px"),
        ("seasons", "Calorie tracker for women", "Made for every<br><em>season of you.</em>", None, "seasons", None, None),
    ]),
    # B: Rafe's own promise. Lead with how it feels.
    "B": dict(name="Kind by design", ground="dawn", slides=[
        ("promise", "The calm calorie tracker", "Lose weight.<br><em>Not yourself.</em>", None, "home", None, None),
        ("heart", "No red alarms", "Over your goal?<br><em>A coral heart.</em>", None, "heart",
         callout_heart, "left:36px;top:2480px"),
        ("garden", "Rest days count", "Your garden<br><em>never breaks.</em>", None, "garden",
         callout_flower, "right:36px;top:1840px"),
        ("snap", "AI calorie counter", "Snap a meal.<br><em>See the calories.</em>", None, "photo-result",
         callout_kcal, "right:36px;top:1120px"),
        ("inside", "What's in every meal", "Every item,<br><em>leaf by leaf.</em>", None, "home-stem", None, None),
        ("seasons", "Calorie tracker for women", "Made for every<br><em>season of you.</em>", None, "seasons", None, None),
    ]),
    # C: the niche Rafe can own. Lead with life stages.
    "C": dict(name="Every season", ground="petal", slides=[
        ("seasons", "Calorie tracker for women", "Made for every<br><em>season of you.</em>", None, "seasons", None, None),
        ("care", "Pregnancy & breastfeeding", "Gentle targets<br><em>when it matters.</em>", None, None, None, None),
        ("snap", "AI calorie counter", "Snap a meal.<br><em>See the calories.</em>", None, "photo-result",
         callout_kcal, "right:36px;top:1120px"),
        ("garden", "A garden, not a scoreboard", "Rest days never<br><em>break your garden.</em>", None, "garden",
         callout_flower, "right:36px;top:1840px"),
        ("inside", "What's in every meal", "Every item,<br><em>leaf by leaf.</em>", None, "home-stem", None, None),
        ("water", "Water from your Home Screen", "One tap.<br><em>No app to open.</em>", None, "widget",
         callout_widget, "left:0;right:0;top:1720px;display:flex;justify-content:center"),
    ]),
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
    """C2: the pregnancy and breastfeeding cards from the app, without a phone."""
    return (f'<div style="position:absolute;left:80px;right:80px;top:880px;z-index:10;display:flex;flex-direction:column;gap:56px">'
            f'<div style="transform:rotate(-2deg)">{P.preg_card(1.6)}</div>'
            f'<div style="transform:rotate(1.5deg)">{P.nursing_card(1.6)}</div></div>')


def slide(t, i, s):
    tr = TREATMENTS[t]
    g = tr["ground"]
    gr = GROUNDS[g]
    slug, eyebrow, head, sub, key, call, css = s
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
