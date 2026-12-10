"""Screenshots for Rafe's four custom product pages (App Store search pages).

    python3 cpp.py                # every page
    python3 cpp.py scanner        # one page
    python3 cpp.py --prep         # first prepare captures dropped in ../store-screens/raw/

Canvas 1320 x 2868 (6.9-inch iPhone), same system as store.py. Output goes
straight to release/store-pages/<page>/ in the app repo, which the
"Rafe Store Pages" Codemagic workflow uploads.

New screens (cycle tab, barcode card, nutrition-label camera) use a redrawn
stand-in until their real TestFlight capture is in raw/; the log names them.
"""
import os
import sys

import store
from store import S, W, H, cap, CARD
from kit import C, scr_wrap, screen_cycle, flower, bud, icon
from layouts import GROUNDS
import render

REPO = os.environ.get("RAFE_REPO", "/home/claude/rafewomenios")
OUT = os.path.join(REPO, "release", "store-pages")

MINT = "#8FD6BA"
SURF = "#FFFDF9"


# ---------------------------------------------------------------------------
# Stand-ins for the 1.0.2 scanner, drawn from BarcodeScanner.swift
# ---------------------------------------------------------------------------

def _camera(inner, reticle):
    """The scanner's camera layer: a pack on a kitchen counter, top bar, reticle."""
    w, h, top = reticle
    circle = (f'<div style="width:44px;height:44px;border-radius:50%;background:rgba(0,0,0,.45);display:flex;'
              f'align-items:center;justify-content:center">{{}}</div>')
    xmark = ('<svg width="16" height="16" viewBox="0 0 16 16"><path d="M3 3l10 10M13 3L3 13" stroke="#BFEBD8" '
             'stroke-width="2.4" stroke-linecap="round"/></svg>')
    torch = ('<svg width="16" height="18" viewBox="0 0 16 18"><path d="M3 1h10v3l-3 4v9H6V8L3 4z" fill="#BFEBD8"/></svg>')
    return (f'<div style="position:absolute;inset:0;background:radial-gradient(90% 60% at 50% 30%,#8a7a66 0%,#5b4f43 45%,#2b2622 100%)">'
            f'{inner}'
            f'<div style="position:absolute;left:{(390-w)/2}px;top:{top}px;width:{w}px;height:{h}px;border-radius:24px;'
            f'border:3px solid {MINT};background:rgba(143,214,186,.08)"></div>'
            f'<div style="position:absolute;top:58px;left:16px;right:16px;display:flex;justify-content:space-between;z-index:22">'
            f'{circle.format(xmark)}{circle.format(torch)}</div></div>')


def _yogurt():
    """A plain yoghurt pot, label side out, with an EAN barcode."""
    bars = "".join(f'<rect x="{x}" y="0" width="{wd}" height="44" fill="#111"/>'
                   for x, wd in ((0, 2), (4, 1), (7, 3), (12, 1), (15, 2), (19, 1), (22, 3), (27, 2), (31, 1), (34, 2),
                                 (38, 3), (43, 1), (46, 2), (50, 1), (53, 3), (58, 2), (62, 1), (65, 2), (69, 3), (74, 1),
                                 (77, 2), (81, 1), (84, 3), (89, 2), (93, 1), (96, 2)))
    return (f'<div style="position:absolute;left:62px;top:2px;width:266px;height:330px;border-radius:30px 30px 46px 46px;'
            f'background:linear-gradient(90deg,#d9dfe4,#f7f9fa 30%,#ffffff 55%,#dfe5ea);box-shadow:0 30px 60px rgba(0,0,0,.45)">'
            f'<div style="position:absolute;left:0;right:0;top:0;height:46px;border-radius:30px 30px 0 0;background:#2f5f8a"></div>'
            f'<div style="position:absolute;left:28px;top:70px;font:700 30px Inter;color:#2f5f8a;letter-spacing:-.01em">GREEK</div>'
            f'<div style="position:absolute;left:28px;top:104px;font:500 16px Inter;color:#2f5f8a">Plain strained yoghurt</div>'
            f'<div style="position:absolute;left:84px;top:172px;width:100px;height:64px;background:#fff;padding:6px 2px 0;border-radius:4px">'
            f'<svg width="98" height="44">{bars}</svg>'
            f'<div style="font:500 8px Inter;color:#111;text-align:center;letter-spacing:.12em">5 201 054 012 344</div></div>'
            f'<div style="position:absolute;right:26px;bottom:26px;font:600 15px Inter;color:#2f5f8a">500 g</div></div>')


def _chip(text, on=False):
    return (f'<span style="flex:none;height:38px;padding:0 14px;border-radius:19px;display:inline-flex;align-items:center;'
            f'font:600 13.5px Inter;{"background:#2F6B5A;color:#fff" if on else "background:#EFE8DD;color:#1F3A34"}">{text}</span>')


def _macro(name, g, col):
    return (f'<span style="display:inline-flex;align-items:center;gap:6px;font:500 14px Inter;color:{C["ink"]}">'
            f'<i style="width:9px;height:9px;border-radius:50%;background:{col};display:block"></i>{name} {g} g</span>')


def _card(head, kcal, phrase, macros, chips, extra, button):
    return (f'<div style="position:absolute;left:12px;right:12px;bottom:104px;border-radius:30px;background:{SURF};'
            f'padding:20px 20px 16px;box-shadow:0 -10px 40px rgba(0,0,0,.25);z-index:21;color:{C["ink"]}">'
            f'{head}'
            f'<div style="margin-top:14px"><span style="font:600 42px Playfair;color:{C["ink"]}">{kcal}</span> '
            f'<span style="font:600 16px Inter;color:{C["ink2"]}">kcal</span>&nbsp; '
            f'<span style="font:500 14px Inter;color:{C["ink2"]}">{phrase}</span></div>'
            f'<div style="display:flex;gap:14px;margin-top:8px">'
            f'{_macro("Protein", macros[0], C["pine"])}{_macro("Carbs", macros[1], C["butter"])}{_macro("Fat", macros[2], C["peri"])}</div>'
            f'<div style="display:flex;gap:8px;margin-top:16px">{chips}</div>{extra}'
            f'<div style="margin-top:16px;height:52px;border-radius:26px;background:{C["pine"]};color:#fff;display:flex;'
            f'align-items:center;justify-content:center;font:600 17px Inter">{button}</div>'
            f'<div style="display:flex;justify-content:center;gap:34px;margin-top:12px;font:600 14px Inter;color:{C["pine"]}">'
            f'<span>Review &amp; adjust</span><span>Scan another</span></div></div>')


def screen_barcode():
    head = (f'<div style="font:700 21px Playfair;color:{C["ink"]}">Greek Yoghurt, Plain</div>'
            f'<div style="font:500 13px Inter;color:{C["ink2"]};margin-top:3px">500 g · '
            f'<span style="color:{C["pine"]}">Open Food Facts (ODbL)</span></div>')
    chips = _chip("1 serving · 150 g", True) + _chip("100 g") + _chip("Custom")
    stepper = (f'<div style="display:flex;align-items:center;justify-content:space-between;margin-top:14px">'
               f'<span style="font:500 15px Inter;color:{C["ink2"]}">Servings</span>'
               f'<span style="display:flex;align-items:center;gap:16px;font:600 17px Inter">'
               f'<span style="width:36px;height:36px;border-radius:50%;background:#EFE8DD;display:flex;align-items:center;justify-content:center">−</span>1'
               f'<span style="width:36px;height:36px;border-radius:50%;background:#EFE8DD;display:flex;align-items:center;justify-content:center">+</span></span></div>')
    card = _card(head, "146", "for 1 serving · 150 g", (14, 6, 8), chips, stepper, "Add to Lunch")
    return _camera(_yogurt() + card, (250, 150, 131))


def _label_paper():
    rows = [("Calories", "190", True), ("Total Fat 6g", "8%", False), ("Saturated Fat 1g", "5%", False),
            ("Sodium 95mg", "4%", False), ("Total Carbohydrate 29g", "11%", True), ("Dietary Fiber 4g", "14%", False),
            ("Total Sugars 10g", "", False), ("Protein 5g", "", True)]
    lines = "".join(
        f'<div style="display:flex;justify-content:space-between;border-top:{"4px" if i == 0 else "1px"} solid #111;'
        f'padding:3px 0;font:{"800 17px" if r[2] and i == 0 else ("700 12px" if r[2] else "500 12px")} Inter">'
        f'<span>{r[0]}</span><span>{r[1]}</span></div>' for i, r in enumerate(rows))
    return (f'<div style="position:absolute;left:72px;top:96px;width:246px;padding:12px 12px 10px;background:#fbfaf6;'
            f'transform:rotate(-1.2deg);box-shadow:0 24px 50px rgba(0,0,0,.4);color:#111">'
            f'<div style="font:900 26px Inter;letter-spacing:-.02em;border-bottom:8px solid #111;padding-bottom:2px">Nutrition Facts</div>'
            f'<div style="font:500 12px Inter;padding:4px 0">8 servings per container</div>'
            f'<div style="display:flex;justify-content:space-between;font:800 14px Inter;padding-bottom:4px">'
            f'<span>Serving size</span><span>1/2 cup (50g)</span></div>{lines}</div>')


def screen_label():
    """Label mode after the photo: the table, and the card Rafe builds from it."""
    head = (f'<div style="height:48px;border-radius:14px;background:#F1EAE1;display:flex;align-items:center;padding:0 14px;'
            f'font:700 20px Playfair;color:{C["ink"]}">Oat &amp; honey granola</div>'
            f'<div style="font:500 13px Inter;color:{C["ink2"]};margin-top:6px">Read from the label on this phone · remembered by its code</div>')
    chips = _chip("1 serving · 50 g", True) + _chip("100 g") + _chip("Custom")
    card = _card(head, "190", "for 1 serving · 50 g", (5, 29, 6), chips, "", "Add to Breakfast")
    card = card.replace("<span>Review &amp; adjust</span><span>Scan another</span>",
                        "<span>Check the numbers</span><span>Retake</span>")
    return _camera(_label_paper() + card, (0, 0, 0)).replace("border:3px solid", "border:0 solid")


# ---------------------------------------------------------------------------
# Pages
# ---------------------------------------------------------------------------

store.SHOTS.update({"cycle": "Home > Cycle tab", "barcode": "Scanner: barcode card", "label": "Scanner: Nutrition label mode"})
store.STANDINS.update({"cycle": lambda: screen_cycle(22, 28, "Luteal"), "barcode": screen_barcode, "label": screen_label})


def board(row, line, points):
    """One season row from the app's picker, the promise that comes with it, and what else she gets."""
    def make(g):
        gr = GROUNDS[g]
        tick = (f'<svg width="52" height="52" viewBox="0 0 44 44" style="flex:none"><circle cx="22" cy="22" r="22" fill="{C["pine"]}"/>'
                f'<path d="M13 22.5l6 6 12-13" fill="none" stroke="#fff" stroke-width="4" stroke-linecap="round" stroke-linejoin="round"/></svg>')
        rows = "".join(f'<div style="display:flex;gap:26px;align-items:center;font:500 54px/1.25 Inter;color:{C["ink"]}">'
                       f'{tick}<span>{p}</span></div>' for p in points)
        return (f'<div style="position:absolute;left:70px;right:70px;top:1040px;z-index:10">'
                f'<div style="{CARD};padding:44px 44px 56px;transform:rotate(-1deg)">'
                f'<img src="{cap(row)}" style="width:1092px;display:block;filter:drop-shadow(0 10px 18px rgba(31,58,52,.12))">'
                f'<div style="font:600 92px/1.1 Playfair;letter-spacing:-.015em;color:{C["ink"]};margin:52px 10px 0">{line}</div>'
                f'<div style="height:2px;background:{C["hair"]};margin:50px 10px 46px"></div>'
                f'<div style="display:flex;flex-direction:column;gap:46px;margin:0 10px">{rows}</div></div></div>'
                f'<div style="position:absolute;left:0;right:0;bottom:-60px;height:560px;z-index:5;display:flex;justify-content:center;'
                f'align-items:flex-end;gap:40px">{flower(5, 230, C["butter"])}{bud(120, C["pine"])}{flower(6, 300, "#F2C4CC")}'
                f'{bud(100, C["pine"])}{flower(5, 210, C["butter"])}</div>')
    return make


def s(slug, eyebrow, head, key, call=None, css=None):
    return (slug, eyebrow, head, key, call, css)


PAGES = {
    "pregnancy": dict(name="Pregnancy", ground="petal", board=board(
        "row-pregnant", "No weight-loss goal while you're pregnant.",
        ("Log meals by photo, voice or barcode", "Protein, carbs and fat, gently", "Change your season anytime")), slides=[
        s("eat-for-two", "Pregnancy nutrition", "Eat well for two.<br><em>No diet.</em>", None),
        s("log", "Pregnancy food diary", "Snap it. Say it.<br><em>Rafe counts it.</em>", "write"),
        s("inside", "Protein, carbs &amp; fat", "See what's inside<br><em>every bite.</em>", "result"),
        s("garden", "Gentle by design", "Rest days never<br><em>break your garden.</em>", "garden"),
        s("seasons", "Every life stage", "Change your season<br><em>anytime.</em>", "seasons")]),
    "breastfeeding": dict(name="Breastfeeding and postpartum", ground="linen", board=board(
        "row-breastfeeding", "No calorie deficit in the first 8 weeks after birth.",
        ("Log a meal by photo or voice", "Water from your Home Screen", "Rest days never break your garden")), slides=[
        s("feed", "Breastfeeding &amp; postpartum", "Feed your baby.<br><em>Feed yourself.</em>", None),
        s("log", "Quick meal logging", "Log a meal<br><em>in seconds.</em>", "write"),
        S["water"],
        s("stem", "Postpartum food diary", "Every meal grows<br><em>leaf by leaf.</em>", "home-stem"),
        s("garden", "No streak pressure", "Rest days never<br><em>break your garden.</em>", "garden")]),
    "cycle": dict(name="Cycle syncing", ground="dawn", slides=[
        s("cycle", "Cycle syncing", "Eat with your cycle,<br><em>not against it.</em>", "home"),
        s("rhythm", "Cycle-aware calorie tracker", "Your rhythm,<br><em>week by week.</em>", "seasons"),
        S["heart"],
        s("log", "AI calorie counter", "Type it. Snap it.<br><em>Rafe counts it.</em>", "write"),
        s("garden", "No streak pressure", "Rest days never<br><em>break your garden.</em>", "garden")]),
    "scanner": dict(name="Barcode and label scanner", ground="night", slides=[
        s("barcode", "Barcode scanner", "Scan it. See<br><em>your real portion.</em>", "barcode"),
        s("label", "Nutrition facts scanner", "No match?<br><em>Snap the label.</em>", "label"),
        s("inside", "Calorie &amp; macro counter", "See what's inside<br><em>every bite.</em>", "result"),
        s("day", "Your food diary", "Your whole day<br><em>at a glance.</em>", "home"),
        s("garden", "A garden, not a streak", "Rest days never<br><em>break your garden.</em>", "garden")]),
}


def run(which):
    r = render.Renderer()
    n = 0
    for key in which:
        page = PAGES[key]
        store.TREATMENTS[key] = page
        if page.get("board"):
            store.care_board = page["board"]
        folder = os.path.join(OUT, key)
        os.makedirs(folder, exist_ok=True)
        for f in os.listdir(folder):
            if f.endswith(".jpg"):
                os.remove(os.path.join(folder, f))
        for i, sl in enumerate(page["slides"]):
            r.png(store.slide(key, i, sl), W, H, os.path.join(folder, f"{i+1:02d}-{sl[0]}.jpg"), bg="#000")
            n += 1
    r.close()
    if store.USED_STANDINS:
        print("stand-ins (no real capture yet):", sorted(set(store.USED_STANDINS)))
    return n


if __name__ == "__main__":
    args = sys.argv[1:]
    if "--prep" in args:
        store.prep_captures()
        args = [a for a in args if a != "--prep"]
    print(run(args or list(PAGES)), "screenshots")
