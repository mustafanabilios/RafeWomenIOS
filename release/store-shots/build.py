#!/usr/bin/env python3
"""Rafe's App Store pictures for iPhone Duo and iPad, in the same look as the iPhone set.

    python3 release/store-shots/build.py <captures folder> <version> [another folder to write to]

Every picture shows the real app: the captures come from the "Rafe Screens
Check" workflow (full-size PNGs in its artifacts), never from a mockup. A
slide whose capture is missing is skipped and named, not faked.

Writes release/<version>/screenshots-duo and screenshots-ipad at Apple's exact
sizes. Needs Playwright with Chromium, and Pillow.
"""
import base64
import html
import io
import json
import os
import sys

from PIL import Image
from playwright.sync_api import sync_playwright

HERE = os.path.dirname(os.path.abspath(__file__))
FONTS = os.path.normpath(os.path.join(HERE, "../../RafeWomen/Resources/Fonts"))


def font(name, file, extra=""):
    data = base64.b64encode(open(os.path.join(FONTS, file), "rb").read()).decode()
    return f"@font-face{{font-family:'{name}';src:url(data:font/ttf;base64,{data});{extra}}}"


def capture(folder, name, wide):
    """The capture as a data address, turned the right way up. simctl saves an open Duo on its side."""
    path = os.path.join(folder, name + ".png")
    if not os.path.exists(path):
        path = os.path.join(folder, name + ".jpg")
    if not os.path.exists(path):
        return None
    picture = Image.open(path).convert("RGB")
    if wide and picture.height > picture.width:
        picture = picture.rotate(90, expand=True)
    box = io.BytesIO()
    picture.save(box, "JPEG", quality=95)
    return "data:image/jpeg;base64," + base64.b64encode(box.getvalue()).decode(), picture.width / picture.height


VINE = """<svg class="vine" viewBox="0 0 1000 200" preserveAspectRatio="none"><path d="M-10 120 C 180 20 330 60 500 120 S 860 190 1010 60"
 fill="none" stroke="#a2405f" stroke-width="3" vector-effect="non-scaling-stroke"/></svg>"""


def flower(x, ground, size, turn=0):
    """A small flower whose stem ends on the vine, at `ground` pixels from the top."""
    petals = "".join(f'<ellipse cx="50" cy="26" rx="15" ry="24" transform="rotate({a} 50 50)" fill="#f3cf6b" opacity=".92"/>'
                     for a in range(0, 360, 60))
    return (f'<svg class="flower" style="left:{x}%;top:{ground - size * 1.28:.0f}px;width:{size}px;transform:rotate({turn}deg)" viewBox="0 0 100 130">'
            f'<path d="M50 60 C 52 90 48 110 44 130" stroke="#5f8f79" stroke-width="4" fill="none"/>'
            f'<path d="M48 98 q 20 -18 34 -8 q -10 18 -34 8" fill="#7ba692"/>{petals}<circle cx="50" cy="50" r="10" fill="#d88aa3"/></svg>')


def page(slide, picture, ratio, css):
    width, height = slide["size"]
    kind = slide["kind"]
    # u is one hundredth of the short side: type and spacing follow it.
    u = min(width, height) / 100
    shape = {
        "duo-open": dict(w=.700 * width, top=.247 * height, r=4.2 * u, b=1.25 * u),
        "duo-closed": dict(w=.690 * width, top=.262 * height, r=6.4 * u, b=1.7 * u),
        "ipad": dict(w=.800 * width, top=.232 * height, r=3.0 * u, b=2.2 * u),
        # Off the bottom edge: a sheet of paper that goes on.
        "ipad-wide": dict(w=.845 * width, top=.206 * height, r=2.6 * u, b=1.9 * u),
    }[kind]
    head = {"duo-open": 7.1, "duo-closed": 8.4, "ipad": 7.4, "ipad-wide": 6.4}[kind] * u
    # Beside the wide iPad there is only a narrow margin, so they are smaller.
    flowers = (flower(1.0, .896 * height, 6.2 * u, -6) + flower(94.2, .884 * height, 5.6 * u, 8) if kind == "ipad-wide"
               else flower(1.6, .896 * height, 10 * u, -6) + flower(92.6, .884 * height, 8 * u, 8))
    fold = '<i class="fold"></i>' if kind == "duo-open" else ""
    return f"""<!doctype html><meta charset=utf-8><style>{css}
html,body{{margin:0;width:{width}px;height:{height}px;overflow:hidden}}
body{{position:relative;text-align:center;color:#3f1c33;
 background:radial-gradient(120% 60% at 78% 0%,#fbf1f1 0%,rgba(251,241,241,0) 60%),linear-gradient(180deg,#f3d7dc 0%,#efcfd6 45%,#e6bcc7 100%)}}
.eyebrow{{font:700 {1.75 * u:.1f}px Inter;letter-spacing:.14em;color:#a2335a;margin-top:{(.036 * height):.1f}px;text-transform:uppercase}}
h1{{font:700 {head:.1f}px/1.02 Playfair;letter-spacing:-.018em;margin:{1.5 * u:.1f}px 0 0;font-variation-settings:'wght' 640}}
h1 em{{font:500 {head * 1.09:.1f}px/1.02 CormorantI;font-style:italic;letter-spacing:-.012em;color:#a2335a;display:{"inline" if slide.get("one_line") else "block"}}}
.device{{position:absolute;left:50%;top:{shape["top"]:.1f}px;width:{shape["w"]:.1f}px;transform:translateX(-50%);
 border:{shape["b"]:.1f}px solid #0d0d0f;border-radius:{shape["r"] + shape["b"]:.1f}px;background:#0d0d0f;box-sizing:content-box;
 box-shadow:0 0 0 {.28 * u:.1f}px #3a3a3e,0 {3 * u:.1f}px {7 * u:.1f}px rgba(74,20,45,.30),0 {.8 * u:.1f}px {2 * u:.1f}px rgba(74,20,45,.22)}}
.device img{{display:block;width:100%;aspect-ratio:{ratio:.5f};border-radius:{shape["r"]:.1f}px}}
.fold{{position:absolute;top:0;bottom:0;left:50%;width:{3.4 * u:.1f}px;transform:translateX(-50%);
 background:linear-gradient(90deg,rgba(60,30,40,0),rgba(60,30,40,.075) 46%,rgba(255,255,255,.16) 54%,rgba(255,255,255,0))}}
.vine{{position:absolute;left:0;bottom:{.05 * height:.1f}px;width:100%;height:{.12 * height:.1f}px}}
.flower{{position:absolute}}
</style><div class=eyebrow>{html.escape(slide["eyebrow"])}</div>
<h1>{html.escape(slide["head"])}{" " if slide.get("one_line") else ""}<em>{html.escape(slide["turn"])}</em></h1>
{VINE}{flowers}
<div class=device><img src="{picture}">{fold}</div>"""


def main():
    folder, version = sys.argv[1], sys.argv[2]
    slides = json.load(open(os.path.join(HERE, "slides.json")))
    css = (font("Playfair", "PlayfairDisplay.ttf", "font-weight:400 900")
           + font("CormorantI", "CormorantGaramond-Italic.ttf", "font-weight:300 700;font-style:italic")
           + font("Inter", "Inter.ttf", "font-weight:100 900"))
    root = os.path.normpath(sys.argv[3] if len(sys.argv) > 3 else os.path.join(HERE, "..", version))
    missing = []
    with sync_playwright() as pw:
        browser = pw.chromium.launch()
        for name, group in slides.items():
            out = os.path.join(root, "screenshots-" + name)
            os.makedirs(out, exist_ok=True)
            for old in os.listdir(out):
                os.remove(os.path.join(out, old))
            for number, slide in enumerate(group, 1):
                shot = capture(folder, slide["capture"], slide["kind"] in ("duo-open", "ipad-wide"))
                if not shot:
                    missing.append(slide["capture"])
                    continue
                width, height = slide["size"]
                view = browser.new_page(viewport={"width": width, "height": height})
                view.set_content(page(slide, shot[0], shot[1], css))
                view.evaluate("() => document.fonts.ready")
                view.wait_for_timeout(150)
                raw = view.screenshot(type="png")
                view.close()
                file = os.path.join(out, f"{number:02d}-{slide['name']}.jpg")
                Image.open(io.BytesIO(raw)).convert("RGB").save(file, "JPEG", quality=90)
                print(os.path.relpath(file, root), (width, height))
        browser.close()
    if missing:
        print("no capture yet for:", ", ".join(missing))


if __name__ == "__main__":
    main()
