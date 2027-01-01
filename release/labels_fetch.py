#!/usr/bin/env python3
"""Photos of real nutrition tables with their known numbers, from Open Food Facts.

Photos are CC BY-SA, numbers ODbL. They are downloaded for the run and thrown away; only what
was read from them is kept. A push with [labels] runs it (.github/workflows/rafe-meals.yml).

    python3 release/labels_fetch.py <folder> [labels per country]
"""
import json
import os
import re
import sys
import time
import urllib.parse
import urllib.request

SOURCE = open("RafeWomen/Services/Barcode/BarcodeSources.swift", encoding="utf-8").read()
CONTACT = re.search(r'return "Rafe/\\\(version\) (\([^)]*\))"', SOURCE).group(1)
COUNTRIES = ["united-states", "saudi-arabia", "egypt", "united-arab-emirates", "united-kingdom", "turkey", "france"]
WANTED = {"kcal": "energy-kcal_100g", "protein": "proteins_100g", "carbs": "carbohydrates_100g", "fat": "fat_100g"}


def get(url, limit=60):
    request = urllib.request.Request(url, headers={"User-Agent": f"Rafe-check/1.0 {CONTACT}"})
    with urllib.request.urlopen(request, timeout=limit) as reply:
        return reply.read()


def number(value):
    try:
        return float(value)
    except (TypeError, ValueError):
        return None


def main():
    folder, each = sys.argv[1], int(sys.argv[2]) if len(sys.argv) > 2 else 25
    os.makedirs(folder, exist_ok=True)
    truth, seen = {}, set()
    for country in COUNTRIES:
        query = urllib.parse.urlencode({
            "countries_tags": f"en:{country}", "states_tags": "en:nutrition-photo-selected",
            "sort_by": "unique_scans_n", "page_size": 100,
            "fields": "code,product_name,lang,countries_tags,image_nutrition_url,nutriments,serving_size,serving_quantity"})
        products = []
        for _ in range(4):
            try:
                products = json.loads(get(f"https://world.openfoodfacts.org/api/v2/search?{query}")).get("products") or []
            except Exception as error:
                print(country, type(error).__name__)
            if products:
                break
            time.sleep(15)
        # Those sold in few places first: they carry the country's own label.
        products.sort(key=lambda p: len(p.get("countries_tags") or []))
        kept = 0
        for product in products:
            code, photo = product.get("code"), product.get("image_nutrition_url")
            facts = product.get("nutriments") or {}
            known = {name: number(facts.get(field)) for name, field in WANTED.items()}
            if kept >= each or not code or code in seen or not photo or None in known.values():
                continue
            seen.add(code)
            try:
                data = get(re.sub(r"\.\d+\.jpg$", ".full.jpg", photo))
            except Exception as error:
                print(code, type(error).__name__)
                continue
            with open(os.path.join(folder, f"{code}.jpg"), "wb") as file:
                file.write(data)
            truth[code] = {"country": country, "lang": product.get("lang"), "name": product.get("product_name"),
                           "serving": number(product.get("serving_quantity")), **known}
            kept += 1
            time.sleep(0.4)
        print(f"{country}: {kept} labels of {len(products)} products", flush=True)
        time.sleep(7)
    with open(os.path.join(folder, "truth.json"), "w", encoding="utf-8") as file:
        json.dump(truth, file, ensure_ascii=False)


main()
