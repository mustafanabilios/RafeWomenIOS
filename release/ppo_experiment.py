#!/usr/bin/env python3
"""Run Rafe's App Store screenshot A/B test (product page optimization) from Codemagic.

    python3 release/ppo_experiment.py            # do the next step
    python3 release/ppo_experiment.py status     # only report

Reads release/ppo/test.json and the screenshots next to it. Each run does the
next step, so the same Codemagic workflow is run again until the test is live:

  1. no test yet               -> create the test and its treatments, upload the
                                  screenshots, send the test to App Review
  2. waiting for / in review   -> report and stop
  3. approved, not started     -> start the test
  4. running or finished       -> report and stop

Re-running is safe: treatments and screenshots that already match are kept.
Credentials come from Codemagic's App Store Connect integration, as in
asc_release.py.
"""
import hashlib
import json
import os
import sys
import time
import urllib.request

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from asc_release import Api as _Api, log, make_token  # noqa: E402

V2 = "https://api.appstoreconnect.apple.com/v2"
HERE = os.path.dirname(os.path.abspath(__file__))
PPO = os.path.join(HERE, "ppo")

EDITABLE = {"PREPARE_FOR_SUBMISSION", "READY_FOR_REVIEW", "REJECTED"}
IN_REVIEW = {"WAITING_FOR_REVIEW", "IN_REVIEW"}
APPROVED = {"ACCEPTED", "APPROVED"}
DONE = {"COMPLETED", "STOPPED"}


class Api(_Api):
    """Renews the 15-minute token on long uploads."""

    def __init__(self):
        super().__init__()
        self.born = time.time()

    def call(self, method, path, body=None):
        if time.time() - self.born > 600:
            self.token, self.born = make_token(), time.time()
        return super().call(method, path, body)


class Stop(Exception):
    """A reason to end this run without an error."""


def md5(path):
    h = hashlib.md5()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def load_config():
    cfg = json.load(open(os.path.join(PPO, "test.json")))
    for t in cfg["treatments"]:
        folder = os.path.join(PPO, t["folder"])
        files = sorted(f for f in os.listdir(folder) if f.lower().endswith((".jpg", ".jpeg", ".png")))
        if not 1 <= len(files) <= 10:
            raise SystemExit(f"{folder}: needs 1-10 screenshots, found {len(files)}")
        t["files"] = [os.path.join(folder, f) for f in files]
    return cfg


# ------------------------------------------------------------------ the test

def find_experiment(api, app_id, name):
    for e in api.get_all(f"/apps/{app_id}/appStoreVersionExperimentsV2?limit=50"):
        if e["attributes"].get("name") == name:
            return e
    return None


def create_experiment(api, app_id, cfg):
    log(f"Creating test “{cfg['name']}” ({cfg['traffic_proportion']}% of visitors)")
    return api.call("POST", f"{V2}/appStoreVersionExperiments", {"data": {
        "type": "appStoreVersionExperiments",
        "attributes": {"name": cfg["name"], "platform": "IOS", "trafficProportion": cfg["traffic_proportion"]},
        "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}})["data"]


def ensure_treatments(api, exp_id, cfg):
    have = {t["attributes"]["name"]: t for t in
            api.get_all(f"{V2}/appStoreVersionExperiments/{exp_id}/appStoreVersionExperimentTreatments?limit=50")}
    out = []
    for t in cfg["treatments"]:
        cur = have.get(t["name"])
        if not cur:
            log(f"Adding treatment “{t['name']}”")
            cur = api.call("POST", "/appStoreVersionExperimentTreatments", {"data": {
                "type": "appStoreVersionExperimentTreatments", "attributes": {"name": t["name"]},
                "relationships": {"appStoreVersionExperimentV2": {
                    "data": {"type": "appStoreVersionExperiments", "id": exp_id}}}}})["data"]
        out.append((t, cur["id"]))
    extra = set(have) - {t["name"] for t in cfg["treatments"]}
    for name in extra:
        log(f"Removing treatment “{name}”, not in test.json")
        api.call("DELETE", f"/appStoreVersionExperimentTreatments/{have[name]['id']}")
    return out


def ensure_localization(api, treatment_id, locale):
    locs = api.get_all(f"/appStoreVersionExperimentTreatments/{treatment_id}/appStoreVersionExperimentTreatmentLocalizations")
    for loc in locs:
        if loc["attributes"].get("locale") == locale:
            return loc["id"]
    return api.call("POST", "/appStoreVersionExperimentTreatmentLocalizations", {"data": {
        "type": "appStoreVersionExperimentTreatmentLocalizations", "attributes": {"locale": locale},
        "relationships": {"appStoreVersionExperimentTreatment": {
            "data": {"type": "appStoreVersionExperimentTreatments", "id": treatment_id}}}}})["data"]["id"]


def ensure_set(api, loc_id, display_type):
    for s in api.get_all(f"/appStoreVersionExperimentTreatmentLocalizations/{loc_id}/appScreenshotSets"):
        if s["attributes"].get("screenshotDisplayType") == display_type:
            return s["id"]
    return api.call("POST", "/appScreenshotSets", {"data": {
        "type": "appScreenshotSets", "attributes": {"screenshotDisplayType": display_type},
        "relationships": {"appStoreVersionExperimentTreatmentLocalization": {
            "data": {"type": "appStoreVersionExperimentTreatmentLocalizations", "id": loc_id}}}}})["data"]["id"]


def upload(api, set_id, path):
    size = os.path.getsize(path)
    shot = api.call("POST", "/appScreenshots", {"data": {
        "type": "appScreenshots", "attributes": {"fileName": os.path.basename(path), "fileSize": size},
        "relationships": {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": set_id}}}}})["data"]
    raw = open(path, "rb").read()
    for op in shot["attributes"]["uploadOperations"]:
        part = raw[op["offset"]:op["offset"] + op["length"]]
        req = urllib.request.Request(op["url"], data=part, method=op.get("method", "PUT"),
                                     headers={h["name"]: h["value"] for h in op.get("requestHeaders", [])})
        with urllib.request.urlopen(req, timeout=120) as resp:
            resp.read()
    api.call("PATCH", f"/appScreenshots/{shot['id']}", {"data": {
        "type": "appScreenshots", "id": shot["id"],
        "attributes": {"uploaded": True, "sourceFileChecksum": md5(path)}}})
    return shot["id"]


def sync_screenshots(api, set_id, files, label):
    current = api.get_all(f"/appScreenshotSets/{set_id}/appScreenshots?limit=50")
    want = [(os.path.basename(f), md5(f)) for f in files]
    have = [(s["attributes"].get("fileName"), s["attributes"].get("sourceFileChecksum")) for s in current]
    ok = all((s["attributes"].get("assetDeliveryState") or {}).get("state") == "COMPLETE" for s in current)
    if have == want and ok:
        log(f"{label}: {len(files)} screenshots already up to date")
        return []
    for s in current:
        api.call("DELETE", f"/appScreenshots/{s['id']}")
    ids = []
    for f in files:
        ids.append(upload(api, set_id, f))
        log(f"{label}: uploaded {os.path.basename(f)}")
    api.call("PATCH", f"/appScreenshotSets/{set_id}/relationships/appScreenshots",
             {"data": [{"type": "appScreenshots", "id": i} for i in ids]})
    return ids


def wait_processed(api, ids, timeout=300):
    pending, t0 = set(ids), time.time()
    while pending and time.time() - t0 < timeout:
        time.sleep(5)
        for i in list(pending):
            st = (api.call("GET", f"/appScreenshots/{i}")["data"]["attributes"].get("assetDeliveryState") or {})
            if st.get("state") == "COMPLETE":
                pending.discard(i)
            elif st.get("state") == "FAILED":
                errs = "; ".join(e.get("description", e.get("code", "")) for e in st.get("errors", []))
                raise RuntimeError(f"Apple rejected a screenshot: {errs}")
    if pending:
        raise RuntimeError(f"{len(pending)} screenshots still processing after {timeout}s; run the workflow again")
    log("Every screenshot processed")


def live_locales(api, app_id):
    """Every localization of the version on the App Store, primary first."""
    live = api.get_all(f"/apps/{app_id}/appStoreVersions?filter[platform]=IOS"
                       f"&filter[appStoreState]=READY_FOR_SALE&limit=5")
    if not live:
        raise RuntimeError("no version is live on the App Store; a test needs one")
    primary = api.call("GET", f"/apps/{app_id}")["data"]["attributes"].get("primaryLocale")
    locs = [l["attributes"]["locale"] for l in api.get_all(f"/appStoreVersions/{live[0]['id']}/appStoreVersionLocalizations")]
    return sorted(locs, key=lambda l: (l != primary, l))


# ------------------------------------------------------------------ App Review

def submit(api, app_id, exp_id):
    subs = api.get_all(f"/reviewSubmissions?filter[app]={app_id}&filter[platform]=IOS"
                       f"&filter[state]=READY_FOR_REVIEW,WAITING_FOR_REVIEW,IN_REVIEW,UNRESOLVED_ISSUES")
    busy = [s for s in subs if s["attributes"].get("state") != "READY_FOR_REVIEW"]
    draft = next((s for s in subs if s["attributes"].get("state") == "READY_FOR_REVIEW"), None)
    if not draft:
        try:
            draft = api.call("POST", "/reviewSubmissions", {"data": {
                "type": "reviewSubmissions", "attributes": {"platform": "IOS"},
                "relationships": {"app": {"data": {"type": "apps", "id": app_id}}}}})["data"]
        except RuntimeError as err:
            if busy:
                raise Stop("App Review is still busy with another submission (likely version 1.0.1). "
                           "The test is ready; run this workflow again once that review is done.") from err
            raise
    items = api.call("GET", f"/reviewSubmissions/{draft['id']}/items?include=appStoreVersionExperimentV2").get("data", [])
    linked = any((it.get("relationships", {}).get("appStoreVersionExperimentV2", {}).get("data") or {}).get("id") == exp_id
                 for it in items)
    if not linked:
        api.call("POST", "/reviewSubmissionItems", {"data": {"type": "reviewSubmissionItems", "relationships": {
            "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": draft["id"]}},
            "appStoreVersionExperimentV2": {"data": {"type": "appStoreVersionExperiments", "id": exp_id}}}}})
        log(f"Added the test to review submission {draft['id']}")
    try:
        api.call("PATCH", f"/reviewSubmissions/{draft['id']}", {"data": {
            "type": "reviewSubmissions", "id": draft["id"], "attributes": {"submitted": True}}})
    except RuntimeError as err:
        if busy:
            raise Stop("The test is attached to a review submission, but App Review is still busy with "
                       "another one (likely version 1.0.1). Run this workflow again once that review is done.") from err
        raise
    log("Sent the test to App Review")


def start(api, exp_id):
    api.call("PATCH", f"{V2}/appStoreVersionExperiments/{exp_id}", {"data": {
        "type": "appStoreVersionExperiments", "id": exp_id, "attributes": {"started": True}}})
    log("Test started. Results appear in App Analytics > Product Pages.")


# ------------------------------------------------------------------ main

def main():
    mode = sys.argv[1] if len(sys.argv) > 1 else "next"
    cfg = load_config()
    app_id = os.environ.get("APP_STORE_APPLE_ID") or cfg["app_id"]
    api = Api()
    exp = find_experiment(api, app_id, cfg["name"])
    state = exp["attributes"].get("state") if exp else None
    started = exp and exp["attributes"].get("startDate")
    log(f"Test “{cfg['name']}”: {state or 'not created yet'}" + (f", started {started}" if started else ""))
    if mode == "status":
        return
    if state in IN_REVIEW:
        raise Stop("Waiting for App Review. Run this workflow again after Apple approves the test.")
    if state in DONE or started:
        raise Stop("Nothing to do: the test is running or finished. Results: App Analytics > Product Pages.")
    if state in APPROVED:
        start(api, exp["id"])
        return
    if exp and state not in EDITABLE:
        raise Stop(f"The test is in state {state}; nothing this workflow can do.")
    if not exp:
        others = [e for e in api.get_all(f"/apps/{app_id}/appStoreVersionExperimentsV2?limit=50")
                  if e["attributes"].get("state") not in DONE
                  and (e["attributes"].get("startDate") or e["attributes"].get("state") in IN_REVIEW | APPROVED)]
        if others:
            o = others[0]["attributes"]
            raise Stop(f"Another test, “{o.get('name')}”, is {o.get('state')}"
                       f"{' (running since ' + o['startDate'] + ')' if o.get('startDate') else ''}. Apple runs one test "
                       "at a time: let it finish, or stop it in App Store Connect > Product Page Optimization, "
                       "then run this again.")
        exp = create_experiment(api, app_id, cfg)
    exp_id = exp["id"]
    locales = cfg["locales"] if cfg["locales"] != "all" else live_locales(api, app_id)
    log(f"Locales in the test: {', '.join(locales)}")
    uploaded = []
    for t, tid in ensure_treatments(api, exp_id, cfg):
        for locale in locales:
            loc = ensure_localization(api, tid, locale)
            set_id = ensure_set(api, loc, cfg["display_type"])
            uploaded += sync_screenshots(api, set_id, t["files"], f"{t['name']} [{locale}]")
    if uploaded:
        wait_processed(api, uploaded)
    submit(api, app_id, exp_id)


if __name__ == "__main__":
    try:
        main()
    except Stop as why:
        log(str(why))
    except Exception as err:  # noqa: BLE001
        log(f"FAILED: {err}")
        sys.exit(1)
