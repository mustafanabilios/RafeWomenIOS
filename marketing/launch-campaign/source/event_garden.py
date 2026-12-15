"""In-App Event media for "30-Day Garden" (January): card 1920x1080, details 1080x1920.
A winter garden: snow falling over a meadow that grows, beside the real Garden screen.
No words: the App Store lays the event name over the lower part.
    python3 event_garden.py
"""
import os
import random

import store
from kit import C, phone, flower, bud
import render

REPO = os.environ.get("RAFE_REPO", "/home/claude/rafewomenios")
OUT = os.path.join(REPO, "release", "store-pages", "event-garden")
SKY = "linear-gradient(180deg,#1B2B33 0%,#24414A 55%,#2F5560 100%)"


def snow(w, h, n, seed):
    rnd = random.Random(seed)
    dots = []
    for _ in range(n):
        r = rnd.choice((3, 4, 5, 6, 8))
        dots.append(f'<i style="position:absolute;left:{rnd.uniform(0, w):.0f}px;top:{rnd.uniform(0, h):.0f}px;'
                    f'width:{r}px;height:{r}px;border-radius:50%;background:#fff;opacity:{rnd.uniform(.35, .9):.2f};'
                    f'filter:blur({0 if r < 6 else 1}px)"></i>')
    return "".join(dots)


def capped(item, cap_w):
    """A flower or bud with a little snow on top."""
    return (f'<div style="position:relative;display:flex;flex-direction:column;align-items:center">'
            f'<div style="position:absolute;top:-6px;width:{cap_w}px;height:{cap_w * .32:.0f}px;border-radius:50% 50% 40% 40%;'
            f'background:#fff;opacity:.92;z-index:3"></div>{item}</div>')


def meadow(width, scale, seed, count=30):
    """Thirty days: buds early, blooms later, a little snow on the tallest."""
    rnd = random.Random(seed)
    colors = [C["butter"], "#F2C4CC", "#BFE3DA", C["butter"], "#F2C4CC"]
    items = []
    for day in range(count):
        grown = day / (count - 1)
        if grown < .3:
            it = bud(int((40 + 40 * grown) * scale), C["mint"])
        else:
            it = flower(5 + day % 2, int((70 + 120 * grown) * scale), colors[day % 5])
        if day % 4 == 1 and grown > .3:
            it = capped(it, int((40 + 50 * grown) * scale))
        stem = int((50 + 170 * grown + rnd.uniform(0, 30)) * scale)
        items.append(f'<div style="display:flex;flex-direction:column;align-items:center">{it}'
                     f'<div style="width:{max(3, int(5 * scale))}px;height:{stem}px;margin-top:-4px;'
                     f'border-radius:3px;background:{C["pine"]}"></div></div>')
    return (f'<div style="display:flex;align-items:flex-end;justify-content:space-between;width:{width}px">'
            f'{"".join(items)}</div>')


def ground(h):
    return (f'<div style="position:absolute;left:-5%;right:-5%;bottom:-{h * .4:.0f}px;height:{h * .55:.0f}px;'
            f'border-radius:50% 50% 0 0;background:linear-gradient(180deg,#EEF3F4,#DCE7EA)"></div>')


def card():
    w, h = 1920, 1080
    return (f'<div style="position:absolute;inset:0;background:{SKY};overflow:hidden">'
            f'{snow(w, h, 160, 7)}'
            f'<div style="position:absolute;left:1180px;top:90px;z-index:7;transform:rotate(4deg)">'
            f'{phone(store.shot("garden"), 560, glow="rgba(191,227,218,.35)")}</div>'
            f'<div style="position:absolute;left:0;right:0;bottom:0;height:300px;z-index:4">{ground(300)}</div>'
            f'<div style="position:absolute;left:120px;bottom:70px;z-index:4">{meadow(980, .5, 3, 16)}</div>'
            f'</div>')


def details():
    w, h = 1080, 1920
    return (f'<div style="position:absolute;inset:0;background:{SKY};overflow:hidden">'
            f'{snow(w, h, 200, 11)}'
            f'<div style="position:absolute;left:280px;top:90px;z-index:5;transform:rotate(-3deg)">'
            f'{phone(store.shot("garden"), 520, glow="rgba(191,227,218,.35)")}</div>'
            f'<div style="position:absolute;left:0;right:0;bottom:0;height:640px;z-index:4">{ground(640)}</div>'
            f'<div style="position:absolute;left:60px;bottom:300px;z-index:6">{meadow(960, .8, 5)}</div>'
            f'</div>')


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    r = render.Renderer()
    r.png(card(), 1920, 1080, os.path.join(OUT, "card.jpg"), bg="#000")
    r.png(details(), 1080, 1920, os.path.join(OUT, "details.jpg"), bg="#000")
    r.close()
    print("garden event art ->", OUT)
