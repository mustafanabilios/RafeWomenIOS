#!/usr/bin/env python3
"""Asks Gemini about a few real meals with Rafe's own prompt and schema.

    GEMINI_API_KEY=... python3 release/meals_check.py

The prompt and the schema are read from GeminiAIService.swift, so what is tried
here is what the app sends. Each meal has a range a dietitian would accept, not
one right answer. It costs well under a cent. Never print the key.
"""
import json
import os
import re
import sys
import textwrap
import time
import urllib.error
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
SWIFT = open(os.path.join(HERE, "..", "RafeWomen", "Services", "GeminiAIService.swift"), encoding="utf-8").read()
PROMPT = textwrap.dedent(re.search(r'basePrompt = """\n(.*?)\n    """', SWIFT, re.S).group(1))
SCHEMA = json.loads(re.search(r'schemaJSON = #"""\n(.*?)\n    """#', SWIFT, re.S).group(1))
MAX_TOKENS = int(re.search(r'"maxOutputTokens": (\d+)', SWIFT).group(1))
MODELS = list(dict.fromkeys(
    re.findall(r'"(gemini-[^"]+)"', re.search(r"textModels = \[(.*?)\]", SWIFT, re.S).group(1))))

# text, kcal range, foods range, and per food: a word in its name -> {number: (low, high)}
MEALS = [
    ("مفتول فلسطيني 300 g", (380, 720), (1, 2), {}),
    ("2 boiled eggs, 1 pita bread and 2 spoons labneh", (330, 640), (3, 3),
     {"egg": {"p": (11, 14), "c": (0, 3)}, "pita": {"c": (25, 60), "f": (0, 4)}}),
    ("salmon 150 g with half cup rice and green salad", (330, 620), (3, 3),
     {"salmon": {"p": (28, 40), "c": (0, 2)}, "rice": {"c": (18, 32), "p": (1, 4)}}),
    ("ساندويش شاورما دجاج مع كولا", (480, 1050), (2, 2), {"كولا": {"p": (0, 1), "f": (0, 1)}}),
    ("200 g grilled chicken breast", (290, 400), (1, 1), {"chicken": {"p": (55, 70), "c": (0, 2)}}),
    ("نص رغيف خبز مع جبنة بيضا وكاسة شاي بسكر", (150, 520), (3, 3), {"شاي": {"p": (0, 1), "f": (0, 1)}}),
    ("chicken caesar salad without croutons", (250, 750), (1, 5), {}),
    ("a slice of pizza and 330 ml cola", (350, 560), (2, 2), {"cola": {"c": (33, 42), "p": (0, 1)}}),
    ("قطعتين كنافة", (450, 1100), (1, 1), {}),
    # Not a meal: Rafe says so instead of making one up.
    ("asdf jkl", (0, 0), (0, 0), {}),
    ("صباح الخير كيفك اليوم", (0, 0), (0, 0), {}),
    ("كاسة مي", (0, 5), (1, 1), {}),
    ("greek yogurt with honey and 5 walnuts", (180, 480), (3, 3), {"honey": {"p": (0, 1), "f": (0, 1)}}),
]


def ask(key, model, text):
    body = {
        "contents": [{"parts": [{"text": f'{PROMPT}\n\nMeal description:\n"{text}"'}]}],
        "generationConfig": {"maxOutputTokens": MAX_TOKENS, "temperature": 0.2, "responseMimeType": "application/json",
                             "responseSchema": SCHEMA, "thinkingConfig": {"thinkingLevel": "minimal"}},
    }
    req = urllib.request.Request(
        f"https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent",
        data=json.dumps(body).encode(), headers={"Content-Type": "application/json", "x-goog-api-key": key}, method="POST")
    start = time.time()
    try:
        with urllib.request.urlopen(req, timeout=30) as resp:
            reply = json.load(resp)
    except urllib.error.HTTPError as err:
        said = err.read().decode(errors="replace").replace(key, "***")
        return None, f"{err.code} {said[:900]}", time.time() - start, 0
    except OSError as err:
        return None, str(err)[:200], time.time() - start, 0
    took = time.time() - start
    first = (reply.get("candidates") or [{}])[0]
    tokens = reply.get("usageMetadata", {}).get("candidatesTokenCount", 0)
    text = "".join(p.get("text", "") for p in first.get("content", {}).get("parts", []) if not p.get("thought"))
    try:
        return json.loads(text), first.get("finishReason"), took, tokens
    except ValueError:
        return None, f"unreadable, {first.get('finishReason')}: {text[:160]}", took, tokens


def judge(meal, answer):
    text, kcal, count, foods = meal
    items, wrong = answer.get("items") or [], []
    total = sum(i["k"] for i in items)
    if not kcal[0] <= total <= kcal[1]:
        wrong.append(f"total {total:.0f}, wanted {kcal[0]} to {kcal[1]}")
    if not count[0] <= len(items) <= count[1]:
        wrong.append(f"{len(items)} foods, wanted {count[0]} to {count[1]}")
    for item in items:
        if not re.match(r"\s*[\d½¼¾⅓⅔]", item["q"]):
            wrong.append(f"amount without a number: {item['q']}")
        parts = 4 * item["p"] + 4 * item["c"] + 9 * item["f"]
        if item["k"] > 60 and not 0.7 <= parts / item["k"] <= 1.35:
            wrong.append(f"{item['n']}: {item['k']} kcal but its parts make {parts:.0f}")
    for word, numbers in foods.items():
        hit = next((i for i in items if word.lower() in i["n"].lower()), None)
        if not hit:
            wrong.append(f"no {word}")
            continue
        for key, (low, high) in numbers.items():
            if not low <= hit[key] <= high:
                wrong.append(f"{word} {key}={hit[key]}, wanted {low} to {high}")
    return wrong


def speed(key, times):
    """How long each text model takes, to decide who is asked first and how long the head start is."""
    for model in MODELS:
        took, refusals = [], {}
        for n in range(times):
            answer, said, seconds, _ = ask(key, model, MEALS[n % len(MEALS)][0])
            took.append(seconds if answer else 99)
            if not answer:
                why = " ".join(str(said).split())
                refusals[why] = refusals.get(why, 0) + 1
        took.sort()
        print(f"{model}: " + " ".join(f"{t:.1f}" for t in took), flush=True)
        for why, count in refusals.items():
            print(f"  {count} x {why[:700]}", flush=True)


def main():
    key = os.environ.get("GEMINI_API_KEY", "").strip()
    if not key:
        sys.exit("::error::GEMINI_API_KEY is missing from the build service's secrets")
    if "--speed" in sys.argv:
        speed(key, 4)
        return
    missed, broken, times = 0, 0, []
    # Every meal on the model that answers first, two on each of the ones behind it.
    plan = [(MODELS[0], m) for m in MEALS] + [(model, m) for model in MODELS[1:] for m in MEALS[1:3]]
    for model, meal in plan:
        for wait in (3, 10, 0):
            answer, said, took, tokens = ask(key, model, meal[0])
            if answer or not wait or not str(said).startswith(("429", "500", "503")):
                break
            time.sleep(wait)
        print(f"\n{model} | {meal[0]} | {took:.1f} s, {tokens} tokens")
        if not answer:
            broken += 1
            print(f"  NO ANSWER: {said}")
            continue
        times.append(took)
        for i in answer["items"]:
            print(f"  {i['n']} | {i['q']} | {i['k']} kcal  P{i['p']} C{i['c']} F{i['f']}")
        print(f"  = {answer.get('name')} | {answer.get('conf')} | {answer.get('note', '')}")
        wrong = judge(meal, answer)
        missed += bool(wrong)
        for w in wrong:
            print(f"  LOOK: {w}")
    times.sort()
    middle = times[len(times) // 2] if times else 0
    print(f"\n{len(plan)} meals, {broken} without an answer, {missed} to look at; "
          f"half within {middle:.1f} s, slowest {times[-1] if times else 0:.1f} s")
    # One odd estimate is life. A build that reads meals badly is not.
    # The models behind the first may be busy: the app then takes whoever answers.
    if broken > 5 or missed > 3:
        sys.exit("::error::Rafe reads meals badly with this prompt. Not building.")


if __name__ == "__main__":
    main()
