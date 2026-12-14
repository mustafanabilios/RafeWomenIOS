"""Rafe's main App Store screenshots, written as a sales pitch to every season of her life.

    python3 sales.py --prep     # once, after new captures land in ../store-screens/raw/
    python3 sales.py

One promise (Lose weight. Not yourself.), then proof for each season. Every
phone shows a real capture. Output: release/1.0.3/screenshots/ in the app repo.
"""
import os
import sys

import store
from store import S, W, H, cap
from kit import phone
import render

REPO = os.environ.get("RAFE_REPO", "/home/claude/rafewomenios")
OUT = os.path.join(REPO, "release", "1.0.3", "screenshots")

NEW = {
    "welcome-cycle": "Welcome, Cycle chip", "welcome-pregnancy": "Welcome, Pregnancy chip",
    "welcome-nursing": "Welcome, Nursing chip", "welcome-normal": "Welcome, Normal chip",
    "pick-cycle": "Season picker, Cycle", "pick-feeding": "Season picker, Breastfeeding",
    "pick-pregnant": "Season picker, Pregnant",
}
store.SHOTS.update(NEW)


def fan(keys, width, top, spread, tilt, lift=0):
    """Several real screens fanned like cards; the middle ones sit forward."""
    n = len(keys)
    out = []
    for i, k in enumerate(keys):
        off = i - (n - 1) / 2
        x = W / 2 - width / 2 + off * spread
        y = top + abs(off) * lift
        z = 10 + int(10 - abs(off) * 2)
        out.append(f'<div style="position:absolute;left:{x:.0f}px;top:{y:.0f}px;z-index:{z}">'
                   f'{phone(store.shot(k), width, tilt=off * tilt)}</div>')
    return "".join(out)


SEASONS = [  # capture, name, the line Rafe itself shows for that season
    ("welcome-cycle", "Cycle", "Energy ebbs and flows. Rafe follows, never pushes."),
    ("welcome-pregnancy", "Pregnancy", "Nourishment for two, without pressure."),
    ("welcome-nursing", "Breastfeeding", "Steady energy for you both."),
    ("welcome-normal", "Everyday", "Your pace, your plate, your calm."),
]


def arches():
    """The four season flowers, cut from the real welcome screen."""
    from PIL import Image
    for key, _, _ in SEASONS:
        im = Image.open(os.path.join(store.RAW, key + ".png")).convert("RGB")
        sx = im.width / 828
        store._rounded(im.crop(tuple(round(v * sx) for v in (176, 140, 652, 680))), round(60 * sx)).save(
            os.path.join(store.CAPS, "arch-" + key.split("-")[1] + ".png"))


def season_grid(g):
    cards = "".join(
        f'<div style="background:#FFFDF9;border-radius:56px;padding:34px 34px 44px;box-shadow:0 50px 90px -40px rgba(15,31,28,.45);'
        f'transform:rotate({(-1.2, 1.2, 1, -1)[i]}deg)">'
        f'<img src="{cap("arch-" + key.split("-")[1])}" style="width:100%;display:block;border-radius:40px">'
        f'<div style="font:600 64px Playfair;color:#1F3A34;margin-top:30px;text-align:center">{name}</div>'
        f'<div style="font:500 30px/1.35 Inter;color:#5B6B66;margin-top:12px;text-align:center">{line}</div></div>'
        for i, (key, name, line) in enumerate(SEASONS))
    return (f'<div style="position:absolute;left:80px;right:80px;top:760px;display:grid;'
            f'grid-template-columns:repeat(2,minmax(0,1fr));gap:56px 48px;z-index:10">{cards}</div>')


BODIES = {
    "every-season": season_grid,
    "season-rules": lambda g: fan(["pick-cycle", "pick-pregnant", "pick-feeding"], 760, 860, 330, 6, 90),
}

SLIDES = [
    ("every-season", "Calorie tracker for women", "Lose weight.<br><em>Not yourself.</em>", None, None, None),
    ("log", "Photo · voice · barcode", "A meal logged<br><em>in seconds.</em>", "write", None, None),
    ("season-rules", "Cycle · pregnancy · breastfeeding", "Your season changes.<br><em>Rafe changes too.</em>",
     None, None, None),
    S["heart"],
    ("garden", "No streak pressure", "Rest days never<br><em>break your garden.</em>", "garden", None, None),
    ("inside", "Protein, carbs &amp; fat", "See what's inside<br><em>every bite.</em>", "result", None, None),
    S["water"],
    ("private", "Private by design · No ads", "Your garden stays<br><em>on your iPhone.</em>", "welcome-normal",
     None, None),
]


def run():
    store.TREATMENTS["sales"] = dict(name="Every season", ground="petal", slides=SLIDES)
    os.makedirs(OUT, exist_ok=True)
    for f in os.listdir(OUT):
        if f.endswith(".jpg"):
            os.remove(os.path.join(OUT, f))
    r = render.Renderer()
    for i, sl in enumerate(SLIDES):
        if sl[3] is None:
            store.care_board = BODIES[sl[0]]
        r.png(store.slide("sales", i, sl), W, H, os.path.join(OUT, f"{i+1:02d}-{sl[0]}.jpg"), bg="#000")
    r.close()
    print(len(SLIDES), "screenshots ->", OUT)


if __name__ == "__main__":
    if "--prep" in sys.argv:
        store.prep_captures()
        arches()
    run()
