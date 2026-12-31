#!/usr/bin/env python3
"""Prepare an App Store release on Codemagic, before `app-store-connect publish`.

    python3 release/asc_release.py 1.0.1

Reads release/<version>/app-store.json and writes release/out/:
  beta-build-localizations.json        TestFlight "What to Test"
  app-store-version-localizations.json description, keywords, promo text, What's New
  release.env                          SUBMIT=1|0 and RELEASE_TYPE for the publish step

When the version should go to App Review and isn't already submitted, it makes
sure an editable App Store version exists, then sets the app name and subtitle
(App Information), which `app-store-connect publish` can't set.

Never stops the build: on any problem it logs why and writes SUBMIT=0, so the
build still reaches TestFlight. Credentials come from the environment variables
Codemagic injects for `integrations: app_store_connect`.
"""
import base64
import json
import os
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request

API = "https://api.appstoreconnect.apple.com/v1"
ROOT = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(ROOT, "out")

# appStoreState / appVersionState values
EDITABLE = {"PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "INVALID_BINARY"}
BUSY = {"WAITING_FOR_REVIEW", "IN_REVIEW", "WAITING_FOR_EXPORT_COMPLIANCE", "PENDING_DEVELOPER_RELEASE",
        "PENDING_APPLE_RELEASE", "PROCESSING_FOR_APP_STORE", "PROCESSING_FOR_DISTRIBUTION", "ACCEPTED",
        "READY_FOR_REVIEW"}
SHIPPED = {"READY_FOR_SALE", "READY_FOR_DISTRIBUTION", "PREORDER_READY_FOR_SALE", "REPLACED_WITH_NEW_VERSION",
           "DEVELOPER_REMOVED_FROM_SALE", "REMOVED_FROM_SALE"}
# appInfo state values that can't be edited
INFO_LOCKED = {"READY_FOR_SALE", "READY_FOR_DISTRIBUTION", "REPLACED_WITH_NEW_INFO", "WAITING_FOR_REVIEW",
               "IN_REVIEW", "ACCEPTED", "PENDING_RELEASE", "PENDING_DEVELOPER_RELEASE", "PROCESSING_FOR_APP_STORE"}


def log(msg):
    print(f"[release] {msg}", flush=True)


# ---------------------------------------------------------------- auth

def _b64(raw):
    return base64.urlsafe_b64encode(raw).rstrip(b"=").decode()


def _der_to_raw(der):
    """ECDSA DER signature -> 64-byte r||s, as JWT ES256 needs."""
    assert der[0] == 0x30
    i = 2 if der[1] < 0x80 else 2 + (der[1] & 0x7F)
    out = b""
    for _ in range(2):
        assert der[i] == 0x02
        n = der[i + 1]
        v = der[i + 2:i + 2 + n].lstrip(b"\x00")
        out += v.rjust(32, b"\x00")
        i += 2 + n
    return out


def _private_key(key_id):
    key = os.environ.get("APP_STORE_CONNECT_PRIVATE_KEY", "")
    if key.startswith("@file:"):
        key = open(os.path.expanduser(key[6:])).read()
    if "BEGIN" in key:
        return key.replace("\\n", "\n")
    for d in ("private_keys", "~/private_keys", "~/.private_keys", "~/.appstoreconnect/private_keys"):
        p = os.path.join(os.path.expanduser(d), f"AuthKey_{key_id}.p8")
        if os.path.exists(p):
            return open(p).read()
    raise RuntimeError("no App Store Connect private key in the environment")


def make_token():
    kid = os.environ.get("APP_STORE_CONNECT_KEY_IDENTIFIER")
    iss = os.environ.get("APP_STORE_CONNECT_ISSUER_ID")
    if not kid or not iss:
        raise RuntimeError("APP_STORE_CONNECT_KEY_IDENTIFIER / APP_STORE_CONNECT_ISSUER_ID are not set")
    key = _private_key(kid)
    now = int(time.time())
    payload = {"iss": iss, "iat": now, "exp": now + 15 * 60, "aud": "appstoreconnect-v1"}
    header = {"alg": "ES256", "kid": kid, "typ": "JWT"}
    try:
        import jwt  # PyJWT, installed with codemagic-cli-tools
        tok = jwt.encode(payload, key, algorithm="ES256", headers={"kid": kid})
        return tok if isinstance(tok, str) else tok.decode()
    except ImportError:
        pass
    signing_input = f"{_b64(json.dumps(header, separators=(',', ':')).encode())}." \
                    f"{_b64(json.dumps(payload, separators=(',', ':')).encode())}"
    with tempfile.NamedTemporaryFile("w", suffix=".p8", delete=False) as fh:
        fh.write(key)
        path = fh.name
    try:
        der = subprocess.run(["openssl", "dgst", "-sha256", "-sign", path], input=signing_input.encode(),
                             capture_output=True, check=True).stdout
    finally:
        os.unlink(path)
    return f"{signing_input}.{_b64(_der_to_raw(der))}"


class Api:
    def __init__(self):
        self.token = make_token()

    def call(self, method, path, body=None):
        url = path if path.startswith("http") else API + path
        data = json.dumps(body).encode() if body is not None else None
        req = urllib.request.Request(url, data=data, method=method, headers={
            "Authorization": f"Bearer {self.token}", "Content-Type": "application/json"})
        try:
            with urllib.request.urlopen(req, timeout=60) as resp:
                raw = resp.read()
                return json.loads(raw) if raw else {}
        except urllib.error.HTTPError as err:
            detail = err.read().decode(errors="replace")
            raise RuntimeError(f"{method} {path} -> {err.code}: {detail[:6000]}") from None

    def get_all(self, path):
        out, nxt = [], path
        while nxt:
            page = self.call("GET", nxt)
            out += page.get("data", [])
            nxt = page.get("links", {}).get("next")
        return out


def state_of(resource):
    a = resource.get("attributes", {})
    return a.get("appVersionState") or a.get("appStoreState") or a.get("state") or ""


# ---------------------------------------------------------------- steps

def write_outputs(cfg, locale, submit, reason):
    os.makedirs(OUT, exist_ok=True)
    tf = (cfg.get("testflight") or {}).get("what_to_test")
    if tf:
        with open(os.path.join(OUT, "beta-build-localizations.json"), "w") as fh:
            json.dump([{"locale": locale, "whats_new": tf}], fh, ensure_ascii=False)
    vl = cfg.get("version_localization") or {}
    if vl:
        loc = {"locale": locale}
        loc.update({k: v for k, v in vl.items() if v})
        with open(os.path.join(OUT, "app-store-version-localizations.json"), "w") as fh:
            json.dump([loc], fh, ensure_ascii=False)
    with open(os.path.join(OUT, "release.env"), "w") as fh:
        fh.write(f"SUBMIT={1 if submit else 0}\n")
        fh.write(f"RELEASE_TYPE={cfg.get('release_type', 'MANUAL')}\n")
        fh.write(f"LOCALE={locale}\n")
    log(f"{'WILL SUBMIT' if submit else 'TestFlight only'}: {reason}")


def ensure_version(api, app_id, version, release_type):
    """Return (ok, reason). Makes sure an editable App Store version `version` exists."""
    versions = api.get_all(f"/apps/{app_id}/appStoreVersions?filter[platform]=IOS&limit=50")
    for v in versions:
        log(f"App Store version {v['attributes'].get('versionString')}: {state_of(v)}")
    same = [v for v in versions if v["attributes"].get("versionString") == version]
    for v in same:
        st = state_of(v)
        if st in BUSY or st in SHIPPED:
            return False, f"version {version} is already {st}"
    busy_other = [v for v in versions if state_of(v) in BUSY]
    if busy_other:
        v = busy_other[0]
        return False, f"version {v['attributes'].get('versionString')} is {state_of(v)}; wait for it first"
    editable = [v for v in versions if state_of(v) in EDITABLE]
    if editable:
        v = editable[0]
        if v["attributes"].get("versionString") != version:
            log(f"Renaming editable version {v['attributes'].get('versionString')} to {version}")
            new_name = {"data": {"type": "appStoreVersions", "id": v["id"], "attributes": {"versionString": version}}}
            try:
                api.call("PATCH", f"/appStoreVersions/{v['id']}", new_name)
            except RuntimeError as err:
                # The build of the old number may be what Apple objects to.
                log(f"Not renamed yet ({str(err)[:200]}); taking the old build off the page first")
                api.call("PATCH", f"/appStoreVersions/{v['id']}/relationships/build", {"data": None})
                api.call("PATCH", f"/appStoreVersions/{v['id']}", new_name)
        return True, f"using editable version {version}"
    log(f"Creating App Store version {version}")
    api.call("POST", "/appStoreVersions", {"data": {
        "type": "appStoreVersions",
        "attributes": {"platform": "IOS", "versionString": version, "releaseType": release_type},
        "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}})
    return True, f"created version {version}"


def set_app_info(api, app_id, locale, info):
    """Set name and subtitle on the editable App Information. Logs and carries on if Apple refuses."""
    if not info:
        return
    editable = []
    for attempt in range(4):  # a new version's editable App Information can take a moment to appear
        infos = api.get_all(f"/apps/{app_id}/appInfos")
        editable = [i for i in infos if state_of(i) not in INFO_LOCKED]
        if editable:
            break
        time.sleep(5)
    for i in infos:
        log(f"App info {i['id']}: {state_of(i)}")
    if not editable:
        log("WARNING: no editable App Information found; name and subtitle unchanged")
        return
    info_id = editable[0]["id"]
    locs = api.get_all(f"/appInfos/{info_id}/appInfoLocalizations")
    loc = next((l for l in locs if l["attributes"].get("locale") == locale), None)
    if loc is None:
        log(f"WARNING: no App Information localization for {locale}; name and subtitle unchanged")
        return
    for field in ("name", "subtitle"):
        value = info.get(field)
        if not value:
            continue
        if loc["attributes"].get(field) == value:
            log(f"{field} already '{value}'")
            continue
        try:
            api.call("PATCH", f"/appInfoLocalizations/{loc['id']}", {"data": {
                "type": "appInfoLocalizations", "id": loc["id"], "attributes": {field: value}}})
            log(f"{field} set to '{value}'")
        except RuntimeError as err:
            log(f"WARNING: could not set {field}: {err}")


def editable_app_info(api, app_id):
    """The App Information record a new version can still change, or None."""
    for attempt in range(4):
        infos = api.get_all(f"/apps/{app_id}/appInfos")
        editable = [i for i in infos if state_of(i) not in INFO_LOCKED]
        if editable:
            return editable[0]["id"]
        time.sleep(5)
    return None


def apply_localizations(api, app_id, version, primary, cfg):
    """Name, subtitle and keywords for every other App Store language in `localizations`.

    A language the page already has is updated in place. A language it doesn't
    have yet is added, with its description, promotional text and What's New
    (Apple shows the primary language's screenshots for it). Every language
    adds its own name, subtitle and 100 keyword characters to the storefronts
    that read it: the US store also reads Spanish (Mexico), Arabic, Russian,
    French, Portuguese (Brazil), Chinese, Vietnamese and Korean.
    """
    table = cfg.get("localizations") or {}
    if not table:
        return
    base = cfg.get("version_localization") or {}
    versions = api.get_all(f"/apps/{app_id}/appStoreVersions?filter[platform]=IOS&filter[versionString]={version}")
    if not versions:
        log("WARNING: version not found while setting languages")
        return
    vlocs = {l["attributes"].get("locale"): l
             for l in api.get_all(f"/appStoreVersions/{versions[0]['id']}/appStoreVersionLocalizations")}
    info_id = editable_app_info(api, app_id)
    ilocs = ({l["attributes"].get("locale"): l for l in api.get_all(f"/appInfos/{info_id}/appInfoLocalizations")}
             if info_id else {})
    privacy = cfg.get("privacy_policy_url")
    for locale, spec in table.items():
        if locale == primary:
            continue
        names = {k: spec[k] for k in ("name", "subtitle") if spec.get(k)}
        try:
            if locale in ilocs:
                changed = {k: v for k, v in names.items() if ilocs[locale]["attributes"].get(k) != v}
                if changed:
                    api.call("PATCH", f"/appInfoLocalizations/{ilocs[locale]['id']}", {"data": {
                        "type": "appInfoLocalizations", "id": ilocs[locale]["id"], "attributes": changed}})
                    log(f"{locale}: name and subtitle set")
            elif info_id and names.get("name"):
                attrs = dict(names, locale=locale)
                if privacy:
                    attrs["privacyPolicyUrl"] = privacy
                api.call("POST", "/appInfoLocalizations", {"data": {
                    "type": "appInfoLocalizations", "attributes": attrs,
                    "relationships": {"appInfo": {"data": {"type": "appInfos", "id": info_id}}}}})
                log(f"{locale}: added to App Information")
        except RuntimeError as err:
            log(f"WARNING: {locale} name and subtitle: {err}")
        try:
            if locale in vlocs:
                attrs = {}
                if spec.get("keywords") and vlocs[locale]["attributes"].get("keywords") != spec["keywords"]:
                    attrs["keywords"] = spec["keywords"]
                if spec.get("promotional_text"):
                    attrs["promotionalText"] = spec["promotional_text"]
                if attrs:
                    api.call("PATCH", f"/appStoreVersionLocalizations/{vlocs[locale]['id']}", {"data": {
                        "type": "appStoreVersionLocalizations", "id": vlocs[locale]["id"], "attributes": attrs}})
                    log(f"{locale}: keywords set")
            else:
                lang = locale.split("-")[0]
                whats_new = (spec.get("whats_new") or (cfg.get("whats_new_localized") or {}).get(lang)
                             or base.get("whats_new"))
                attrs = {"locale": locale,
                         "description": spec.get("description") or base.get("description"),
                         "keywords": spec.get("keywords") or base.get("keywords"),
                         "promotionalText": spec.get("promotional_text") or base.get("promotional_text"),
                         "supportUrl": base.get("support_url"),
                         "whatsNew": whats_new}
                api.call("POST", "/appStoreVersionLocalizations", {"data": {
                    "type": "appStoreVersionLocalizations",
                    "attributes": {k: v for k, v in attrs.items() if v},
                    "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions",
                                                                    "id": versions[0]["id"]}}}}})
                log(f"{locale}: added to version {version}")
        except RuntimeError as err:
            log(f"WARNING: {locale} keywords: {err}")


def replace_descriptions(api, app_id, version, cfg):
    """Swap the description of every language marked "replace_description" in `localizations`.

    apply_localizations leaves the description of a language that is already on the page alone.
    This is for one whose old text no longer matches the app. Returns the languages it could
    not change, so the page isn't sent to App Review with the old text.
    """
    todo = {k: s["description"] for k, s in (cfg.get("localizations") or {}).items() if s.get("replace_description")}
    if not todo:
        return []
    v = version_record(api, app_id, version)
    locs = ({l["attributes"].get("locale"): l
             for l in api.get_all(f"/appStoreVersions/{v['id']}/appStoreVersionLocalizations")} if v else {})
    failed = []
    for locale, text in todo.items():
        loc = locs.get(locale)
        if not loc:
            log(f"WARNING: {locale}: not on version {version}; description not replaced")
            failed.append(locale)
        elif (loc["attributes"].get("description") or "").strip() == text.strip():
            log(f"{locale}: description already up to date")
        else:
            try:
                api.call("PATCH", f"/appStoreVersionLocalizations/{loc['id']}", {"data": {
                    "type": "appStoreVersionLocalizations", "id": loc["id"], "attributes": {"description": text}}})
                log(f"{locale}: description replaced")
            except RuntimeError as err:
                log(f"WARNING: {locale} description: {err}")
                failed.append(locale)
    return failed


def link_for(links, kind, locale):
    """The address of "support", "privacy" or "marketing" for one App Store language."""
    table = links.get(kind) or {}
    return table.get(locale) or table.get(locale.split("-")[0]) or table.get("default")


def set_links(api, app_id, version, cfg):
    """Point every language of the page at `links`: support, marketing, privacy, and the
    addresses written inside the descriptions.

    A new version starts as a copy of the last one, old addresses included, and the other
    steps leave a language that is already there alone. Returns what still has an old address.
    """
    links = cfg.get("links")
    if not links:
        return []
    failed = []
    v = version_record(api, app_id, version)
    for l in api.get_all(f"/appStoreVersions/{v['id']}/appStoreVersionLocalizations") if v else []:
        a, locale = l["attributes"], l["attributes"].get("locale", "")
        text = a.get("description") or ""
        for old, kind in (links.get("replace") or {}).items():
            text = text.replace(old, link_for(links, kind, locale))
        want = {"supportUrl": link_for(links, "support", locale), "marketingUrl": link_for(links, "marketing", locale),
                "description": text}
        change = {k: val for k, val in want.items() if val and a.get(k) != val}
        if not change:
            continue
        try:
            api.call("PATCH", f"/appStoreVersionLocalizations/{l['id']}", {"data": {
                "type": "appStoreVersionLocalizations", "id": l["id"], "attributes": change}})
            log(f"{locale}: links set ({', '.join(sorted(change))})")
        except RuntimeError as err:
            log(f"WARNING: {locale} links: {err}")
            failed.append(locale)
    info = editable_app_info(api, app_id)
    if not info:
        log("WARNING: no editable App Information; the privacy address was not changed")
        return failed + ["privacy address"]
    for l in api.get_all(f"/appInfos/{info}/appInfoLocalizations"):
        locale = l["attributes"].get("locale", "")
        want = link_for(links, "privacy", locale)
        if not want or l["attributes"].get("privacyPolicyUrl") == want:
            continue
        try:
            api.call("PATCH", f"/appInfoLocalizations/{l['id']}", {"data": {
                "type": "appInfoLocalizations", "id": l["id"], "attributes": {"privacyPolicyUrl": want}}})
            log(f"{locale}: privacy address set")
        except RuntimeError as err:
            log(f"WARNING: {locale} privacy address: {err}")
            failed.append(f"{locale} privacy address")
    return failed


def fill_whats_new(api, app_id, version, primary, cfg):
    """Apple needs What's New in every language of an update, not only the primary one.

    Each localization without it gets the translation for its language from
    `whats_new_localized` (keyed by language, e.g. "ar", "pt"), else the
    primary text. The primary locale itself is written by the publish step.
    """
    base = (cfg.get("version_localization") or {}).get("whats_new")
    if not base:
        return
    table = cfg.get("whats_new_localized") or {}
    versions = api.get_all(f"/apps/{app_id}/appStoreVersions?filter[platform]=IOS&filter[versionString]={version}")
    if not versions:
        log("WARNING: version not found while filling What's New")
        return
    locs = api.get_all(f"/appStoreVersions/{versions[0]['id']}/appStoreVersionLocalizations")
    log("Version languages: " + ", ".join(l["attributes"].get("locale", "?") for l in locs))
    for l in locs:
        loc = l["attributes"].get("locale", "")
        if loc == primary:
            continue
        lang = loc.split("-")[0]
        text = table.get(loc) or table.get(lang) or base
        try:
            api.call("PATCH", f"/appStoreVersionLocalizations/{l['id']}", {"data": {
                "type": "appStoreVersionLocalizations", "id": l["id"], "attributes": {"whatsNew": text}}})
            log(f"What's New set for {loc}{'' if text is not base else ' (English)'}")
        except RuntimeError as err:
            log(f"WARNING: What's New for {loc}: {err}")


def version_record(api, app_id, version):
    found = api.get_all(f"/apps/{app_id}/appStoreVersions?filter[platform]=IOS&filter[versionString]={version}")
    return found[0] if found else None


def fill_primary(api, app_id, version, primary, cfg):
    """The primary language's description, keywords, promo text, support URL and What's New.

    When the version is submitted, `app-store-connect publish` writes these; when the page
    is only prepared, nothing else does.
    """
    vl = cfg.get("version_localization") or {}
    v = version_record(api, app_id, version)
    if not v or not vl:
        return
    locs = api.get_all(f"/appStoreVersions/{v['id']}/appStoreVersionLocalizations")
    loc = next((l for l in locs if l["attributes"].get("locale") == primary), None)
    if not loc:
        log(f"WARNING: no {primary} localization on {version}")
        return
    names = {"description": "description", "keywords": "keywords", "promotional_text": "promotionalText",
             "support_url": "supportUrl", "marketing_url": "marketingUrl", "whats_new": "whatsNew"}
    attrs = {names[k]: val for k, val in vl.items() if k in names and val}
    try:
        api.call("PATCH", f"/appStoreVersionLocalizations/{loc['id']}", {"data": {
            "type": "appStoreVersionLocalizations", "id": loc["id"], "attributes": attrs}})
        log(f"{primary}: {', '.join(sorted(attrs))} set")
    except RuntimeError as err:
        log(f"WARNING: {primary} text: {err}")


# Every screenshot set a version can carry, by Apple's name for the display.
# Sizes are Apple's; a picture of any other size is refused before upload.
SCREENSHOT_SIZES = {
    "APP_IPHONE_67": {(1320, 2868), (1290, 2796), (1284, 2778)},
    # One set for both of the Duo's displays: closed, then open.
    "APP_IPHONE_DUO": {(1398, 2034), (2034, 1398), (2007, 2853), (2853, 2007)},
    # The 13-inch iPad. Required once a build runs on iPad.
    "APP_IPAD_PRO_3GEN_129": {(2064, 2752), (2752, 2064), (2048, 2732), (2732, 2048)},
}


def image_size(path):
    """Width and height of a PNG or JPEG, read from its header."""
    with open(path, "rb") as fh:
        head = fh.read(26)
        if head[:8] == b"\x89PNG\r\n\x1a\n":
            return int.from_bytes(head[16:20], "big"), int.from_bytes(head[20:24], "big")
        if head[:2] != b"\xff\xd8":
            raise RuntimeError(f"{os.path.basename(path)} is not a PNG or JPEG")
        fh.seek(2)
        while True:
            marker = fh.read(2)
            if len(marker) < 2 or marker[0] != 0xFF:
                raise RuntimeError(f"{os.path.basename(path)}: no size found")
            length = int.from_bytes(fh.read(2), "big")
            if 0xC0 <= marker[1] <= 0xCF and marker[1] not in (0xC4, 0xC8, 0xCC):
                data = fh.read(5)
                return int.from_bytes(data[3:5], "big"), int.from_bytes(data[1:3], "big")
            fh.seek(length - 2, 1)


def screenshot_sets(version, cfg):
    """[(display type, [files])] for a version. "screenshots" is the iPhone folder, as always;
    "screenshot_sets" adds more, e.g. {"APP_IPHONE_DUO": "screenshots-duo"}."""
    wanted = {}
    if cfg.get("screenshots"):
        wanted[cfg.get("display_type", "APP_IPHONE_67")] = cfg["screenshots"]
    wanted.update(cfg.get("screenshot_sets") or {})
    out = []
    for display, folder in wanted.items():
        path = os.path.join(ROOT, version, folder)
        files = sorted(os.path.join(path, f) for f in os.listdir(path) if f.lower().endswith((".jpg", ".png"))) \
            if os.path.isdir(path) else []
        if not files:
            log(f"WARNING: {display}: no pictures in release/{version}/{folder}; left as it is")
            continue
        if len(files) > 10:
            raise RuntimeError(f"{display}: Apple takes at most 10 screenshots, found {len(files)}")
        allowed = SCREENSHOT_SIZES.get(display)
        for f in files:
            size = image_size(f)
            if allowed and size not in allowed:
                raise RuntimeError(f"{display}: {os.path.basename(f)} is {size[0]}x{size[1]}, not a size Apple takes")
        out.append((display, files))
    return out


def sync_version_screenshots(api, app_id, version, primary, cfg):
    """Replace the primary language's screenshots with the version's folders, in name order, one set per display."""
    wanted = screenshot_sets(version, cfg)
    if not wanted:
        return
    from ppo_experiment import sync_screenshots, wait_processed  # lazy: that module imports this one
    v = version_record(api, app_id, version)
    if not v:
        return
    loc = next((l for l in api.get_all(f"/appStoreVersions/{v['id']}/appStoreVersionLocalizations")
                if l["attributes"].get("locale") == primary), None)
    if not loc:
        return
    problems = []

    def put(loc, only=None):
        code = loc["attributes"].get("locale")
        sets = api.get_all(f"/appStoreVersionLocalizations/{loc['id']}/appScreenshotSets")
        for display, files in wanted:
            if only is not None and display not in only:
                continue
            try:
                found = next((x for x in sets if x["attributes"].get("screenshotDisplayType") == display), None)
                set_id = found["id"] if found else api.call("POST", "/appScreenshotSets", {"data": {
                    "type": "appScreenshotSets", "attributes": {"screenshotDisplayType": display},
                    "relationships": {"appStoreVersionLocalization": {"data": {
                        "type": "appStoreVersionLocalizations", "id": loc["id"]}}}}})["data"]["id"]
                ids = sync_screenshots(api, set_id, files, f"{code} {display}")
                if ids:
                    wait_processed(api, ids)
                    log(f"{code}: {display}: {len(files)} screenshots uploaded")
            except RuntimeError as err:
                # One display must not cost the others theirs.
                problems.append(f"{code} {display}: {err}")

    put(loc)
    # A language with pictures of its own doesn't borrow the primary one's. "screenshot_locales"
    # names, per display, the languages that get this version's pictures too.
    also = cfg.get("screenshot_locales") or {}
    for l in api.get_all(f"/appStoreVersions/{v['id']}/appStoreVersionLocalizations"):
        code = l["attributes"].get("locale")
        only = [display for display, codes in also.items() if code in codes]
        if only and code != primary:
            put(l, only)
    if problems:
        raise RuntimeError("; ".join(problems))


def attach(version, build_number):
    """After upload: wait for the build, attach it to the version page, and send it to every TestFlight group.

        python3 release/asc_release.py attach 1.0.2 23

    Never submits the version to App Review. Never stops the build.
    """
    app_id = os.environ.get("APP_STORE_APPLE_ID", "")
    try:
        cfg = json.load(open(os.path.join(ROOT, version, "app-store.json"), encoding="utf-8"))
    except OSError:
        cfg = {}
    try:
        api = Api()
        build = None
        for attempt in range(80):  # up to 40 minutes
            api = Api()  # a fresh token: each one lasts 20 minutes
            found = api.get_all(f"/builds?filter[app]={app_id}&filter[version]={build_number}"
                                f"&filter[preReleaseVersion.version]={version}&limit=5")
            build = found[0] if found else None
            st = build["attributes"].get("processingState") if build else "NOT_FOUND"
            if st == "VALID":
                break
            if st in {"FAILED", "INVALID"}:
                log(f"WARNING: build {version} ({build_number}) is {st}")
                return
            if attempt % 6 == 0:
                log(f"Build {version} ({build_number}): {st}, waiting")
            time.sleep(30)
        else:
            log(f"WARNING: build {version} ({build_number}) still processing; attach it in App Store Connect")
            return
        log(f"Build {version} ({build_number}) is ready")
        v = version_record(api, app_id, version)
        if v and state_of(v) in EDITABLE:
            api.call("PATCH", f"/appStoreVersions/{v['id']}/relationships/build",
                     {"data": {"type": "builds", "id": build["id"]}})
            log(f"Build {build_number} attached to the {version} App Store page (not submitted)")
        elif v:
            log(f"Version {version} is {state_of(v)}; build not attached")
        if (cfg.get("testflight") or {}).get("all_groups", True):
            beta_groups(api, app_id, build, version, build_number)
    except Exception as err:  # never stop the build here
        log(f"WARNING: attach: {err}")


def find_build(api, app_id, version, build_number):
    found = api.get_all(f"/builds?filter[app]={app_id}&filter[version]={build_number}"
                        f"&filter[preReleaseVersion.version]={version}&limit=5")
    return found[0] if found else None


def beta_groups(api, app_id, build, version=None, build_number=None):
    """Adds the build to every group that doesn't get all builds by itself.

    Right after processing, App Store Connect can still answer 404 ("no
    resource of type 'builds'") for a few minutes, so each group is retried
    for up to 15 minutes, reading the build again each time.
    """
    groups = api.get_all(f"/betaGroups?filter[app]={app_id}&limit=50")
    external = False
    for g in groups:
        a = g["attributes"]
        name = a.get("name")
        if a.get("isInternalGroup") and a.get("hasAccessToAllBuilds"):
            log(f"TestFlight group “{name}” gets every build already")
            continue
        for attempt in range(30):
            try:
                api.call("POST", f"/betaGroups/{g['id']}/relationships/builds",
                         {"data": [{"type": "builds", "id": build["id"]}]})
                log(f"TestFlight group “{name}”: build added")
                external = external or not a.get("isInternalGroup")
                break
            except RuntimeError as err:
                if "-> 404" not in str(err) or attempt == 29 or not (version and build_number):
                    log(f"WARNING: group {name}: {err}")
                    break
                if attempt % 4 == 0:
                    log(f"TestFlight group “{name}”: Apple isn't ready to hand the build to testers yet, waiting")
                time.sleep(30)
                api = Api()
                build = find_build(api, app_id, version, build_number) or build
    if external:
        try:
            api.call("POST", "/betaAppReviewSubmissions", {"data": {
                "type": "betaAppReviewSubmissions",
                "relationships": {"build": {"data": {"type": "builds", "id": build["id"]}}}}})
            log("Sent to TestFlight beta review for the external testers")
        except RuntimeError as err:
            log(f"Beta review: {err}")


def complete_locales(api, v, primary, cfg):
    """App Review refuses a version while any language lacks a required field.

    Fills what is empty in every language: description, keywords, support URL,
    What's New. Text comes from that language's entry in `localizations`, else
    the primary language's text.
    """
    base = cfg.get("version_localization") or {}
    table = cfg.get("localizations") or {}
    wn = cfg.get("whats_new_localized") or {}
    for l in api.get_all(f"/appStoreVersions/{v['id']}/appStoreVersionLocalizations"):
        a = l["attributes"]
        loc = a.get("locale", "")
        spec = table.get(loc) or {}
        lang = loc.split("-")[0]
        want = {
            "description": spec.get("description") or base.get("description"),
            "keywords": spec.get("keywords") or base.get("keywords"),
            "supportUrl": base.get("support_url"),
            "whatsNew": spec.get("whats_new") or wn.get(loc) or wn.get(lang) or base.get("whats_new"),
        }
        missing = {k: val for k, val in want.items() if val and not (a.get(k) or "").strip()}
        if not missing:
            continue
        try:
            api.call("PATCH", f"/appStoreVersionLocalizations/{l['id']}", {"data": {
                "type": "appStoreVersionLocalizations", "id": l["id"], "attributes": missing}})
            log(f"{loc}: filled empty {', '.join(sorted(missing))}")
        except RuntimeError as err:
            log(f"WARNING: {loc}: {err}")


def explain_refusal(api, err):
    """Turn Apple's 409 on a review item into one line per language and field."""
    text = str(err)
    try:
        body = json.loads(text[text.index("{"):])
    except ValueError:
        log(text)
        return
    for e in body.get("errors", []):
        log(f"Apple: {e.get('title')}")
        for path, errs in (e.get("meta", {}).get("associatedErrors") or {}).items():
            where = path
            if "appStoreVersionLocalizations/" in path:
                try:
                    where = api.call("GET", path)["data"]["attributes"].get("locale", path)
                except RuntimeError:
                    pass
            for x in errs:
                log(f"  {where}: {x.get('code')} {x.get('detail') or x.get('title')}")


def remove_app_previews(api, app_id, version, cfg):
    """With "app_previews": "remove", take the preview videos off the page of `version`, in every language.

    Only the page being prepared changes; the live page keeps its video until this version is released.
    Each video's address is written to release/out/app-previews.json first (a Codemagic artifact).
    """
    if cfg.get("app_previews") != "remove":
        return
    v = version_record(api, app_id, version)
    if not v or state_of(v) not in EDITABLE:
        log("App previews: the page isn't editable; left as they are")
        return
    kept, set_ids = [], []
    for loc in api.get_all(f"/appStoreVersions/{v['id']}/appStoreVersionLocalizations"):
        code = loc["attributes"].get("locale")
        for s in api.get_all(f"/appStoreVersionLocalizations/{loc['id']}/appPreviewSets"):
            for p in api.get_all(f"/appPreviewSets/{s['id']}/appPreviews"):
                at = p["attributes"]
                kept.append({"locale": code, "type": s["attributes"].get("previewType"),
                             "file": at.get("fileName"), "url": at.get("videoUrl")})
            set_ids.append((code, s["id"]))
    if not set_ids:
        log("App previews: none on the page")
        return
    os.makedirs(OUT, exist_ok=True)
    with open(os.path.join(OUT, "app-previews.json"), "w") as fh:
        json.dump(kept, fh, indent=2)
    for code, set_id in set_ids:
        api.call("DELETE", f"/appPreviewSets/{set_id}")
        log(f"{code}: preview video removed")


def submit_version(version, send=True):
    """Send the prepared page of `version`, with the build already on TestFlight, to App Review.

        python3 release/asc_release.py submit 1.0.2
        python3 release/asc_release.py page 1.0.2      everything but sending

    No new build: it uses the build named by "build" in release/<version>/app-store.json,
    else the one on the page, else the latest processed build of that version. Re-applies the
    page text from the same file first. Returns a process exit code.
    """
    app_id = os.environ.get("APP_STORE_APPLE_ID", "")
    cfg = json.load(open(os.path.join(ROOT, version, "app-store.json"), encoding="utf-8"))
    api = Api()
    locale = cfg.get("locale") or api.call("GET", f"/apps/{app_id}")["data"]["attributes"].get("primaryLocale") or "en-US"
    v = version_record(api, app_id, version)
    if not v:
        ok, reason = ensure_version(api, app_id, version, cfg.get("release_type", "MANUAL"))
        log(reason)
        if not ok:
            return 1
        v = version_record(api, app_id, version)
    st = state_of(v)
    log(f"Version {version}: {st}")
    if st not in EDITABLE:
        log(f"Nothing to send: {version} is {st}")
        return 0 if st in BUSY or st in SHIPPED else 1

    # The page text, again, so this run is complete on its own.
    set_app_info(api, app_id, locale, cfg.get("app_info"))
    apply_localizations(api, app_id, version, locale, cfg)
    stale = replace_descriptions(api, app_id, version, cfg)
    if stale:
        log(f"ERROR: not sent. The old description is still there for: {', '.join(stale)}")
        return 1
    fill_primary(api, app_id, version, locale, cfg)
    fill_whats_new(api, app_id, version, locale, cfg)
    sync_version_screenshots(api, app_id, version, locale, cfg)
    try:
        remove_app_previews(api, app_id, version, cfg)
    except RuntimeError as err:
        log(f"WARNING: app previews: {err}")
    try:
        api.call("PATCH", f"/appStoreVersions/{v['id']}", {"data": {"type": "appStoreVersions", "id": v["id"],
                 "attributes": {"releaseType": cfg.get("release_type", "MANUAL")}}})
    except RuntimeError as err:
        log(f"WARNING: release type: {err}")

    complete_locales(api, v, locale, cfg)
    stale = set_links(api, app_id, version, cfg)
    if stale:
        log(f"ERROR: not sent. An old address is still there for: {', '.join(stale)}")
        return 1

    # The build: keep the one attached, else the newest processed build of this version.
    attached = (api.call("GET", f"/appStoreVersions/{v['id']}/build").get("data") or None)
    wanted = str(cfg.get("build") or "")
    if wanted and (not attached or attached["attributes"].get("version") != wanted):
        build = find_build(api, app_id, version, wanted)
        if not build or build["attributes"].get("processingState") != "VALID" or build["attributes"].get("expired"):
            log(f"ERROR: build {version} ({wanted}) isn't ready at Apple")
            return 1
        api.call("PATCH", f"/appStoreVersions/{v['id']}/relationships/build",
                 {"data": {"type": "builds", "id": build["id"]}})
        log(f"Build {wanted} attached"
            + (f" in place of {attached['attributes'].get('version')}" if attached else ""))
    elif attached:
        log(f"Build {attached['attributes'].get('version')} is attached")
    else:
        builds = api.get_all(f"/builds?filter[app]={app_id}&filter[preReleaseVersion.version]={version}"
                             f"&filter[processingState]=VALID&sort=-uploadedDate&limit=5")
        if not builds:
            log(f"ERROR: no processed build of {version} on TestFlight")
            return 1
        api.call("PATCH", f"/appStoreVersions/{v['id']}/relationships/build",
                 {"data": {"type": "builds", "id": builds[0]["id"]}})
        log(f"Build {builds[0]['attributes'].get('version')} attached")

    if not send:
        log(f"The page of {version} is ready. Not sent.")
        return 0

    # One review submission: reuse an open draft, else make one.
    subs = api.get_all(f"/reviewSubmissions?filter[app]={app_id}&filter[platform]=IOS"
                       f"&filter[state]=READY_FOR_REVIEW,WAITING_FOR_REVIEW,IN_REVIEW,UNRESOLVED_ISSUES")
    # A plan that waits on its own doesn't hold a version up; a version does.
    busy = [x for x in subs if x["attributes"].get("state") != "READY_FOR_REVIEW" and any(
        (it.get("relationships", {}).get("appStoreVersion", {}) or {}).get("data")
        for it in api.call("GET", f"/reviewSubmissions/{x['id']}/items?include=appStoreVersion").get("data", []))]
    if busy:
        log(f"ERROR: App Review already has a submission ({busy[0]['attributes'].get('state')}). "
            "Wait for it, or remove it in App Store Connect, then run this again.")
        return 1
    draft = next((x for x in subs if x["attributes"].get("state") == "READY_FOR_REVIEW"), None)
    if not draft:
        draft = api.call("POST", "/reviewSubmissions", {"data": {
            "type": "reviewSubmissions", "attributes": {"platform": "IOS"},
            "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}})["data"]
    items = api.call("GET", f"/reviewSubmissions/{draft['id']}/items?include=appStoreVersion").get("data", [])
    if not any((it.get("relationships", {}).get("appStoreVersion", {}).get("data") or {}).get("id") == v["id"]
               for it in items):
        try:
            api.call("POST", "/reviewSubmissionItems", {"data": {"type": "reviewSubmissionItems", "relationships": {
                "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": draft["id"]}},
                "appStoreVersion": {"data": {"type": "appStoreVersions", "id": v["id"]}}}}})
        except RuntimeError as err:
            log(f"ERROR: Apple won't take {version} for review yet:")
            explain_refusal(api, err)
            return 1
    if len(items) > 0:
        log(f"The submission also carries {len(items)} item(s) that were already waiting in it")
    api.call("PATCH", f"/reviewSubmissions/{draft['id']}", {"data": {
        "type": "reviewSubmissions", "id": draft["id"], "attributes": {"submitted": True}}})
    log(f"Sent {version} to App Review. Release: {cfg.get('release_type', 'MANUAL')} "
        "(after approval, press Release in App Store Connect)")
    return 0


def find_plan(api, app_id, product):
    for g in api.get_all(f"/apps/{app_id}/subscriptionGroups"):
        for s in api.get_all(f"/subscriptionGroups/{g['id']}/subscriptions"):
            if s["attributes"].get("productId") == product:
                return s
    return None


def describe_plan(api, plan):
    """Logs what App Review gets to see of a plan: texts, price, trial, picture, countries. Only reads."""
    sid, a = plan["id"], plan["attributes"]
    log(f"Plan {a.get('productId')}: {a.get('state')}, {a.get('name')!r}, every {a.get('subscriptionPeriod')}, "
        f"level {a.get('groupLevel')}, family sharing {a.get('familySharable')}, note for review {bool(a.get('reviewNote'))}")

    def part(title, work):
        try:
            log(f"  {title}: {work()}")
        except Exception as err:
            log(f"  {title}: could not read: {str(err)[:240]}")

    def texts():
        return "; ".join(f"{l['attributes'].get('locale')} {l['attributes'].get('name')!r} "
                         f"{l['attributes'].get('description')!r} {l['attributes'].get('state')}"
                         for l in api.get_all(f"/subscriptions/{sid}/subscriptionLocalizations")) or "none"

    def price():
        page = api.call("GET", f"/subscriptions/{sid}/prices?filter[territory]=USA&include=subscriptionPricePoint")
        return ", ".join(f"${x['attributes'].get('customerPrice')}" for x in page.get("included", [])
                         if x["type"] == "subscriptionPricePoints") or "none"

    def trial():
        offers = api.get_all(f"/subscriptions/{sid}/introductoryOffers?limit=200")
        kinds = sorted({f"{o['attributes'].get('offerMode')} {o['attributes'].get('duration')}"
                        f" from {o['attributes'].get('startDate')} to {o['attributes'].get('endDate')}" for o in offers})
        return f"{len(offers)} countries: {', '.join(kinds) or 'none'}"

    def picture():
        d = api.call("GET", f"/subscriptions/{sid}/appStoreReviewScreenshot").get("data")
        return f"{d['attributes'].get('fileName')} {(d['attributes'].get('assetDeliveryState') or {}).get('state')}" if d else "none"

    def countries():
        d = api.call("GET", f"/subscriptions/{sid}/subscriptionAvailability").get("data")
        if not d:
            return "none"
        t = api.get_all(f"/subscriptionAvailabilities/{d['id']}/availableTerritories?limit=200")
        return f"{len(t)}, new ones too {d['attributes'].get('availableInNewTerritories')}"

    def versions():
        return ", ".join(f"{v['id'][:8]} {v['attributes'].get('state')}"
                         for v in api.get_all(f"/subscriptions/{sid}/versions")) or "none"

    for title, work in (("Texts", texts), ("US price", price), ("Free trial", trial),
                        ("Picture for review", picture), ("Countries", countries), ("Drafts", versions)):
        part(title, work)


def send_plans(version):
    """Send the plans named by "send_plans" in release/<version>/app-store.json to App Review.

        python3 release/asc_release.py plans 1.0.9

    They go in a submission of their own, so a version that is already waiting keeps its place.
    Apple allows one submission with a version and one without at the same time. Returns an exit code.
    """
    app_id = os.environ.get("APP_STORE_APPLE_ID", "")
    api = Api()
    cfg = json.load(open(os.path.join(ROOT, version, "app-store.json"), encoding="utf-8"))
    ready = []
    for product in cfg.get("send_plans") or []:
        plan = find_plan(api, app_id, product)
        if not plan:
            log(f"ERROR: {product} isn't in App Store Connect")
            return 1
        state = plan["attributes"].get("state")
        if state in ("WAITING_FOR_REVIEW", "IN_REVIEW", "PENDING_BINARY_APPROVAL", "APPROVED"):
            log(f"{product} is already {state}")
            continue
        draft = next((v for v in api.get_all(f"/subscriptions/{plan['id']}/versions")
                      if v["attributes"].get("state") in ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED")), None)
        if not draft:
            log(f"ERROR: {product} ({state}) has nothing that can be sent")
            return 1
        ready.append((product, draft))
    if not ready:
        log("No plan to send")
        return 0

    drafts = api.get_all(f"/reviewSubmissions?filter[app]={app_id}&filter[platform]=IOS&filter[state]=READY_FOR_REVIEW")
    for d in drafts:
        if api.call("GET", f"/reviewSubmissions/{d['id']}/items").get("data"):
            log("ERROR: another draft with items of its own is open in App Store Connect. Not sent.")
            return 1
    sub = drafts[0] if drafts else api.call("POST", "/reviewSubmissions", {"data": {
        "type": "reviewSubmissions", "attributes": {"platform": "IOS"},
        "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}})["data"]
    for product, draft in ready:
        try:
            api.call("POST", "/reviewSubmissionItems", {"data": {"type": "reviewSubmissionItems", "relationships": {
                "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": sub["id"]}},
                "subscriptionVersion": {"data": {"type": "subscriptionVersions", "id": draft["id"]}}}}})
        except RuntimeError as err:
            log(f"ERROR: Apple won't take {product} yet. Nothing was sent.")
            explain_refusal(api, err)
            return 1
    api.call("PATCH", f"/reviewSubmissions/{sub['id']}", {"data": {
        "type": "reviewSubmissions", "id": sub["id"], "attributes": {"submitted": True}}})
    log(f"Sent to App Review: {', '.join(p for p, _ in ready)}")
    return 0


def resend_plans(version):
    """Take the plans of "send_plans" back from App Review, give them the texts in "plan_texts", send them again.

        python3 release/asc_release.py replans 1.0.9

    Only touches a submission that holds one of these plans and no app version, and only while it
    waits. Can be run again after a stop halfway: what is already done is skipped.
    """
    app_id = os.environ.get("APP_STORE_APPLE_ID", "")
    api = Api()
    cfg = json.load(open(os.path.join(ROOT, version, "app-store.json"), encoding="utf-8"))
    for product, texts in (cfg.get("plan_texts") or {}).items():
        if product not in (cfg.get("send_plans") or []):
            log(f"ERROR: {product} isn't in send_plans")
            return 1
        plan = find_plan(api, app_id, product)
        if not plan:
            log(f"ERROR: {product} isn't in App Store Connect")
            return 1

        def draft_state():
            return [v["attributes"].get("state") for v in api.get_all(f"/subscriptions/{plan['id']}/versions")]

        def different():
            return [(l, texts[l["attributes"]["locale"]]) for l in
                    api.get_all(f"/subscriptions/{plan['id']}/subscriptionLocalizations")
                    if l["attributes"].get("locale") in texts
                    and l["attributes"].get("description") != texts[l["attributes"]["locale"]]]

        if not different():
            log(f"{product}: the texts are already right")
            continue
        if "WAITING_FOR_REVIEW" in draft_state():
            alone = []
            for sub in api.get_all(f"/reviewSubmissions?filter[app]={app_id}&filter[platform]=IOS"
                                   f"&filter[state]=WAITING_FOR_REVIEW"):
                items = api.call("GET", f"/reviewSubmissions/{sub['id']}/items?include=appStoreVersion").get("data", [])
                if len(items) == 1 and not (items[0].get("relationships", {}).get("appStoreVersion") or {}).get("data"):
                    alone.append(sub)
            if len(alone) != 1:
                log(f"ERROR: {len(alone)} submissions could be the one with {product}. Nothing was changed.")
                return 1
            api.call("PATCH", f"/reviewSubmissions/{alone[0]['id']}", {"data": {
                "type": "reviewSubmissions", "id": alone[0]["id"], "attributes": {"canceled": True}}})
            log(f"{product}: taken back from review")
            for _ in range(60):
                time.sleep(10)
                if "WAITING_FOR_REVIEW" not in draft_state() and "READY_FOR_REVIEW" not in draft_state():
                    break
        states = draft_state()
        log(f"{product}: {', '.join(states)}")
        if not any(x in ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED") for x in states):
            log(f"ERROR: {product} can't be edited yet. Run this again later.")
            return 1
        for l, text in different():
            body = {"data": {"type": "subscriptionLocalizations", "id": l["id"], "attributes": {"description": text}}}
            try:
                api.call("PATCH", f"/subscriptionLocalizations/{l['id']}", body)
            except RuntimeError as err:
                log(f"  Trying the newer way ({str(err)[:200]})")
                api.call("PATCH", API.replace("/v1", "/v2") + f"/subscriptionLocalizations/{l['id']}", body)
            log(f"{product} {l['attributes'].get('locale')}: {l['attributes'].get('description')!r} is now {text!r}")
        if different():
            log(f"ERROR: Apple still shows the old text for {product}. Not sent.")
            return 1
    return send_plans(version)


def look(version):
    """Only reads: where the app stands at Apple. Changes nothing.

        python3 release/asc_release.py look 1.0.9
    """
    app_id = os.environ.get("APP_STORE_APPLE_ID", "")
    api = Api()

    def part(title, work):
        try:
            work()
        except Exception as err:
            log(f"{title}: could not read: {str(err)[:300]}")

    def versions():
        for v in api.get_all(f"/apps/{app_id}/appStoreVersions?filter[platform]=IOS&limit=50"):
            a = v["attributes"]
            build = api.call("GET", f"/appStoreVersions/{v['id']}/build").get("data")
            log(f"Version {a.get('versionString')}: {state_of(v)}, release {a.get('releaseType')}, "
                f"build {build['attributes'].get('version') if build else 'none'}")

    def pictures():
        v = version_record(api, app_id, version)
        if not v:
            log(f"Version {version} has no page yet")
            return
        for l in api.get_all(f"/appStoreVersions/{v['id']}/appStoreVersionLocalizations"):
            sets = api.get_all(f"/appStoreVersionLocalizations/{l['id']}/appScreenshotSets?include=appScreenshots")
            has = ", ".join(f"{s['attributes'].get('screenshotDisplayType')} "
                            f"{len((s.get('relationships', {}).get('appScreenshots', {}).get('data')) or [])}" for s in sets)
            for s in sets:
                if s["attributes"].get("screenshotDisplayType") != "APP_IPHONE_67":
                    for p in api.get_all(f"/appScreenshotSets/{s['id']}/appScreenshots"):
                        i = p["attributes"].get("imageAsset") or {}
                        log(f"  {l['attributes'].get('locale')} {s['attributes'].get('screenshotDisplayType')}: "
                            f"{p['attributes'].get('fileName')} {i.get('width')}x{i.get('height')} "
                            f"{(p['attributes'].get('sourceFileChecksum') or '')[:8]}")
            news = (l["attributes"].get("whatsNew") or "").split("\n")
            log(f"{version} {l['attributes'].get('locale')}: {has or 'no pictures of its own'}; "
                f"What's New: {news[0]} ({sum(x.startswith('•') for x in news)} points)")

    def links():
        every = api.get_all(f"/apps/{app_id}/appStoreVersions?filter[platform]=IOS&limit=50")
        shown = [v for v in every if v["attributes"].get("versionString") == version]
        shown += [v for v in every if state_of(v) == "READY_FOR_DISTRIBUTION" and v not in shown][:1]
        for v in shown:
            for l in api.get_all(f"/appStoreVersions/{v['id']}/appStoreVersionLocalizations"):
                a = l["attributes"]
                inside = [w for w in (a.get("description") or "").split() if w.startswith("http") and "apple.com" not in w]
                log(f"Links {v['attributes'].get('versionString')} {a.get('locale')}: support {a.get('supportUrl')}, "
                    f"marketing {a.get('marketingUrl')}, in the text {inside}")
        for i in api.get_all(f"/apps/{app_id}/appInfos"):
            for l in api.get_all(f"/appInfos/{i['id']}/appInfoLocalizations"):
                log(f"Privacy address ({state_of(i)}) {l['attributes'].get('locale')}: {l['attributes'].get('privacyPolicyUrl')}")

    def reviews():
        for s in api.get_all(f"/reviewSubmissions?filter[app]={app_id}&filter[platform]=IOS&limit=20"):
            items = api.call("GET", f"/reviewSubmissions/{s['id']}/items?include=appStoreVersion").get("data", [])
            log(f"Review {s['attributes'].get('state')}, sent {s['attributes'].get('submittedDate')}: "
                + (", ".join(f"{i['attributes'].get('state')} {[k for k, r in i.get('relationships', {}).items() if (r or {}).get('data')]}"
                             for i in items) or "empty"))

    def plans():
        for g in api.get_all(f"/apps/{app_id}/subscriptionGroups"):
            for s in api.get_all(f"/subscriptionGroups/{g['id']}/subscriptions"):
                usd = api.call("GET", f"/subscriptions/{s['id']}/prices?filter[territory]=USA&include=subscriptionPricePoint")
                log(f"Plan {s['attributes'].get('productId')}: {s['attributes'].get('state')}, $"
                    + ", ".join(x["attributes"].get("customerPrice", "") for x in usd.get("included", [])
                                if x["type"] == "subscriptionPricePoints")
                    + "".join(f", en-US {l['attributes'].get('description')!r}" for l in
                              api.get_all(f"/subscriptions/{s['id']}/subscriptionLocalizations")
                              if l["attributes"].get("locale") == "en-US"))

    def waiting_plans():
        cfg = json.load(open(os.path.join(ROOT, version, "app-store.json"), encoding="utf-8"))
        for product in cfg.get("send_plans") or []:
            plan = find_plan(api, app_id, product)
            if plan:
                describe_plan(api, plan)
            else:
                log(f"Plan {product}: not found")

    def builds():
        for b in api.get_all(f"/builds?filter[app]={app_id}&filter[preReleaseVersion.version]={version}&limit=20"):
            beta = api.call("GET", f"/builds/{b['id']}/buildBetaDetail").get("data") or {}
            a = beta.get("attributes", {})
            log(f"Build {b['attributes'].get('version')}: {b['attributes'].get('processingState')}, "
                f"expired {b['attributes'].get('expired')}, own testers {a.get('internalBuildState')}, "
                f"outside testers {a.get('externalBuildState')}")

    for title, work in (("Versions", versions), ("App information", lambda: [
            log(f"App information: {state_of(i)}") for i in api.get_all(f"/apps/{app_id}/appInfos")]),
            ("Pictures", pictures), ("Links", links), ("Reviews", reviews), ("Plans", plans), ("Plans to send", waiting_plans), ("Builds", builds)):
        part(title, work)


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        return
    if sys.argv[1] == "page":
        sys.exit(submit_version(sys.argv[2].strip(), send=False))
    if sys.argv[1] == "replans":
        sys.exit(resend_plans(sys.argv[2].strip()))
    if sys.argv[1] == "plans":
        sys.exit(send_plans(sys.argv[2].strip()))
    if sys.argv[1] == "look":
        look(sys.argv[2].strip())
        return
    if sys.argv[1] == "submit":
        sys.exit(submit_version(sys.argv[2].strip()))
    if sys.argv[1] == "attach":
        attach(sys.argv[2].strip(), sys.argv[3].strip())
        return
    version = sys.argv[1].strip()
    cfg_path = os.path.join(ROOT, version, "app-store.json")
    if not os.path.exists(cfg_path):
        write_outputs({}, "en-US", False, f"no {cfg_path}")
        return
    cfg = json.load(open(cfg_path, encoding="utf-8"))
    app_id = os.environ.get("APP_STORE_APPLE_ID", "")
    locale = cfg.get("locale", "en-US")
    try:
        api = Api()
        app = api.call("GET", f"/apps/{app_id}")
        locale = cfg.get("locale") or app["data"]["attributes"].get("primaryLocale") or locale
        log(f"App {app_id}, primary locale {locale}")
        submit = bool(cfg.get("submit_for_review"))
        if not submit and not cfg.get("prepare_page"):
            write_outputs(cfg, locale, False, "submit_for_review is off")
            return
        ok, reason = ensure_version(api, app_id, version, cfg.get("release_type", "MANUAL"))
        if ok:
            set_app_info(api, app_id, locale, cfg.get("app_info"))
            apply_localizations(api, app_id, version, locale, cfg)
            replace_descriptions(api, app_id, version, cfg)
            if not submit:
                fill_primary(api, app_id, version, locale, cfg)
            fill_whats_new(api, app_id, version, locale, cfg)
            try:
                sync_version_screenshots(api, app_id, version, locale, cfg)
            except Exception as err:  # never stop the build here
                log(f"WARNING: screenshots: {err}")
            try:
                remove_app_previews(api, app_id, version, cfg)
            except Exception as err:
                log(f"WARNING: app previews: {err}")
        if not submit:
            reason = (f"page for {version} prepared, not submitted; the build is attached after upload"
                      if ok else reason)
        write_outputs(cfg, locale, ok and submit, reason)
    except Exception as err:  # never stop the build here
        log(f"WARNING: {err}")
        write_outputs(cfg, locale, False, "release preparation failed")


if __name__ == "__main__":
    main()
