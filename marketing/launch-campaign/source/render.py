"""Headless Chrome renderer shared by the static and motion builds."""
import os
from playwright.sync_api import sync_playwright

from kit import BASE_CSS, font_css

CHROME = os.environ.get("CHROME", "/usr/bin/google-chrome")


def page_html(body, w, h, bg="transparent", extra_css=""):
    return f"""<!doctype html><html><head><meta charset="utf-8"><style>{font_css()}{BASE_CSS}
html,body{{width:{w}px;height:{h}px;overflow:hidden;background:{bg}}}{extra_css}</style></head>
<body><div id="root" style="position:relative;width:{w}px;height:{h}px;overflow:hidden">{body}</div></body></html>"""


class Renderer:
    def __init__(self):
        self._pw = sync_playwright().start()
        self.browser = self._pw.chromium.launch(executable_path=CHROME, args=["--force-color-profile=srgb", "--font-render-hinting=none"])
        self.page = None
        self.size = None

    def _page(self, w, h):
        if self.size != (w, h):
            if self.page:
                self.page.close()
            self.page = self.browser.new_page(viewport={"width": w, "height": h}, device_scale_factor=1)
            self.size = (w, h)
        return self.page

    def load(self, html, w, h):
        """Open the page from a file URL so the local font files can load."""
        p = self._page(w, h)
        d = os.path.join(os.path.dirname(os.path.abspath(__file__)), ".build")
        os.makedirs(d, exist_ok=True)
        path = os.path.join(d, "page.html")
        with open(path, "w") as fh:
            fh.write(html)
        p.goto("file://" + path, wait_until="load")
        p.evaluate("document.fonts.ready.then(() => true)")
        bad = p.evaluate("[...document.fonts].filter(f => f.status === 'error').map(f => f.family)")
        if bad:
            raise RuntimeError(f"fonts not loaded: {bad}")
        return p

    def png(self, body, w, h, out, bg="#000", extra_css=""):
        os.makedirs(os.path.dirname(out), exist_ok=True)
        p = self.load(page_html(body, w, h, bg, extra_css), w, h)
        if out.endswith(".jpg"):
            p.screenshot(path=out, type="jpeg", quality=90, full_page=False)
        else:
            p.screenshot(path=out, type="png", full_page=False)
        return out

    def close(self):
        self.browser.close()
        self._pw.stop()
