#!/usr/bin/env python3
"""Photos of real nutrition tables with their known numbers, from Open Food Facts.

Photos are CC BY-SA, numbers ODbL. They are downloaded for the run and thrown away; only what
was read from them is kept. The photos are the ones people took, before anyone cropped them:
that is what a phone sees. A push with [labels] runs it (.github/workflows/rafe-meals.yml).

    python3 release/labels_fetch.py <folder> [labels per country]
"""
import json
import os
import re
import sys
import time
import urllib.parse
import urllib.request
from concurrent.futures import ThreadPoolExecutor

SOURCE = open("RafeWomen/Services/Barcode/BarcodeSources.swift", encoding="utf-8").read()
CONTACT = re.search(r'return "Rafe/\\\(version\) (\([^)]*\))"', SOURCE).group(1)
COUNTRIES = ["saudi-arabia", "egypt", "united-arab-emirates", "united-states", "united-kingdom", "turkey", "france",
             "jordan", "lebanon", "morocco", "kuwait", "algeria"]
WANTED = {"kcal": "energy-kcal_100g", "protein": "proteins_100g", "carbs": "carbohydrates_100g", "fat": "fat_100g"}
# The library's own copy of its photos for anyone to use in bulk.
BUCKET = "https://openfoodfacts-images.s3.eu-west-3.amazonaws.com/data"


def get(url, limit=60):
    request = urllib.request.Request(url, headers={"User-Agent": f"Rafe-check/1.0 {CONTACT}"})
    with urllib.request.urlopen(request, timeout=limit) as reply:
        return reply.read()


def number(value):
    try:
        return float(value)
    except (TypeError, ValueError):
        return None


def photos(product):
    """Where its nutrition photo can be had, best first."""
    images = product.get("images") or {}
    chosen = (images.get("selected") or {}).get("nutrition") or {}
    if not chosen:
        chosen = {name.split("_", 1)[1]: image for name, image in images.items()
                  if name.startswith("nutrition_") and isinstance(image, dict)}
    if not chosen:
        return []
    lang = product.get("lang") if product.get("lang") in chosen else next(iter(chosen))
    image, code = chosen[lang], str(product["code"])
    found, folders = image.get("imgid"), []
    for padded in {code.zfill(13), code}:
        folders.append("/".join([padded[:3], padded[3:6], padded[6:9], padded[9:]]) if len(padded) > 8 else padded)
    places = [f"{BUCKET}/{folder}/{found}.jpg" for folder in folders] if found else []
    return places + [f"https://images.openfoodfacts.org/images/products/{folders[0]}/nutrition_{lang}.{image.get('rev')}.full.jpg"]


def download(product):
    for place in photos(product):
        try:
            return place, get(place, 20)
        except Exception:
            continue
    return None, None


def main():
    folder, each = sys.argv[1], int(sys.argv[2]) if len(sys.argv) > 2 else 25
    os.makedirs(folder, exist_ok=True)
    truth, seen = {}, set()
    for country in COUNTRIES:
        query = urllib.parse.urlencode({
            "countries_tags": f"en:{country}", "states_tags": "en:nutrition-photo-selected",
            "sort_by": "unique_scans_n", "page_size": 100,
            "fields": "code,product_name,lang,countries_tags,images,nutriments,serving_size,serving_quantity"})
        products = []
        for _ in range(5):
            try:
                products = json.loads(get(f"https://world.openfoodfacts.org/api/v2/search?{query}")).get("products") or []
            except Exception as error:
                print(country, error)
            if products:
                break
            time.sleep(12)
        # Those sold in few places first: they carry the country's own label.
        products.sort(key=lambda p: len(p.get("countries_tags") or []))
        picked = []
        for product in products:
            facts = product.get("nutriments") or {}
            known = {name: number(facts.get(field)) for name, field in WANTED.items()}
            if len(picked) < each and product.get("code") and product["code"] not in seen \
                    and None not in known.values() and photos(product):
                seen.add(product["code"])
                picked.append((product, known))
        begun, kept, bucket = time.time(), 0, 0
        with ThreadPoolExecutor(8) as pool:
            for (product, known), (place, data) in zip(picked, pool.map(download, [p for p, _ in picked])):
                if not data:
                    continue
                kept += 1
                bucket += place.startswith(BUCKET)
                code = product["code"]
                with open(os.path.join(folder, f"{code}.jpg"), "wb") as file:
                    file.write(data)
                truth[code] = {"country": country, "lang": product.get("lang"), "name": product.get("product_name"),
                               "serving": number(product.get("serving_quantity")), **known}
        print(f"{country}: {kept} labels ({bucket} as taken) of {len(picked)} picked, {len(products)} products, "
              f"{time.time() - begun:.0f} s", flush=True)
        time.sleep(7)
    with open(os.path.join(folder, "truth.json"), "w", encoding="utf-8") as file:
        json.dump(truth, file, ensure_ascii=False)


main()
