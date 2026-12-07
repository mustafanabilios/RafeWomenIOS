"""Poster, carousel, comparison, quote, ad and banner layouts."""
from kit import C, lockup, logo_svg, wordmark, icon, apple_glyphless_pill, flower, bud, seed

FORMATS = {
    "feed": (1080, 1350),
    "story": (1080, 1920),
    "square": (1080, 1080),
    "landscape": (1200, 628),
    "pin": (1000, 1500),
    "ph": (1270, 760),
}

GROUNDS = {
    "night": dict(fade="#0C1916", bg="radial-gradient(120% 85% at 78% 18%, #1D3A33 0%, #10221E 46%, #0A1613 100%)", ink=C["cream"], soft=C["sage"], acc=C["mint"], dark=True),
    "linen": dict(fade="#EFE7DB", bg="radial-gradient(110% 80% at 20% 10%, #FBF7F1 0%, #F6F1EA 45%, #EDE4D7 100%)", ink=C["ink"], soft=C["ink2"], acc=C["pine"], dark=False),
    "dawn": dict(fade="#E9A8B0", bg="linear-gradient(172deg,#F8E7AE 0%,#F5DAA9 34%,#F0BFB5 70%,#E8A3AE 100%)", ink=C["ink"], soft="#5A4A44", acc="#9B3F55", dark=False),
    "petal": dict(fade="#EECBD1", bg="radial-gradient(120% 90% at 80% 0%, #FBEFF0 0%, #F4DDE1 50%, #EBC6CD 100%)", ink=C["plum"], soft="#6E4A55", acc="#A2405C", dark=False),
    "moss": dict(fade="#14231F", bg="radial-gradient(120% 90% at 20% 0%, #2A4A41 0%, #1B2B27 55%, #12201C 100%)", ink=C["cream"], soft=C["sage"], acc=C["butter"], dark=True),
    "dusk": dict(fade="#141A29", bg="radial-gradient(120% 90% at 70% 10%, #33405E 0%, #1E2436 55%, #121624 100%)", ink="#F1EEF7", soft="#B8B4CC", acc=C["aqua"], dark=True),
}


class F:
    def __init__(self, name):
        self.name = name
        self.W, self.H = FORMATS[name]
        self.u = self.W / 1080

    def px(self, v):
        return f"{v * self.u:.1f}px"


def text_css(g, f):
    u = f.u
    return f"""
.eb{{font:600 {23*u:.1f}px Inter;letter-spacing:.26em;text-transform:uppercase;color:{g['acc']}}}
.hl{{font-family:Playfair;font-weight:500;color:{g['ink']};letter-spacing:-.02em;line-height:1.0}}
.hl em{{font-family:CormI;font-style:italic;font-weight:500;color:{g['acc']};letter-spacing:-.005em;font-size:1.1em;line-height:.9}}
.sub{{font:400 {31*u:.1f}px/1.42 Inter;color:{g['soft']}}}
.sub b{{font-weight:600;color:{g['ink']}}}
.small{{font:500 {21*u:.1f}px Inter;color:{g['soft']}}}
"""


def chrome(g, f, number=None, footer="brand", cta="Free on the App Store", top=True):
    """Shared top bar (logo + issue number) and footer (brand line or CTA)."""
    u = f.u
    dark = g["dark"]
    out = []
    pad = 64 * u
    if f.name == "story":
        ty, by = 150 * u, 230 * u
    else:
        ty, by = 58 * u, 58 * u
    if top:
        out.append(f'<div style="position:absolute;left:{pad:.0f}px;top:{ty:.0f}px;display:flex;align-items:center;gap:{12*u:.0f}px;z-index:40">'
                   f'{logo_svg(54*u, dark)}<span style="font:700 {30*u:.0f}px Playfair;color:{g["ink"]}">Rafe</span></div>')
        if number:
            out.append(f'<div style="position:absolute;right:{pad:.0f}px;top:{ty+14*u:.0f}px;font:600 {19*u:.0f}px Inter;letter-spacing:.22em;color:{g["soft"]};z-index:40">{number}</div>')
    if footer == "brand":
        out.append(f'<div style="position:absolute;left:{pad:.0f}px;right:{pad:.0f}px;bottom:{by:.0f}px;display:flex;justify-content:space-between;align-items:center;'
                   f'font:500 {21*u:.0f}px Inter;color:{g["soft"]};z-index:40"><span>Rafe for iPhone · Free to start</span><span>#EverySeasonOfYou</span></div>')
    elif footer == "cta":
        out.append(f'<div style="position:absolute;left:{pad:.0f}px;right:{pad:.0f}px;bottom:{by:.0f}px;display:flex;justify-content:space-between;align-items:center;z-index:40">'
                   f'{apple_glyphless_pill(cta, 84*u, dark)}<span style="font:500 {20*u:.0f}px Inter;color:{g["soft"]}">No card. No countdown.</span></div>')
    return "".join(out)


def poster(f, g, eyebrow, headline, sub, visual="", text_pos=None, hl_size=112, number=None, footer="brand", cta=None,
           sub_w=780, align="left", extra=""):
    """A poster: ground, text block, visual (absolutely placed html), chrome."""
    u = f.u
    gr = GROUNDS[g]
    if text_pos is None:
        top = (330 if f.name == "story" else 170) * u
        text_pos = f"left:{64*u:.0f}px;top:{top:.0f}px;right:{64*u:.0f}px"
    ta = "center" if align == "center" else "left"
    mx = "margin-left:auto;margin-right:auto;" if align == "center" else ""
    text = (f'<div style="position:absolute;{text_pos};text-align:{ta};z-index:30">'
            f'{f"<div class=eb>{eyebrow}</div>" if eyebrow else ""}'
            f'<div class="hl" style="font-size:{hl_size*u:.1f}px;margin-top:{26*u:.0f}px">{headline}</div>'
            f'{f"<div class=sub style=margin-top:{30*u:.0f}px;max-width:{sub_w*u:.0f}px;{mx}>{sub}</div>" if sub else ""}</div>')
    body = (f'<style>{text_css(gr, f)}</style>'
            f'<div class="grain {"dark" if gr["dark"] else ""}" style="position:absolute;inset:0;background:{gr["bg"]};overflow:hidden">'
            f'{visual}{text}{extra}'
            f'<div style="position:absolute;left:0;right:0;bottom:0;height:{(360 if footer=="cta" else 300)*u:.0f}px;z-index:26;'
            f'background:linear-gradient(to top,{gr["fade"]} 42%,{gr["fade"]}00)"></div>'
            f'{chrome(gr, f, number, footer, cta or "Free on the App Store")}</div>')
    return body


def place(html, css):
    return f'<div style="position:absolute;{css}">{html}</div>'


# ---------------------------------------------------------------------------
# Carousel slides (1080 x 1350)
# ---------------------------------------------------------------------------


def slide_shell(f, g, inner, idx, total, swipe=True):
    u = f.u
    gr = GROUNDS[g]
    counter = (f'<div style="position:absolute;right:{64*u:.0f}px;top:{72*u:.0f}px;font:600 {20*u:.0f}px Inter;letter-spacing:.2em;color:{gr["soft"]};z-index:40">'
               f'{idx:02d} / {total:02d}</div>')
    sw = (f'<div style="position:absolute;right:{64*u:.0f}px;bottom:{60*u:.0f}px;display:flex;align-items:center;gap:{10*u:.0f}px;'
          f'font:600 {21*u:.0f}px Inter;color:{gr["ink"]};z-index:40">Swipe {icon("arrow", 26*u, gr["ink"], 2)}</div>') if swipe else ""
    brand = (f'<div style="position:absolute;left:{64*u:.0f}px;top:{58*u:.0f}px;display:flex;align-items:center;gap:{12*u:.0f}px;z-index:40">'
             f'{logo_svg(50*u, gr["dark"])}<span style="font:700 {28*u:.0f}px Playfair;color:{gr["ink"]}">Rafe</span></div>')
    dots = (f'<div style="position:absolute;left:{64*u:.0f}px;bottom:{72*u:.0f}px;display:flex;gap:{8*u:.0f}px;z-index:40">' +
            "".join(f'<span style="width:{(26 if i+1==idx else 9)*u:.0f}px;height:{9*u:.0f}px;border-radius:9px;background:{gr["acc"] if i+1==idx else gr["soft"]};opacity:{1 if i+1==idx else .4}"></span>'
                    for i in range(total)) + '</div>')
    return (f'<style>{text_css(gr, f)}</style><div class="grain {"dark" if gr["dark"] else ""}" style="position:absolute;inset:0;background:{gr["bg"]};overflow:hidden">'
            f'{inner}{brand}{counter}{dots}{sw}</div>')


def slide_text(f, g, eyebrow, headline, body="", ornament="", hl=96, top=300):
    u = f.u
    return (f'<div style="position:absolute;left:{64*u:.0f}px;right:{80*u:.0f}px;top:{top*u:.0f}px">'
            f'<div class="eb">{eyebrow}</div><div class="hl" style="font-size:{hl*u:.0f}px;margin-top:{26*u:.0f}px">{headline}</div>'
            f'{f"<div class=sub style=margin-top:{34*u:.0f}px;max-width:{820*u:.0f}px>{body}</div>" if body else ""}</div>{ornament}')


def compare_rows(f, g, rows, left="Most calorie apps", right="Rafe", top=300, row_h=150, size=34):
    """Two-column comparison. rows: list of (theirs, ours)."""
    u = f.u
    gr = GROUNDS[g]
    dark = gr["dark"]
    line = "rgba(242,238,230,.14)" if dark else "rgba(31,58,52,.14)"
    head = (f'<div style="display:grid;grid-template-columns:1fr 1fr;gap:{36*u:.0f}px;padding-bottom:{20*u:.0f}px;border-bottom:1.5px solid {line}">'
            f'<div style="font:600 {21*u:.0f}px Inter;letter-spacing:.2em;text-transform:uppercase;color:{gr["soft"]}">{left}</div>'
            f'<div style="display:flex;align-items:center;gap:{10*u:.0f}px">{logo_svg(40*u, dark)}<span style="font:700 {30*u:.0f}px Playfair;color:{gr["ink"]}">{right}</span></div></div>')
    body = "".join(
        f'<div style="display:grid;grid-template-columns:1fr 1fr;gap:{36*u:.0f}px;padding:{26*u:.0f}px 0;border-bottom:1.5px solid {line};align-items:center">'
        f'<div style="display:flex;gap:{14*u:.0f}px;align-items:flex-start;font:400 {size*0.86*u:.0f}px/1.3 Inter;color:{gr["soft"]}">'
        f'<span style="margin-top:{4*u:.0f}px">{icon("x", 26*u, gr["soft"], 2)}</span><span style="text-decoration:line-through;text-decoration-color:rgba(201,107,91,.55);text-decoration-thickness:{2*u:.1f}px">{a}</span></div>'
        f'<div style="display:flex;gap:{14*u:.0f}px;align-items:flex-start;font:600 {size*u:.0f}px/1.25 Inter;color:{gr["ink"]}">'
        f'<span style="flex:none;margin-top:{2*u:.0f}px">{flower(5, 30*u, C["butter"])}</span><span>{b}</span></div></div>'
        for a, b in rows)
    return f'<div style="position:absolute;left:{64*u:.0f}px;right:{64*u:.0f}px;top:{top*u:.0f}px">{head}{body}</div>'


def quote_card(f, g, line, attribution="From inside Rafe", number=None, orn=None):
    u = f.u
    gr = GROUNDS[g]
    top = 560 if f.name == "story" else (330 if f.name == "feed" else 250)
    size = 92 if len(line) < 60 else (78 if len(line) < 95 else 66)
    orn = orn or (f'<div style="display:flex;gap:{18*u:.0f}px;align-items:center">{flower(5,54*u,C["butter"])}{flower(6,40*u,C["petal"])}'
                  f'{bud(30*u, C["mint"])}{seed(14*u, gr["soft"])}{flower(4,46*u,C["peri"])}</div>')
    inner = (f'<div style="position:absolute;left:{80*u:.0f}px;right:{80*u:.0f}px;top:{top*u:.0f}px">'
             f'<div style="font:700 {150*u:.0f}px/0.6 Playfair;color:{gr["acc"]};opacity:.9">“</div>'
             f'<div style="font-family:CormI;font-style:italic;font-weight:500;font-size:{size*u:.0f}px;line-height:1.12;color:{gr["ink"]};margin-top:{20*u:.0f}px">{line}</div>'
             f'<div style="margin-top:{44*u:.0f}px;font:600 {21*u:.0f}px Inter;letter-spacing:.22em;text-transform:uppercase;color:{gr["soft"]}">{attribution}</div>'
             f'<div style="margin-top:{56*u:.0f}px">{orn}</div></div>')
    return (f'<style>{text_css(gr, f)}</style><div class="grain {"dark" if gr["dark"] else ""}" style="position:absolute;inset:0;background:{gr["bg"]};overflow:hidden">'
            f'{inner}{chrome(gr, f, number, "brand")}</div>')
