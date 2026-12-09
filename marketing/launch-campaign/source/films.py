"""Motion films (1080x1920, 30 fps). Every frame is drawn by the browser from a
deterministic render(t) function, captured as JPEG and encoded with ffmpeg.

    python3 films.py                 # all films
    python3 films.py v01 v03         # some films
    python3 films.py --stills v01    # key frames only, for checking
"""
import os
import subprocess
import sys

from kit import (C, phone, screen_home, screen_result, screen_stem, screen_garden, screen_stages, widget_medium, flower, bud,
                 seed, icon, logo_svg, apple_glyphless_pill, scaled, bowl_svg)
from layouts import GROUNDS, F, text_css
import posters as P
import render
from wave2 import NATIVE_CSS

W, H, FPS = 1080, 1920, 30
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.abspath(os.path.join(HERE, "..", "assets", "video"))
BLOOM = os.path.join(HERE, "rafe_bloom.caf")

JS = r"""
const cl=x=>Math.max(0,Math.min(1,x));
const E={out:t=>1-Math.pow(1-t,3),back:t=>{const c1=1.5,c3=c1+1;return 1+c3*Math.pow(t-1,3)+c1*Math.pow(t-1,2)},io:t=>t<.5?4*t*t*t:1-Math.pow(-2*t+2,3)/2};
function fmt(n){return Math.round(n).toLocaleString('en-US')}
function render(t){
  document.querySelectorAll('.scene').forEach(s=>{const a=+s.dataset.s,b=+s.dataset.e,f=.35;
    let o=(t<a||t>=b)?0:Math.min(a==0?1:cl((t-a)/f),cl((b-t)/f)); if(s.dataset.last&&t>=a) o=cl((t-a)/f);
    s.style.opacity=o; s.style.visibility=o>0?'visible':'hidden';});
  document.querySelectorAll('[data-a]').forEach(el=>{const a=+el.dataset.a,d=+(el.dataset.d||.6),k=el.dataset.k||'up';
    const p=cl((t-a)/d), e=E.out(p);
    if(k=='up'){el.style.opacity=e;el.style.transform=`translateY(${(1-e)*70}px)`}
    else if(k=='fade'){el.style.opacity=e}
    else if(k=='pop'){el.style.opacity=cl(p*3);el.style.transform=`scale(${p<=0?0:E.back(p)})`}
    else if(k=='rise'){const q=E.io(p);el.style.opacity=cl(p*2.5);el.style.transform=`translateY(${(1-q)*900}px)`}
    else if(k=='left'){el.style.opacity=e;el.style.transform=`translateX(${(1-e)*-90}px)`}
    else if(k=='strike'){el.style.setProperty('--s',E.io(p))}
    else if(k=='wipe'){el.style.clipPath=`inset(0 ${(1-E.io(p))*100}% 0 0)`}
    else if(k=='out'){el.style.opacity=1-e}
  });
  document.querySelectorAll('[data-ra]').forEach(c=>{const p=E.io(cl((t-c.dataset.ra)/c.dataset.rd));const L=c.dataset.circ*c.dataset.frac*p;
    c.setAttribute('stroke-dasharray',`${Math.max(L,0.01)} ${c.dataset.circ}`)});
  document.querySelectorAll('[data-count]').forEach(el=>{const p=E.io(cl((t-el.dataset.ca)/el.dataset.cd));el.textContent=fmt(el.dataset.count*p)});
  if(window.custom) custom(t);
}
"""

CSS = """
.scene{position:absolute;inset:0;overflow:hidden}
.strk{position:relative;display:inline-block}
.strk::after{content:'';position:absolute;left:-2%;top:54%;height:7px;border-radius:4px;background:#C96B5B;width:calc(var(--s,0)*104%)}
.ab{position:absolute}
.ing{transform-box:fill-box;transform-origin:center}
""" + NATIVE_CSS


def A(html, a, d=0.6, k="up", style=""):
    init = "opacity:0;" if k not in ("strike", "out") else ""
    return f'<div data-a="{a}" data-d="{d}" data-k="{k}" style="{init}{style}">{html}</div>'


def at(html, css):
    return f'<div class="ab" style="{css}">{html}</div>'


def ground(g):
    gr = GROUNDS[g]
    return f'<div class="grain {"dark" if gr["dark"] else ""}" style="position:absolute;inset:0;background:{gr["bg"]}"></div>'


_N = [0]


def scene(s, e, g, inner, last=False):
    import re
    gr = GROUNDS[g]
    _N[0] += 1
    cls = f"sc{_N[0]}"
    css = re.sub(r"(^|\n)\.(eb|hl|sub|small)", lambda m: f"{m.group(1)}.{cls} .{m.group(2)}", text_css(gr, F("story")))
    return (f'<div class="scene {cls}" data-s="{s}" data-e="{e}" {"data-last=1" if last else ""} style="opacity:0;color:{gr["ink"]}">'
            f'<style>{css}</style>{ground(g)}{inner}</div>')


def hl(text, size=120, g="night"):
    return f'<div class="hl" style="font-size:{size}px">{text}</div>'


def eb(text):
    return f'<div class="eb" style="font-size:26px">{text}</div>'


def sub(text, size=36, w=900):
    return f'<div class="sub" style="font-size:{size}px;max-width:{w}px">{text}</div>'


def brand_tag(g, a=0.2):
    gr = GROUNDS[g]
    return at(A(f'<div style="display:flex;align-items:center;gap:14px">{logo_svg(60, gr["dark"])}'
                f'<span style="font:700 34px Playfair;color:{gr["ink"]}">Rafe</span></div>', a, .5, "fade"), "left:70px;top:150px")


def end_card(s, e, g="night", line="Lose weight. <em>Not yourself.</em>"):
    gr = GROUNDS[g]
    inner = (at(f'<div style="display:flex;flex-direction:column;align-items:center;text-align:center">'
                f'{A(logo_svg(230, gr["dark"]), s+.1, .7, "pop")}'
                f'{A(hl(line, 112), s+.45, .7, "up", "margin-top:50px")}'
                f'{A(sub("The calm calorie tracker for every season of you.", 34, 760), s+.8, .6, "up", "margin-top:30px")}'
                f'{A(apple_glyphless_pill("Free on the App Store", 100, gr["dark"]), s+1.1, .6, "pop", "margin-top:60px")}'
                f'{A(f"<div style=\'font:500 26px Inter;color:{gr["soft"]}\'>iPhone · No card · No countdown</div>", s+1.4, .6, "fade", "margin-top:28px")}</div>',
                "left:80px;right:80px;top:480px"))
    return scene(s, e, g, inner, last=True)


# ---------------------------------------------------------------------------
# V01 Launch film (24 s)
# ---------------------------------------------------------------------------

def v01():
    s = []
    # 1. Most apps keep score
    s.append(scene(0, 3.2, "night",
                   at(A(f'<div style="font:800 104px/1.02 Inter;letter-spacing:-.04em;color:{C["sage"]}">Most calorie<br>apps keep score.</div>', .15, .6),
                      "left:70px;top:520px") +
                   at(A(f'<div style="display:inline-block;background:#D0453A;color:#fff;border-radius:18px;padding:18px 30px;font:800 58px Inter;letter-spacing:-.02em">'
                        f'<span class="strk" data-a="2.25" data-d=".45" data-k="strike">+215 OVER</span></div>', 1.1, .35, "pop"), "left:70px;top:860px") +
                   at(A(f'<div style="font:700 44px Inter;color:{C["sage"]};opacity:.8">Streak: <span class="strk" data-a="2.45" data-d=".4" data-k="strike">0 days</span></div>', 1.5, .4, "up"),
                      "left:70px;top:1010px")))
    # 2. Rafe grows a garden
    strip = P.week_strip(1.0, 1.1, dark=True)
    s.append(scene(3.2, 6.4, "night",
                   brand_tag("night", 3.3) +
                   at(A(hl("Rafe grows<br><em>a garden.</em>", 136), 3.4, .7), "left:70px;top:430px") +
                   at(A(strip, 4.2, .8, "fade"), "left:70px;right:70px;top:960px") +
                   at(A(sub("Every day you log grows a flower. Every meal is a petal.", 36, 860), 4.6, .6), "left:70px;top:1260px")))
    # 3. Phone: snap say scan, ring fills
    chips = "".join(A(f'<span style="display:inline-flex;align-items:center;gap:10px;background:rgba(242,238,230,.1);border:1px solid rgba(242,238,230,.16);'
                      f'border-radius:40px;padding:14px 24px;font:600 28px Inter;color:{C["cream"]}">{icon(i,30,C["mint"],2)}{t}</span>', 7.0 + n * .2, .45, "pop",
                      "display:inline-block;margin:0 10px 12px 0")
                    for n, (i, t) in enumerate((("camera", "Photo"), ("mic", "Voice"), ("barcode", "Barcode"), ("pen", "Words"))))
    s.append(scene(6.4, 10.6, "night",
                   at(A(hl("Snap it. Say it. <em>Scan it.</em>", 96), 6.5, .6), "left:70px;right:70px;top:300px") +
                   at(chips, "left:70px;right:90px;top:560px") +
                   at(A(phone(screen_home(anim=(8.0, 1.6)), 640), 6.7, 1.1, "rise"), "left:220px;top:760px")))
    # 4. Garden reveal
    s.append(scene(10.6, 14.6, "night",
                   at(A(hl("One flower for every day <em>you show up.</em>", 92), 10.7, .6), "left:70px;right:70px;top:300px") +
                   at(A(phone(screen_garden(), 660), 10.8, 1.0, "rise"), "left:210px;top:640px")))
    # 5. Rest days
    s.append(scene(14.6, 17.8, "linen",
                   at(A(hl("Rest days never <em>break a garden.</em>", 120), 14.7, .6), "left:70px;right:70px;top:430px") +
                   at(A(P.week_strip(1.0, 1.15), 15.3, .7, "fade"), "left:70px;right:70px;top:1000px") +
                   at(A(sub("A day off is a seed, not a failure.", 38), 15.8, .6), "left:70px;top:1300px")))
    # 6. Seasons
    words = ["Everyday.", "Cycle-aware.", "Pregnant.", "Nursing."]
    wl = "".join(A(f'<div class="hl" style="font-size:118px;line-height:1.08"><em>{w}</em></div>', 18.4 + i * .45, .5, "left") for i, w in enumerate(words))
    s.append(scene(17.8, 21.4, "petal",
                   at(A(eb("Every season of you"), 17.9, .5, "fade"), "left:70px;top:400px") +
                   at(A(hl("Your body has seasons.", 84), 18.0, .6), "left:70px;right:70px;top:470px") +
                   at(wl, "left:70px;top:700px") +
                   at(A(sub("Pregnant? Rafe never sets a weight‑loss goal.", 36, 860), 20.3, .5), "left:70px;top:1280px")))
    s.append(end_card(21.4, 24.0))
    custom = """
window.custom=function(t){
  document.querySelectorAll('.gf').forEach(el=>{const i=+el.dataset.i;const a=11.5+i*0.06;const p=cl((t-a)/.35);
    el.style.opacity=p;el.style.transform=`scale(${p<=0?0:E.back(p)})`});
};"""
    return dict(id="v01-launch-film", dur=24.0, html="".join(s), custom=custom, chimes=[3.9, 11.6, 21.6], keys=[1.0, 2.9, 5.2, 9.5, 13.8, 16.5, 20.4, 23.0])


# ---------------------------------------------------------------------------
# V02 Snap it (14 s)
# ---------------------------------------------------------------------------

def v02():
    s = []
    timer = (f'<div style="display:flex;align-items:baseline;gap:12px"><span class="num" style="font-size:160px;color:{C["ink"]}" id="tm">0.0</span>'
             f'<span style="font:600 40px Inter;color:{C["ink2"]}">sec</span></div>')
    s.append(scene(0, 7.4, "linen",
                   at(A(hl("I logged lunch in <em>4 seconds.</em>", 100), .1, .6), "left:70px;right:70px;top:300px") +
                   at(A(timer, .4, .4, "fade"), "left:70px;top:560px") +
                   at(A(phone(screen_result(), 620), 1.6, 1.0, "rise"), "left:230px;top:820px")))
    s.append(scene(7.4, 11.4, "night",
                   at(A(hl("See what's inside. <em>Fix any leaf.</em>", 96), 7.5, .6), "left:70px;right:70px;top:300px") +
                   at(A(phone(screen_stem(), 660), 7.6, .9, "rise"), "left:210px;top:620px")))
    s.append(end_card(11.4, 14.0, "night", "Snap it. Say it.<br><em>Scan it.</em>"))
    custom = """
window.custom=function(t){
  const tm=document.getElementById('tm'); if(tm){tm.textContent=Math.min(4.0,Math.max(0,(t-.6)*1.0)).toFixed(1)}
  document.querySelectorAll('.lf').forEach(el=>{const i=+el.dataset.i;const p=cl((t-(8.6+i*.35))/.45);el.style.opacity=p;el.style.transform=`scale(${p<=0?0:E.back(p)})`});
  document.querySelectorAll('.ll').forEach(el=>{const i=+el.dataset.i;const p=E.out(cl((t-(8.7+i*.35))/.45));el.style.opacity=p;el.style.transform=`translateX(${(1-p)*-30}px)`});
  document.querySelectorAll('.lb,.lt').forEach(el=>{const p=cl((t-10.2)/.5);el.style.opacity=p});
};"""
    return dict(id="v02-snap-it", dur=14.0, html="".join(s), custom=custom, chimes=[4.6, 10.2], keys=[.8, 4.0, 6.8, 9.4, 11.0, 13.5])


# ---------------------------------------------------------------------------
# V03 Garden (12 s)
# ---------------------------------------------------------------------------

def v03():
    s = []
    s.append(scene(0, 9.0, "night",
                   at(A(eb("Your last 34 days"), .1, .5, "fade"), "left:70px;top:290px") +
                   at(A(hl("Drawn in <em>flowers.</em>", 120), .2, .6), "left:70px;right:70px;top:350px") +
                   at(A(phone(screen_garden(), 680), .5, 1.0, "rise"), "left:200px;top:620px")))
    s.append(scene(9.0, 12.0, "linen",
                   at(A(hl("Rest days never <em>break a garden.</em>", 120), 9.1, .6), "left:70px;right:70px;top:500px") +
                   at(A(P.week_strip(1.0, 1.15), 9.6, .7, "fade"), "left:70px;right:70px;top:1050px") +
                   brand_tag("linen", 9.2), last=True))
    custom = """
window.custom=function(t){
  document.querySelectorAll('.gf').forEach(el=>{const i=+el.dataset.i;const a=1.6+i*0.17;const p=cl((t-a)/.35);
    el.style.opacity=p;el.style.transform=`scale(${p<=0?0:E.back(p)})`});
};"""
    return dict(id="v03-garden", dur=12.0, html="".join(s), custom=custom, chimes=[1.7, 4.5, 7.4], keys=[.9, 3.5, 7.8, 11.5])


# ---------------------------------------------------------------------------
# V04 Every season (14 s)
# ---------------------------------------------------------------------------

def v04():
    lines = [("Everyday", "Balance, <em>tuned to you.</em>"), ("Cycle-aware", "Notes, <em>not rules.</em>"),
             ("Pregnant", "No weight‑loss goals. <em>Ever.</em>"), ("Breastfeeding", "Energy <em>comes first.</em>")]
    inner = at(A(eb("Every season of you"), .1, .5, "fade"), "left:70px;top:290px")
    for i, (stage, line) in enumerate(lines):
        a = .3 + i * 2.6
        inner += at(f'<div data-a="{a}" data-d=".5" data-k="up" style="opacity:0">'
                    f'<div data-a="{a+2.35}" data-d=".3" data-k="out">{hl(line, 104)}</div></div>', "left:70px;right:70px;top:350px")
    phones = "".join(at(f'<div class="stg" data-i="{i}" style="opacity:{1 if i==0 else 0}">{phone(screen_stages(i), 640)}</div>', "left:0;top:0")
                     for i in range(4))
    inner += at(A(f'<div style="position:relative;width:640px;height:1342px">{phones}</div>', .3, 1.0, "rise"), "left:220px;top:640px")
    s = [scene(0, 11.2, "night", inner), end_card(11.2, 14.0, "night", "Every season <em>of you.</em>")]
    custom = """
window.custom=function(t){
  document.querySelectorAll('.stg').forEach(el=>{const i=+el.dataset.i;const a=.3+i*2.6;
    const pin=i==0?1:cl((t-a)/.35); const pout=i==3?0:cl((t-(a+2.6))/.35); el.style.opacity=Math.min(pin,1-pout)});
};"""
    return dict(id="v04-every-season", dur=14.0, html="".join(s), custom=custom, chimes=[], keys=[1.2, 3.8, 6.4, 9.0, 12.8])


# ---------------------------------------------------------------------------
# V05 Coral heart vs red alarm (12 s)
# ---------------------------------------------------------------------------

def v05():
    alarm = (f'<div id="alarm" style="width:820px;border-radius:44px;background:#ECE7E1;padding:56px">'
             f'<div style="font:600 26px Inter;letter-spacing:.2em;color:#9A948C">OTHER APPS</div>'
             f'<div style="font:800 150px Inter;color:#D0453A;margin-top:20px;letter-spacing:-.04em;line-height:1">+215</div>'
             f'<div style="font:800 44px Inter;color:#D0453A">OVER YOUR LIMIT</div>'
             f'<div style="height:18px;border-radius:10px;background:#D0453A;margin-top:34px"></div></div>')
    ours = (f'<div style="width:860px;border-radius:44px;background:#fff;padding:56px;box-shadow:0 50px 100px -40px rgba(31,58,52,.45)">'
            f'<div style="font:600 26px Inter;letter-spacing:.2em;color:{C["ink2"]}">RAFE · THURSDAY</div>'
            f'<div style="display:flex;align-items:center;gap:40px;margin-top:30px"><div id="heart">{flower(6, 230, C["butter"], over=True)}</div>'
            f'<div><div style="font:500 70px Playfair;color:{C["ink"]}">1,890 kcal</div>'
            f'<div style="font:500 34px/1.4 Inter;color:{C["ink2"]};margin-top:10px">A little over your target.<br>Information, never a grade.</div></div></div></div>')
    s = [scene(0, 4.4, "linen", at(A(hl("You went over <em>your calories.</em>", 104), .1, .6), "left:70px;right:70px;top:320px") +
               at(A(alarm, .8, .4, "pop"), "left:130px;top:760px")),
         scene(4.4, 9.4, "linen", at(A(hl("A coral heart.<br><em>Not a red alarm.</em>", 118), 4.5, .6), "left:70px;right:70px;top:320px") +
               at(A(ours, 5.0, .7, "pop"), "left:110px;top:820px")),
         end_card(9.4, 12.0, "linen")]
    custom = """
window.custom=function(t){
  const a=document.getElementById('alarm'); if(a){const p=cl((t-1.6)/1.4); a.style.transform=`translateX(${Math.sin(t*38)*14*(p>0&&p<1?1-p:0)}px)`}
};"""
    return dict(id="v05-coral-heart", dur=12.0, html="".join(s), custom=custom, chimes=[5.2], keys=[1.8, 3.6, 6.5, 11.5])


# ---------------------------------------------------------------------------
# V06 Water widget (10 s)
# ---------------------------------------------------------------------------

def v06():
    wid = widget_medium(water=0.25, scale=2.6)
    finger = (f'<div id="tap" style="position:absolute;width:120px;height:120px;border-radius:50%;background:rgba(255,255,255,.35);'
              f'border:3px solid rgba(255,255,255,.7);opacity:0"></div>')
    s = [scene(0, 7.6, "dusk",
               at(A(hl("Water in one tap. <em>Rafe stays closed.</em>", 100), .1, .6), "left:70px;right:70px;top:320px") +
               at(A(f'<div style="position:relative">{wid}{finger}</div>', .6, .7, "pop"), "left:67px;top:800px") +
               at(A(sub("+250 or +500 ml, straight from your Home Screen widget.", 36, 880), 1.2, .6), "left:70px;top:1370px")),
         end_card(7.6, 10.0, "dusk", "Water in <em>one tap.</em>")]
    custom = """
window.custom=function(t){
  const taps=[[2.0,0.5,'b250'],[4.2,1.0,'b500']]; let w=0.25;
  taps.forEach(([a,to])=>{ if(t>=a+.15){ const p=E.out(cl((t-a-.15)/.8)); w=w+(to-w)*p; } });
  const f=document.getElementById('wfill'); if(f){ f.setAttribute('y', (62-62*(w/2)).toFixed(2)) }
  const tx=document.getElementById('wtext'); if(tx){ tx.textContent=w.toFixed(2) }
  const tap=document.getElementById('tap'); if(tap){ let o=0,x=0,y=0,sc=1;
    taps.forEach(([a,to,id])=>{ const p=(t-a)/.6; if(p>-0.5&&p<1){ const b=document.getElementById(id).getBoundingClientRect(); const r=tap.parentElement.getBoundingClientRect();
      x=b.left-r.left+b.width/2-60; y=b.top-r.top+b.height/2-60; o=p<0?(p+.5)*2:1-p; sc=p<0?1:1+p*.6; } });
    tap.style.left=x+'px'; tap.style.top=y+'px'; tap.style.opacity=Math.max(0,o); tap.style.transform=`scale(${sc})`; }
};"""
    return dict(id="v06-water-widget", dur=10.0, html="".join(s), custom=custom, chimes=[2.15, 4.35], keys=[1.5, 2.3, 5.2, 9.5])


# ---------------------------------------------------------------------------
# V07 Things Rafe will never say (16 s)
# ---------------------------------------------------------------------------

def v07():
    pairs = [(["You broke your", "12-day streak."], "Rest days never <em>break a garden.</em>", "night"),
             (["215 kcal over.", "Burn it off?"], "A coral heart. <em>Never a grade.</em>", "night"),
             (["Pregnant? Set a", "weight-loss goal!"], "Not in pregnancy. <em>Not ever.</em>", "petal"),
             (["Your free trial", "ends in 3 days."], "No card. <em>No countdown.</em>", "linen")]
    s = [scene(0, 2.6, "night", at(A(hl("Things Rafe will <em>never</em> say to you.", 116), .1, .7), "left:70px;right:70px;top:560px") +
               at(A(f'<div style="display:flex;gap:28px;align-items:center">{flower(6,120,C["butter"])}{bud(80)}{seed(22,"rgba(242,238,230,.35)")}{flower(4,96,C["petal"])}</div>',
                    .9, .7, "fade"), "left:70px;top:1180px"))]
    t0 = 2.6
    for i, (said, says, g) in enumerate(pairs):
        a = t0 + i * 2.9
        gr = GROUNDS[g]
        said_html = "".join(f'<div><span class="strk" data-a="{a+1.0+j*.15}" data-d=".45" data-k="strike" '
                            f'style="font:700 86px/1.12 Inter;letter-spacing:-.03em;color:{gr["soft"]}">{ln}</span></div>' for j, ln in enumerate(said))
        inner = (at(A(eb("Other apps say"), a + .05, .4, "fade"), "left:70px;top:420px") +
                 at(A(said_html, a + .1, .5), "left:70px;right:90px;top:490px") +
                 at(A(f'<div style="display:flex;align-items:center;gap:16px">{logo_svg(70, gr["dark"])}<span class="eb" style="font-size:26px">Rafe says</span></div>', a + 1.5, .4, "fade"),
                    "left:70px;top:900px") +
                 at(A(hl(says, 118), a + 1.6, .6), "left:70px;right:90px;top:990px"))
        s.append(scene(a, a + 2.9, g, inner))
    end = t0 + 4 * 2.9
    s.append(end_card(end, end + 2.6))
    return dict(id="v07-never-say", dur=end + 2.6, html="".join(s), custom="", chimes=[], keys=[1.5, 4.9, 7.8, 10.6, 13.5, 16.0])


FILMS = {"v01": v01, "v02": v02, "v03": v03, "v04": v04, "v05": v05, "v06": v06, "v07": v07}


# ---------------------------------------------------------------------------
# Wave 2 films (see strategy/07-competitor-study.md)
# ---------------------------------------------------------------------------

OUT2 = os.path.abspath(os.path.join(HERE, "..", "assets", "wave-2", "video"))


def tt(text, cls="w", size=64):
    return f'<span class="tt {cls}" style="font-size:{size}px">{text}</span>'


def bowl_layers(size=760):
    """The app's salmon bowl, split into ingredients that can land one by one."""
    import random
    rnd = random.Random(7)
    grains = "".join(
        f'<ellipse cx="{x:.1f}" cy="{y:.1f}" rx="3.1" ry="1.4" fill="#FFFDF6" transform="rotate({rnd.uniform(0,180):.0f} {x:.1f} {y:.1f})"/>'
        for x, y in [(rnd.uniform(62, 128), rnd.uniform(112, 192)) for _ in range(120)] if (x - 100) ** 2 + (y - 150) ** 2 < 55 ** 2)
    sesame = "".join(f'<ellipse cx="{rnd.uniform(120,190):.1f}" cy="{rnd.uniform(70,120):.1f}" rx="1.6" ry="1" fill="#F6E7C7"/>' for _ in range(14))
    avo = "".join(f'<ellipse cx="0" cy="-30" rx="11" ry="32" fill="#B7CF8F" stroke="#7E9B5A" stroke-width="2.5" transform="rotate({a})"/>' for a in (-40, -15, 10, 35))
    greens = "".join(f'<path d="M0 0 C-10 -18 -6 -32 6 -40 C16 -26 14 -12 0 0Z" fill="{c}" transform="rotate({a})"/>'
                     for a, c in ((-60, '#3F6E54'), (-20, '#4F8063'), (20, '#3A664E'), (60, '#5A8C6C')))
    return f"""<svg width="{size}" height="{size}" viewBox="0 0 300 300" style="overflow:visible">
<defs><radialGradient id="pl2" cx=".45" cy=".4" r=".7"><stop offset="0" stop-color="#F7F1E7"/><stop offset="1" stop-color="#DCD0BE"/></radialGradient>
<radialGradient id="bw2" cx=".5" cy=".45" r=".6"><stop offset="0" stop-color="#2E4A41"/><stop offset="1" stop-color="#1D332C"/></radialGradient></defs>
<g class="ing" data-i="0"><circle cx="150" cy="156" r="146" fill="#000" opacity=".22"/><circle cx="150" cy="150" r="146" fill="url(#pl2)"/><circle cx="150" cy="150" r="118" fill="url(#bw2)"/></g>
<g class="ing" data-i="1"><circle cx="100" cy="152" r="56" fill="#F3EBDD"/>{grains}</g>
<g class="ing" data-i="2"><g transform="rotate(-24 182 96)"><rect x="140" y="70" width="86" height="52" rx="18" fill="#E9876F"/>
<path d="M152 74 C160 92 160 104 152 120 M170 72 C178 92 178 104 170 122 M188 72 C196 92 196 104 188 122 M206 74 C213 92 213 104 206 120" stroke="#F7C7B4" stroke-width="3.5" fill="none" opacity=".9"/></g></g>
<g class="ing" data-i="3"><g transform="translate(196 186)">{avo}<ellipse cx="2" cy="4" rx="10" ry="7" fill="#D9E4B5" opacity=".6"/></g></g>
<g class="ing" data-i="4"><g transform="translate(132 222)">{greens}</g></g>
<g class="ing" data-i="5"><circle cx="236" cy="150" r="17" fill="#F2D78C"/><circle cx="236" cy="150" r="9" fill="#E9A84F"/>
<path d="M70 96 C84 86 96 86 108 92" stroke="#E8A3AE" stroke-width="6" stroke-linecap="round" fill="none"/>
<path d="M66 108 C80 98 92 98 104 104" stroke="#E8A3AE" stroke-width="6" stroke-linecap="round" fill="none" opacity=".8"/>{sesame}</g>
</svg>"""


def screen_camera():
    from kit import scr_wrap
    br = "".join(f'<path d="{d}" stroke="#fff" stroke-width="4" fill="none" stroke-linecap="round"/>'
                 for d in ("M24 70 V24 H70", "M286 24 H332 V70", "M24 286 V332 H70", "M286 332 H332 V286"))
    inner = (f'<div style="position:absolute;top:150px;left:17px;width:356px;height:356px">{bowl_svg(356)}'
             f'<svg width="356" height="356" style="position:absolute;inset:0">{br}</svg></div>'
             f'<div style="position:absolute;top:96px;left:0;right:0;text-align:center;font:600 12px Inter;letter-spacing:.24em;color:{C["sage"]}">SNAP YOUR MEAL</div>'
             f'<div style="position:absolute;left:0;right:0;bottom:70px;display:flex;align-items:center;justify-content:space-around;padding:0 40px">'
             f'<span style="width:52px;height:52px;border-radius:50%;background:{C["moss"]};display:flex;align-items:center;justify-content:center">{icon("barcode", 24, C["cream"], 2)}</span>'
             f'<span style="width:86px;height:86px;border-radius:50%;border:5px solid #fff;display:flex;align-items:center;justify-content:center">'
             f'<span style="width:66px;height:66px;border-radius:50%;background:#fff"></span></span>'
             f'<span style="width:52px;height:52px;border-radius:50%;background:{C["moss"]};display:flex;align-items:center;justify-content:center">{icon("mic", 24, C["cream"], 2)}</span></div>')
    return scr_wrap(inner, bg="#0B1512")


def swap(text_list, starts, size=64, cls="w", top=290):
    """Native text lines that replace each other at the given times."""
    out = ""
    for i, (txt, a) in enumerate(zip(text_list, starts)):
        end = starts[i + 1] if i + 1 < len(starts) else None
        inner = tt(txt, cls, size)
        if end is not None:
            inner = f'<div data-a="{end-.3}" data-d=".3" data-k="out">{inner}</div>'
        out += at(f'<div data-a="{a}" data-d=".45" data-k="up" style="opacity:0">{inner}</div>', f"left:70px;right:150px;top:{top}px")
    return out


# V08 Make a meal (20 s): the format with the highest median views for Cal AI's
# creators. The hook is the meal, not the app; the app arrives at 0:08.
def v08():
    s = []
    caps = ["Day-old rice. Still counts.", "Salmon.", "Half an avocado.", "Greens.", "Soy-ginger dressing."]
    capt = [1.6, 2.7, 3.7, 4.7, 5.6]
    cap_html = ""
    for i, (c, a) in enumerate(zip(caps, capt)):
        end = capt[i + 1] if i + 1 < len(capt) else 7.7
        cap_html += at(f'<div data-a="{a}" data-d=".35" data-k="up" style="opacity:0"><div data-a="{end-.25}" data-d=".25" data-k="out">{tt(c, "k", 54)}</div></div>',
                       "left:70px;right:70px;top:1560px;text-align:center")
    s.append(scene(0, 8.0, "linen",
                   swap(["Making a 10-minute salmon bowl after work"], [.1], 70) +
                   at(f'<div style="width:780px;height:780px">{bowl_layers(780)}</div>', "left:150px;top:640px") + cap_html))
    stack = (f'<div id="camA" style="position:absolute;inset:0">{screen_camera()}</div>'
             f'<div id="camB" style="position:absolute;inset:0;opacity:0">{screen_result()}</div>'
             f'<div id="flash" style="position:absolute;inset:0;background:#fff;opacity:0;z-index:40"></div>')
    s.append(scene(8.0, 13.4, "night",
                   swap(["Snapped it before the first bite", "640 kcal, estimated. Every number editable."], [8.1, 10.6], 62) +
                   at(A(phone(stack, 640), 8.2, 1.0, "rise"), "left:220px;top:620px")))
    s.append(scene(13.4, 16.9, "night",
                   swap(["Checked what's inside. Fixed one part."], [13.5], 62) +
                   at(A(phone(screen_stem(), 660), 13.5, .9, "rise"), "left:210px;top:600px")))
    s.append(scene(16.9, 20.0, "linen",
                   at(A(flower(3, 420, C["butter"]), 17.1, .7, "pop"), "left:330px;top:560px") +
                   at(A(tt("Lunch: logged.", "w", 76), 17.6, .5), "left:70px;right:70px;top:1110px;text-align:center") +
                   at(A(tt("Dishes: tomorrow.", "k", 76), 18.0, .5), "left:70px;right:70px;top:1230px;text-align:center") +
                   brand_tag("linen", 18.4), last=True))
    custom = """
window.custom=function(t){
  const T8=[0.3,1.6,2.7,3.7,4.7,5.6];
  document.querySelectorAll('.ing').forEach(el=>{const i=+el.dataset.i;const p=cl((t-T8[i])/.5);
    el.style.opacity=cl(p*2.2); el.style.transform=`translateY(${(1-E.out(p))*-60}px) scale(${p<=0?.7:.8+.2*Math.min(E.back(p),1.06)})`;});
  const fl=document.getElementById('flash'), b=document.getElementById('camB');
  if(fl){const p=(t-9.55)/.5; fl.style.opacity=(p>0&&p<1)?(p<.2?p*5:(1-p)/.8):0;}
  if(b){b.style.opacity=cl((t-9.65)/.15);}
  document.querySelectorAll('.lf').forEach(el=>{const i=+el.dataset.i;const p=cl((t-(14.2+i*.32))/.45);el.style.opacity=p;el.style.transform=`scale(${p<=0?0:E.back(p)})`});
  document.querySelectorAll('.ll').forEach(el=>{const i=+el.dataset.i;const p=E.out(cl((t-(14.3+i*.32))/.45));el.style.opacity=p;el.style.transform=`translateX(${(1-p)*-30}px)`});
  document.querySelectorAll('.lb,.lt').forEach(el=>{const p=cl((t-15.7)/.5);el.style.opacity=p});
};"""
    return dict(id="v08-make-a-meal", out=OUT2, dur=20.0, html="".join(s), custom=custom, chimes=[9.65, 17.2],
                keys=[1.0, 6.9, 9.2, 11.5, 15.8, 19.2])


# V09 A real week (20.6 s): an honest, imperfect week, told gently, in the
# spirit of Finch's self-care film. Every day still lands in the garden.
WEEK = [("Monday", "Logged breakfast. <em>Forgot the rest.</em>", "One meal: a bud.", "b", 1, None, False),
        ("Tuesday", "Pizza with friends. <em>Logged it anyway.</em>", "Over the goal: a coral heart.", "f", 4, C["butter"], True),
        ("Wednesday", "Didn't open the app. <em>At all.</em>", "A rest day: a seed. Nothing breaks.", "s", 0, None, False),
        ("Thursday", "Said lunch out loud <em>on the bus.</em>", "Three meals, three petals.", "f", 3, C["mint"], False),
        ("Friday", "Long shift. <em>Two meals, both logged.</em>", "Two petals.", "f", 2, C["peri"], False),
        ("Saturday", "Grandma's cooking, <em>typed in plain words.</em>", "Five meals, five petals.", "f", 5, C["butter"], False),
        ("Sunday", "Slow Sunday. <em>Every meal logged.</em>", "Four petals.", "f", 4, C["mint"], False)]


def v09():
    t0, step = 2.0, 2.1
    cells = ""
    for i, (day, line, note, k, n, colr, over) in enumerate(WEEK):
        if k == "f":
            m = flower(n, 112, colr, over=over)
        elif k == "b":
            m = bud(70, C["pine"])
        else:
            m = seed(22, "rgba(31,58,52,.32)")
        cells += (f'<div style="width:134px;display:flex;flex-direction:column;align-items:center;gap:18px">'
                  f'<div style="height:130px;display:flex;align-items:center"><div class="wm" data-i="{i}" style="opacity:0">{m}</div></div>'
                  f'<div class="dl" data-i="{i}" style="font:700 22px Inter;letter-spacing:.14em;color:{C["ink2"]};opacity:.35;padding:6px 10px;border-radius:12px">{day[:3].upper()}</div></div>')
    final = ""
    for day, line, note, k, n, colr, over in WEEK:
        m = flower(n, 112, colr, over=over) if k == "f" else (bud(70, C["pine"]) if k == "b" else seed(22, "rgba(31,58,52,.32)"))
        final += (f'<div style="width:134px;display:flex;flex-direction:column;align-items:center;gap:18px"><div style="height:130px;display:flex;align-items:center">{m}</div>'
                  f'<div style="font:700 22px Inter;letter-spacing:.14em;color:{C["ink2"]};padding:6px 10px">{day[:3].upper()}</div></div>')
    lines = ""
    for i, (day, line, note, *_r) in enumerate(WEEK):
        a = t0 + i * step
        body = (f'{eb(day)}<div class="hl" style="font-size:90px;margin-top:22px">{line}</div>'
                f'<div class="sub" style="font-size:38px;margin-top:26px">{note}</div>')
        if i < len(WEEK) - 1:
            body = f'<div data-a="{a+step-.3}" data-d=".3" data-k="out">{body}</div>'
        lines += at(f'<div data-a="{a}" data-d=".45" data-k="up" style="opacity:0">{body}</div>', "left:70px;right:90px;top:640px")
    end = t0 + 7 * step
    s = [scene(0, end, "linen",
               swap(["A real week of logging food"], [.1], 70, top=280) +
               at(A(sub("Not a perfect one.", 40), .7, .5), "left:70px;top:500px") +
               lines + at(f'<div style="display:flex;justify-content:space-between">{cells}</div>', "left:70px;right:70px;top:1180px")),
         scene(end, end + 3.9, "linen",
               at(A(hl("Not a perfect week.<br><em>Still a garden.</em>", 112), end + .2, .7), "left:70px;right:70px;top:420px") +
               at(A(f'<div style="display:flex;justify-content:space-between">{final}</div>', end + .6, .7, "fade"), "left:70px;right:70px;top:960px") +
               at(A(sub("Rest days never break a garden.", 40), end + 1.0, .6), "left:70px;top:1300px") +
               brand_tag("linen", end + 1.2), last=True)]
    custom = f"""
window.custom=function(t){{
  const t0={t0}, st={step};
  document.querySelectorAll('.wm').forEach(el=>{{const i=+el.dataset.i;const p=cl((t-(t0+i*st+.55))/.4);el.style.opacity=p;el.style.transform=`scale(${{p<=0?0:E.back(p)}})`}});
  document.querySelectorAll('.dl').forEach(el=>{{const i=+el.dataset.i;const a=t0+i*st;const on=t>=a&&t<a+st;
    el.style.opacity=t>=a?1:.35; el.style.background=on?'{C["ink"]}':'transparent'; el.style.color=on?'#fff':'{C["ink2"]}';}});
}};"""
    return dict(id="v09-a-real-week", out=OUT2, dur=round(end + 3.9, 2), html="".join(s), custom=custom,
                chimes=[t0 + step + .6, t0 + 6 * step + .6, end + .3], keys=[1.0, 4.9, 7.0, 13.4, 16.3, 19.5])


# V10 Now on the App Store (10 s)
def v10():
    s = [scene(0, 3.4, "night",
               at(f'<div style="display:flex;flex-direction:column;align-items:center;text-align:center">'
                  f'{A(logo_svg(230, True), .2, .7, "pop")}'
                  f'{A(eb("Now available"), .9, .5, "fade", "margin-top:60px")}'
                  f'{A(hl("Rafe is on <em>the App Store.</em>", 112), 1.0, .6, "up", "margin-top:26px")}</div>', "left:70px;right:70px;top:520px")),
         scene(3.4, 7.4, "night",
               at(A(hl("The calm calorie tracker <em>for every season of you.</em>", 84), 3.5, .6), "left:70px;right:70px;top:300px") +
               at(A(phone(screen_garden(), 470, tilt=-8), 3.8, .9, "rise"), "left:40px;top:860px") +
               at(A(phone(screen_result(), 470, tilt=8), 4.0, .9, "rise"), "left:570px;top:860px") +
               at(A(phone(screen_home(), 520), 3.6, .9, "rise"), "left:280px;top:760px")),
         end_card(7.4, 10.0, "night")]
    return dict(id="v10-now-on-the-app-store", out=OUT2, dur=10.0, html="".join(s), custom="", chimes=[.3, 7.6], keys=[1.8, 5.6, 9.5])


FILMS.update({"v08": v08, "v09": v09, "v10": v10})


def page(film):
    return (f'<style>{CSS}</style>{film["html"]}<script>{JS}{film["custom"]}</script>')


def soundtrack(dur, chimes, out):
    """A quiet A-major pad with the app's own bloom sound on key moments."""
    pad = ("aevalsrc='0.05*sin(2*PI*110*t)+0.045*sin(2*PI*164.81*t)+0.035*sin(2*PI*220*t)+0.03*sin(2*PI*277.18*t)"
           f"+0.02*sin(2*PI*329.63*t)+0.012*sin(2*PI*415.30*t)':s=44100:d={dur}")
    inputs = ["-f", "lavfi", "-i", pad]
    filt = [f"[0]tremolo=f=0.18:d=0.35,lowpass=f=1400,aecho=0.8:0.6:180|340:0.22|0.14,afade=t=in:d=1.2,afade=t=out:st={dur-1.6}:d=1.6,volume=0.9[pad]"]
    mix = ["[pad]"]
    for i, c in enumerate(chimes):
        inputs += ["-i", BLOOM]
        filt.append(f"[{i+1}]adelay={int(c*1000)}|{int(c*1000)},volume=0.55[c{i}]")
        mix.append(f"[c{i}]")
    filt.append(f"{''.join(mix)}amix=inputs={len(mix)}:normalize=0,atrim=0:{dur}[a]")
    cmd = ["ffmpeg", "-y", "-v", "error", *inputs, "-filter_complex", ";".join(filt), "-map", "[a]", "-c:a", "aac", "-b:a", "160k", out]
    subprocess.run(cmd, check=True)


def build(film, stills_only=False, r=None):
    OUT = film.get("out", globals()["OUT"])
    os.makedirs(OUT, exist_ok=True)
    own = r is None
    r = r or render.Renderer()
    p = r.load(render.page_html(page(film), W, H, "#000"), W, H)
    if stills_only:
        paths = []
        for k in film["keys"]:
            p.evaluate(f"render({k})")
            path = os.path.join(OUT, "_stills", f'{film["id"]}_{k:05.2f}.jpg')
            os.makedirs(os.path.dirname(path), exist_ok=True)
            p.screenshot(path=path, type="jpeg", quality=85)
            paths.append(path)
        if own:
            r.close()
        return paths
    tmp_v = os.path.join(OUT, f'.{film["id"]}.video.tmp.mp4')
    tmp_a = os.path.join(OUT, f'.{film["id"]}.audio.tmp.m4a')
    tmp = os.path.join(OUT, f'.{film["id"]}.tmp.mp4')
    final = os.path.join(OUT, f'{film["id"]}.mp4')
    n = int(round(film["dur"] * FPS))
    ff = subprocess.Popen(["ffmpeg", "-y", "-v", "error", "-f", "image2pipe", "-framerate", str(FPS), "-c:v", "mjpeg", "-i", "-",
                           "-c:v", "libx264", "-preset", "veryfast", "-crf", "18", "-pix_fmt", "yuv420p", "-movflags", "+faststart", tmp_v],
                          stdin=subprocess.PIPE)
    for i in range(n):
        p.evaluate(f"render({i / FPS})")
        ff.stdin.write(p.screenshot(type="jpeg", quality=92))
    ff.stdin.close()
    if ff.wait() != 0:
        raise RuntimeError("ffmpeg failed")
    soundtrack(film["dur"], film["chimes"], tmp_a)
    subprocess.run(["ffmpeg", "-y", "-v", "error", "-i", tmp_v, "-i", tmp_a, "-map", "0:v", "-map", "1:a", "-c:v", "copy", "-c:a", "copy",
                    "-shortest", "-movflags", "+faststart", tmp], check=True)
    os.replace(tmp, final)
    # cover image for platforms that ask for one
    p.evaluate(f"render({film['keys'][1]})")
    p.screenshot(path=os.path.join(OUT, f'{film["id"]}_cover.jpg'), type="jpeg", quality=90)
    for t in (tmp_v, tmp_a):
        os.path.exists(t) and os.remove(t)
    if own:
        r.close()
    return final


if __name__ == "__main__":
    args = sys.argv[1:]
    stills = "--stills" in args
    names = [a for a in args if not a.startswith("--")] or list(FILMS)
    r = render.Renderer()
    for nm in names:
        res = build(FILMS[nm](), stills, r)
        print(nm, res if not stills else len(res))
    r.close()
