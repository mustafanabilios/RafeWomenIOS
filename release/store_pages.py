#!/usr/bin/env python3
"""Rafe's four custom product pages, the In-App Event and the featuring nomination, from Codemagic.

    python3 release/store_pages.py            # do the next step
    python3 release/store_pages.py status     # only report

Reads release/store-pages/pages.json and the images next to it. Each run does
what can be done now and stops, so the same workflow is run again later:

  1. Builds or updates the In-App Event and the four custom product pages
     (promotional text + screenshots) and submits the featuring nomination.
  2. Sends the pages and the event to App Review, unless App Review is busy
     with another submission (version 1.0.2): then it says so and stops.
  3. After approval: assigns each page its search keywords and makes it
     visible. Keywords come from the keyword field of the latest approved
     version, so this step needs 1.0.2 approved first.

Re-running is safe: everything that already matches is kept. Credentials come
from Codemagic's App Store Connect integration, as in asc_release.py.
"""
import datetime as dt
import json
import os
import sys
import urllib.request

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from asc_release import log  # noqa: E402
from ppo_experiment import Api, Stop, sync_screenshots, wait_processed  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
PAGES = os.path.join(HERE, "store-pages")

OPEN = {"PREPARE_FOR_SUBMISSION", "READY_FOR_REVIEW", "REJECTED"}
REVIEWING = {"WAITING_FOR_REVIEW", "IN_REVIEW"}
APPROVED = {"ACCEPTED", "APPROVED"}
EVENT_OPEN = {"DRAFT", "READY_FOR_REVIEW", "REJECTED"}
EVENT_LIVE = {"ACCEPTED", "APPROVED", "PUBLISHED"}


def load():
    with open(os.path.join(PAGES, "pages.json"), encoding="utf-8") as fh:
        return json.load(fh)


def images(folder):
    path = os.path.join(PAGES, folder)
    return [os.path.join(path, f) for f in sorted(os.listdir(path)) if f.lower().endswith((".jpg", ".png"))]


def iso(days):
    t = dt.datetime.now(dt.timezone.utc).replace(minute=0, second=0, microsecond=0) + dt.timedelta(days=days)
    return t.strftime("%Y-%m-%dT%H:%M:%S.000Z")


# ------------------------------------------------------------------ custom product pages

def find_page(api, app_id, name):
    return next((p for p in api.get_all(f"/apps/{app_id}/appCustomProductPages?limit=50")
                 if p["attributes"].get("name") == name), None)


def create_page(api, app_id, page, locale):
    """A page with its first version and localization, in one request; three if Apple refuses that."""
    try:
        return api.call("POST", "/appCustomProductPages", {
            "data": {"type": "appCustomProductPages", "attributes": {"name": page["name"]},
                     "relationships": {
                         "app": {"data": {"type": "apps", "id": app_id}},
                         "appCustomProductPageVersions": {"data": [
                             {"type": "appCustomProductPageVersions", "id": "${version}"}]}}},
            "included": [
                {"type": "appCustomProductPageVersions", "id": "${version}",
                 "relationships": {"appCustomProductPageLocalizations": {"data": [
                     {"type": "appCustomProductPageLocalizations", "id": "${localization}"}]}}},
                {"type": "appCustomProductPageLocalizations", "id": "${localization}",
                 "attributes": {"locale": locale, "promotionalText": page["promotional_text"]}}]})["data"]
    except RuntimeError as err:
        log(f"{page['name']}: one-step create refused ({err}); creating it in steps")
    created = api.call("POST", "/appCustomProductPages", {"data": {
        "type": "appCustomProductPages", "attributes": {"name": page["name"]},
        "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}})["data"]
    if not api.get_all(f"/appCustomProductPages/{created['id']}/appCustomProductPageVersions"):
        api.call("POST", "/appCustomProductPageVersions", {"data": {
            "type": "appCustomProductPageVersions",
            "relationships": {"appCustomProductPage": {"data": {"type": "appCustomProductPages",
                                                                 "id": created["id"]}}}}})
    return created


def open_version(api, page_id):
    """The version still being prepared, else the newest one."""
    versions = api.get_all(f"/appCustomProductPages/{page_id}/appCustomProductPageVersions")
    editable = [v for v in versions if v["attributes"].get("state") in OPEN]
    return (editable or versions or [None])[0]


def ensure_page_localization(api, version_id, locale, text):
    locs = api.get_all(f"/appCustomProductPageVersions/{version_id}/appCustomProductPageLocalizations")
    loc = next((l for l in locs if l["attributes"].get("locale") == locale), None)
    if loc is None:
        loc = api.call("POST", "/appCustomProductPageLocalizations", {"data": {
            "type": "appCustomProductPageLocalizations",
            "attributes": {"locale": locale, "promotionalText": text},
            "relationships": {"appCustomProductPageVersion": {"data": {
                "type": "appCustomProductPageVersions", "id": version_id}}}}})["data"]
    elif loc["attributes"].get("promotionalText") != text:
        api.call("PATCH", f"/appCustomProductPageLocalizations/{loc['id']}", {"data": {
            "type": "appCustomProductPageLocalizations", "id": loc["id"], "attributes": {"promotionalText": text}}})
    return loc


def ensure_page_set(api, loc_id, display_type):
    for s in api.get_all(f"/appCustomProductPageLocalizations/{loc_id}/appScreenshotSets"):
        if s["attributes"].get("screenshotDisplayType") == display_type:
            return s["id"]
    return api.call("POST", "/appScreenshotSets", {"data": {
        "type": "appScreenshotSets", "attributes": {"screenshotDisplayType": display_type},
        "relationships": {"appCustomProductPageLocalization": {"data": {
            "type": "appCustomProductPageLocalizations", "id": loc_id}}}}})["data"]["id"]


def build_pages(api, app_id, cfg):
    """Every page's text and screenshots, ready for App Review. Returns [(page, version)]."""
    out = []
    uploaded = []
    for page in cfg["pages"]:
        found = find_page(api, app_id, page["name"]) or create_page(api, app_id, page, cfg["locale"])
        version = open_version(api, found["id"])
        state = version["attributes"].get("state") if version else None
        log(f"Page “{page['name']}”: {state or 'no version'}")
        if state in OPEN:
            loc = ensure_page_localization(api, version["id"], cfg["locale"], page["promotional_text"])
            set_id = ensure_page_set(api, loc["id"], cfg["display_type"])
            uploaded += sync_screenshots(api, set_id, images(page["folder"]), page["name"])
        out.append((page, found, version))
    if uploaded:
        wait_processed(api, uploaded)
    return out


def show_pages(api, app_id, cfg, built):
    """After approval: keywords from the approved keyword field, then visible."""
    live = api.get_all(f"/apps/{app_id}/appStoreVersions?filter[platform]=IOS"
                       f"&filter[appStoreState]=READY_FOR_SALE&limit=5")
    if not live:
        raise Stop("No version is live yet, so there are no approved keywords to give the pages.")
    vlocs = api.get_all(f"/appStoreVersions/{live[0]['id']}/appStoreVersionLocalizations")
    vloc = next((l for l in vlocs if l["attributes"].get("locale") == cfg["locale"]), None)
    available = {k["id"].lower(): k["id"] for k in api.get_all(f"/appStoreVersionLocalizations/{vloc['id']}/searchKeywords")}
    log("Approved keywords: " + ", ".join(sorted(available.values())))
    for page, found, version in built:
        if version["attributes"].get("state") not in APPROVED:
            continue
        loc = next(l for l in api.get_all(f"/appCustomProductPageVersions/{version['id']}/appCustomProductPageLocalizations")
                   if l["attributes"].get("locale") == cfg["locale"])
        have = {k["id"].lower() for k in api.get_all(f"/appCustomProductPageLocalizations/{loc['id']}/relationships/searchKeywords")}
        want = [available[w.lower()] for w in page["keywords"] if w.lower() in available]
        missing = [w for w in page["keywords"] if w.lower() not in available]
        if missing:
            log(f"WARNING: “{page['name']}”: not in the approved keyword field: {', '.join(missing)}")
        add = [w for w in want if w.lower() not in have]
        if add:
            api.call("POST", f"/appCustomProductPageLocalizations/{loc['id']}/relationships/searchKeywords",
                     {"data": [{"type": "appKeywords", "id": w} for w in add]})
            log(f"“{page['name']}”: keywords {', '.join(add)}")
        if not found["attributes"].get("visible"):
            api.call("PATCH", f"/appCustomProductPages/{found['id']}", {"data": {
                "type": "appCustomProductPages", "id": found["id"], "attributes": {"visible": True}}})
            log(f"“{page['name']}”: visible, {found['attributes'].get('url') or ''}")


# ------------------------------------------------------------------ In-App Event

def find_event(api, app_id, ref):
    return next((e for e in api.get_all(f"/apps/{app_id}/appEvents?limit=50")
                 if e["attributes"].get("referenceName") == ref), None)


def events_of(cfg):
    """Every In-App Event in the config, oldest format included."""
    return cfg.get("events") or ([cfg["event"]] if cfg.get("event") else [])


def schedule(api, ev):
    territories = [t["id"] for t in api.get_all("/territories?limit=200")]
    if ev.get("event_start"):
        # Fixed dates. The card can't go up in the past, so it shows from
        # tomorrow at the earliest (ISO strings in one format compare as dates).
        publish = max(ev["publish_start"], iso(1))
        return [{"territories": territories, "publishStart": publish,
                 "eventStart": ev["event_start"], "eventEnd": ev["event_end"]}]
    return [{"territories": territories, "publishStart": iso(ev["publish_in_days"]),
             "eventStart": iso(ev["start_in_days"]), "eventEnd": iso(ev["start_in_days"] + ev["days"])}]


def upload_event_image(api, loc_id, path, kind):
    size = os.path.getsize(path)
    shot = api.call("POST", "/appEventScreenshots", {"data": {
        "type": "appEventScreenshots",
        "attributes": {"fileName": os.path.basename(path), "fileSize": size, "appEventAssetType": kind},
        "relationships": {"appEventLocalization": {"data": {"type": "appEventLocalizations", "id": loc_id}}}}})["data"]
    raw = open(path, "rb").read()
    for op in shot["attributes"]["uploadOperations"]:
        req = urllib.request.Request(op["url"], data=raw[op["offset"]:op["offset"] + op["length"]],
                                     method=op.get("method", "PUT"),
                                     headers={h["name"]: h["value"] for h in op.get("requestHeaders", [])})
        with urllib.request.urlopen(req, timeout=120) as resp:
            resp.read()
    api.call("PATCH", f"/appEventScreenshots/{shot['id']}", {"data": {
        "type": "appEventScreenshots", "id": shot["id"], "attributes": {"uploaded": True}}})
    log(f"Event: uploaded {os.path.basename(path)}")


def build_event(api, app_id, cfg, ev):
    found = find_event(api, app_id, ev["reference_name"])
    attrs = {"referenceName": ev["reference_name"], "badge": ev["badge"], "purpose": ev["purpose"],
             "priority": ev["priority"], "purchaseRequirement": ev["purchase_requirement"],
             "primaryLocale": cfg["locale"], "deepLink": ev["deep_link"]}
    if found is None:
        attrs["territorySchedules"] = schedule(api, ev)
        found = api.call("POST", "/appEvents", {"data": {"type": "appEvents", "attributes": attrs,
                                                         "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}})["data"]
        log(f"Event “{ev['name']}” created")
    state = found["attributes"].get("eventState")
    log(f"Event “{ev['name']}”: {state}")
    if state not in EVENT_OPEN:
        return found
    if state != "REJECTED":
        # Dates move with each run until the event is sent, so they never fall in the past.
        api.call("PATCH", f"/appEvents/{found['id']}", {"data": {"type": "appEvents", "id": found["id"],
                                                                "attributes": {"territorySchedules": schedule(api, ev),
                                                                               "deepLink": ev["deep_link"]}}})
    text = {"name": ev["name"], "shortDescription": ev["short_description"], "longDescription": ev["long_description"]}
    locs = api.get_all(f"/appEvents/{found['id']}/localizations")
    loc = next((l for l in locs if l["attributes"].get("locale") == cfg["locale"]), None)
    if loc is None:
        loc = api.call("POST", "/appEventLocalizations", {"data": {
            "type": "appEventLocalizations", "attributes": dict(text, locale=cfg["locale"]),
            "relationships": {"appEvent": {"data": {"type": "appEvents", "id": found["id"]}}}}})["data"]
    elif any(loc["attributes"].get(k) != v for k, v in text.items()):
        api.call("PATCH", f"/appEventLocalizations/{loc['id']}", {"data": {
            "type": "appEventLocalizations", "id": loc["id"], "attributes": text}})
    have = {s["attributes"].get("appEventAssetType"): s for s in
            api.get_all(f"/appEventLocalizations/{loc['id']}/appEventScreenshots")}
    for kind, name in (("EVENT_CARD", ev["card"]), ("EVENT_DETAILS_PAGE", ev["details"])):
        path = os.path.join(PAGES, ev.get("folder", "event"), name)
        old = have.get(kind)
        if old and old["attributes"].get("fileName") == name and old["attributes"].get("fileSize") == os.path.getsize(path):
            continue
        if old:
            api.call("DELETE", f"/appEventScreenshots/{old['id']}")
        upload_event_image(api, loc["id"], path, kind)
    return found


# ------------------------------------------------------------------ nomination

def nominate(api, app_id, nom, event):
    existing = []
    for state in ("DRAFT", "SUBMITTED"):  # Apple takes one state per request
        existing += api.get_all(f"/nominations?filter[state]={state}&filter[relatedApps]={app_id}&limit=50")
    if any(n["attributes"].get("name") == nom["name"] for n in existing):
        log(f"Nomination “{nom['name']}”: already sent")
        return
    rel = {"relatedApps": {"data": [{"type": "apps", "id": app_id}]}}
    attrs = {"name": nom["name"], "type": nom["type"], "description": nom["description"], "submitted": True,
             "publishStartDate": iso(nom["publish_in_days"]), "deviceFamilies": ["IPHONE"],
             "locales": nom["locales"], "notes": nom["notes"], "hasInAppEvents": bool(event)}
    if event:
        rel["inAppEvents"] = {"data": [{"type": "appEvents", "id": event["id"]}]}
    api.call("POST", "/nominations", {"data": {"type": "nominations", "attributes": attrs, "relationships": rel}})
    log(f"Nomination “{nom['name']}” sent to the App Store editorial team")


# ------------------------------------------------------------------ App Review

def submit(api, app_id, items):
    """items: [(relationship name, type, id)]"""
    subs = api.get_all(f"/reviewSubmissions?filter[app]={app_id}&filter[platform]=IOS"
                       f"&filter[state]=READY_FOR_REVIEW,WAITING_FOR_REVIEW,IN_REVIEW,UNRESOLVED_ISSUES")
    busy = [s for s in subs if s["attributes"].get("state") != "READY_FOR_REVIEW"]
    if busy:
        raise Stop("Pages and event are ready. App Review is busy with another submission (likely version 1.0.2); "
                   "run this workflow again once Apple has approved it.")
    draft = next((s for s in subs if s["attributes"].get("state") == "READY_FOR_REVIEW"), None)
    if not draft:
        draft = api.call("POST", "/reviewSubmissions", {"data": {
            "type": "reviewSubmissions", "attributes": {"platform": "IOS"},
            "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}})["data"]
    linked = set()
    for it in api.call("GET", f"/reviewSubmissions/{draft['id']}/items?include=appCustomProductPageVersion,appEvent").get("data", []):
        for rel in ("appCustomProductPageVersion", "appEvent"):
            d = (it.get("relationships", {}).get(rel, {}).get("data") or {})
            if d.get("id"):
                linked.add(d["id"])
    for rel, kind, rid in items:
        if rid in linked:
            continue
        api.call("POST", "/reviewSubmissionItems", {"data": {"type": "reviewSubmissionItems", "relationships": {
            "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": draft["id"]}},
            rel: {"data": {"type": kind, "id": rid}}}}})
    api.call("PATCH", f"/reviewSubmissions/{draft['id']}", {"data": {
        "type": "reviewSubmissions", "id": draft["id"], "attributes": {"submitted": True}}})
    log(f"Sent {len(items)} item(s) to App Review")


# ------------------------------------------------------------------ main

def _newer(a, b):
    def parts(v):
        return [int(x) for x in v.split(".") if x.isdigit()]
    return parts(a) > parts(b)


def main():
    mode = sys.argv[1] if len(sys.argv) > 1 else "next"
    cfg = load()
    app_id = os.environ.get("APP_STORE_APPLE_ID") or cfg["app_id"]
    api = Api()
    if mode == "status":
        for page in cfg["pages"]:
            found = find_page(api, app_id, page["name"])
            v = open_version(api, found["id"]) if found else None
            log(f"Page “{page['name']}”: {v['attributes'].get('state') if v else 'not created'}"
                + (f", visible {found['attributes'].get('url')}" if found and found["attributes"].get("visible") else ""))
        for spec in events_of(cfg):
            ev = find_event(api, app_id, spec["reference_name"])
            log(f"Event “{spec['name']}”: {ev['attributes'].get('eventState') if ev else 'not created'}")
        return
    events = {spec["reference_name"]: build_event(api, app_id, cfg, spec) for spec in events_of(cfg)}
    built = build_pages(api, app_id, cfg)
    for nom in cfg.get("nominations") or ([cfg["nomination"]] if cfg.get("nomination") else []):
        linked = events.get(nom.get("event")) if nom.get("event") else next(iter(events.values()), None)
        try:
            nominate(api, app_id, nom, linked)
        except RuntimeError as err:
            log(f"WARNING: nomination “{nom['name']}”: {err}")
    pending = [("appCustomProductPageVersion", "appCustomProductPageVersions", v["id"])
               for _, _, v in built if v and v["attributes"].get("state") in {"PREPARE_FOR_SUBMISSION", "READY_FOR_REVIEW", "REJECTED"}]
    for event in events.values():
        if event["attributes"].get("eventState") in EVENT_OPEN:
            pending.append(("appEvent", "appEvents", event["id"]))
    if any(v and v["attributes"].get("state") in REVIEWING for _, _, v in built) and not pending:
        raise Stop("Waiting for App Review. Run this workflow again after Apple approves the pages.")
    if pending:
        need = cfg.get("requires_version")
        live = api.get_all(f"/apps/{app_id}/appStoreVersions?filter[platform]=IOS"
                           f"&filter[appStoreState]=READY_FOR_SALE&limit=5")
        shown = live[0]["attributes"].get("versionString") if live else None
        if need and shown != need and not (shown and _newer(shown, need)):
            raise Stop(f"Pages, event and nomination are ready. They show {need}'s scanner, so they go to "
                       f"App Review once {need} is on the App Store (now: {shown or 'none'}). Run again then.")
        submit(api, app_id, pending)
        return
    show_pages(api, app_id, cfg, built)
    log("Done. Each page's link is in App Store Connect > Custom Product Pages; results in App Analytics.")


if __name__ == "__main__":
    try:
        main()
    except Stop as why:
        log(str(why))
