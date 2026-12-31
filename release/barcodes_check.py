#!/usr/bin/env python3
"""What the open food library says about packs people really scan.

Reads the most scanned products of a few countries from Open Food Facts (ODbL) and counts what
the scanner has to live with: which numbers are missing, how many are drinks, how many have no
serving, how the pack size is written. Then asks for single codes the way the app does, and times it.

    python3 release/barcodes_check.py [products per country]

Nothing of hers is involved: only public products. A push with [barcodes] runs it.
"""
import collections
import json
import re
import statistics
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

SOURCE = open("RafeWomen/Services/Barcode/BarcodeSources.swift", encoding="utf-8").read()
CONTACT = re.search(r'return "Rafe/\\\(version\) (\([^)]*\))"', SOURCE).group(1)
FIELDS = re.findall(r'"([a-z_]+)"', re.search(r"static let fields = \[(.*?)\]", SOURCE, re.S).group(1))
MORE = ["nutrition_data_per", "categories_tags"]
COUNTRIES = ["united-states", "saudi-arabia", "united-arab-emirates", "egypt", "united-kingdom"]
MACROS = ["proteins_100g", "carbohydrates_100g", "fat_100g"]


def get(url, limit=20):
    request = urllib.request.Request(url, headers={"User-Agent": f"Rafe-check/1.0 {CONTACT}", "Accept": "application/json"})
    start = time.time()
    try:
        with urllib.request.urlopen(request, timeout=limit) as reply:
            body, status = reply.read(), reply.status
    except urllib.error.HTTPError as error:
        body, status = error.read(), error.code
    except Exception as error:  # a timeout is an answer too
        return None, type(error).__name__, time.time() - start
    try:
        return json.loads(body), status, time.time() - start
    except ValueError:
        return None, status, time.time() - start


def number(value):
    try:
        return float(str(value).replace(",", "."))
    except ValueError:
        return None


def share(part, whole):
    return f"{part:>4} of {whole} ({100 * part / max(whole, 1):.0f}%)"


def main():
    size = int(sys.argv[1]) if len(sys.argv) > 1 else 100
    codes = []
    for country in COUNTRIES:
        query = urllib.parse.urlencode({
            "countries_tags": f"en:{country}", "sort_by": "unique_scans_n", "page_size": size,
            "fields": ",".join(FIELDS + MORE)})
        for _ in range(3):
            answer, status, took = get(f"https://world.openfoodfacts.org/api/v2/search?{query}", 60)
            if answer and answer.get("products"):
                break
            time.sleep(15)
        products = (answer or {}).get("products") or []
        print(f"\n=== {country}: {len(products)} products, status {status}, {took:.1f} s")
        only = sum(f"en:{country}" in (product.get("countries_tags") or []) for product in products)
        alone = sum((product.get("countries_tags") or []) == [f"en:{country}"] for product in products)
        print(f"  {share(only, len(products))}  really sold there, {alone} of them only there")
        count = collections.Counter()
        gaps, packs, servings = collections.Counter(), [], []
        for product in products:
            facts = product.get("nutriments") or {}
            kcal = number(facts.get("energy-kcal_100g"))
            if kcal is None and number(facts.get("energy_100g")) is not None:
                kcal = number(facts.get("energy_100g")) / 4.184
            macros = [number(facts.get(name)) for name in MACROS]
            missing = tuple(name.split("_")[0] for name, value in zip(MACROS, macros) if value is None)
            if kcal is not None and not missing:
                count["complete"] += 1
            elif kcal is not None:
                count["kcal, but a macro is missing"] += 1
                gaps[missing] += 1
            elif len(missing) == 0:
                count["macros, but no kcal"] += 1
            else:
                count["no numbers"] += 1
            unit = (product.get("product_quantity_unit") or product.get("serving_quantity_unit") or "").lower()
            text = f"{product.get('quantity') or ''} {product.get('serving_size') or ''}".lower()
            drink = unit == "ml" or bool(re.search(r"\d\s*(ml|cl|l|litre|liter|fl oz|مل|لتر)\b", text))
            count["drink or liquid"] += drink
            if number(product.get("serving_quantity")):
                count["serving in numbers"] += 1
                count["the serving is just 100"] += number(product["serving_quantity"]) == 100
            else:
                count["no serving in numbers"] += 1
                if product.get("serving_size"):
                    servings.append(product["serving_size"])
                pack = number(product.get("product_quantity"))
                if pack and pack <= (500 if drink else 150):
                    count["no serving, but a pack for one"] += 1
            count[f"unit of the pack: {product.get('product_quantity_unit')}"] += 1
            count[f"unit of the serving: {product.get('serving_quantity_unit')}"] += 1
            count["photo"] += bool(product.get("image_front_small_url"))
            count["pack size as a number"] += bool(number(product.get("product_quantity")))
            if product.get("quantity"):
                packs.append(product["quantity"])
            if len(codes) < 3 * (COUNTRIES.index(country) + 1) and product.get("code"):
                codes.append(product["code"])
        for name, value in count.most_common():
            print(f"  {share(value, len(products))}  {name}")
        print("  missing:", dict(gaps))
        print("  servings without a number:", servings[:25])
        print("  packs:", packs[:40])
        time.sleep(8)

    print("\n=== one code at a time, the way the app asks")
    waits = []
    plain = ",".join(FIELDS)
    for code in codes + ["2990000000009", "4000000000006"]:
        answer, status, took = get(f"https://world.openfoodfacts.org/api/v3/product/{code}?fields={plain}", 9)
        waits.append(took)
        result = (answer or {}).get("result", {}).get("id")
        print(f"  {code:<14} {status} {took:5.2f} s  {(answer or {}).get('status')}  {result}  "
              f"{len(json.dumps(answer or {}))} bytes")
        said = (answer or {}).get("product") or {}
        print("      ", {name: said.get(name) for name in ("product_name", "quantity", "product_quantity",
              "product_quantity_unit", "serving_size", "serving_quantity", "serving_quantity_unit")})
        time.sleep(4.5)
    print(f"  median {statistics.median(waits):.2f} s, slowest {max(waits):.2f} s")


main()
