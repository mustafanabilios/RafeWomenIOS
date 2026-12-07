"""Rafe launch campaign: shared design kit.

Colours, type, the logo, the flower system and faithful recreations of Rafe's
screens (drawn at iPhone logical size 390x844). Static posters, ads, banners,
App Store screenshots and the motion films are all built from these parts, so
every asset matches the app.
"""
import math
import os
import random

HERE = os.path.dirname(os.path.abspath(__file__))
FONTS = os.path.join(HERE, "fonts")

C = dict(
    night="#0F1F1C", moss="#1B2B27", inset="#22332E", cream="#F2EEE6", sage="#A9BDB5",
    mint="#8FD6BA", pine="#2F6B5A", linen="#F6F1EA", oat="#EBE2D6", oatL="#F1EAE1",
    ink="#1F3A34", ink2="#506259", petal="#E8A3AE", butter="#F2D78C", aqua="#9DD4DB",
    peri="#A9B7E8", coral="#C96B5B", coralL="#E5A17C", terra="#C47A56", plum="#3E2130",
    track="#33463C", trackL="#CBBFAC", hair="#D8CDBD", logoSage="#A9BBA0", logoCoral="#E4695E",
)


def font_css():
    f = FONTS
    return f"""
@font-face{{font-family:'Playfair';src:url('file://{f}/PlayfairDisplay.ttf');font-weight:400 900;}}
@font-face{{font-family:'Inter';src:url('file://{f}/Inter.ttf');font-weight:100 900;}}
@font-face{{font-family:'Corm';src:url('file://{f}/CormorantGaramond.ttf');font-weight:300 700;}}
@font-face{{font-family:'CormI';src:url('file://{f}/CormorantGaramond-Italic.ttf');font-weight:300 700;font-style:italic;}}
@font-face{{font-family:'Fraunces';src:url('file://{f}/Fraunces.ttf');font-weight:100 900;}}
"""


GRAIN = ("url(\"data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' width='220' height='220'>"
         "<filter id='n'><feTurbulence type='fractalNoise' baseFrequency='.85' numOctaves='3' stitchTiles='stitch'/>"
         "<feColorMatrix values='0 0 0 0 0  0 0 0 0 0  0 0 0 0 0  0 0 0 .55 0'/></filter>"
         "<rect width='100%25' height='100%25' filter='url(%23n)'/></svg>\")")

BASE_CSS = """
*{box-sizing:border-box;margin:0;padding:0}
html,body{background:transparent}
body{font-family:'Inter',sans-serif;-webkit-font-smoothing:antialiased;text-rendering:geometricPrecision}
.serif{font-family:'Playfair',serif}
.ital{font-family:'CormI',serif;font-style:italic;font-weight:500}
.num{font-family:'Fraunces',serif;font-variation-settings:'opsz' 144,'SOFT' 100}
.grain::after{content:'';position:absolute;inset:0;background-image:%s;opacity:.09;mix-blend-mode:multiply;pointer-events:none;z-index:50}
.grain.dark::after{mix-blend-mode:overlay;opacity:.16}
""" % GRAIN

# ----------------------------------------------------------------------------
# Logo (traced from RafeWomen/Brand/RafeLogoVector.swift, 200-unit grid)
# ----------------------------------------------------------------------------
LOGO_R = ("M62,44 C66,33 79,29 87,34 C94,38 96,45 96,53 L96,118 C96,130 102,138 112,142 L64,142 "
          "C72,136 76,128 76,118 L76,56 C76,47 70,43 62,44 Z M96,88 C110,84 122,74 131,62 L146,70 "
          "C134,85 118,95 100,99 Z")
LOGO_LEAF = "M132,62 C138,39 157,23 183,17 C181,44 164,63 138,69 C136,66 134,64 132,62 Z"
LOGO_VEIN = "M141,59 C152,45 165,33 176,25"
LOGO_CRES = ("M150,74 C161,74 169,84 169,96 C169,124 151,148 121,158 C95,166 65,162 47,148 "
             "C69,156 95,156 115,146 C139,134 151,116 151,98 C151,90 146,85 140,84 C142,78 146,74 150,74 Z")
LOGO_WAVE = ("M40,96 C35,116 44,132 64,138 C86,145 110,143 128,135 C108,140 88,138 74,130 "
             "C60,122 53,110 55,98 C51,94 44,93 40,96 Z")


def logo_svg(size=120, dark=True, mono=None):
    r = C["cream"] if dark else C["plum"]
    wave = "#24342E" if dark else "#E7DCCD"
    vein = C["night"] if dark else C["linen"]
    if mono:
        return (f'<svg width="{size}" height="{size}" viewBox="30 10 160 160">'
                f'<path d="{LOGO_R}" fill="{mono}"/><path d="{LOGO_LEAF}" fill="{mono}"/>'
                f'<path d="{LOGO_CRES}" fill="{mono}"/><path d="{LOGO_WAVE}" fill="{mono}" opacity=".55"/></svg>')
    return (f'<svg width="{size}" height="{size}" viewBox="30 10 160 160">'
            f'<path d="{LOGO_WAVE}" fill="{wave}"/><path d="{LOGO_R}" fill="{r}"/>'
            f'<path d="{LOGO_LEAF}" fill="{C["logoSage"]}"/>'
            f'<path d="{LOGO_VEIN}" stroke="{vein}" stroke-width="4" stroke-linecap="round" fill="none"/>'
            f'<path d="{LOGO_CRES}" fill="{C["logoCoral"]}"/></svg>')


def wordmark(size=64, dark=True, women=True, color=None):
    col = color or (C["cream"] if dark else C["plum"])
    w = (f'<div style="font-family:Inter;font-weight:500;font-size:{size*0.2:.0f}px;letter-spacing:{size*0.16:.0f}px;'
         f'color:{col};opacity:.8;margin-top:{size*0.06:.0f}px;padding-left:{size*0.03:.0f}px">WOMEN</div>') if women else ""
    return (f'<div style="display:inline-flex;flex-direction:column;line-height:1">'
            f'<div style="font-family:Playfair;font-weight:700;font-size:{size}px;color:{col};letter-spacing:-0.01em">Rafe</div>{w}</div>')


def lockup(size=56, dark=True):
    return (f'<div style="display:flex;align-items:center;gap:{size*0.28:.0f}px">{logo_svg(size*1.25, dark)}'
            f'{wordmark(size*0.72, dark)}</div>')

# ----------------------------------------------------------------------------
# Flower system: a flower is a day, a petal is a meal, a bud is one meal,
# a seed is a rest day. Same geometry as GardenBloomShape in the app.
# ----------------------------------------------------------------------------


def bloom_path(petals, cx, cy, r):
    n = min(max(petals, 2), 6)
    pw = r * (0.86 if n <= 3 else 0.74)
    out = []
    for i in range(n):
        ang = (-0.58 if i == 0 else 0.58) if n == 2 else i * 2 * math.pi / n
        deg = math.degrees(ang)
        out.append(f'<ellipse cx="{cx:.2f}" cy="{cy - r + r*0.525:.2f}" rx="{pw/2:.2f}" ry="{r*0.525:.2f}" '
                   f'transform="rotate({deg:.2f} {cx:.2f} {cy:.2f})"/>')
    return "".join(out)


def flower(petals=5, size=40, color=None, center=None, stroke=None, over=False):
    color = color or C["butter"]
    center = C["coral"] if over else (center or C["petal"])
    s = size
    st = f' stroke="{stroke}" stroke-width="{s*0.015:.2f}"' if stroke else ""
    return (f'<svg width="{s}" height="{s}" viewBox="0 0 {s} {s}"><g fill="{color}"{st}>{bloom_path(petals, s/2, s/2, s/2)}</g>'
            f'<circle cx="{s/2}" cy="{s/2}" r="{s*0.1:.2f}" fill="{center}"/></svg>')


def bud(size=16, color=None):
    color = color or C["mint"]
    w, h = size * 0.75, size
    return (f'<svg width="{w:.1f}" height="{h:.1f}" viewBox="0 0 12 16"><path d="M6,1 C10,5 10.5,10 6,14 C1.5,10 2,5 6,1 Z" '
            f'fill="{color}"/></svg>')


def seed(size=8, color="rgba(242,238,230,.32)"):
    return f'<span style="display:inline-block;width:{size}px;height:{size}px;border-radius:50%;background:{color}"></span>'


def sprout(h=90, color=None):
    color = color or C["mint"]
    return (f'<svg width="{h*0.5:.0f}" height="{h}" viewBox="0 0 40 80"><path d="M20,80 C20,60 21,40 20,14" stroke="{color}" '
            f'stroke-width="1.6" fill="none" stroke-linecap="round"/><ellipse cx="20" cy="11" rx="3" ry="5" fill="{color}"/>'
            f'<path d="M20,46 C26,38 33,35 38,35 C35,42 28,46 20,46 Z" fill="{color}" opacity=".85"/>'
            f'<path d="M20,56 C15,50 9,49 5,50 C8,56 14,58 20,56 Z" fill="{color}" opacity=".7"/></svg>')

# ----------------------------------------------------------------------------
# Icons (simple monoline, drawn to match SF Symbols weight)
# ----------------------------------------------------------------------------


def icon(name, size=20, color="currentColor", sw=1.8):
    p = {
        "flame": '<path d="M12 3c1 3.5 5 5.5 5 10a5 5 0 0 1-10 0c0-2 1-3.5 2-4.5.3 1.5 1 2.5 2 3 0-3 0-6 1-8.5z"/>',
        "info": '<circle cx="12" cy="12" r="9"/><path d="M12 11v5M12 8h.01"/>',
        "cycle": '<path d="M4 12a8 8 0 0 1 14-5.3M20 12a8 8 0 0 1-14 5.3"/><path d="M18 3v4h-4M6 21v-4h4"/>',
        "home": '<path d="M4 11l8-6 8 6v8a1 1 0 0 1-1 1h-4v-5h-6v5H5a1 1 0 0 1-1-1z"/>',
        "wave": '<path d="M3 13c2-5 4-5 6 0s4 5 6 0 3-4 4-2"/><circle cx="20.5" cy="9" r="1.2"/>',
        "user": '<circle cx="12" cy="8" r="4"/><path d="M4 21c1-4 4-6 8-6s7 2 8 6"/>',
        "plus": '<path d="M12 5v14M5 12h14"/>',
        "camera": '<path d="M4 8h3l2-2.5h6L17 8h3v11H4z"/><circle cx="12" cy="13" r="3.5"/>',
        "barcode": '<path d="M4 6v12M7 6v12M10 6v12M14 6v12M16 6v12M20 6v12"/>',
        "mic": '<rect x="9" y="3" width="6" height="11" rx="3"/><path d="M5 11a7 7 0 0 0 14 0M12 18v3"/>',
        "pen": '<path d="M4 20l4-1 11-11-3-3L5 16z"/>',
        "check": '<path d="M5 12.5l4.5 4.5L19 7.5"/>',
        "chev": '<path d="M15 5l-7 7 7 7"/>',
        "lock": '<rect x="5" y="11" width="14" height="10" rx="2"/><path d="M8 11V8a4 4 0 0 1 8 0v3"/>',
        "drop": '<path d="M12 3c3 4.5 6 7.5 6 11a6 6 0 0 1-12 0c0-3.5 3-6.5 6-11z"/>',
        "leaf": '<path d="M5 19c0-9 5-14 15-14 0 9-5 14-14 14z"/><path d="M5 19L14 10"/>',
        "fork": '<path d="M7 3v8M5 3v5a2 2 0 0 0 4 0V3M7 11v10M16 3c-2 1-3 4-3 7h3v11"/>',
        "heart": '<path d="M12 20s-7-4.5-7-10a4 4 0 0 1 7-2.5A4 4 0 0 1 19 10c0 5.5-7 10-7 10z"/>',
        "sparkle": '<path d="M12 3c.5 4.5 2 6.5 6.5 9-4.5 2.5-6 4.5-6.5 9-.5-4.5-2-6.5-6.5-9C10 9.5 11.5 7.5 12 3z"/>',
        "shield": '<path d="M12 3l7 3v5c0 5-3 8.5-7 10-4-1.5-7-5-7-10V6z"/>',
        "phone": '<rect x="7" y="3" width="10" height="18" rx="2.5"/><path d="M11 18h2"/>',
        "x": '<path d="M6 6l12 12M18 6L6 18"/>',
        "arrow": '<path d="M5 12h14M13 6l6 6-6 6"/>',
        "bars": '<path d="M5 18v-4M10 18v-8M15 18v-11M20 18v-6"/>',
        "tulip": '<path d="M12 21v-8"/><path d="M12 13c-3.5 0-5.5-2.5-5.5-6.5L9 8l3-4 3 4 2.5-1.5c0 4-2 6.5-5.5 6.5z"/>'
                 '<path d="M12 17c-2-2.5-4.5-3-6.5-2.5M12 18c2-2.5 4.5-3 6.5-2.5"/>',
    }[name]
    return (f'<svg width="{size}" height="{size}" viewBox="0 0 24 24" fill="none" stroke="{color}" stroke-width="{sw}" '
            f'stroke-linecap="round" stroke-linejoin="round" style="flex:none">{p}</svg>')


def apple_glyphless_pill(text="Free on the App Store", h=64, dark=True, bg=None, fg=None):
    bg = bg or (C["cream"] if dark else C["ink"])
    fg = fg or (C["night"] if dark else C["linen"])
    return (f'<div style="display:inline-flex;align-items:center;gap:{h*0.22:.0f}px;height:{h}px;padding:0 {h*0.46:.0f}px;'
            f'border-radius:{h}px;background:{bg};color:{fg};font:600 {h*0.33:.0f}px Inter;letter-spacing:.01em">'
            f'{icon("phone", h*0.4, fg, 1.8)}<span>{text}</span></div>')

# ----------------------------------------------------------------------------
# Phone frame
# ----------------------------------------------------------------------------


def status_bar(dark=True, time="9:41"):
    col = C["cream"] if dark else C["ink"]
    return f"""<div style="position:absolute;top:0;left:0;right:0;height:54px;display:flex;align-items:center;
justify-content:space-between;padding:14px 32px 0 40px;color:{col};z-index:20;font:600 16px Inter">
<span>{time}</span><span style="display:flex;gap:6px;align-items:center">
<svg width="18" height="11" viewBox="0 0 18 11" fill="{col}"><rect x="0" y="7" width="3" height="4" rx="1"/><rect x="5" y="5" width="3" height="6" rx="1"/><rect x="10" y="2.5" width="3" height="8.5" rx="1"/><rect x="15" y="0" width="3" height="11" rx="1"/></svg>
<svg width="16" height="12" viewBox="0 0 16 12" fill="none" stroke="{col}" stroke-width="1.8" stroke-linecap="round"><path d="M1.5 4.2a9.5 9.5 0 0 1 13 0M4 7a6 6 0 0 1 8 0"/><circle cx="8" cy="10" r="1" fill="{col}"/></svg>
<svg width="27" height="13" viewBox="0 0 27 13"><rect x=".5" y=".5" width="23" height="12" rx="3.5" fill="none" stroke="{col}" opacity=".45"/><rect x="2.5" y="2.5" width="17" height="8" rx="2" fill="{col}"/><rect x="24.6" y="4.3" width="1.6" height="4.4" rx=".8" fill="{col}" opacity=".45"/></svg>
</span></div>"""


def phone(screen_html, width=420, tilt=0, shadow=True, glow=None):
    """A device frame (no brand marks). The screen is drawn at 390x844."""
    s = width / 414
    sh = "0 60px 120px -30px rgba(0,0,0,.55),0 30px 60px -30px rgba(0,0,0,.45)" if shadow else "none"
    if glow:
        sh += f",0 0 140px -10px {glow}"
    rot = f"rotate({tilt}deg)" if tilt else ""
    return f"""<div style="width:{414*s:.1f}px;height:{868*s:.1f}px;position:relative;flex:none;transform:{rot}">
<div style="position:absolute;left:0;top:0;width:414px;height:868px;transform:scale({s:.5f});transform-origin:0 0;
border-radius:66px;background:linear-gradient(145deg,#3b403e,#121514 40%,#2a2e2d);padding:3px;box-shadow:{sh}">
<div style="width:100%;height:100%;border-radius:63px;background:#060707;padding:9px">
<div style="width:390px;height:844px;border-radius:54px;overflow:hidden;position:relative">{screen_html}
<div style="position:absolute;top:11px;left:50%;transform:translateX(-50%);width:122px;height:36px;border-radius:20px;background:#000;z-index:30"></div>
</div></div></div></div>"""


def scaled(html, w, h, scale):
    """Show an element designed at w x h, scaled."""
    return (f'<div style="width:{w*scale:.1f}px;height:{h*scale:.1f}px;position:relative;flex:none">'
            f'<div style="position:absolute;left:0;top:0;width:{w}px;height:{h}px;transform:scale({scale:.5f});transform-origin:0 0">'
            f'{html}</div></div>')

# ----------------------------------------------------------------------------
# Rings and bars
# ----------------------------------------------------------------------------


def ring(size=112, frac=0.57, width=12, track=None, grad=("#8FD6BA", "#9DD4DB"), dot=True, rid="r", anim=None):
    track = track or C["track"]
    r = (size - width) / 2
    circ = 2 * math.pi * r
    end = -math.pi / 2 + 2 * math.pi * frac
    dx, dy = size / 2 + r * math.cos(end), size / 2 + r * math.sin(end)
    d = (f'<circle cx="{dx:.1f}" cy="{dy:.1f}" r="{width*0.62:.1f}" fill="{grad[1]}" stroke="{C["night"]}" stroke-width="2.5"/>'
         if dot and frac > 0.02 and not anim else "")
    ra = f' data-ra="{anim[0]}" data-rd="{anim[1]}" data-circ="{circ:.1f}" data-frac="{frac:.3f}"' if anim else ""
    return (f'<svg width="{size}" height="{size}" viewBox="0 0 {size} {size}" style="flex:none">'
            f'<defs><linearGradient id="{rid}" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="{grad[0]}"/>'
            f'<stop offset="1" stop-color="{grad[1]}"/></linearGradient></defs>'
            f'<circle cx="{size/2}" cy="{size/2}" r="{r:.1f}" fill="none" stroke="{track}" stroke-width="{width}"/>'
            f'<circle cx="{size/2}" cy="{size/2}" r="{r:.1f}" fill="none" stroke="url(#{rid})" stroke-width="{width}" '
            f'stroke-linecap="round" stroke-dasharray="{circ*frac:.1f} {circ:.1f}" transform="rotate(-90 {size/2} {size/2})"{ra}/>{d}</svg>')


def bar(frac, color, track, h=6, w="100%"):
    return (f'<div style="width:{w};height:{h}px;border-radius:{h}px;background:{track};overflow:hidden">'
            f'<div style="width:{max(frac,0.03)*100:.1f}%;height:100%;border-radius:{h}px;background:{color}"></div></div>')

# ----------------------------------------------------------------------------
# Illustrated meal (top-down bowl, flat cut-paper style in the app palette)
# ----------------------------------------------------------------------------


def bowl_svg(size=300, seed_=7):
    rnd = random.Random(seed_)
    s = size
    rice = "".join(f'<ellipse cx="{rnd.uniform(70,150):.1f}" cy="{rnd.uniform(118,188):.1f}" rx="3.2" ry="1.5" '
                   f'transform="rotate({rnd.uniform(0,180):.0f} 0 0)" fill="#fffaf0" opacity=".9"/>' for _ in range(0))
    grains = "".join(
        f'<ellipse cx="{x:.1f}" cy="{y:.1f}" rx="3.1" ry="1.4" fill="#FFFDF6" transform="rotate({rnd.uniform(0,180):.0f} {x:.1f} {y:.1f})"/>'
        for x, y in [(rnd.uniform(62, 128), rnd.uniform(112, 192)) for _ in range(120)]
        if (x - 100) ** 2 + (y - 150) ** 2 < 55 ** 2)
    sesame = "".join(f'<ellipse cx="{rnd.uniform(120,190):.1f}" cy="{rnd.uniform(70,120):.1f}" rx="1.6" ry="1" fill="#F6E7C7"/>'
                     for _ in range(14))
    return f"""<svg width="{s}" height="{s}" viewBox="0 0 300 300">
<defs><radialGradient id="pl" cx=".45" cy=".4" r=".7"><stop offset="0" stop-color="#F7F1E7"/><stop offset="1" stop-color="#DCD0BE"/></radialGradient>
<radialGradient id="bw" cx=".5" cy=".45" r=".6"><stop offset="0" stop-color="#2E4A41"/><stop offset="1" stop-color="#1D332C"/></radialGradient></defs>
<circle cx="150" cy="156" r="146" fill="#000" opacity=".22"/>
<circle cx="150" cy="150" r="146" fill="url(#pl)"/>
<circle cx="150" cy="150" r="118" fill="url(#bw)"/>
<g>
<circle cx="100" cy="152" r="56" fill="#F3EBDD"/>{grains}
<g transform="rotate(-24 182 96)"><rect x="140" y="70" width="86" height="52" rx="18" fill="#E9876F"/>
<path d="M152 74 C160 92 160 104 152 120 M170 72 C178 92 178 104 170 122 M188 72 C196 92 196 104 188 122 M206 74 C213 92 213 104 206 120" stroke="#F7C7B4" stroke-width="3.5" fill="none" opacity=".9"/></g>{sesame}
<g transform="translate(196 186)">{''.join(f'<ellipse cx="0" cy="-30" rx="11" ry="32" fill="#B7CF8F" stroke="#7E9B5A" stroke-width="2.5" transform="rotate({a})"/>' for a in (-40,-15,10,35))}
<ellipse cx="2" cy="4" rx="10" ry="7" fill="#D9E4B5" opacity=".6"/></g>
<g transform="translate(132 222)">{''.join(f'<path d="M0 0 C-10 -18 -6 -32 6 -40 C16 -26 14 -12 0 0Z" fill="{c}" transform="rotate({a})"/>' for a,c in ((-60,'#3F6E54'),(-20,'#4F8063'),(20,'#3A664E'),(60,'#5A8C6C')))}</g>
<circle cx="236" cy="150" r="17" fill="#F2D78C"/><circle cx="236" cy="150" r="9" fill="#E9A84F"/>
<path d="M70 96 C84 86 96 86 108 92" stroke="#E8A3AE" stroke-width="6" stroke-linecap="round" fill="none"/>
<path d="M66 108 C80 98 92 98 104 104" stroke="#E8A3AE" stroke-width="6" stroke-linecap="round" fill="none" opacity=".8"/>
</g></svg>"""


def toast_svg(size=300):
    return f"""<svg width="{size}" height="{size}" viewBox="0 0 300 300">
<circle cx="150" cy="156" r="140" fill="#000" opacity=".2"/><circle cx="150" cy="150" r="140" fill="#EFE6D8"/>
<circle cx="150" cy="150" r="112" fill="#E5D9C6"/>
<rect x="70" y="92" width="110" height="120" rx="26" fill="#D9A56A"/><rect x="80" y="102" width="90" height="100" rx="20" fill="#F1D3A2"/>
<path d="M92 130 C110 120 130 128 152 120" stroke="#F7E7C6" stroke-width="10" stroke-linecap="round" fill="none"/>
<ellipse cx="205" cy="118" rx="38" ry="30" fill="#FFFDF7"/><circle cx="211" cy="122" r="15" fill="#F2B93B"/>
<ellipse cx="200" cy="196" rx="36" ry="28" fill="#FFFDF7"/><circle cx="194" cy="192" r="14" fill="#F2B93B"/>
</svg>"""

# ----------------------------------------------------------------------------
# Screens (390 x 844). Meadow Linen dark unless noted.
# ----------------------------------------------------------------------------


def tab_bar(active="home", dark=True):
    bg = "rgba(27,43,39,.86)" if dark else "rgba(255,255,255,.82)"
    col, act = (C["sage"], C["mint"]) if dark else (C["ink2"], C["pine"])
    items = [("home", "Home", "home"), ("insights", "Insights", "wave"), ("you", "You", "user")]
    cells = "".join(
        f'<div style="display:flex;flex-direction:column;align-items:center;gap:3px;color:{act if k==active else col};'
        f'font:600 11px Inter">{icon(ic,22)}<span>{t}</span></div>' for k, t, ic in items)
    fab = C["mint"] if dark else C["pine"]
    return f"""<div style="position:absolute;left:16px;right:16px;bottom:26px;height:66px;display:flex;gap:12px;z-index:15">
<div style="flex:1;border-radius:33px;background:{bg};border:1px solid rgba(255,255,255,.06);display:flex;align-items:center;justify-content:space-around;
backdrop-filter:blur(10px)">{cells}</div>
<div style="width:66px;height:66px;border-radius:50%;background:{fab};display:flex;align-items:center;justify-content:center;
box-shadow:0 10px 24px rgba(0,0,0,.35)">{icon('plus',28,C['night'] if dark else '#fff',2.6)}</div></div>"""


def scr_wrap(inner, dark=True, bg=None, status=True):
    bg = bg or (C["night"] if dark else C["linen"])
    return (f'<div style="position:absolute;inset:0;background:{bg};color:{C["cream"] if dark else C["ink"]};overflow:hidden">'
            f'{status_bar(dark) if status else ""}{inner}</div>')


def screen_home(name="Maya", logged=950, target=1675, p=(32, 105), c=(115, 188), f=(42, 56), chip="Cycle-aware · Lose weight",
                meals=None, frac=None, anim=None):
    frac = logged / target if frac is None else frac
    meals = meals if meals is not None else [("Breakfast", "Oat porridge, berries & honey", 410),
                                             ("Lunch", "Salmon rice bowl", 540), ("Dinner", "Nothing logged yet", 0)]
    mrows = "".join(f"""<div style="display:flex;align-items:center;gap:14px;background:{C['moss']};border-radius:22px;padding:14px 16px;margin-bottom:10px">
<div style="width:44px;height:44px;border-radius:50%;background:{C['inset']};display:flex;align-items:center;justify-content:center;color:{C['sage']}">{icon('fork',20)}</div>
<div style="flex:1;min-width:0"><div class="serif" style="font-size:21px;font-weight:500">{t}</div>
<div style="font:500 13px Inter;color:{C['sage']};white-space:nowrap;overflow:hidden;text-overflow:ellipsis">{d}</div></div>
<div style="text-align:right"><div class="num" style="font-size:22px">{k:,}</div><div style="font:500 11px Inter;color:{C['sage']}">kcal</div></div></div>"""
                    for t, d, k in meals)

    def macro(nm, v, col, ic):
        return f"""<div style="flex:1"><div style="display:flex;align-items:center;gap:7px;font:500 13px Inter;color:{C['sage']}">
<span style="width:26px;height:26px;border-radius:50%;background:{col};display:flex;align-items:center;justify-content:center">{icon(ic,15,C['night'],2)}</span>{nm}</div>
<div style="font:700 19px Inter;margin:8px 0 7px;letter-spacing:.01em">{v[0]} / {v[1]} g</div>{bar(v[0]/v[1], col, C['track'], 6)}</div>"""
    inner = f"""<div style="padding:62px 18px 0">
<div style="display:flex;justify-content:space-between;align-items:center"><div style="font:500 17px Inter;color:{C['cream']}">Hello, <span class="serif" style="font-weight:600">{name}</span></div>
<div style="width:52px;height:52px;border-radius:50%;background:#16302A;border:2px solid #2C4A41;display:flex;align-items:center;justify-content:center">{icon('tulip',26,C['mint'],1.8)}</div></div>
<div style="display:inline-flex;align-items:center;gap:8px;margin-top:14px;background:{C['petal']};color:{C['plum']};border-radius:20px;padding:8px 14px;font:600 14px Inter">{icon('cycle',16,C['plum'],2)}{chip}</div>
<div style="display:flex;gap:26px;align-items:center;margin:16px 0 14px;font:600 15px Inter;color:{C['sage']}">
<span style="background:{C['petal']};color:{C['plum']};padding:7px 16px;border-radius:18px">Today</span><span>Yesterday</span><span style="display:flex;gap:6px;align-items:center">{icon('cycle',15)}Cycle</span></div>
<div style="background:{C['moss']};border-radius:24px;padding:16px">
<div style="display:flex;justify-content:space-between;align-items:center;font:500 14px Inter;color:{C['sage']}">
<span style="display:flex;gap:8px;align-items:center">{icon('flame',17,C['mint'])}Daily target · {target:,} kcal</span>{icon('info',18,C['sage'])}</div>
<div style="margin-top:12px;background:{C['inset']};border-radius:18px;padding:16px 14px;display:flex;align-items:center;gap:16px;position:relative;overflow:hidden">
<div style="position:relative;width:112px;height:112px">{ring(112, frac, 11, rid='hr', anim=anim)}
<div style="position:absolute;inset:0;display:flex;flex-direction:column;align-items:center;justify-content:center">
<div class="num" style="font-size:25px"><span {f'data-count="{round(frac*100)}" data-ca="{anim[0]}" data-cd="{anim[1]}"' if anim else ''}>{round(frac*100)}</span>%</div><div style="font:500 11px Inter;color:{C['sage']}">logged</div></div></div>
<div style="flex:1"><div class="num" style="font-size:38px;line-height:1" {f'data-count="{logged}" data-ca="{anim[0]}" data-cd="{anim[1]}"' if anim else ''}>{logged:,}</div>
<div style="font:500 13px Inter;color:{C['sage']};margin:6px 0 10px">of {target:,} kcal logged</div>
<div style="display:inline-flex;gap:6px;align-items:center;background:rgba(255,255,255,.05);border-radius:16px;padding:6px 10px;font:600 13px Inter">{icon('info',14,C['cream'])}{max(target-logged,0):,} kcal left</div></div>
<div style="position:absolute;right:10px;bottom:6px">{sprout(70)}</div></div>
<div style="display:flex;gap:14px;margin-top:16px">{macro('Protein',p,C['mint'],'fork')}{macro('Carbs',c,C['butter'],'leaf')}{macro('Fat',f,C['peri'],'drop')}</div></div>
<div style="display:flex;justify-content:space-between;align-items:center;margin:18px 2px 10px"><span style="font:600 12px Inter;letter-spacing:.24em;color:{C['sage']}">MEALS</span>
<span style="font:600 12px Inter;color:{C['cream']};border:1px solid {C['track']};border-radius:16px;padding:6px 12px">Collapse all</span></div>{mrows}</div>{tab_bar('home')}"""
    return scr_wrap(inner)


def screen_result(title="Salmon rice bowl", kcal=640, macros=((34, 60), (72, 120), (22, 50)), food="bowl",
                  badge="Estimated by AI", summary="Salmon, sushi rice, avocado and greens with a soy-ginger dressing."):
    food_svg = bowl_svg(330) if food == "bowl" else toast_svg(330)
    rows = "".join(f"""<div style="margin-bottom:9px"><div style="display:flex;justify-content:space-between;font:500 12px Inter;color:{C['ink2']}">
<span>{n}</span><span style="color:{C['ink']}">{v[0]:.1f} g</span></div>{bar(v[0]/v[1], col, '#D9CFC0', 8)}</div>"""
                   for n, v, col in zip(("Protein", "Carbs", "Fat"), macros, (C['pine'], C['butter'], C['peri'])))
    inner = f"""<div style="position:absolute;top:70px;left:30px;width:330px;height:330px;filter:saturate(1.05)">{food_svg}</div>
<div style="position:absolute;top:62px;left:16px;width:40px;height:40px;border-radius:50%;background:rgba(0,0,0,.45);display:flex;align-items:center;justify-content:center;color:#fff">{icon('chev',18,'#fff',2.2)}</div>
<div style="position:absolute;left:14px;right:14px;top:418px;background:{C['oat']};color:{C['ink']};border-radius:26px;padding:20px 20px 18px;box-shadow:0 20px 50px rgba(0,0,0,.4)">
<div style="display:flex;justify-content:space-between;align-items:flex-start;gap:10px"><div class="serif" style="font-size:25px;font-weight:600;line-height:1.1">{title}</div>
<span style="flex:none;background:{C['petal']};color:{C['plum']};border-radius:14px;padding:6px 10px;font:600 11px Inter;margin-top:3px">{badge}</span></div>
<div style="font:400 13.5px Inter;color:{C['ink2']};margin:8px 0 14px;line-height:1.4">{summary}</div>
<div style="display:flex;gap:16px;align-items:center"><div style="position:relative;width:118px;height:118px">{ring(118, 0.74, 11, track='#D9CFC0', grad=('#9DD4DB','#2F6B5A'), dot=False, rid='rr')}
<div style="position:absolute;inset:0;display:flex;flex-direction:column;align-items:center;justify-content:center"><div class="num" style="font-size:30px">{kcal}</div><div style="font:500 11px Inter;color:{C['ink2']}">kcal</div></div></div>
<div style="flex:1">{rows}</div></div>
<div style="font:400 12.5px Inter;color:{C['ink2']};margin:12px 0 14px">Every value is an estimate you can adjust on the next screen.</div>
<div style="height:54px;border-radius:27px;background:{C['pine']};color:#fff;display:flex;align-items:center;justify-content:center;gap:10px;font:600 17px Inter">
<span style="width:24px;height:24px;border-radius:50%;background:#fff;display:flex;align-items:center;justify-content:center">{icon('check',16,C['pine'],2.6)}</span>Review this meal</div></div>"""
    return scr_wrap(inner, bg="#0B1512")


def stem_block(items, total, title="Salmon rice bowl", note="Estimated from your photo · edited by you", dark=True, t=1.0):
    """The meal breakdown: a stem grows, one leaf per item, a bloom holds the total."""
    ink = C["cream"] if dark else C["ink"]
    sub = C["sage"] if dark else C["ink2"]
    stemc = C["mint"] if dark else C["pine"]
    n = len(items)
    top = 70
    gap = 50
    h = top + gap * n + 110
    accents = [1, .8, .62, .46, .38]
    mx = max(k for _, k in items)
    svg = [f'<path d="M30 {top-26} C31 {top+40} 28 {top+gap*n} 30 {top+gap*n+40}" stroke="{stemc}" stroke-width="2.2" fill="none" stroke-linecap="round" opacity=".9"/>']
    labels = []
    for i, (nm, k) in enumerate(items):
        y = top + gap * i + 14
        L = 18 + 22 * (k / mx) ** 0.8
        side = -1 if i % 2 else 1
        tx, ty = 30 + side * L, y - L * 0.62
        svg.append(f'<g class="lf" data-i="{i}" style="transform-origin:30px {y}px">')
        svg.append(f'<path d="M30 {y} Q{30+side*L*0.15:.1f} {y-L*0.85:.1f} {tx:.1f} {ty:.1f} Q{30+side*L*0.85:.1f} {y-L*0.05:.1f} 30 {y} Z" '
                   f'fill="{stemc}" opacity="{accents[min(i,4)]}"/>'
                   f'<path d="M30 {y} Q{30+side*L*0.5:.1f} {y-L*0.42:.1f} {tx:.1f} {ty:.1f}" stroke="{C["night"] if dark else C["linen"]}" stroke-width="1" fill="none" opacity=".5"/></g>')
        labels.append(f"""<div class="ll" data-i="{i}" style="position:absolute;left:74px;right:6px;top:{y-24}px;display:flex;align-items:baseline;gap:8px">
<span style="font:500 16px Inter;color:{ink};white-space:nowrap">{nm}</span>
<span style="flex:1;border-bottom:1.5px dotted {C['track'] if dark else C['hair']};transform:translateY(-4px)"></span>
<span class="num" style="font-size:19px;color:{ink}">{k}</span><span style="font:500 11px Inter;color:{sub}">kcal</span></div>""")
    by = top + gap * n + 46
    svg.append(f'<g class="lb" transform="translate(30 {by})">{flower(5, 40, C["butter"])}</g>'.replace('<svg', '<svg x="-20" y="-20"'))
    labels.append(f"""<div class="lt" style="position:absolute;left:74px;top:{by-22}px;"><div style="font:600 11px Inter;letter-spacing:.2em;color:{sub}">TOTAL</div>
<div><span class="num" style="font-size:32px;color:{ink}">{total}</span> <span style="font:500 13px Inter;color:{sub}">kcal</span></div></div>
<div style="position:absolute;left:74px;top:{by+34}px;font:400 12.5px Inter;color:{sub}">{note}</div>""")
    return (f'<div style="position:relative;height:{h+30}px">'
            f'<svg width="80" height="{h+30}" style="position:absolute;left:0;top:0;overflow:visible">{"".join(svg)}</svg>{"".join(labels)}</div>')


def screen_stem(items=(("Salmon", 280), ("Sushi rice", 210), ("Avocado", 120), ("Soy-ginger dressing", 30)), total=640):
    inner = f"""<div style="padding:62px 18px 0">
<div style="display:flex;justify-content:space-between;align-items:center;margin:4px 2px 12px"><span style="font:600 12px Inter;letter-spacing:.24em;color:{C['sage']}">MEALS</span>
<span style="font:600 12px Inter;color:{C['cream']};border:1px solid {C['track']};border-radius:16px;padding:6px 12px">Collapse all</span></div>
<div style="background:{C['moss']};border-radius:24px;padding:16px 16px 8px">
<div style="display:flex;align-items:center;gap:14px"><div style="width:44px;height:44px;border-radius:50%;background:{C['inset']};display:flex;align-items:center;justify-content:center;color:{C['sage']}">{icon('fork',20)}</div>
<div style="flex:1"><div class="serif" style="font-size:21px;font-weight:500">Lunch</div><div style="font:500 13px Inter;color:{C['mint']}">Salmon rice bowl</div></div>
<div style="text-align:right"><div class="num" style="font-size:22px">{total}</div><div style="font:500 11px Inter;color:{C['sage']}">kcal</div></div></div>
<div style="margin-top:6px">{stem_block(items, total)}</div></div>
<div style="background:{C['moss']};border-radius:22px;padding:14px 16px;margin-top:10px;display:flex;align-items:center;gap:14px">
<div style="width:44px;height:44px;border-radius:50%;background:{C['inset']};display:flex;align-items:center;justify-content:center;color:{C['sage']}">{icon('fork',20)}</div>
<div style="flex:1"><div class="serif" style="font-size:21px;font-weight:500">Dinner</div><div style="font:500 13px Inter;color:{C['sage']}">Nothing logged yet</div></div>
<div class="num" style="font-size:22px">0</div></div></div>{tab_bar('home')}"""
    return scr_wrap(inner)


def screen_talk(transcript="Two eggs, sourdough toast with butter, and a flat white.",
                items=(("2 eggs", 156), ("Sourdough toast", 130), ("Butter, 1 tsp", 34), ("Flat white", 110)), t=1.0):
    bars = "".join(f'<span style="width:6px;border-radius:3px;background:{C["mint"]};height:{h}px;opacity:{.5+.5*(h/70):.2f}"></span>'
                   for h in (14, 26, 44, 62, 70, 52, 36, 58, 66, 40, 24, 46, 30, 18, 10))
    chips = "".join(f"""<div style="display:flex;justify-content:space-between;align-items:center;padding:13px 4px;border-bottom:1px solid {C['track']}">
<span style="font:500 16px Inter">{n}</span><span><span class="num" style="font-size:19px">+{k}</span> <span style="font:500 11px Inter;color:{C['sage']}">kcal</span></span></div>"""
                    for n, k in items)
    inner = f"""<div style="padding:62px 22px 0">
<div style="display:flex;justify-content:space-between;align-items:center"><div style="width:40px;height:40px;border-radius:50%;background:{C['moss']};display:flex;align-items:center;justify-content:center">{icon('x',18,C['cream'],2)}</div>
<span style="font:600 12px Inter;letter-spacing:.24em;color:{C['sage']}">TALK TO LOG</span><span style="width:40px"></span></div>
<div class="serif" style="font-size:34px;font-weight:500;margin-top:26px;line-height:1.1">Tell me what<br>you ate.</div>
<div style="display:flex;gap:5px;align-items:center;height:80px;margin:22px 0 10px">{bars}</div>
<div style="background:{C['moss']};border-radius:22px;padding:16px 18px;font-family:CormI;font-style:italic;font-size:22px;line-height:1.3;color:{C['cream']}">“{transcript}”</div>
<div style="font:600 11px Inter;letter-spacing:.22em;color:{C['sage']};margin:22px 0 4px">WHAT RAFE HEARD</div>{chips}
<div style="display:flex;justify-content:space-between;margin-top:12px;font:600 15px Inter"><span>Breakfast</span><span><span class="num" style="font-size:22px;color:{C['mint']}">{sum(k for _,k in items)}</span> kcal</span></div></div>
<div style="position:absolute;left:0;right:0;bottom:40px;display:flex;justify-content:center"><div style="width:86px;height:86px;border-radius:50%;background:{C['mint']};display:flex;align-items:center;justify-content:center;box-shadow:0 0 0 14px rgba(143,214,186,.14),0 0 0 30px rgba(143,214,186,.06)">{icon('mic',34,C['night'],2.2)}</div></div>"""
    return scr_wrap(inner)


GARDEN_SEED = [4, 2, 5, 3, 6, 0, 1, 4, 3, 3, 5, 1, 0, 4, 6, 3, 2, 4, 1, 5, 3, 0, 4, 2, 3, 5, 1, 4, 0, 2, 6, 3, 4, 1, 5]


def garden_grid(days=34, start_dow=1, start_day=10, month_len=30, month_next="DEC", today_index=None, cell=50,
                dark=True, meals=None, reveal=None, selected=None, over=(6, 14, 30)):
    meals = meals or GARDEN_SEED
    ink = C["cream"] if dark else C["ink"]
    soft = C["sage"] if dark else C["ink2"]
    hi = C["mint"] if dark else C["pine"]
    cols = []
    for i in range(start_dow):
        cols.append('<div></div>')
    colours = [C["butter"], C["mint"], C["butter"], C["peri"], C["butter"], C["mint"]]
    for i in range(days):
        dnum = start_day + i
        label = str(dnum) if dnum <= month_len else (month_next if dnum == month_len + 1 else str(dnum - month_len))
        m = meals[i % len(meals)]
        shown = reveal is None or i < reveal
        today = today_index == i
        if not shown:
            f = ''
        elif m >= 2:
            sz = 22 + min(m, 6) * 1.2
            f = flower(m, sz, colours[i % 6], over=(i in over))
        elif m == 1:
            f = bud(15, C["mint"] if dark else C["pine"])
        else:
            f = seed(6, "rgba(242,238,230,.30)" if dark else "rgba(31,58,52,.25)")
        ismonth = not label.isdigit()
        lab_style = (f'background:{hi};color:{C["night"] if dark else "#fff"};border-radius:9px;padding:0 6px' if today else '')
        lcol = hi if ismonth else (ink if today else soft)
        sel = (f'background:rgba(143,214,186,.14);outline:1.5px solid {hi};border-radius:14px;' if selected == i else '')
        cols.append(f"""<div style="height:{cell}px;display:flex;flex-direction:column;align-items:center;gap:2px;{sel}">
<div style="height:15px;font:{'700 9px' if ismonth else '600 10.5px'} Inter;letter-spacing:{'.08em' if ismonth else '0'};color:{lcol};{lab_style};line-height:15px">{label}</div>
<div class="gf" data-i="{i}" style="width:28px;height:28px;display:flex;align-items:center;justify-content:center">{f}</div></div>""")
    wk = "".join(f'<div style="text-align:center;font:700 11px Inter;color:{soft}">{d}</div>' for d in ("Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"))
    return (f'<div style="display:grid;grid-template-columns:repeat(7,1fr);row-gap:6px">{wk}</div>'
            f'<div style="display:grid;grid-template-columns:repeat(7,1fr);row-gap:3px;margin-top:8px">{"".join(cols)}</div>')


def garden_legend(dark=True, cols=2, size=12.5):
    soft = C["sage"] if dark else C["ink2"]
    items = [(flower(5, 16, C["butter"]), "One petal per meal"), (bud(13, C["mint"]), "A bud: one meal"),
             (seed(10, C["mint"]), "Protein"), (seed(10, C["butter"]), "Carbs"), (seed(10, C["peri"]), "Fat"),
             (seed(10, C["coral"]), "Coral heart: over goal"), (seed(10, "rgba(242,238,230,.35)" if dark else "rgba(31,58,52,.3)"), "Seed: a rest day")]
    return (f'<div style="display:grid;grid-template-columns:repeat({cols},1fr);gap:9px 14px">' +
            "".join(f'<div style="display:flex;align-items:center;gap:8px;font:500 {size}px Inter;color:{soft}">'
                    f'<span style="width:16px;display:flex;justify-content:center">{m}</span>{t}</div>' for m, t in items) + '</div>')


def screen_garden(reveal=None, selected=None, today_index=33):
    inner = f"""<div style="padding:60px 18px 0">
<div style="display:flex;align-items:center;gap:14px"><div style="width:40px;height:40px;border-radius:50%;background:{C['moss']};display:flex;align-items:center;justify-content:center">{icon('chev',18,C['cream'],2)}</div>
<div class="serif" style="font-size:30px;font-weight:500">Garden</div></div>
<div style="font:600 11px Inter;letter-spacing:.24em;color:{C['mint']};margin:16px 2px 4px">YOUR · LAST 60 DAYS</div>
<div style="font:400 13px Inter;color:{C['sage']};margin:0 2px 14px">One flower for every day. Tap any day to open it.</div>
<div style="display:flex;gap:8px;margin-bottom:16px">{''.join(f'<div style="flex:1;background:{C["moss"]};border-radius:16px;padding:10px 12px"><div class="num" style="font-size:26px">{v}</div><div style="font:500 11px Inter;color:{C["sage"]}">{l}</div></div>' for v,l in ((41,'blooming days'),(9,'buds'),(10,'rest days')))}</div>
<div style="background:{C['moss']};border-radius:24px;padding:14px 10px 16px">{garden_grid(reveal=reveal, selected=selected, today_index=today_index)}
<div style="height:1px;background:{C['track']};margin:12px 6px 14px"></div><div style="padding:0 6px">{garden_legend()}</div></div></div>"""
    return scr_wrap(inner)


def meadow_wreath(size=300, count=14, reveal=None, ringw=6):
    r = size * 0.36
    cx = cy = size / 2
    parts = [f'<svg width="{size}" height="{size}" viewBox="0 0 {size} {size}" style="position:absolute;inset:0">'
             f'<defs><linearGradient id="mw" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="#E8A3AE"/><stop offset=".5" stop-color="#9DD4DB"/>'
             f'<stop offset="1" stop-color="#F2D78C"/></linearGradient></defs><circle cx="{cx}" cy="{cy}" r="{r}" fill="none" stroke="url(#mw)" stroke-width="{ringw}"/></svg>']
    cols = [C["butter"], C["petal"], C["butter"], C["mint"], C["butter"], C["peri"]]
    for i in range(count):
        if reveal is not None and i >= reveal:
            continue
        a = math.pi * (0.15 + 0.7 * i / max(count - 1, 1))
        fx, fy = cx + (r + size * 0.1) * math.cos(a), cy + (r + size * 0.1) * math.sin(a)
        fs = size * (0.075 if i % 3 else 0.095)
        parts.append(f'<div style="position:absolute;left:{fx-fs/2:.1f}px;top:{fy-fs/2:.1f}px">{flower(5 if i%2 else 6, fs, cols[i%6])}</div>')
    return f'<div style="position:relative;width:{size}px;height:{size}px">{"".join(parts)}</div>'


def screen_meadow():
    inner = f"""<div style="padding:62px 22px 0">
<div class="serif" style="font-size:32px;font-weight:600">Your meadow</div>
<div style="font:400 13px Inter;color:{C['sage']};margin-top:4px">Every logged day grows a flower on your cycle ring.</div>
<div style="display:flex;justify-content:center;margin-top:30px;position:relative">{meadow_wreath(330)}
<div style="position:absolute;top:150px;left:0;right:0;text-align:center;font:600 10px Inter;letter-spacing:.24em;color:{C['sage']}">YOUR MEADOW</div></div>
<div style="background:{C['moss']};border-radius:20px;padding:14px 16px;display:flex;align-items:center;gap:12px;margin-top:22px">{flower(5,26,C['butter'])}
<div style="flex:1"><div class="serif" style="font-size:16px">Nov 21 · 1,512 kcal</div><div style="font:400 12px Inter;color:{C['sage']}">Top: Green bean stew with flatbread</div></div>
<span style="background:{C['inset']};color:{C['mint']};border-radius:12px;padding:5px 9px;font:600 11px Inter">full bloom</span></div>
<div style="margin-top:22px;display:flex;gap:10px"><span style="font:700 26px Playfair;color:{C['mint']};line-height:.8">“</span>
<div><div class="serif" style="font-size:17px;line-height:1.35">Small choices, a bigger tomorrow. Your garden grows at your pace.</div>
<div style="font:400 11.5px Inter;color:{C['sage']};margin-top:6px">the gardener's note · tap for another</div></div></div></div>{tab_bar('insights')}"""
    return scr_wrap(inner)


def screen_cycle(day=22, of=28, phase="Luteal"):
    notes = {"Luteal": ("Appetite often rises in this phase. Plan magnesium-rich snacks and complex carbs.", ("Magnesium", "Complex carbs", "Hydration")),
             "Menstrual": ("Iron and fluids matter most now. Go gently with yourself.", ("Iron", "Vitamin C", "Hydration")),
             "Follicular": ("Energy often builds. A good time for protein and fibre-rich meals.", ("Protein", "Fibre", "Leafy greens")),
             "Mid-cycle": ("Energy is often at its peak. Keep meals balanced and stay hydrated.", ("Fibre", "Protein", "Hydration"))}
    note, chips = notes[phase]
    chiph = "".join(f'<span style="background:#E3EADF;color:{C["pine"]};border-radius:16px;padding:7px 12px;font:600 12.5px Inter">{c}</span>' for c in chips)
    inner = f"""<div style="padding:62px 20px 0;color:{C['ink']}">
<div style="display:flex;justify-content:space-between;align-items:center"><div class="serif" style="font-size:32px;font-weight:600">Hello, Maya</div>
<div style="width:46px;height:46px;border-radius:50%;background:{C['petal']};color:#fff;display:flex;align-items:center;justify-content:center;font:600 18px Playfair">M</div></div>
<div style="display:inline-flex;align-items:center;gap:8px;margin-top:12px;background:#F3DDE1;color:{C['plum']};border-radius:18px;padding:7px 13px;font:600 13px Inter">{icon('sparkle',14,C['plum'],2)}Cycle · Day {day} · Maintain weight</div>
<div style="display:flex;background:{C['oat']};border-radius:16px;padding:4px;margin:16px 0;font:500 14px Inter;color:{C['ink2']}">
<span style="flex:1;text-align:center;padding:9px">Today</span><span style="flex:1;text-align:center;padding:9px">Yesterday</span>
<span style="flex:1;text-align:center;padding:9px;background:#fff;border-radius:12px;color:{C['ink']};font-weight:600;box-shadow:0 2px 6px rgba(0,0,0,.06)">Cycle</span></div>
<div style="background:#fff;border-radius:26px;padding:20px;box-shadow:0 10px 30px rgba(31,58,52,.08)">
<div style="display:flex;gap:18px;align-items:center"><div style="position:relative;width:118px;height:118px">{ring(118, day/of, 10, track=C['oat'], grad=(C['pine'],C['pine']), dot=False, rid='cr')}
<div style="position:absolute;inset:0;display:flex;flex-direction:column;align-items:center;justify-content:center"><div class="num" style="font-size:30px">{day}</div><div style="font:600 10px Inter;letter-spacing:.14em;color:{C['ink2']}">OF {of}</div></div></div>
<div style="flex:1"><div><span class="serif" style="font-size:28px;font-weight:600">{phase}</span> <span style="font:500 13px Inter;color:{C['ink2']}">phase</span></div>
<div style="font:400 13.5px Inter;color:{C['ink2']};line-height:1.4;margin-top:6px">{note}</div></div></div>
<div style="display:flex;flex-wrap:wrap;gap:8px;margin-top:16px">{chiph}</div>
<div style="font:500 11.5px Inter;color:{C['ink2']};margin-top:14px;display:flex;gap:6px;align-items:center">{icon('lock',13,C['ink2'],2)}Period dates stay on this iPhone · notes, not rules</div></div>
<div style="margin-top:20px"><div class="serif" style="font-size:22px">Breakfast</div><div style="font:400 13px Inter;color:{C['ink2']}">0 kcal · nothing logged yet</div></div>
<div style="height:1px;background:{C['hair']};margin:14px 0"></div>
<div class="serif" style="font-size:22px">Lunch</div></div>{tab_bar('home', dark=False)}"""
    return scr_wrap(inner, dark=False)


def screen_stages(selected=1):
    opts = [("Everyday", "Everyday balance, tuned to your body, activity and goal.", "leaf"),
            ("Cycle-aware", "Gentle notes for each phase. Notes, not rules.", "cycle"),
            ("Pregnant", "Nourish both of you. No weight-loss goals, ever.", "heart"),
            ("Breastfeeding", "Energy first. No deficit in the first 8 weeks.", "drop")]
    cards = "".join(f"""<div style="display:flex;gap:14px;align-items:center;padding:16px;border-radius:22px;margin-bottom:10px;
background:{C['moss'] if i!=selected else 'rgba(143,214,186,.12)'};border:1.5px solid {C['mint'] if i==selected else 'transparent'}">
<div style="width:46px;height:46px;border-radius:50%;background:{C['inset']};display:flex;align-items:center;justify-content:center">{icon(ic,22,C['mint'])}</div>
<div style="flex:1"><div class="serif" style="font-size:21px;font-weight:500">{t}</div><div style="font:400 13px Inter;color:{C['sage']};line-height:1.35;margin-top:3px">{d}</div></div>
<div style="width:22px;height:22px;border-radius:50%;border:2px solid {C['mint'] if i==selected else C['track']};display:flex;align-items:center;justify-content:center">{'<div style="width:11px;height:11px;border-radius:50%;background:'+C['mint']+'"></div>' if i==selected else ''}</div></div>"""
                    for i, (t, d, ic) in enumerate(opts))
    inner = f"""<div style="padding:70px 20px 0"><div style="display:flex;gap:6px;margin-bottom:28px">{''.join(f'<span style="flex:1;height:4px;border-radius:2px;background:{C["mint"] if i<2 else C["track"]}"></span>' for i in range(5))}</div>
<div class="serif" style="font-size:33px;font-weight:500;line-height:1.12">What season of life<br>are you in?</div>
<div style="font:400 15px Inter;color:{C['sage']};margin:10px 0 24px">Rafe shapes its guidance around your stage.</div>{cards}
<div style="height:56px;border-radius:28px;background:{C['mint']};color:{C['night']};display:flex;align-items:center;justify-content:center;font:600 17px Inter;margin-top:22px">Continue</div></div>"""
    return scr_wrap(inner)


def widget_medium(water=0.75, goal=2.0, frac=0.57, kcal=950, target=1675, scale=1.0):
    W, H = 364, 170
    bottle_fill = water / goal
    inner = f"""<div style="width:{W}px;height:{H}px;border-radius:24px;background:#13231F;color:{C['cream']};display:flex;padding:14px 14px;gap:8px;
box-shadow:0 30px 60px -20px rgba(0,0,0,.6);border:1px solid rgba(255,255,255,.05)">
<div style="width:92px;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:5px">
<svg width="34" height="62" viewBox="0 0 34 62"><defs><clipPath id="bt"><path d="M12 2h10v8c0 2 6 5 6 12v34a4 4 0 0 1-4 4H10a4 4 0 0 1-4-4V22c0-7 6-10 6-12z"/></clipPath></defs>
<rect id="wfill" x="0" y="{62-62*bottle_fill:.1f}" width="34" height="62" fill="{C['aqua']}" opacity=".75" clip-path="url(#bt)"/>
<path d="M12 2h10v8c0 2 6 5 6 12v34a4 4 0 0 1-4 4H10a4 4 0 0 1-4-4V22c0-7 6-10 6-12z" fill="none" stroke="{C['sage']}" stroke-width="1.6"/>
<rect x="11" y="0" width="12" height="4" rx="1.5" fill="{C['petal']}"/></svg>
<div><span id="wtext" class="num" style="font-size:16px">{water:.2f}</span><span style="font:500 8px Inter;color:{C['sage']}"> / {goal:.0f} L</span></div>
<div style="display:flex;gap:4px"><span id="b250" style="background:{C['mint']};color:{C['night']};border-radius:10px;padding:3px 7px;font:700 9px Inter;position:relative">+250</span>
<span id="b500" style="background:rgba(169,189,181,.25);color:{C['mint']};border-radius:10px;padding:3px 7px;font:700 9px Inter;position:relative">+500</span></div></div>
<div style="width:110px;display:flex;align-items:center;justify-content:center;position:relative">{ring(104, frac, 6, rid='wr', dot=False)}
<div style="position:absolute;inset:0;display:flex;flex-direction:column;align-items:center;justify-content:center">
<div style="font:700 7px Inter;letter-spacing:.2em;color:{C['mint']}">CONSUMED</div><div class="num" style="font-size:26px;line-height:1.05">{round(frac*100)}<span style="font-size:10px">%</span></div>
<div style="font:500 7px Inter;color:{C['sage']}">{kcal:,} / {target:,} kcal</div></div></div>
<div style="flex:1;display:flex;flex-direction:column;justify-content:center;gap:5px">
<div style="display:flex;justify-content:space-between;font:700 8px Inter;letter-spacing:.16em;color:{C['sage']}"><span>TODAY</span><span style="letter-spacing:0;color:{C['cream']}">2 meals</span></div>
{''.join(f'<div><div style="display:flex;justify-content:space-between;font:600 8px Inter"><span>{n}</span><span style="color:{C["sage"]}">{a}/{b}</span></div><div style="margin-top:2px">{bar(a/b,col,C["track"],3)}</div></div>' for n,a,b,col in (("Protein",32,105,C['mint']),("Carbs",115,188,C['butter']),("Fat",42,56,C['peri'])))}
<div style="display:flex;gap:5px;margin-top:3px"><span style="flex:1;text-align:center;background:{C['inset']};border-radius:12px;padding:5px 0;font:700 9px Inter">Talk</span>
<span style="flex:1;text-align:center;background:{C['mint']};color:{C['night']};border-radius:12px;padding:5px 0;font:700 9px Inter">+ Log</span></div></div></div>"""
    return scaled(inner, W, H, scale)


def insights_summary_card(w=330, h=440):
    return f"""<div style="width:{w}px;height:{h}px;border-radius:34px;position:relative;overflow:hidden;
background:linear-gradient(180deg,#F7E4A6 0%,#F5D9A6 38%,#EFB9B6 72%,#E8A3AE 100%);color:{C['ink']}">
{''.join(f'<div style="position:absolute;left:50%;top:58%;width:{d}px;height:{d}px;margin:-{d/2}px 0 0 -{d/2}px;border-radius:50%;border:1px solid rgba(31,58,52,.16)"></div>' for d in (180,270,360,450))}
<div style="position:absolute;left:50%;top:58%;width:124px;height:124px;margin:-62px 0 0 -62px;border-radius:50%;background:radial-gradient(circle at 50% 35%,#FFFCF2,#F7E1D8)"></div>
<div style="position:absolute;left:{w*0.14}px;top:{h*0.42}px">{flower(5,34,C['petal'])}</div>
<div style="position:absolute;right:{w*0.12}px;top:{h*0.7}px;width:40px;height:40px;border-radius:50%;background:rgba(255,255,255,.55);display:flex;align-items:center;justify-content:center">{flower(6,22,C['mint'])}</div>
<div style="position:absolute;left:24px;top:28px;font:700 11px Inter;letter-spacing:.24em">AT A GLANCE</div>
<div class="serif" style="position:absolute;left:24px;top:52px;font-size:46px;font-weight:500">Summary</div>
<div style="position:absolute;left:24px;bottom:58px;font-family:CormI;font-style:italic;font-size:28px">A softer week.</div>
<div style="position:absolute;left:24px;bottom:30px;font:600 14px Inter">5 of 7 days in bloom</div>
<div style="position:absolute;right:22px;bottom:26px;width:48px;height:48px;border-radius:50%;background:{C['ink']};display:flex;align-items:center;justify-content:center">{icon('arrow',20,'#fff',2.2)}</div></div>"""


THEMES = [
    ("Meadow Linen", "#0F1F1C", "#1B2B27", "#8FD6BA", "#E8A3AE", "#F2EEE6", "Playfair"),
    ("Pearl & Peony", "#FBF5F3", "#F2E6E3", "#B9566F", "#E8B4BE", "#3A2229", "Corm"),
    ("Lavender Dusk", "#211D2B", "#302B3B", "#C0ADD9", "#D6C4E8", "#F2EDF7", "Corm"),
    ("Ivory & Onyx", "#FBF8F4", "#F3EDEA", "#151113", "#E3B6BD", "#151113", "Playfair"),
    ("Velvet & Verdigris", "#1C060E", "#2B0D18", "#E8A3B3", "#7DB6A4", "#F7EBE4", "Playfair"),
]


def theme_mini(t, w=150):
    name, bg, surf, acc, pet, ink, fam = t
    h = w * 2.05
    return f"""<div style="width:{w}px;height:{h:.0f}px;border-radius:{w*0.16:.0f}px;background:{bg};border:{w*0.035:.1f}px solid #0b0c0c;
box-shadow:0 26px 50px -20px rgba(0,0,0,.55);padding:{w*0.1:.0f}px {w*0.08:.0f}px;color:{ink};position:relative;overflow:hidden;flex:none">
<div style="font-family:{fam};font-weight:600;font-size:{w*0.11:.1f}px">Hello, Maya</div>
<div style="display:inline-block;margin-top:{w*0.04:.0f}px;background:{pet};border-radius:20px;padding:{w*0.015:.1f}px {w*0.05:.1f}px;font:600 {w*0.05:.1f}px Inter;color:#2a1a20">Cycle-aware</div>
<div style="margin-top:{w*0.07:.0f}px;background:{surf};border-radius:{w*0.09:.0f}px;padding:{w*0.07:.0f}px;display:flex;align-items:center;gap:{w*0.05:.0f}px">
{ring(int(w*0.36), 0.62, max(3,int(w*0.035)), track='rgba(128,128,128,.25)', grad=(acc,acc), dot=False, rid='t'+str(abs(hash(name))%999))}
<div><div style="font-family:Fraunces;font-size:{w*0.12:.1f}px">1,040</div><div style="font:500 {w*0.045:.1f}px Inter;opacity:.7">of 1,675 kcal</div></div></div>
{''.join(f'<div style="margin-top:{w*0.05:.0f}px;background:{surf};border-radius:{w*0.07:.0f}px;height:{w*0.16:.0f}px"></div>' for _ in range(3))}
<div style="position:absolute;bottom:{w*0.07:.0f}px;right:{w*0.07:.0f}px;width:{w*0.2:.0f}px;height:{w*0.2:.0f}px;border-radius:50%;background:{acc}"></div></div>"""
