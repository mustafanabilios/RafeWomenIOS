#!/usr/bin/env python3
"""How well and how fast Gemini reads plates that were weighed on a scale.

    GEMINI_API_KEY=... python3 release/photos_check.py [how many plates]

The plates are from Nutrition5k (Google Research, CC BY 4.0): real cafeteria
dishes with the weight and calories of every ingredient. The prompt and the
schema are read from GeminiAIService.swift. It streams like the app does, so it
also shows when the first food would appear on her photo. Costs a few cents:
run it to choose, not with every build. Never print the key.
"""
import base64
import csv
import io
import json
import os
import re
import statistics
import sys
import textwrap
import time
import urllib.error
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
SWIFT = open(os.path.join(HERE, "..", "RafeWomen", "Services", "GeminiAIService.swift"), encoding="utf-8").read()


def swift_text(name):
    return textwrap.dedent(re.search(name + r' = #?"""\n(.*?)\n    """', SWIFT, re.S).group(1))


OLD = swift_text("basePrompt")
NEW = OLD + "\n\n" + swift_text("photoPrompt")
SCHEMA = json.loads(swift_text("schemaJSON"))
DATA = "https://storage.googleapis.com/nutrition5k_dataset/nutrition5k_dataset"
# What to compare. Add a line to try another model or another sentence in the prompt.
PLANS = [("gemini-3.1-flash-lite", NEW, "app"), ("gemini-3.5-flash-lite", NEW, "app"),
         ("gemini-3.1-flash-lite", NEW + "\nAmounts on a plate are usually smaller than they look.", "smaller"),
         ("gemini-3.5-flash-lite", NEW + "\nAmounts on a plate are usually smaller than they look.", "smaller")]


def fetch(url):
    with urllib.request.urlopen(url, timeout=60) as r:
        return r.read()


def plates(count):
    rows = [r for r in csv.reader(io.StringIO(fetch(f"{DATA}/metadata/dish_metadata_cafe1.csv").decode()))
            if len(r) > 27 and 300 <= float(r[1]) <= 900]
    chosen = []
    for r in rows[7::max(1, len(rows) // (count * 3))]:
        try:
            photo = fetch(f"{DATA}/imagery/realsense_overhead/{r[0]}/rgb.png")
        except urllib.error.HTTPError:
            continue
        foods = [x for x in r if x and not re.match(r"^(ingr_|dish_|-?[\d.]+(e-?\d+)?$)", x)]
        chosen.append((r[0], float(r[1]), float(r[5]), foods, photo, "image/png"))
        if len(chosen) == count:
            break
    return chosen


def ask(key, model, prompt, photo, kind):
    body = {"contents": [{"parts": [{"text": prompt},
                                    {"inlineData": {"mimeType": kind, "data": base64.b64encode(photo).decode()}}]}],
            "generationConfig": {"maxOutputTokens": 1600, "temperature": 0.2, "responseMimeType": "application/json",
                                 "responseSchema": SCHEMA, "thinkingConfig": {"thinkingLevel": "minimal"}}}
    req = urllib.request.Request(
        f"https://generativelanguage.googleapis.com/v1beta/models/{model}:streamGenerateContent?alt=sse",
        data=json.dumps(body).encode(), headers={"Content-Type": "application/json", "x-goog-api-key": key}, method="POST")
    start, text, first, pieces = time.time(), "", None, 0
    try:
        with urllib.request.urlopen(req, timeout=40) as r:
            for line in r:
                if not line.startswith(b"data:"):
                    continue
                part = json.loads(line[5:])
                pieces += 1
                for c in part.get("candidates") or []:
                    text += "".join(p.get("text", "") for p in c.get("content", {}).get("parts", []) if not p.get("thought"))
                if first is None and re.search(r'"items"\s*:\s*\[\s*\{[^}]*\}', text):
                    first = time.time() - start
        return json.loads(text), first, time.time() - start, pieces, ""
    except urllib.error.HTTPError as err:
        return None, None, time.time() - start, 0, f"{err.code} {err.read().decode(errors='replace').replace(key, '***')[:160]}"
    except (OSError, ValueError) as err:
        return None, None, time.time() - start, pieces, str(err)[:160]


def main():
    key = os.environ.get("GEMINI_API_KEY", "").strip()
    if not key:
        sys.exit("::error::GEMINI_API_KEY is missing")
    count = int(sys.argv[1]) if len(sys.argv) > 1 else 8
    dishes = plates(count)
    print(f"{len(dishes)} weighed plates")
    scores = {}
    for name, kcal, protein, foods, photo, kind in dishes:
        print(f"\n{name}: {kcal:.0f} kcal, P{protein:.0f}, {len(photo) // 1024} KB: {', '.join(foods[:9])}", flush=True)
        for model, prompt, label in PLANS:
            answer, first, took, pieces, why = ask(key, model, prompt, photo, kind)
            tag = f"{model.replace('gemini-', '')} {label}"
            s = scores.setdefault(tag, {"off": [], "bias": [], "protein": [], "first": [], "took": [], "none": 0})
            if not answer or not answer.get("items"):
                s["none"] += 1
                print(f"  {tag:22} NO ANSWER after {took:.1f} s {why}", flush=True)
                continue
            total, prot = sum(i["k"] for i in answer["items"]), sum(i["p"] for i in answer["items"])
            s["off"].append(abs(total - kcal) / kcal); s["bias"].append((total - kcal) / kcal)
            s["protein"].append(abs(prot - protein)); s["first"].append(first or took); s["took"].append(took)
            print(f"  {tag:22} {total:4.0f} kcal P{prot:3.0f} | first {first or 0:.1f} s, all {took:.1f} s, {pieces} pieces | "
                  + ", ".join(f"{i['n']} {i['q']} {i['k']:.0f}" for i in answer["items"]) + f" | {answer.get('note', '')}", flush=True)
    print("\nmodel | plates | off by (median) | leans | protein off | first food | whole answer | slowest | no answer")
    for tag, s in scores.items():
        if s["off"]:
            m = statistics.median
            print(f"{tag} | {len(s['off'])} | {m(s['off']):.0%} | {m(s['bias']):+.0%} | {m(s['protein']):.0f} g | "
                  f"{m(s['first']):.1f} s | {m(s['took']):.1f} s | {max(s['took']):.1f} s | {s['none']}")
        else:
            print(f"{tag} | no answers")
    # No food at all: a page of the app's own store pictures.
    shots = os.path.join(HERE, "1.0.8", "screenshots")
    blank = [f for f in sorted(os.listdir(shots)) if "priva" in f] or sorted(os.listdir(shots))[-1:]
    photo = open(os.path.join(shots, blank[0]), "rb").read()
    answer, _, took, _, why = ask(key, PLANS[0][0], NEW, photo, "image/png" if blank[0].endswith("png") else "image/jpeg")
    print(f"\nno food in the picture ({blank[0]}): {json.dumps(answer, ensure_ascii=False) if answer else why} {took:.1f} s")


if __name__ == "__main__":
    main()
