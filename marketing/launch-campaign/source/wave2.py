"""Wave 2: materials built on what worked for other apps (strategy/07-competitor-study.md).

    python3 wave2.py                          # slideshows, ads, templates
    python3 wave2.py slideshows               # one group
    python3 wave2.py reviews                  # real reviews and comments from ../copy/*.json

Output goes to ../assets/wave-2/. Films for wave 2 live in films.py (v08, v09, v10).
"""
import json
import os
import sys

from kit import (C, phone, screen_home, screen_result, screen_stem, screen_talk, screen_garden, screen_stages, screen_cycle,
                 widget_medium, garden_grid, flower, bud, seed, icon, logo_svg, apple_glyphless_pill, scaled, bowl_svg)
from layouts import F, GROUNDS, text_css, poster, place
import posters as P
import extras as X
import render

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.abspath(os.path.join(HERE, "..", "assets", "wave-2"))
COPY = os.path.abspath(os.path.join(HERE, "..", "copy"))
SW, SH = 1080, 1920

# ---------------------------------------------------------------------------
# Native text: the look of text typed inside TikTok / Instagram, not a poster.
# ---------------------------------------------------------------------------

NATIVE_CSS = """
.tt{display:inline;font:800 64px/1.42 Inter;letter-spacing:-.018em;padding:5px 22px;border-radius:18px;
  -webkit-box-decoration-break:clone;box-decoration-break:clone}
.tt.w{background:#fff;color:#151515}
.tt.k{background:#151515;color:#fff}
.tt.p{background:#F4DDE1;color:#3E2130}
.tt.m{background:#8FD6BA;color:#0F1F1C}
.tt.b{background:#F2D78C;color:#1F3A34}
.tb{font:600 40px/1.38 Inter;letter-spacing:-.01em}
.tag{display:inline-flex;align-items:center;gap:14px;font:700 26px Inter;letter-spacing:.16em;text-transform:uppercase}
"""


def ss(g, inner):
    gr = GROUNDS[g]
    return (f'<style>{text_css(gr, F("story"))}{NATIVE_CSS}</style>'
            f'<div class="grain {"dark" if gr["dark"] else ""}" style="position:absolute;inset:0;background:{gr["bg"]};overflow:hidden">{inner}</div>')


def T(text, cls="w", size=64, mt=None):
    mt = round(size * .22) if mt is None else mt
    return f'<div style="margin-top:{mt}px"><span class="tt {cls}" style="font-size:{size}px">{text}</span></div>'


def B(text, g, size=40, mt=34, soft=False):
    gr = GROUNDS[g]
    return f'<div class="tb" style="margin-top:{mt}px;font-size:{size}px;color:{gr["soft"] if soft else gr["ink"]}">{text}</div>'


def TAG(text, g):
    return f'<div class="tag" style="color:{GROUNDS[g]["acc"]};margin-bottom:10px">{text}</div>'


def col(items, top=240, left=70, right=170, center=False):
    al = "text-align:center;" if center else ""
    return f'<div style="position:absolute;left:{left}px;right:{left if center else right}px;top:{top}px;z-index:20;{al}">{"".join(items)}</div>'


def vis(html, top, z=10):
    return f'<div style="position:absolute;left:0;right:0;top:{top}px;display:flex;justify-content:center;z-index:{z}">{html}</div>'


def fade(g, h=330):
    c = GROUNDS[g]["fade"]
    return f'<div style="position:absolute;left:0;right:0;bottom:0;height:{h}px;z-index:15;background:linear-gradient(to top,{c} 30%,{c}00)"></div>'


def ph(screen, top=760, w=540, tilt=0):
    return vis(phone(screen, w, tilt=tilt), top)


# ---------------------------------------------------------------------------
# Cards (sizes in px at k = 1)
# ---------------------------------------------------------------------------

def _card(inner, k, w, bg="#FFFDF9", pad=44, radius=46, extra=""):
    return (f'<div style="width:{w*k:.0f}px;border-radius:{radius*k:.0f}px;background:{bg};padding:{pad*k:.0f}px {pad*1.05*k:.0f}px;'
            f'box-shadow:0 {50*k:.0f}px {100*k:.0f}px -{40*k:.0f}px rgba(20,30,28,.5);{extra}">{inner}</div>')


def _cap(text, k, color=None, ic=None):
    color = color or C["ink2"]
    i = icon(ic, 30 * k, C["pine"], 2.2) if ic else ""
    return f'<div style="display:flex;align-items:center;gap:{14*k:.0f}px;font:700 {22*k:.0f}px Inter;letter-spacing:.2em;color:{color}">{i}{text}</div>'


def words_card(text, kcal, k=1.0, w=880, note="Estimate · edit any part"):
    inner = (_cap("WRITE IT YOUR WAY", k, ic="pen") +
             f'<div style="margin-top:{26*k:.0f}px;border-radius:{28*k:.0f}px;background:{C["oatL"]};padding:{28*k:.0f}px {32*k:.0f}px;'
             f'font:500 {42*k:.0f}px/1.3 Inter;color:{C["ink"]}">{text}<span style="display:inline-block;width:{4*k:.0f}px;height:{44*k:.0f}px;'
             f'background:{C["pine"]};margin-left:{6*k:.0f}px;vertical-align:-{8*k:.0f}px"></span></div>'
             f'<div style="display:flex;justify-content:space-between;align-items:center;margin-top:{30*k:.0f}px">'
             f'<div><span style="font:600 {64*k:.0f}px Playfair;color:{C["ink"]}">{kcal}</span> <span style="font:600 {26*k:.0f}px Inter;color:{C["ink2"]}">kcal</span></div>'
             f'<span style="background:{C["petal"]};color:{C["plum"]};border-radius:{22*k:.0f}px;padding:{12*k:.0f}px {20*k:.0f}px;font:600 {22*k:.0f}px Inter">{note}</span></div>')
    return _card(inner, k, w)


def label_card(k=1.0, w=860):
    chips = "".join(f'<div style="flex:1;border-radius:{22*k:.0f}px;background:{bg};padding:{18*k:.0f}px {20*k:.0f}px">'
                    f'<div style="font:600 {20*k:.0f}px Inter;color:{C["ink2"]}">{n}</div><div style="font:700 {34*k:.0f}px Inter;color:{C["ink"]};margin-top:{4*k:.0f}px">{v}</div></div>'
                    for n, v, bg in (("Protein", "17 g", "#E4EFEA"), ("Carbs", "6 g", "#F8EFD3"), ("Fat", "0 g", "#E8ECF9")))
    inner = (_cap("SCANNED · BARCODE", k, ic="barcode") +
             f'<div style="display:flex;align-items:flex-end;justify-content:space-between;margin-top:{26*k:.0f}px">'
             f'<div><div style="font:500 {48*k:.0f}px/1.1 Playfair;color:{C["ink"]}">Plain Greek yogurt</div>'
             f'<div style="font:500 {26*k:.0f}px Inter;color:{C["ink2"]};margin-top:{10*k:.0f}px">One 170 g pot · values from the label</div></div>'
             f'<div style="text-align:right"><span style="font:600 {72*k:.0f}px Playfair;color:{C["ink"]}">100</span>'
             f'<div style="font:600 {24*k:.0f}px Inter;color:{C["ink2"]}">kcal</div></div></div>'
             f'<div style="display:flex;gap:{14*k:.0f}px;margin-top:{30*k:.0f}px">{chips}</div>')
    return _card(inner, k, w)


def streak_card(k=1.0, w=820):
    inner = (f'<div style="font:600 {24*k:.0f}px Inter;letter-spacing:.2em;color:#9A948C">YOUR STREAK</div>'
             f'<div style="display:flex;align-items:center;gap:{24*k:.0f}px;margin-top:{20*k:.0f}px">{icon("flame", 120*k, "#B9B2A8", 2)}'
             f'<div><div style="font:800 {130*k:.0f}px/1 Inter;letter-spacing:-.04em;color:#D0453A">0 days</div>'
             f'<div style="font:700 {34*k:.0f}px Inter;color:#D0453A;margin-top:{8*k:.0f}px">You missed yesterday.</div></div></div>'
             f'<div style="font:600 {28*k:.0f}px Inter;color:#9A948C;margin-top:{30*k:.0f}px">Start again from day 1?</div>')
    return _card(inner, k, w, bg="#ECE7E1", extra="filter:grayscale(.15)")


def alarm_card(k=1.0, w=820):
    inner = (f'<div style="font:600 {26*k:.0f}px Inter;letter-spacing:.2em;color:#9A948C">TODAY</div>'
             f'<div style="font:800 {150*k:.0f}px/1 Inter;color:#D0453A;margin-top:{20*k:.0f}px;letter-spacing:-.04em">+215</div>'
             f'<div style="font:800 {44*k:.0f}px Inter;color:#D0453A">OVER YOUR LIMIT</div>'
             f'<div style="height:{18*k:.0f}px;border-radius:10px;background:#D0453A;margin-top:{34*k:.0f}px"></div>')
    return _card(inner, k, w, bg="#ECE7E1")


def heart_card(k=1.0, w=860):
    inner = (f'<div style="font:600 {26*k:.0f}px Inter;letter-spacing:.2em;color:{C["ink2"]}">RAFE · THURSDAY</div>'
             f'<div style="display:flex;align-items:center;gap:{40*k:.0f}px;margin-top:{30*k:.0f}px">{flower(6, 220*k, C["butter"], over=True)}'
             f'<div><div style="font:500 {68*k:.0f}px Playfair;color:{C["ink"]}">1,890 kcal</div>'
             f'<div style="font:500 {33*k:.0f}px/1.4 Inter;color:{C["ink2"]};margin-top:{10*k:.0f}px">A little over your target.<br>Information, never a grade.</div></div></div>')
    return _card(inner, k, w, bg="#fff")


def target_card(k=1.0, w=860):
    rows = "".join(f'<div style="display:flex;align-items:center;gap:{22*k:.0f}px;padding:{22*k:.0f}px 0;border-top:{1.5*k:.1f}px solid {C["hair"]}">'
                   f'<span style="width:{58*k:.0f}px;height:{58*k:.0f}px;border-radius:50%;background:{bg};display:flex;align-items:center;justify-content:center">{icon(ic, 30*k, C["ink"], 2)}</span>'
                   f'<div><div style="font:600 {30*k:.0f}px Inter;color:{C["ink"]}">{t}</div><div style="font:500 {24*k:.0f}px Inter;color:{C["ink2"]};margin-top:{4*k:.0f}px">{d}</div></div></div>'
                   for ic, t, d, bg in (("user", "Your body", "Age, height and weight", "#E4EFEA"), ("wave", "Your days", "How active most days are", "#F8EFD3"),
                                        ("leaf", "Your aim", "A gentle pace, never aggressive", "#F3DDE1")))
    inner = (_cap("YOUR STARTING NUMBER", k) +
             f'<div style="display:flex;align-items:baseline;gap:{12*k:.0f}px;margin:{14*k:.0f}px 0 {22*k:.0f}px"><span style="font:600 {104*k:.0f}px Playfair;color:{C["ink"]}">1,675</span>'
             f'<span style="font:600 {30*k:.0f}px Inter;color:{C["ink2"]}">kcal a day</span></div>{rows}'
             f'<div style="font:600 {24*k:.0f}px Inter;letter-spacing:.06em;color:{C["pine"]};margin-top:{18*k:.0f}px">How Rafe got here. Nothing hidden.</div>')
    return _card(inner, k, w)


SEASONS = [("Normal", "Balanced everyday nutrition.", "leaf"), ("Cycle", "Nutrition with cycle context.", "cycle"),
           ("Pregnant", "Gentle, conservative support.", "heart"), ("Breastfeeding", "Nourishing support while you feed.", "drop")]


def season_options(k=1.0, w=880, sel=1):
    rows = "".join(
        f'<div style="display:flex;align-items:center;gap:{24*k:.0f}px;border-radius:{30*k:.0f}px;padding:{24*k:.0f}px {28*k:.0f}px;margin-top:{16*k:.0f}px;'
        f'background:{"#fff" if i == sel else "rgba(255,255,255,.62)"};border:{3*k:.0f}px solid {C["pine"] if i == sel else "transparent"};'
        f'box-shadow:{"0 24px 50px -24px rgba(62,33,48,.45)" if i == sel else "none"}">'
        f'<span style="width:{64*k:.0f}px;height:{64*k:.0f}px;border-radius:50%;background:{C["oatL"]};display:flex;align-items:center;justify-content:center">{icon(ic, 32*k, C["pine"], 2)}</span>'
        f'<div style="flex:1"><div style="font:600 {38*k:.0f}px Playfair;color:{C["ink"]}">{t}</div><div style="font:500 {24*k:.0f}px Inter;color:{C["ink2"]};margin-top:{4*k:.0f}px">{d}</div></div>'
        f'<span style="width:{40*k:.0f}px;height:{40*k:.0f}px;border-radius:50%;border:{3*k:.0f}px solid {C["pine"] if i == sel else "#C9BFB2"};'
        f'display:flex;align-items:center;justify-content:center">{f"<span style=\'width:{22*k:.0f}px;height:{22*k:.0f}px;border-radius:50%;background:{C["pine"]}\'></span>" if i == sel else ""}</span></div>'
        for i, (t, d, ic) in enumerate(SEASONS))
    return f'<div style="width:{w*k:.0f}px">{rows}</div>'


LOGGERS = [("📸", "The Snapper", "Photo"), ("🎙️", "The Talker", "Voice"), ("🏷️", "The Label Reader", "Barcode or label"), ("🍲", "The Home Cook", "Plain words")]


def logger_tiles(k=1.0, w=880):
    tiles = "".join(f'<div style="border-radius:{34*k:.0f}px;background:#fff;padding:{30*k:.0f}px;box-shadow:0 {24*k:.0f}px {50*k:.0f}px -{26*k:.0f}px rgba(31,58,52,.4)">'
                    f'<div style="font-size:{70*k:.0f}px;line-height:1">{e}</div><div style="font:600 {34*k:.0f}px Playfair;color:{C["ink"]};margin-top:{18*k:.0f}px">{t}</div>'
                    f'<div style="font:600 {22*k:.0f}px Inter;color:{C["pine"]};margin-top:{8*k:.0f}px;letter-spacing:.04em">Logs by: {how}</div></div>'
                    for e, t, how in LOGGERS)
    return f'<div style="width:{w*k:.0f}px;display:grid;grid-template-columns:1fr 1fr;gap:{22*k:.0f}px">{tiles}</div>'


POLL = [("A", "📸", "The Snapper"), ("B", "🎙️", "The Talker"), ("C", "🏷️", "The Label Reader"), ("D", "🍲", "The Home Cook"),
        ("E", "🌙", "The 9 p.m. Rememberer")]


def poll(k=1.0, w=900):
    rows = "".join(f'<div style="display:flex;align-items:center;gap:{26*k:.0f}px;background:#fff;border-radius:{60*k:.0f}px;padding:{18*k:.0f}px {30*k:.0f}px;margin-top:{20*k:.0f}px;'
                   f'box-shadow:0 {18*k:.0f}px {40*k:.0f}px -{22*k:.0f}px rgba(62,33,48,.45)">'
                   f'<span style="width:{70*k:.0f}px;height:{70*k:.0f}px;border-radius:50%;background:{C["plum"]};color:#fff;display:flex;align-items:center;justify-content:center;font:800 {34*k:.0f}px Inter">{l}</span>'
                   f'<span style="font-size:{50*k:.0f}px">{e}</span><span style="font:700 {40*k:.0f}px Inter;color:#151515;letter-spacing:-.01em">{t}</span></div>'
                   for l, e, t in POLL)
    return f'<div style="width:{w*k:.0f}px">{rows}</div>'


def icon_row(items, g, k=1.0, size=170):
    gr = GROUNDS[g]
    bg = "rgba(242,238,230,.1)" if gr["dark"] else "#fff"
    cells = "".join(f'<div style="display:flex;flex-direction:column;align-items:center;gap:{20*k:.0f}px">'
                    f'<div style="width:{size*k:.0f}px;height:{size*k:.0f}px;border-radius:50%;background:{bg};display:flex;align-items:center;justify-content:center;'
                    f'box-shadow:0 {20*k:.0f}px {40*k:.0f}px -{20*k:.0f}px rgba(0,0,0,.35)">{icon(ic, size*.42*k, gr["acc"], 1.8)}</div>'
                    f'<div style="font:700 {30*k:.0f}px Inter;color:{gr["ink"]}">{t}</div></div>' for ic, t in items)
    return f'<div style="display:flex;gap:{46*k:.0f}px;justify-content:center">{cells}</div>'


def chips(words, g, k=1.0, w=900, hi=None):
    gr = GROUNDS[g]
    dark = gr["dark"]
    out = "".join(f'<span style="display:inline-block;margin:0 {14*k:.0f}px {18*k:.0f}px 0;border-radius:{50*k:.0f}px;padding:{18*k:.0f}px {30*k:.0f}px;'
                  f'font:700 {38*k:.0f}px Inter;{"background:" + C["mint"] + ";color:" + C["night"] if hi and t in hi else ("background:rgba(242,238,230,.1);color:" + C["cream"] + ";border:2px solid rgba(242,238,230,.18)" if dark else "background:#fff;color:#151515")}">{t}</span>'
                  for t in words)
    return f'<div style="width:{w*k:.0f}px">{out}</div>'


def unit_cloud(g, k=1.0, w=920):
    gr = GROUNDS[g]
    spell = ["200 g", "200 gr", "200 grams", "200 gramos", "200 grammes", "200 gramas", "200 غرام", "200 جم", "200 克", "200 грамм"]
    return (f'<div style="width:{w*k:.0f}px">{chips(spell, g, k, w)}'
            f'<div style="display:flex;align-items:center;gap:{24*k:.0f}px;margin-top:{20*k:.0f}px">{icon("arrow", 60*k, gr["acc"], 2.4)}'
            f'<span style="border-radius:{50*k:.0f}px;padding:{18*k:.0f}px {34*k:.0f}px;background:{C["mint"]};color:{C["night"]};font:800 {46*k:.0f}px Inter">200 g</span>'
            f'<span style="font:600 {28*k:.0f}px Inter;color:{gr["soft"]}">one meaning</span></div></div>')


def week_card(k=1.0, w=900, note="Wednesday became a seed. Your garden is still here.", dark=False):
    bg = C["moss"] if dark else "#FFFDF9"
    ink = C["cream"] if dark else C["ink"]
    return _card(P.week_strip(k * 0.86, 1.0, dark) + f'<div style="font:600 {30*k:.0f}px/1.4 Inter;color:{ink};margin-top:{30*k:.0f}px">{note}</div>',
                 k, w, bg=bg, pad=46)


G30 = [3, 4, 0, 5, 1, 4, 6, 3, 0, 2, 5, 4, 1, 0, 3, 6, 4, 2, 5, 0, 3, 4, 1, 5, 4, 0, 6, 3, 5, 4]


def garden_card(k=1.0, w=900, reveal=None, today=29, label="DAY 30"):
    gw = (w - 80) * k
    sc = gw / 360
    grid = garden_grid(days=30, start_dow=2, start_day=5, month_len=31, month_next="FEB", today_index=today, reveal=reveal,
                       meals=G30, over=(6, 15, 26))
    shown = G30[:reveal] if reveal else G30
    counts = (sum(1 for m in shown if m >= 2), sum(1 for m in shown if m == 1), sum(1 for m in shown if m == 0))
    stats = tuple((v, t if v == 1 else t2) for v, (t, t2) in zip(counts, (("blooming day", "blooming days"), ("bud", "buds"), ("rest day", "rest days"))))
    st = "".join(f'<div style="flex:1;background:{C["inset"]};border-radius:{22*k:.0f}px;padding:{16*k:.0f}px {20*k:.0f}px">'
                 f'<div style="font:600 {44*k:.0f}px Playfair;color:{C["cream"]}">{v}</div><div style="font:500 {20*k:.0f}px Inter;color:{C["sage"]}">{t}</div></div>' for v, t in stats)
    inner = (f'<div style="display:flex;justify-content:space-between;align-items:center;font:700 {22*k:.0f}px Inter;letter-spacing:.22em;color:{C["mint"]}">'
             f'<span>YOUR GARDEN</span><span>{label}</span></div>'
             f'<div style="display:flex;gap:{12*k:.0f}px;margin:{22*k:.0f}px 0 {26*k:.0f}px">{st}</div>'
             f'<div style="width:360px;zoom:{sc:.4f}">{grid}</div>')
    return _card(inner, k, w, bg=C["moss"], pad=40, extra="border:1px solid rgba(242,238,230,.08)")


def notes_card(k=1.0, w=860):
    lines = ["Breakfast: oats + banana (350?)", "Lunch: chicken wrap… 500? 600??", "Snack: a handful of almonds (how many is a handful)",
             "Dinner: forgot to write it down", "Total: no idea"]
    body = "".join(f'<div style="padding:{16*k:.0f}px 0;border-bottom:{1.5*k:.1f}px solid #EEE7D8;font:500 {33*k:.0f}px/1.35 Inter;color:#2A2A2A">{t}</div>' for t in lines)
    inner = (f'<div style="font:700 {24*k:.0f}px Inter;color:#C8A13B;letter-spacing:.04em">‹ Notes</div>'
             f'<div style="font:800 {50*k:.0f}px Inter;color:#111;margin-top:{18*k:.0f}px;letter-spacing:-.02em">food log (day 3) 😩</div>{body}')
    return _card(inner, k, w, bg="#FFFEF8", radius=36)


def bouquet(k=1.0):
    return (f'<div style="display:flex;align-items:flex-end;gap:{26*k:.0f}px">{flower(5, 210*k, C["butter"])}{flower(6, 290*k, C["petal"])}'
            f'{bud(90*k, C["pine"])}{flower(4, 190*k, C["peri"])}{seed(int(26*k), "rgba(31,58,52,.3)")}</div>')


def growth_row(g, k=1.0):
    gr = GROUNDS[g]
    soft = "rgba(242,238,230,.35)" if gr["dark"] else "rgba(62,33,48,.32)"
    items = [(seed(int(40 * k), soft), "Rest"), (bud(120 * k, C["pine"]), "One meal"), (flower(4, 200 * k, C["butter"]), "A day"),
             (flower(6, 260 * k, C["petal"]), "Over? A heart")]
    items[3] = (flower(6, 260 * k, C["butter"], over=True), "Over? A heart")
    return ('<div style="display:flex;align-items:flex-end;gap:' + f'{40*k:.0f}px">' +
            "".join(f'<div style="display:flex;flex-direction:column;align-items:center;gap:{20*k:.0f}px"><div style="height:{270*k:.0f}px;display:flex;align-items:flex-end">{m}</div>'
                    f'<div style="font:700 {26*k:.0f}px Inter;color:{gr["ink"]}">{t}</div></div>' for m, t in items) + '</div>')


# ---------------------------------------------------------------------------
# Slideshows (TikTok photo mode, 1080 x 1920). Formats from the 2026 slideshow
# study: 10 slides (hook, second hook, body, CTA) or 2 slides (before, after).
# ---------------------------------------------------------------------------

def cta_slide(g, line, sub_txt):
    gr = GROUNDS[g]
    inner = (f'<div style="position:absolute;left:70px;right:70px;top:360px;display:flex;flex-direction:column;align-items:center;text-align:center;z-index:20">'
             f'{logo_svg(170, gr["dark"])}<div style="font:700 66px Playfair;color:{gr["ink"]};margin-top:22px">Rafe</div>'
             f'<div style="margin-top:56px"><span class="tt w" style="font-size:60px">{line}</span></div>'
             f'<div class="tb" style="margin-top:34px;color:{gr["soft"]};max-width:820px">{sub_txt}</div>'
             f'<div style="margin-top:56px">{apple_glyphless_pill("Free on the App Store", 100, gr["dark"])}</div>'
             f'<div style="margin-top:24px;font:500 26px Inter;color:{gr["soft"]}">iPhone · No card · No countdown</div></div>')
    return ss(g, inner)


def body_slide(g, tag, head, body, visual, head_size=62, cls="w", text_top=230, fade_h=320):
    items = ([TAG(tag, g)] if tag else []) + [T(head, cls, head_size, mt=0)] + ([B(body, g)] if body else [])
    return ss(g, col(items, text_top) + visual + (fade(g, fade_h) if fade_h else ""))


def slideshows():
    S = {}
    # 01 · Quiz (Noom's "what's your type" hook, as a comment prompt)
    S["ss01-what-kind-of-logger"] = [
        ss("petal", col([T("What kind of food logger are you?", "w", 78, mt=0), B("Pick one. Be honest. 👇", "petal", 44, 40)], 250) + vis(poll(), 760)),
        ss("linen", col([T("There's no wrong answer.", "k", 82, mt=0), T("Only a wrong app.", "w", 82, mt=26)], 420) + vis(bouquet(1.0), 1060)),
        body_slide("linen", "A · The Snapper", "Photographs every plate before anyone eats.", "Log it: one photo. Rafe estimates, you edit.",
                   ph(screen_result(), 820, 520)),
        body_slide("night", "B · The Talker", "Sends voice notes instead of texts.", "Log it: say what you ate. Rafe writes it down.",
                   ph(screen_talk(), 800, 520)),
        body_slide("linen", "C · The Label Reader", "Reads the back of every packet in the shop.", "Log it: scan the barcode or the nutrition label.",
                   vis(label_card(1.0), 700), fade_h=0),
        body_slide("dawn", "D · The Home Cook", "“A bit of this, a handful of that.”", "Nothing has a barcode. Log it: type it the way you'd say it.",
                   vis(words_card("2 ladles of lentil soup and a piece of bread", 420), 720), fade_h=0),
        body_slide("linen", "E · The 9 p.m. Rememberer", "Remembers lunch at dinner time.", "Log it later. Skip a day if you need to. Nothing breaks.",
                   vis(week_card(1.0, note="A day off becomes a seed, not a broken streak."), 720), fade_h=0),
        ss("night", col([T("Plot twist:", "m", 76, mt=0), T("you don't have to pick one.", "w", 76, mt=22),
                         B("Photo, voice, barcode, label or plain words. Mix them in the same day.", "night", 40, 44)], 260) +
           vis(chips(["📸 Photo", "🎙️ Voice", "🏷️ Barcode", "🧾 Label", "✍️ Words"], "night", 1.15, 900), 1000)),
        ss("linen", col([T("And if you skip a day?", "w", 80, mt=0), B("It's a seed. Not a broken streak.", "linen", 46, 40)], 280) +
           vis(growth_row("linen", 1.0), 760)),
        cta_slide("night", "Comment your letter 👇", "We'll reply with the quickest way to log like that."),
    ]
    # 02 · Two-slide transformation, applied to the garden (never a body)
    S["ss02-day-1-vs-day-30"] = [
        ss("night", col([T("Day 1 of tracking food without the guilt", "w", 70, mt=0)], 250) +
           vis(garden_card(1.0, reveal=1, today=0, label="DAY 1"), 520) +
           col([B("One flower. That's a start.", "night", 42, 0)], 1480)),
        ss("night", col([T("Day 30. Not perfect.", "w", 70, mt=0), T("Still blooming.", "m", 70, mt=18)], 250) +
           vis(garden_card(1.0, reveal=None, today=29, label="DAY 30"), 520) +
           col([B("Seeds are rest days. Hearts mean over the goal. All of it still counts.", "night", 38, 0, soft=True)], 1480)),
    ]
    # 03 · Two-slide before/after: a missed day
    S["ss03-missed-a-day"] = [
        ss("linen", col([T("Missed one day.", "k", 84, mt=0), T("A streak app:", "w", 66, mt=24)], 300) + vis(streak_card(1.0), 680)),
        ss("linen", col([T("Missed one day.", "k", 84, mt=0), T("Rafe:", "w", 66, mt=24)], 300) + vis(week_card(1.0), 680)),
    ]
    # 04 · Listicle (the "my rules" format)
    S["ss04-7-calm-rules"] = [
        ss("linen", col([T("7 calm rules for counting calories", "w", 82, mt=0), B("(that nobody tells you)", "linen", 46, 36)], 250) + vis(bouquet(1.1), 1020)),
        ss("petal", col([T("Save this for the day you feel like quitting.", "w", 76, mt=0)], 300) + vis(growth_row("petal", 1.0), 760)),
        body_slide("linen", "Rule 1", "An estimate is still information.", "Every AI guess is marked as an estimate. Every number is yours to edit.",
                   ph(screen_result(), 840, 520)),
        body_slide("dawn", "Rule 2", "Log the messy meals too.", "Leftovers, buffets, grandma's cooking. Plain words work.",
                   vis(words_card("leftover pasta bake, about half a plate", 480), 680), fade_h=0),
        body_slide("linen", "Rule 3", "Going over isn't a crime.", "Rafe shows a coral heart. Information, never a grade.",
                   vis(heart_card(1.0), 680), fade_h=0),
        body_slide("linen", "Rule 4", "Rest days count.", "A day off becomes a seed. Nothing breaks.",
                   vis(week_card(1.0, note="Seeds belong in a garden too."), 640), fade_h=0),
        body_slide("night", "Rule 5", "Your number can change with your season.", "Everyday, cycle, pregnancy, breastfeeding. Switch whenever life does.",
                   ph(screen_stages(1), 860, 500)),
        body_slide("petal", "Rule 6", "Pregnancy is not a weight&#8209;loss season.", "Rafe never sets a weight-loss goal while you're pregnant.",
                   vis(f'<div style="width:860px">{P.preg_card(1.0)}</div>', 720), fade_h=0),
        body_slide("night", "Rule 7", "Notice. Don't punish.", "One flower for every day you show up.", ph(screen_garden(), 800, 520)),
        cta_slide("night", "A tracker that keeps all 7.", "Rafe: the calm calorie tracker for every season of you."),
    ]
    # 05 · Tutorial
    S["ss05-log-a-meal-you-didnt-cook"] = [
        ss("dawn", col([T("How to log a meal you didn't cook", "w", 82, mt=0), B("Restaurant. Party. Grandma's kitchen.", "dawn", 44, 36)], 250) +
           vis(bowl_svg(700), 950)),
        ss("linen", col([T("3 ways.", "k", 86, mt=0), T("None need a food scale.", "w", 76, mt=24)], 330) +
           vis(icon_row([("camera", "Snap"), ("mic", "Say"), ("pen", "Write")], "linen", 1.4), 860)),
        body_slide("night", "Way 1", "Snap it before the first bite.", "Rafe estimates what's on the plate.", ph(screen_result(), 800, 520)),
        body_slide("night", "Then", "Check what's inside. Fix any part.", "", ph(screen_stem(), 700, 560)),
        body_slide("night", "Way 2", "Say it on the way home.", "Talk to log writes it down for you.", ph(screen_talk(), 800, 520)),
        body_slide("dawn", "Way 3", "Write it like a text.", "", vis(words_card("a plate of grandma's chicken and rice with salad", 620), 600), fade_h=0),
        body_slide("linen", "Not sure how much?", "Use real-life amounts.", "Rafe turns them into an estimate you can edit.",
                   vis(chips(["a plate", "a ladle", "a handful", "two slices", "a splash of milk", "half a cup"], "linen", 1.1, 900), 700), fade_h=0),
        body_slide("night", "Any language", "Write amounts your way.", "Rafe reads amounts in 10 languages.", vis(unit_cloud("night", 1.0), 640), fade_h=0),
        body_slide("linen", "Last step", "A rough log still tells you something.", "Then enjoy the meal. Really.", ph(screen_home(), 860, 500)),
        cta_slide("night", "Save this for your next dinner out.", "Rafe: the calm calorie tracker for every season of you."),
    ]
    # 06 · Two-slide before/after: notes app vs Rafe
    S["ss06-notes-app-vs-rafe"] = [
        ss("linen", col([T("Tracking food in the Notes app:", "w", 70, mt=0)], 260) + vis(notes_card(1.0), 620)),
        ss("night", col([T("Tracking food in Rafe:", "w", 70, mt=0)], 260) + ph(screen_home(), 520, 560) + fade("night", 360)),
    ]
    # 07 · "A day of eating", told through the logging, not the body
    S["ss07-a-day-logged-4-ways"] = [
        ss("night", col([T("A whole day of food, logged 4 different ways", "w", 78, mt=0)], 250) +
           vis(icon_row([("mic", "Say"), ("camera", "Snap"), ("barcode", "Scan"), ("pen", "Write")], "night", 1.1), 1000)),
        ss("linen", col([T("No food scale.", "k", 84, mt=0), T("No typing grams.", "w", 84, mt=24)], 380) + vis(bouquet(1.0), 1060)),
        body_slide("night", "8:10 · Breakfast", "Said it out loud.", "", ph(screen_talk(), 620, 560)),
        body_slide("night", "13:05 · Lunch", "One photo.", "", ph(screen_result(), 620, 560)),
        body_slide("linen", "16:30 · Snack", "Scanned the barcode.", "", vis(label_card(1.0), 520), fade_h=0),
        body_slide("dawn", "20:00 · Dinner", "Typed it like a text.", "", vis(words_card("chicken stir-fry with rice, a big plate", 650), 520), fade_h=0),
        body_slide("linen", "The day", "The whole day, in one flower.", "4 meals, 4 petals. The colour shows what led the plate.",
                   vis(flower(4, 560, C["butter"]), 760), fade_h=0),
        body_slide("night", "The ring", "Filled up. No red numbers.", "", ph(screen_home(), 620, 560)),
        ss("linen", col([T("Tomorrow: a new flower.", "w", 76, mt=0), T("Or a seed.", "k", 76, mt=22), B("Both are fine.", "linen", 46, 40)], 260) +
           vis(growth_row("linen", 1.0), 980)),
        cta_slide("night", "Which way would you log?", "Comment: snap, say, scan or write."),
    ]
    # 08 · Two-slide before/after: going over
    S["ss08-went-over"] = [
        ss("linen", col([T("Went 215 over.", "k", 84, mt=0), T("A typical tracker:", "w", 66, mt=24)], 300) + vis(alarm_card(1.0), 700)),
        ss("linen", col([T("Went 215 over.", "k", 84, mt=0), T("Rafe:", "w", 66, mt=24)], 300) + vis(heart_card(1.0), 700)),
    ]
    return S


# ---------------------------------------------------------------------------
# Static ads (feed 4:5, story 9:16, square 1:1, some landscape)
# ---------------------------------------------------------------------------

def _k(f):
    return f.u * (1.0 if f.name == "story" else (0.78 if f.name == "feed" else 0.6))


def _card_at(html_fn, story_top=1000, feed_top=None, square=None):
    def v(f):
        u = f.u
        k = _k(f)
        # cards sit above the bottom fade (z 26) and below the chrome (z 40), clear of the CTA row
        if f.name == "story":
            return place(html_fn(k), f"left:0;right:0;top:{story_top*u:.0f}px;display:flex;justify-content:center;z-index:27")
        if f.name == "feed":
            return place(html_fn(k), f"left:0;right:0;top:{(feed_top or 700)*u:.0f}px;display:flex;justify-content:center;z-index:27")
        return place(html_fn(f.u * 0.52), (square or f"right:{56*u:.0f}px;bottom:{170*u:.0f}px") + ";z-index:27")
    return v


def _phone(screen_fn, w=560):
    return lambda f: P.phone_at(f, screen_fn(), w)


def _widget(f):
    return P.v_widget(f)


ADS = [
    # id, ground, eyebrow, headline, sub, visual, landscape kind (or None)
    ("w2-quiz-season", "petal", "4 quick steps", "What season of life <em>are you in?</em>",
     "Answer honestly. Rafe builds a starting number around you, and shows how it got there.",
     _card_at(lambda k: season_options(k), 880, 700, None), None),
    ("w2-quiz-logger", "linen", "A two-second quiz", "What kind of logger <em>are you?</em>",
     "Snapper, talker, label reader or home cook. Rafe works all four ways.",
     _card_at(lambda k: logger_tiles(k), 1000, 690, None), None),
    ("w2-moment-dinner-out", "dusk", "Real life · Dinner out", "One photo. <em>Then enjoy the night.</em>",
     "Snap the plate. Rafe estimates it, and you can fix any part later.", _phone(screen_result), "result"),
    ("w2-moment-busy-day", "night", "Real life · Back-to-back day", "Say lunch out loud. <em>Rafe writes it down.</em>",
     "Talk to log turns what you say into a meal you can edit.", _phone(screen_talk), "talk"),
    ("w2-moment-family-cooking", "dawn", "Real life · Family cooking", "Family recipes <em>don't have barcodes.</em>",
     "Write it the way you'd say it. Rafe turns it into an estimate you can edit.",
     _card_at(lambda k: words_card("2 ladles of lentil soup and a piece of bread", 420, k), 1040, 760, None), None),
    ("w2-moment-night-feed", "dusk", "Real life · 3 a.m. feed", "Water in one tap. <em>Back to sleep.</em>",
     "+250 or +500 ml from your Home Screen widget. Rafe stays closed.", _widget, "widget"),
    ("w2-relief-not-a-verdict", "linen", "Your number", "A starting point, <em>not a verdict.</em>",
     "Rafe shows how it reached your number. Nothing hidden. It changes as your life does.",
     _card_at(lambda k: target_card(k), 880, 690, None), None),
    ("w2-relief-no-ads", "night", "Your food diary", "No ads <em>between your meals.</em>",
     "There are no ads inside Rafe. Free to start, Pro if you want more.", _phone(screen_home, 600), "home"),
    ("w2-relief-your-cycle", "petal", "Privacy", "Your cycle is <em>your business.</em>",
     "Period dates from Apple Health stay on your iPhone.", _phone(screen_cycle, 580), "cycle"),
    ("w2-now-on-the-app-store", "night", "Now on the App Store", "Rafe is <em>here.</em>",
     "The calm calorie tracker for every season of you.", lambda f: P.phone_at(f, screen_home(), 600, glow="rgba(143,214,186,.18)"), "home"),
]


def ad(fmt, g, eb, hl, sub, visual, hs=104):
    f = F(fmt)
    size = hs * (1.06 if fmt == "story" else (0.82 if fmt == "square" else 1.0))
    text_pos = f"left:{64*f.u:.0f}px;top:{150*f.u:.0f}px;right:{64*f.u:.0f}px" if fmt == "square" else None
    sub_w = 560 if fmt == "square" else 820
    return poster(f, g, eb, hl, sub, visual(f), text_pos=text_pos, hl_size=size, footer="cta", sub_w=sub_w)


# ---------------------------------------------------------------------------
# Social proof: only ever real words from real people
# ---------------------------------------------------------------------------

def _star(size, color):
    return (f'<svg width="{size}" height="{size}" viewBox="0 0 24 24"><path d="M12 2.8l2.8 5.9 6.4.8-4.7 4.4 1.2 6.4L12 17.2l-5.7 3.1 1.2-6.4L2.8 9.5l6.4-.8z" '
            f'fill="{color}"/></svg>')


def review_card(fmt, text, name, where, stars=5, template=False):
    f = F(fmt)
    u = f.u
    g = GROUNDS["linen"]
    top = (520 if fmt == "story" else 260) * u
    size = 80 if len(text) < 90 else (66 if len(text) < 160 else 54)
    st = "".join(_star(56 * u, C["butter"] if i < stars else "#D9CFC0") for i in range(5))
    inner = (f'<div style="position:absolute;left:{80*u:.0f}px;right:{80*u:.0f}px;top:{top:.0f}px">'
             f'<div style="display:flex;gap:{8*u:.0f}px">{st}</div>'
             f'<div style="font-family:CormI;font-style:italic;font-weight:500;font-size:{size*u:.0f}px;line-height:1.14;color:{g["ink"]};margin-top:{40*u:.0f}px">“{text}”</div>'
             f'<div style="margin-top:{44*u:.0f}px;font:600 {24*u:.0f}px Inter;letter-spacing:.16em;text-transform:uppercase;color:{g["soft"]}">{name} · {where}</div></div>')
    wm = (f'<div style="position:absolute;inset:0;display:flex;align-items:center;justify-content:center;z-index:60;pointer-events:none">'
          f'<div style="transform:rotate(-24deg);font:800 {92*u:.0f}px Inter;color:rgba(201,107,91,.28);letter-spacing:.06em;white-space:nowrap">TEMPLATE · NOT FOR POSTING</div></div>') if template else ""
    from layouts import chrome
    return (f'<style>{text_css(g, f)}</style><div class="grain" style="position:absolute;inset:0;background:{g["bg"]};overflow:hidden">'
            f'{inner}{place(flower(6, 260*u, C["butter"]), f"right:{-40*u:.0f}px;bottom:{(380 if fmt=="story" else 150)*u:.0f}px;opacity:.9;transform:rotate(12deg)")}'
            f'{chrome(g, f, "REAL REVIEW", "brand")}{wm}</div>')


def reply_card(handle, comment, reply, template=False):
    g = "night"
    gr = GROUNDS[g]
    bubble = (f'<div style="width:900px;border-radius:40px;background:#fff;padding:34px 38px;box-shadow:0 40px 80px -30px rgba(0,0,0,.6)">'
              f'<div style="display:flex;align-items:center;gap:16px"><span style="width:56px;height:56px;border-radius:50%;background:#D9D4CC"></span>'
              f'<span style="font:600 28px Inter;color:#6B6B6B">Reply to {handle}\'s comment</span></div>'
              f'<div style="font:700 44px/1.3 Inter;color:#151515;margin-top:22px;letter-spacing:-.01em">{comment}</div></div>')
    wm = (f'<div style="position:absolute;inset:0;display:flex;align-items:center;justify-content:center;z-index:60">'
          f'<div style="transform:rotate(-24deg);font:800 92px Inter;color:rgba(201,107,91,.35);letter-spacing:.06em;white-space:nowrap">TEMPLATE · NOT FOR POSTING</div></div>') if template else ""
    inner = (vis(bubble, 300, 20) + col([T(reply, "m", 60, mt=0)], 820) +
             f'<div style="position:absolute;left:70px;bottom:520px;display:flex;align-items:center;gap:14px;z-index:20">{logo_svg(64, True)}'
             f'<span style="font:700 34px Playfair;color:{gr["ink"]}">Rafe</span></div>{wm}')
    return ss(g, inner)


def _load(name):
    p = os.path.join(COPY, name)
    if not os.path.exists(p):
        return []
    with open(p, encoding="utf-8") as fh:
        return json.load(fh)


def _ok(item, fields):
    return all(str(item.get(k, "")).strip() for k in fields) and str(item.get("source_url", "")).startswith("http") and item.get("permission") is True


# ---------------------------------------------------------------------------

def run(groups):
    r = render.Renderer()
    n = 0

    def save(body, w, h, path):
        nonlocal n
        os.makedirs(os.path.dirname(path), exist_ok=True)
        r.png(body, w, h, path)
        n += 1

    if "slideshows" in groups:
        for sid, slides in slideshows().items():
            for i, body in enumerate(slides, 1):
                save(body, SW, SH, os.path.join(OUT, "slideshows", sid, f"{sid}_{i:02d}.jpg"))
    if "ads" in groups:
        sizes = {"feed": (1080, 1350), "story": (1080, 1920), "square": (1080, 1080)}
        for aid, g, eb, hl, sub, visual, lk in ADS:
            for fmt, (w, h) in sizes.items():
                save(ad(fmt, g, eb, hl, sub, visual), w, h, os.path.join(OUT, "ads", aid, f"{aid}_{fmt}.jpg"))
            if lk:
                save(X.landscape("landscape", g, eb, hl, sub, lk, hs=68), 1200, 628, os.path.join(OUT, "ads", aid, f"{aid}_landscape.jpg"))
    if "templates" in groups:
        t = "Paste a real App Store review here, word for word. Never edit or invent one."
        save(review_card("feed", t, "Reviewer name as shown", "App Store, country", template=True), 1080, 1350,
             os.path.join(OUT, "templates", "review-card_TEMPLATE_feed.jpg"))
        save(review_card("story", t, "Reviewer name as shown", "App Store, country", template=True), 1080, 1920,
             os.path.join(OUT, "templates", "review-card_TEMPLATE_story.jpg"))
        save(reply_card("@username", "Paste the real comment here, word for word.", "Your answer goes here, short and kind.", template=True),
             SW, SH, os.path.join(OUT, "templates", "reply-to-comment_TEMPLATE_story.jpg"))
    if "reviews" in groups:
        for it in _load("real-reviews.json"):
            if not _ok(it, ("id", "text", "name", "where")):
                print("skipped review (needs text, name, where, source_url and permission: true):", it.get("id"))
                continue
            for fmt, (w, h) in (("feed", (1080, 1350)), ("story", (1080, 1920))):
                save(review_card(fmt, it["text"], it["name"], it["where"], int(it.get("stars", 5))), w, h,
                     os.path.join(OUT, "social-proof", f'review-{it["id"]}_{fmt}.jpg'))
        for it in _load("real-comments.json"):
            if not _ok(it, ("id", "handle", "comment", "reply")):
                print("skipped comment (needs handle, comment, reply, source_url and permission: true):", it.get("id"))
                continue
            save(reply_card(it["handle"], it["comment"], it["reply"]), SW, SH, os.path.join(OUT, "social-proof", f'reply-{it["id"]}_story.jpg'))
    r.close()
    return n


if __name__ == "__main__":
    groups = sys.argv[1:] or ["slideshows", "ads", "templates"]
    print(run(groups), "files")
