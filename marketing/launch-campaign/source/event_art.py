"""In-App Event media for "Scan Any Nutrition Label": card 1920x1080, details page 1080x1920.
No words in the artwork: the App Store lays the event name and description over its lower part.
    python3 event_art.py
"""
import os
from kit import C, phone, flower, bud
from layouts import GROUNDS
import cpp
import render

OUT = os.path.join(cpp.OUT, "event")
BG = GROUNDS["night"]["bg"]


def paper(scale, rot):
    return (f'<div style="position:relative;width:270px;height:330px;transform:scale({scale}) rotate({rot}deg);'
            f'transform-origin:0 0;filter:drop-shadow(0 40px 50px rgba(0,0,0,.5))">'
            f'{cpp._label_paper().replace("left:72px;top:96px;", "left:0;top:0;")}</div>')


def scene(w, h, ph_w, ph_xy, paper_xy, paper_scale, flowers_y, flowers_x=0, fw=None):
    fw = fw or w
    px, py = ph_xy
    ax, ay = paper_xy
    glow = "radial-gradient(40% 40% at 50% 50%, rgba(143,214,186,.28), rgba(143,214,186,0))"
    return (f'<div style="position:absolute;inset:0;background:{BG};overflow:hidden">'
            f'<div style="position:absolute;left:{px - ph_w * .4}px;top:{py - ph_w * .3}px;width:{ph_w * 1.8}px;height:{ph_w * 1.8}px;background:{glow}"></div>'
            f'<div style="position:absolute;left:{ax}px;top:{ay}px;z-index:3">{paper(paper_scale, -7)}</div>'
            f'<div style="position:absolute;left:{px}px;top:{py}px;z-index:4;transform:rotate(4deg)">'
            f'{phone(cpp.store.shot("label"), ph_w, glow="rgba(143,214,186,.25)")}</div>'
            f'<div style="position:absolute;left:{flowers_x}px;width:{fw}px;top:{flowers_y}px;display:flex;justify-content:center;gap:{fw * .03}px;z-index:5;opacity:.95">'
            f'{flower(5, fw * .09, C["butter"])}{bud(fw * .045, C["mint"])}{flower(6, fw * .12, "#F2C4CC")}{bud(fw * .04, C["mint"])}{flower(5, fw * .085, C["butter"])}</div>'
            f'</div>')


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    r = render.Renderer()
    # Card: subject in the upper right; the lower left stays calm for the event name.
    r.png(scene(1920, 1080, 620, (1150, 70), (720, 190), 1.6, 5000), 1920, 1080, os.path.join(OUT, "card.jpg"), bg="#000")
    # Details page: subject in the upper half; the lower third stays calm for the text.
    r.png(scene(1080, 1920, 620, (250, 90), (30, 330), 1.45, 1470, 240, 600), 1080, 1920, os.path.join(OUT, "details.jpg"), bg="#000")
    r.close()
    print("event art ->", OUT)
