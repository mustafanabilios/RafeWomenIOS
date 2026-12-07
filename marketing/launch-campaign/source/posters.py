"""The 21 campaign posters. Each renders in feed, story and square (and ad variants)."""
from kit import (C, phone, screen_home, screen_result, screen_stem, screen_talk, screen_garden, screen_meadow, screen_cycle,
                 screen_stages, widget_medium, insights_summary_card, theme_mini, THEMES, flower, bud, seed, icon, logo_svg,
                 meadow_wreath, garden_grid, garden_legend, scaled, bowl_svg, ring)
from layouts import poster, place


def phone_at(f, screen, width_feed=560, css_feed=None, css_story=None, css_square=None, tilt=0, glow=None):
    u = f.u
    if f.name == "story":
        w = width_feed * 1.18 * u
        css = css_story or f"left:50%;transform:translateX(-50%);bottom:{-w*0.62:.0f}px"
    elif f.name == "square":
        w = width_feed * 0.86 * u
        css = css_square or f"right:{40*u:.0f}px;bottom:{-w*1.05:.0f}px"
    else:
        w = width_feed * u
        css = css_feed or f"left:50%;transform:translateX(-50%);bottom:{-w*0.86:.0f}px"
    return place(phone(screen, w, tilt=tilt, glow=glow), css + ";z-index:10")


def week_strip(u, big=1.0, dark=False):
    """A week drawn in Rafe's flower language, with rest days as seeds."""
    days = [("Mon", "f", 4, C["butter"]), ("Tue", "f", 3, C["mint"]), ("Wed", "s", 0, None), ("Thu", "f", 5, C["butter"]),
            ("Fri", "b", 1, None), ("Sat", "s", 0, None), ("Sun", "f", 6, C["peri"])]
    ink = C["cream"] if dark else C["ink2"]
    cells = []
    for d, k, n, col in days:
        if k == "f":
            m = flower(n, 104 * u * big, col)
        elif k == "b":
            m = bud(64 * u * big, C["pine"] if not dark else C["mint"])
        else:
            m = seed(int(20 * u * big), "rgba(31,58,52,.28)" if not dark else "rgba(242,238,230,.35)")
        cells.append(f'<div style="display:flex;flex-direction:column;align-items:center;gap:{16*u:.0f}px">'
                     f'<div style="height:{110*u*big:.0f}px;display:flex;align-items:center">{m}</div>'
                     f'<div style="font:600 {20*u:.0f}px Inter;letter-spacing:.12em;color:{ink}">{d.upper()}</div></div>')
    return f'<div style="display:flex;justify-content:space-between;width:100%">{"".join(cells)}</div>'


def cu(f):
    return f.u * (1.12 if f.name == "story" else (0.78 if f.name == "square" else 1.0))


def card(inner, bg, pad, radius, shadow=True, extra=""):
    sh = "box-shadow:0 40px 80px -30px rgba(20,30,28,.45);" if shadow else ""
    return f'<div style="background:{bg};border-radius:{radius:.0f}px;padding:{pad:.0f}px;{sh}{extra}">{inner}</div>'


# --- visual builders --------------------------------------------------------

def v_launch(f):
    return phone_at(f, screen_home(), 600, glow="rgba(143,214,186,.18)")


def v_snap(f):
    u = f.u
    if f.name == "story":
        a = place(phone(screen_result(), 560 * u, tilt=-6), f"left:{40*u:.0f}px;bottom:{-260*u:.0f}px;z-index:11")
        b = place(phone(screen_talk(), 520 * u, tilt=6), f"right:{20*u:.0f}px;bottom:{-180*u:.0f}px;z-index:10")
    elif f.name == "square":
        a = place(phone(screen_result(), 430 * u, tilt=-5), f"right:{300*u:.0f}px;bottom:{-430*u:.0f}px;z-index:11")
        b = place(phone(screen_talk(), 400 * u, tilt=6), f"right:{-20*u:.0f}px;bottom:{-380*u:.0f}px;z-index:10")
    else:
        a = place(phone(screen_result(), 500 * u, tilt=-6), f"left:{60*u:.0f}px;bottom:{-500*u:.0f}px;z-index:11")
        b = place(phone(screen_talk(), 470 * u, tilt=6), f"right:{40*u:.0f}px;bottom:{-420*u:.0f}px;z-index:10")
    chips = "".join(f'<span style="display:inline-flex;align-items:center;gap:{10*u:.0f}px;background:#fff;color:{C["ink"]};border-radius:40px;'
                    f'padding:{12*u:.0f}px {22*u:.0f}px;font:600 {24*u:.0f}px Inter;box-shadow:0 10px 30px rgba(31,58,52,.12)">{icon(i,26*u,C["pine"],2)}{t}</span>'
                    for i, t in (("camera", "Photo"), ("mic", "Voice"), ("barcode", "Barcode"), ("pen", "Words")))
    ctop = (1010 if f.name == "story" else (600 if f.name == "feed" else 560)) * u
    c = (f'<div style="position:absolute;left:{64*u:.0f}px;top:{ctop:.0f}px;display:flex;gap:{12*u:.0f}px;flex-wrap:wrap;'
         f'max-width:{(600 if f.name=="square" else 900)*u:.0f}px;z-index:31">{chips}</div>')
    return a + b + c


def v_garden(f):
    return phone_at(f, screen_garden(), 600)


def v_rest(f):
    u = f.u
    top = (1120 if f.name == "story" else (780 if f.name == "feed" else 640)) * u
    strip = week_strip(u, 1.25 if f.name == "story" else (1.05 if f.name == "feed" else 0.85))
    note = (f'<div style="margin-top:{60*u:.0f}px;display:flex;gap:{16*u:.0f}px;align-items:flex-start;max-width:{760*u:.0f}px">'
            f'<span style="font:700 {64*u:.0f}px/0.8 Playfair;color:{C["pine"]}">“</span>'
            f'<div style="font-family:CormI;font-style:italic;font-size:{38*u:.0f}px;line-height:1.25;color:{C["ink"]}">A quiet day is resting soil. '
            f'Your garden can pause and still belong to you.<div style="font:600 {18*u:.0f}px Inter;letter-spacing:.2em;color:{C["ink2"]};margin-top:{14*u:.0f}px;font-style:normal">FROM INSIDE RAFE</div></div></div>')
    return place(strip + (note if f.name != "square" else ""), f"left:{64*u:.0f}px;right:{64*u:.0f}px;top:{top:.0f}px;z-index:20")


def v_seasons(f):
    return phone_at(f, screen_stages(1), 580)


def preg_card(u):
    inner = (f'<div style="display:flex;justify-content:space-between;align-items:center"><span style="font:600 {20*u:.0f}px Inter;letter-spacing:.2em;color:{C["ink2"]}">YOUR SEASON</span>'
             f'<span style="background:#F3DDE1;color:{C["plum"]};border-radius:30px;padding:{8*u:.0f}px {18*u:.0f}px;font:600 {22*u:.0f}px Inter">Pregnant · Week 24</span></div>'
             f'<div style="font:500 {44*u:.0f}px Playfair;color:{C["ink"]};margin-top:{26*u:.0f}px">Your goal</div>'
             + "".join(f'<div style="display:flex;justify-content:space-between;align-items:center;padding:{22*u:.0f}px 0;border-top:1.5px solid {C["hair"]};'
                       f'font:500 {30*u:.0f}px Inter;color:{C["ink"] if on else "#B3AA9C"}"><span style="{"" if on else "text-decoration:line-through"}">{t}</span>'
                       f'{icon("check" if on else "lock", 30*u, C["pine"] if on else "#B3AA9C", 2.4)}</div>'
                       for t, on in (("Nourish both of you", True), ("Maintain", True), ("Lose weight", False)))
             + f'<div style="font:400 {22*u:.0f}px/1.45 Inter;color:{C["ink2"]};margin-top:{14*u:.0f}px">Weight-loss goals are off during pregnancy. '
             f'Talk to your midwife or doctor about what you need.</div>')
    return card(inner, "#FFFDFB", 44 * u, 40 * u)


def v_pregnancy(f):
    u = f.u
    k = cu(f)
    w = 820 * k
    if f.name == "story":
        css = f"left:50%;transform:translateX(-50%);top:{1080*u:.0f}px;width:{w:.0f}px"
    elif f.name == "square":
        css = f"right:{60*u:.0f}px;bottom:{110*u:.0f}px;width:{w:.0f}px"
    else:
        css = f"left:{130*u:.0f}px;bottom:{150*u:.0f}px;width:{w:.0f}px"
    fl = place(flower(6, 150 * u, C["butter"]), f"right:{60*u:.0f}px;top:{(990 if f.name=='story' else 610)*u:.0f}px;z-index:21;transform:rotate(12deg)") if f.name != "square" else ""
    return place(preg_card(k), css + ";z-index:20") + fl


def v_stem(f):
    return phone_at(f, screen_stem(), 600)


def v_units(f):
    u = f.u * (1.12 if f.name == "story" else 1.0)
    lines = [("200 g rice", "Inter"), ("200 grams of rice", "Inter"), ("200 gr rice", "Inter"), ("٢٠٠ جم رز", "Inter"),
             ("200 gramos de arroz", "Inter"), ("200 г риса", "Inter"), ("200 克米饭", "Inter")]
    rot = [-3, 2, -1.5, 3, -2, 1.5, -2.5]
    chips = "".join(f'<div style="transform:rotate({r}deg);background:#fff;border-radius:{22*u:.0f}px;padding:{16*u:.0f}px {26*u:.0f}px;'
                    f'font:500 {30*u:.0f}px Inter;color:{C["ink"]};box-shadow:0 12px 30px rgba(31,58,52,.10);white-space:nowrap" dir="auto">{t}</div>'
                    for (t, _), r in zip(lines, rot))
    arrow = (f'<div style="display:flex;align-items:center;gap:{18*u:.0f}px;margin-top:{40*u:.0f}px">{icon("arrow", 44*u, C["pine"], 2.2)}'
             f'<div style="background:{C["pine"]};color:#fff;border-radius:{24*u:.0f}px;padding:{18*u:.0f}px {30*u:.0f}px;font:700 {34*u:.0f}px Inter">200 g · rice</div>'
             f'<div style="font:500 {22*u:.0f}px/1.35 Inter;color:{C["ink2"]};max-width:{300*u:.0f}px">Same meal. Same estimate.</div></div>')
    top = (1060 if f.name == "story" else (700 if f.name == "feed" else 560)) * f.u
    wrap = f'<div style="display:flex;flex-wrap:wrap;gap:{16*u:.0f}px {18*u:.0f}px;max-width:{900*u:.0f}px">{chips}</div>'
    return place(wrap + arrow, f"left:{64*u:.0f}px;right:{64*u:.0f}px;top:{top:.0f}px;z-index:20")


def v_privacy(f):
    u = f.u
    if f.name == "feed":
        out = phone_at(f, screen_cycle(), 540, css_feed=f"right:{60*u:.0f}px;bottom:{-430*u:.0f}px")
    else:
        out = phone_at(f, screen_cycle(), 560)
    badge = (f'<div style="display:flex;align-items:center;gap:{18*u:.0f}px;font:600 {25*u:.0f}px/1.35 Inter;color:{C["cream"]}">'
             f'<div style="width:{72*u:.0f}px;height:{72*u:.0f}px;border-radius:50%;background:rgba(143,214,186,.14);display:flex;align-items:center;justify-content:center">'
             f'{icon("shield", 36*u, C["mint"], 2)}</div><div>On-device only.<br><span style="color:{C["sage"]};font-weight:500">Never uploaded.</span></div></div>')
    top = (800 if f.name == "story" else (700 if f.name == "feed" else 560)) * u
    return out + place(badge, f"left:{64*u:.0f}px;top:{top:.0f}px;z-index:31")


def v_coral(f):
    u = f.u
    s = 1.15 if f.name == "story" else (1.0 if f.name == "feed" else 0.8)
    alarm = (f'<div style="width:{400*u*s:.0f}px;border-radius:{34*u:.0f}px;background:#ECE7E1;padding:{36*u*s:.0f}px;filter:grayscale(.2);opacity:.85">'
             f'<div style="font:600 {18*u*s:.0f}px Inter;letter-spacing:.2em;color:#9A948C">OTHER APPS</div>'
             f'<div style="font:800 {66*u*s:.0f}px Inter;color:#D0453A;margin-top:{16*u*s:.0f}px;letter-spacing:-.02em">+215</div>'
             f'<div style="font:700 {24*u*s:.0f}px Inter;color:#D0453A">OVER YOUR LIMIT</div>'
             f'<div style="height:{10*u*s:.0f}px;border-radius:10px;background:#D0453A;margin-top:{22*u*s:.0f}px"></div></div>')
    ours = (f'<div style="width:{440*u*s:.0f}px;border-radius:{34*u:.0f}px;background:#fff;padding:{36*u*s:.0f}px;box-shadow:0 40px 80px -30px rgba(31,58,52,.35)">'
            f'<div style="font:600 {18*u*s:.0f}px Inter;letter-spacing:.2em;color:{C["ink2"]}">RAFE · THU 14</div>'
            f'<div style="display:flex;align-items:center;gap:{22*u*s:.0f}px;margin-top:{18*u*s:.0f}px">{flower(6, 120*u*s, C["butter"], over=True)}'
            f'<div><div style="font:500 {40*u*s:.0f}px Playfair;color:{C["ink"]}">1,890 kcal</div>'
            f'<div style="font:500 {21*u*s:.0f}px/1.4 Inter;color:{C["ink2"]};margin-top:{6*u*s:.0f}px">A little over your target.<br>Information, never a grade.</div></div></div></div>')
    top = (1080 if f.name == "story" else (760 if f.name == "feed" else 600)) * u
    if f.name == "story":
        return place(alarm, f"left:{90*u:.0f}px;top:{top:.0f}px;transform:rotate(-4deg);z-index:19") + place(ours, f"right:{70*u:.0f}px;top:{top+240*u:.0f}px;transform:rotate(2deg);z-index:20")
    return place(alarm, f"left:{64*u:.0f}px;top:{top:.0f}px;transform:rotate(-4deg);z-index:19") + place(ours, f"right:{64*u:.0f}px;top:{top+120*u:.0f}px;transform:rotate(2deg);z-index:20")


def v_widget(f):
    u = f.u
    sc = (2.7 if f.name == "story" else (2.5 if f.name == "feed" else 2.1)) * u
    top = (1180 if f.name == "story" else (780 if f.name == "feed" else 600)) * u
    drops = "".join(place(icon("drop", s * u, C["aqua"], 2), f"left:{x*u:.0f}px;top:{y*u:.0f}px;opacity:{o};z-index:5")
                    for x, y, s, o in ((860, top / u - 120, 60, .7), (140, top / u + 520, 44, .5), (930, top / u + 470, 34, .45)))
    return place(widget_medium(scale=sc), f"left:50%;transform:translateX(-50%);top:{top:.0f}px;z-index:20") + drops


def v_themes(f):
    u = f.u
    w = (190 if f.name != "square" else 160) * u
    minis = "".join(f'<div style="transform:translateY({abs(i-2)*40*u:.0f}px) rotate({(i-2)*5}deg);margin:0 {-14*u:.0f}px">{theme_mini(t, w)}'
                    f'<div style="text-align:center;margin-top:{20*u:.0f}px;font:600 {17*u:.0f}px Inter;color:{C["sage"]}">{t[0]}</div></div>' for i, t in enumerate(THEMES))
    top = (1060 if f.name == "story" else (700 if f.name == "feed" else 540)) * u
    return place(f'<div style="display:flex;justify-content:center;align-items:flex-start">{minis}</div>', f"left:0;right:0;top:{top:.0f}px;z-index:20")


def v_cycle_notes(f):
    return phone_at(f, screen_cycle(), 580)


def nursing_card(u):
    inner = (f'<div style="display:flex;justify-content:space-between;align-items:center"><span style="font:600 {20*u:.0f}px Inter;letter-spacing:.2em;color:{C["ink2"]}">BREASTFEEDING</span>'
             f'<span style="background:#E4EFEA;color:{C["pine"]};border-radius:30px;padding:{8*u:.0f}px {18*u:.0f}px;font:600 {22*u:.0f}px Inter">Baby · 5 weeks</span></div>'
             f'<div style="display:flex;align-items:center;gap:{30*u:.0f}px;margin-top:{30*u:.0f}px">'
             f'<div style="position:relative;width:{180*u:.0f}px;height:{180*u:.0f}px">{ring(int(180*u), 0.62, int(16*u), track="#E9E1D5", grad=(C["butter"], C["petal"]), dot=False, rid="nr")}'
             f'<div style="position:absolute;inset:0;display:flex;flex-direction:column;align-items:center;justify-content:center"><div class="num" style="font-size:{44*u:.0f}px;color:{C["ink"]}">2,310</div>'
             f'<div style="font:500 {17*u:.0f}px Inter;color:{C["ink2"]}">kcal target</div></div></div>'
             f'<div style="font:500 {28*u:.0f}px/1.4 Inter;color:{C["ink"]}">No deficit for the first <b>8 weeks</b>.<div style="font:400 {21*u:.0f}px/1.45 Inter;color:{C["ink2"]};margin-top:{10*u:.0f}px">'
             f'Your energy comes first. Ask your doctor or lactation consultant what you need.</div></div></div>')
    return card(inner, "#FFFDFB", 44 * u, 40 * u)


def v_nursing(f):
    u = f.u
    k = cu(f)
    w = 860 * k
    if f.name == "story":
        css = f"left:50%;transform:translateX(-50%);top:{1120*u:.0f}px;width:{w:.0f}px"
    elif f.name == "square":
        css = f"right:{60*u:.0f}px;bottom:{110*u:.0f}px;width:{w:.0f}px"
    else:
        css = f"left:{110*u:.0f}px;bottom:{170*u:.0f}px;width:{w:.0f}px"
    return place(nursing_card(k), css + ";z-index:20")


def levels_card(u):
    rows = [("4", "Pearl & Peony", "A new theme", C["petal"], True), ("5", "Ivory & Onyx", "A new theme", C["cream"], True),
            ("6", "One month of Rafe Pro", "A gift from the garden", C["butter"], False), ("7", "Velvet & Verdigris", "A new theme", "#E8A3B3", False)]
    body = "".join(f'<div style="display:flex;align-items:center;gap:{22*u:.0f}px;padding:{22*u:.0f}px 0;border-top:1px solid rgba(242,238,230,.1)">'
                   f'<div style="width:{66*u:.0f}px;height:{66*u:.0f}px;border-radius:50%;background:{"rgba(143,214,186,.16)" if done else C["inset"]};'
                   f'display:flex;align-items:center;justify-content:center;font:600 {28*u:.0f}px Fraunces;color:{C["mint"] if done else C["cream"]}">{n}</div>'
                   f'<div style="flex:1"><div style="font:500 {30*u:.0f}px Playfair;color:{C["cream"]}">{t}</div><div style="font:500 {19*u:.0f}px Inter;color:{C["sage"]}">Level {n} · {s}</div></div>'
                   f'{icon("check" if done else "lock", 30*u, C["mint"] if done else C["sage"], 2.2)}</div>' for n, t, s, col, done in rows)
    return card(f'<div style="font:600 {20*u:.0f}px Inter;letter-spacing:.22em;color:{C["mint"]};margin-bottom:{14*u:.0f}px">YOUR LEVELS</div>{body}',
                C["moss"], 40 * u, 40 * u)


def v_levels(f):
    u = f.u
    k = cu(f)
    w = 860 * k
    if f.name == "story":
        css = f"left:50%;transform:translateX(-50%);top:{1000*u:.0f}px;width:{w:.0f}px"
    elif f.name == "square":
        css = f"right:{60*u:.0f}px;bottom:{100*u:.0f}px;width:{w:.0f}px"
    else:
        css = f"left:{110*u:.0f}px;bottom:{150*u:.0f}px;width:{w:.0f}px"
    return place(levels_card(k), css + ";z-index:20")


def v_talk(f):
    u = f.u
    return phone_at(f, screen_talk(), 560, css_feed=f"left:50%;transform:translateX(-50%);bottom:{-560*0.86*u:.0f}px")


def v_insights(f):
    u = f.u
    if f.name == "story":
        return (place(scaled(insights_summary_card(), 330, 440, 1.9 * u), f"left:{70*u:.0f}px;top:{1000*u:.0f}px;transform:rotate(-4deg);z-index:21")
                + place(phone(screen_garden(), 470 * u, tilt=5), f"right:{40*u:.0f}px;top:{1180*u:.0f}px;z-index:20"))
    if f.name == "square":
        return (place(scaled(insights_summary_card(), 330, 440, 1.25 * u), f"right:{390*u:.0f}px;bottom:{-60*u:.0f}px;transform:rotate(-4deg);z-index:21")
                + place(phone(screen_garden(), 380 * u, tilt=5), f"right:{40*u:.0f}px;bottom:{-330*u:.0f}px;z-index:20"))
    return (place(scaled(insights_summary_card(), 330, 440, 1.5 * u), f"left:{70*u:.0f}px;top:{690*u:.0f}px;transform:rotate(-4deg);z-index:21")
            + place(phone(screen_garden(), 440 * u, tilt=5), f"right:{50*u:.0f}px;top:{760*u:.0f}px;z-index:20"))


def seed_card(u):
    inner = (f'<div style="display:flex;justify-content:center">{logo_svg(110*u, False)}</div>'
             f'<div style="font:500 {50*u:.0f}px/1.1 Playfair;color:{C["ink"]};text-align:center;margin-top:{20*u:.0f}px">Maya, your plot<br>is ready.</div>'
             f'<div style="height:{84*u:.0f}px;border-radius:{42*u:.0f}px;background:{C["pine"]};color:#fff;display:flex;align-items:center;justify-content:center;'
             f'font:600 {28*u:.0f}px Inter;margin-top:{34*u:.0f}px">Start my garden</div>'
             f'<div style="text-align:center;font:600 {21*u:.0f}px Inter;color:{C["pine"]};margin-top:{20*u:.0f}px">See plans</div>'
             f'<div style="text-align:center;font-family:CormI;font-style:italic;font-size:{30*u:.0f}px;color:{C["ink2"]};margin-top:{22*u:.0f}px">No card. No countdown. Your garden stays yours.</div>')
    return card(inner, "#FFFDFB", 48 * u, 44 * u)


def v_nocard(f):
    u = f.u
    k = cu(f)
    w = 720 * k
    if f.name == "story":
        css = f"left:50%;transform:translateX(-50%);top:{1040*u:.0f}px;width:{w:.0f}px"
    elif f.name == "square":
        css = f"right:{60*u:.0f}px;bottom:{90*u:.0f}px;width:{w:.0f}px"
    else:
        css = f"left:50%;transform:translateX(-50%);bottom:{150*u:.0f}px;width:{w:.0f}px"
    return place(seed_card(k), css + ";z-index:20")


def v_thirty(f):
    u = f.u
    size = (900 if f.name == "story" else (760 if f.name == "feed" else 560)) * u
    top = (980 if f.name == "story" else (600 if f.name == "feed" else 470)) * u
    css = f"left:50%;transform:translateX(-50%);top:{top:.0f}px" if f.name != "square" else f"right:{20*u:.0f}px;top:{top:.0f}px"
    mid = (f'<div style="position:absolute;inset:0;display:flex;flex-direction:column;align-items:center;justify-content:center">'
           f'<div class="num" style="font-size:{size*0.3:.0f}px;line-height:1;color:{C["ink"]}">30</div>'
           f'<div style="font:600 {size*0.028:.0f}px Inter;letter-spacing:.3em;color:#5A4A44;margin-top:{size*0.02:.0f}px">DAYS · 30 FLOWERS</div></div>')
    return place(f'<div style="position:relative">{meadow_wreath(int(size), 18, ringw=6 * u)}{mid}</div>', css + ";z-index:20")


def v_challenge(f):
    u = cu(f)
    steps = [("01", "Log at least one meal a day."), ("02", "Rest when you need to. Seeds count too."),
             ("03", "Share your Garden on days 7, 14 and 30."), ("04", "Tag #30DayGarden. We feature 5 gardens a week.")]
    rows = "".join(f'<div style="display:flex;gap:{26*u:.0f}px;align-items:baseline;padding:{20*u:.0f}px 0;border-top:1.5px solid rgba(31,58,52,.16)">'
                   f'<span class="num" style="font-size:{40*u:.0f}px;color:{C["pine"]}">{n}</span><span style="font:500 {30*u:.0f}px/1.35 Inter;color:{C["ink"]}">{t}</span></div>'
                   for n, t in steps)
    top = (1060 if f.name == "story" else (700 if f.name == "feed" else 520)) * f.u
    w = 900 if f.name != "square" else 780
    return place(f'<div style="max-width:{w*u:.0f}px">{rows}</div>', f"left:{64*u:.0f}px;top:{top:.0f}px;z-index:20") + \
        place(flower(6, 170 * u, C["butter"]), f"right:{50*u:.0f}px;top:{(840 if f.name=='story' else 520 if f.name=='feed' else 380)*u:.0f}px;transform:rotate(10deg);z-index:19")


def v_meadow(f):
    return phone_at(f, screen_meadow(), 600)


POSTERS = [
    dict(id="p01-lose-weight-not-yourself", g="night", n="NO. 01", eb="Introducing Rafe", hl="Lose weight.<br><em>Not yourself.</em>",
         sub="The calm calorie tracker for <b>every season of you.</b>", vis=v_launch, hs=132),
    dict(id="p02-snap-say-scan", g="linen", n="NO. 02", eb="Logging, in seconds", hl="Snap it. Say it.<br><em>Scan it.</em>",
         sub="Or just write it. Rafe estimates, and you can edit every number.", vis=v_snap, hs=120),
    dict(id="p03-one-flower-a-day", g="night", n="NO. 03", eb="The garden", hl="One flower for every day <em>you show up.</em>",
         sub="Each meal is a petal. Sixty days from now, you're looking at a meadow you grew.", vis=v_garden, hs=100),
    dict(id="p04-rest-days", g="linen", n="NO. 04", eb="Rest days", hl="Rest days never <em>break a garden.</em>",
         sub="No streak to lose. A day off is a seed, not a failure.", vis=v_rest, hs=112),
    dict(id="p05-every-season", g="night", n="NO. 05", eb="Every season of you", hl="Your body has seasons. <em>Your app should too.</em>",
         sub="Everyday · Cycle-aware · Pregnancy · Nursing", vis=v_seasons, hs=100),
    dict(id="p06-pregnancy", g="petal", n="NO. 06", eb="Pregnancy", hl="Pregnant? Rafe will <em>never</em> set you a weight‑loss goal.",
         sub="It's a rule in the app, not a setting.", vis=v_pregnancy, hs=96),
    dict(id="p07-whats-inside", g="night", n="NO. 07", eb="What's inside", hl="Every meal, <em>leaf by leaf.</em>",
         sub="Tap a meal to see what's inside, item by item, and fix any single value.", vis=v_stem, hs=118),
    dict(id="p08-write-it-your-way", g="linen", n="NO. 08", eb="Your words, your language", hl="Write it <em>your way.</em>",
         sub="Grams, gr, جم or 克: Rafe reads them all the same, in 10 languages.", vis=v_units, hs=124),
    dict(id="p09-privacy", g="night", n="NO. 09", eb="Privacy", hl="Your period dates <em>stay on your phone.</em>",
         sub="Read from Apple Health and used only on your iPhone. Never uploaded.", vis=v_privacy, hs=100),
    dict(id="p10-coral-heart", g="linen", n="NO. 10", eb="Over your goal", hl="A coral heart.<br><em>Not a red alarm.</em>",
         sub="Going over is information, never a grade.", vis=v_coral, hs=118),
    dict(id="p11-water-widget", g="dusk", n="NO. 11", eb="Water", hl="Water in one tap. <em>From your Home Screen.</em>",
         sub="+250 or +500 ml, straight from the widget. Rafe doesn't even need to open.", vis=v_widget, hs=100),
    dict(id="p12-five-themes", g="moss", n="NO. 12", eb="Themes", hl="Five themes. <em>One you.</em>",
         sub="Meadow Linen, Pearl &amp; Peony, Lavender Dusk, Ivory &amp; Onyx and Velvet &amp; Verdigris. Light and dark.", vis=v_themes, hs=120),
    dict(id="p13-notes-not-rules", g="petal", n="NO. 13", eb="Cycle-aware", hl="Notes, <em>not rules.</em>",
         sub="Gentle ideas for each phase of your cycle. Never requirements, never promises.", vis=v_cycle_notes, hs=128),
    dict(id="p14-nursing", g="dawn", n="NO. 14", eb="Nursing", hl="Feeding a baby? <em>Energy comes first.</em>",
         sub="Rafe protects your energy while your body does the most important job.", vis=v_nursing, hs=104),
    dict(id="p15-levels", g="night", n="NO. 15", eb="Levels", hl="Keep showing up. <em>The garden gives back.</em>",
         sub="Levels unlock new themes and, at Level 6, a month of Rafe Pro.", vis=v_levels, hs=100),
    dict(id="p16-talk-to-log", g="night", n="NO. 16", eb="Talk to log", hl="Just say it.<br><em>“Two eggs and toast.”</em>",
         sub="Talk to log turns what you say into a meal you can check and save.", vis=v_talk, hs=96),
    dict(id="p17-insights", g="dawn", n="NO. 17", eb="Insights", hl="Your 60-day picture, <em>gently told.</em>",
         sub="Summary, Garden, Rhythm, Macros and Weight: patterns, never verdicts.", vis=v_insights, hs=104),
    dict(id="p18-no-card-no-countdown", g="linen", n="NO. 18", eb="Free to start", hl="No card.<br><em>No countdown.</em>",
         sub="Start free with 3 photo scans and 3 voice logs. Rafe Pro is there when you want more.", vis=v_nocard, hs=124),
    dict(id="p19-thirty-days-in-bloom", g="dawn", n="NO. 30", eb="Thank you", hl="30 days <em>in bloom.</em>",
         sub="Thank you for growing with us. Your garden keeps going.", vis=v_thirty, hs=132),
    dict(id="p20-30daygarden-challenge", g="linen", n="#30DAYGARDEN", eb="The challenge", hl="Grow a garden <em>in 30 days.</em>",
         sub="Rest days allowed. That's the whole point.", vis=v_challenge, hs=116),
    dict(id="p21-your-meadow", g="night", n="NO. 21", eb="Your meadow", hl="Small choices, <em>a bigger tomorrow.</em>",
         sub="Every logged day grows a flower on your ring. Your garden grows at your pace.", vis=v_meadow, hs=104),
]


def build(spec, fmt, F, ad=False, cta=None):
    f = F(fmt)
    hs = spec["hs"] * (1.06 if fmt == "story" else (0.86 if fmt == "square" else 1.0))
    sub_w = 600 if fmt == "square" else 800
    text_pos = None
    if fmt == "square":
        text_pos = f"left:{64*f.u:.0f}px;top:{150*f.u:.0f}px;right:{64*f.u:.0f}px"
    return poster(f, spec["g"], spec["eb"], spec["hl"], spec["sub"], spec["vis"](f), text_pos=text_pos, hl_size=hs,
                  number=spec["n"], footer="cta" if ad else "brand", cta=cta, sub_w=sub_w)
