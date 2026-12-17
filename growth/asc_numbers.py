#!/usr/bin/env python3
"""Rafe daily numbers: pulls App Store Connect data with the API key Codemagic already holds
and writes it to growth/data/ so Claude can read it for the daily growth review.

What it collects (each part is independent; one failing never stops the others):
  1. Analytics Reports API: makes sure an ONGOING and a ONE_TIME_SNAPSHOT report request exist,
     then downloads every DAILY instance of the engagement (impressions, page views) and
     commerce (downloads, purchases) reports and sums them by date, event, source and territory.
     Apple produces the first files 24-48 h after the request is created.
  2. Customer reviews and ratings (newest first).
  3. Sales and Trends daily summary for the last 21 days, only when VENDOR_NUMBER is set.

Run in Codemagic (workflow "growth-numbers"); env vars come from the app_store_connect integration.
"""
import csv, datetime as dt, gzip, io, json, os, sys, urllib.request, urllib.error

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "release"))
from asc_release import Api  # noqa: E402  (reuses the JWT + HTTP helper)

APP_ID = os.environ.get("APP_STORE_APPLE_ID", "6821346711")
OUT = os.path.join(HERE, "data")
RAW = os.path.join(OUT, "raw")
os.makedirs(RAW, exist_ok=True)
summary = {"generated_at": dt.datetime.utcnow().isoformat() + "Z", "app_id": APP_ID, "errors": []}


def log(m):
    print(f"[numbers] {m}", flush=True)


def fetch_bytes(url, token=None):
    headers = {"Authorization": f"Bearer {token}"} if token else {}
    if token and "/v1/salesReports" in url:
        headers["Accept"] = "application/a-gzip"  # sales reports answer 406 without it
    with urllib.request.urlopen(urllib.request.Request(url, headers=headers), timeout=120) as r:
        data = r.read()
    try:
        return gzip.decompress(data)
    except OSError:
        return data


def rows_of(blob):
    text = blob.decode("utf-8", errors="replace")
    return list(csv.DictReader(io.StringIO(text), delimiter="\t"))


def num(v):
    try:
        return float(str(v).replace(",", ""))
    except ValueError:
        return 0.0


# ------------------------------------------------------------------ 1. analytics reports
def analytics(api):
    reqs = api.get_all(f"/apps/{APP_ID}/analyticsReportRequests")
    kinds = {r["attributes"].get("accessType") for r in reqs if not r["attributes"].get("stoppedDueToInactivity")}
    for kind in ("ONGOING", "ONE_TIME_SNAPSHOT"):
        if kind not in kinds:
            log(f"creating {kind} analytics report request")
            try:
                r = api.call("POST", "/analyticsReportRequests", {"data": {
                    "type": "analyticsReportRequests", "attributes": {"accessType": kind},
                    "relationships": {"app": {"data": {"type": "apps", "id": APP_ID}}}}})
                reqs.append(r["data"])
            except RuntimeError as e:
                summary["errors"].append(f"create {kind}: {e}")
    summary["report_requests"] = [{"id": r["id"], "type": r["attributes"].get("accessType")} for r in reqs]

    daily = {}      # date -> metric -> value
    by_source = {}  # metric|source -> value
    by_territory = {}
    files = 0
    for req in reqs:
        for cat in ("APP_STORE_ENGAGEMENT", "COMMERCE"):  # Apple's category name is COMMERCE
            try:
                reports = api.get_all(f"/analyticsReportRequests/{req['id']}/reports?filter[category]={cat}")
            except RuntimeError as e:
                summary["errors"].append(f"reports {cat}: {e}")
                continue
            for rep in reports:
                name = rep["attributes"].get("name", "")
                if "Standard" not in name:
                    continue  # Detailed reports duplicate the same counts with more columns
                try:
                    insts = api.get_all(f"/analyticsReports/{rep['id']}/instances?filter[granularity]=DAILY")
                except RuntimeError as e:
                    summary["errors"].append(f"instances {name}: {e}")
                    continue
                for inst in insts:
                    day = inst["attributes"].get("processingDate", "")
                    tag = f"{name}|{day}"
                    if tag in seen:
                        continue
                    seen.add(tag)
                    try:
                        segs = api.get_all(f"/analyticsReportInstances/{inst['id']}/segments")
                    except RuntimeError as e:
                        summary["errors"].append(f"segments {name} {day}: {e}")
                        continue
                    for seg in segs:
                        blob = fetch_bytes(seg["attributes"]["url"])
                        files += 1
                        safe = name.replace(" ", "_")
                        with open(os.path.join(RAW, f"{safe}_{day}_{seg['id'][:8]}.tsv"), "wb") as fh:
                            fh.write(blob)
                        for row in rows_of(blob):
                            date = row.get("Date", day)
                            count = num(row.get("Counts", 0))
                            if "Discovery and Engagement" in name:
                                metric = (row.get("Event") or "event").lower().replace(" ", "_")
                            elif "Downloads" in name:
                                metric = "downloads_" + (row.get("Download Type") or "all").lower().replace(" ", "_")
                            else:
                                metric = safe.lower() + "_" + (row.get("Event") or row.get("Purchase Type") or "count").lower().replace(" ", "_")
                            d = daily.setdefault(date, {})
                            d[metric] = d.get(metric, 0) + count
                            src = row.get("Source Type") or "unknown"
                            k = f"{metric}|{src}"
                            by_source[k] = by_source.get(k, 0) + count
                            ter = row.get("Territory") or "?"
                            k2 = f"{metric}|{ter}"
                            by_territory[k2] = by_territory.get(k2, 0) + count
    summary["analytics_files"] = files
    summary["daily"] = dict(sorted(daily.items()))
    summary["by_source"] = dict(sorted(by_source.items(), key=lambda kv: -kv[1]))
    summary["by_territory"] = dict(sorted(by_territory.items(), key=lambda kv: -kv[1])[:60])


seen = set()


# ------------------------------------------------------------------ 2. reviews
def reviews(api):
    rs = api.call("GET", f"/apps/{APP_ID}/customerReviews?sort=-createdDate&limit=50").get("data", [])
    summary["reviews"] = [{k: r["attributes"].get(k) for k in ("rating", "title", "body", "territory", "createdDate")} for r in rs]


# ------------------------------------------------------------------ 3. sales (optional)
def sales(api):
    vendor = os.environ.get("VENDOR_NUMBER", "").strip()
    if not vendor:
        summary["sales"] = "VENDOR_NUMBER not set (Payments and Financial Reports, top left)"
        return
    countries = {}
    others = {}
    try:
        app_sku = api.call("GET", f"/apps/{APP_ID}").get("data", {}).get("attributes", {}).get("sku", "")
    except Exception as e:
        app_sku = ""
        summary["errors"].append(f"app sku: {e}")
    summary["app_sku"] = app_sku
    out = {}
    for back in range(1, 22):
        day = (dt.date.today() - dt.timedelta(days=back)).isoformat()
        url = ("https://api.appstoreconnect.apple.com/v1/salesReports?filter[frequency]=DAILY"
               f"&filter[reportType]=SALES&filter[reportSubType]=SUMMARY&filter[vendorNumber]={vendor}"
               f"&filter[reportDate]={day}&filter[version]=1_1")
        try:
            rows = rows_of(fetch_bytes(url, api.token))
        except urllib.error.HTTPError as e:
            if e.code != 404:  # 404 = no sales that day
                summary["errors"].append(f"sales {day}: {e.code}")
            continue
        d = {}
        for r in rows:
            # The vendor report covers every app on the account: keep Rafe's rows only
            # (the app itself by Apple ID, its in-app purchases by parent SKU).
            if r.get("Apple Identifier") != APP_ID and (not app_sku or r.get("Parent Identifier") != app_sku):
                other = r.get("Title", "?")
                others[other] = others.get(other, 0) + num(r.get("Units", 0))
                continue
            t = r.get("Product Type Identifier", "?")
            d[t] = d.get(t, 0) + num(r.get("Units", 0))
            d["proceeds_" + r.get("Currency of Proceeds", "?")] = d.get("proceeds_" + r.get("Currency of Proceeds", "?"), 0) + num(r.get("Developer Proceeds", 0)) * num(r.get("Units", 0))
            if t in ("1", "1F", "1T", "3", "3F", "3T"):  # new downloads + re-downloads, by country
                k = f"{'new' if t.startswith('1') else 'redownload'}_{r.get('Country Code', '?')}"
                countries[k] = countries.get(k, 0) + num(r.get("Units", 0))
            elif t.startswith("IA") or t.startswith("Auto"):  # in-app purchases / subscriptions
                k = f"iap_{r.get('SKU', '?')}_{r.get('Country Code', '?')}"
                countries[k] = countries.get(k, 0) + num(r.get("Units", 0))
        out[day] = d
    summary["sales"] = dict(sorted(out.items()))
    summary["sales_other_apps_units"] = others
    summary["sales_by_country"] = dict(sorted(countries.items(), key=lambda kv: -kv[1]))


def main():
    api = Api()
    for step in (analytics, reviews, sales):
        try:
            step(api)
        except Exception as e:  # keep going; the review reads errors from the summary
            summary["errors"].append(f"{step.__name__}: {e}")
            log(f"{step.__name__} failed: {e}")
    today = dt.date.today().isoformat()
    for path in (os.path.join(OUT, f"{today}.json"), os.path.join(OUT, "latest.json")):
        with open(path, "w") as fh:
            json.dump(summary, fh, ensure_ascii=False, indent=1)
    log(json.dumps({k: summary[k] for k in ("analytics_files", "errors") if k in summary}, ensure_ascii=False)[:2000])


if __name__ == "__main__":
    main()
