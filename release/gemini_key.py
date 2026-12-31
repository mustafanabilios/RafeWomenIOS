#!/usr/bin/env python3
"""Tries the Gemini key, then puts it in the app that is about to be built.

    GEMINI_API_KEY=... python3 release/gemini_key.py

The key lives only in the build service's secrets, never in the repo: Google
switches off a key that shows up in a public repo, and then every meal falls
back to the offline estimate. The build stops here when the key does not work,
so a build that cannot analyse a meal never reaches a tester.

It is sealed the way ApiKeyManager.swift opens it. That only hides it from a
casual look; anyone can take a key out of an app. Never print it.
"""
import base64
import hashlib
import json
import os
import plistlib
import sys
import time
import urllib.error
import urllib.request

from cryptography.hazmat.primitives.ciphers.aead import AESGCM

NAME = "GEMINI_API_KEY"
PROJECT = "rafe"   # the last part of the bundle ID, as ApiKeyManager.projectName
PLIST = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "RafeWomen", "ENCRYPTED_KEYS.plist")
# The two Rafe asks first, for typed meals and for photos (GeminiAIService.swift).
MODELS = ("gemini-3.1-flash-lite", "gemini-3.5-flash-lite")


def ask(key, model):
    """(status, what Google said) for one tiny question."""
    req = urllib.request.Request(
        f"https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent",
        data=json.dumps({"contents": [{"parts": [{"text": "Calories in one apple? Answer with a number."}]}]}).encode(),
        headers={"Content-Type": "application/json", "x-goog-api-key": key}, method="POST")
    try:
        with urllib.request.urlopen(req, timeout=40) as resp:
            return resp.status, "ok"
    except urllib.error.HTTPError as err:
        try:
            said = json.loads(err.read())["error"]["message"]
        except Exception:
            said = err.reason
        return err.code, str(said).replace(key, "***")[:300]
    except OSError as err:
        return 0, str(err)[:200]


def seal(value, project=PROJECT):
    nonce = os.urandom(12)
    return base64.b64encode(nonce + AESGCM(hashlib.sha256(project.encode()).digest())
                            .encrypt(nonce, value.encode(), None)).decode()


def unseal(value, project=PROJECT):
    raw = base64.b64decode(value)
    return AESGCM(hashlib.sha256(project.encode()).digest()).decrypt(raw[:12], raw[12:], None).decode()


def main():
    key = os.environ.get(NAME, "").strip()
    if not key:
        sys.exit(f"::error::{NAME} is missing from the build service's secrets")
    answered = False
    for model in MODELS:
        for wait in (5, 15, 30, 0):
            status, said = ask(key, model)
            if status not in (0, 500, 503) or not wait:
                break
            time.sleep(wait)
        print(f"{model}: {status} {said}", flush=True)
        # Google being busy or slow is not the key's fault. Anything else would leave the app offline.
        if status not in (0, 200, 500, 503):
            sys.exit(f"::error::Gemini refused the key for {model} ({status}): {said}")
        answered = answered or status == 200
    if not answered:
        sys.exit("::error::Neither model answered, so the key could not be tried. Run this again later")
    with open(PLIST, "rb") as fh:
        keys = plistlib.load(fh)
    keys[NAME] = seal(key)
    assert unseal(keys[NAME]) == key
    with open(PLIST, "wb") as fh:
        plistlib.dump(keys, fh)
    print("The key works and is in this build")


if __name__ == "__main__":
    main()
