#!/usr/bin/env python3
"""Installs the App Store provisioning profiles that match the certificate in the keychain.

    python3 release/signing_profiles.py

Only for the GitHub build (.github/workflows/rafe-testflight.yml); Codemagic keeps
its own. For the app and its widget it takes a valid App Store profile that holds
this certificate, and makes one when there is none. It never deletes or changes a
profile, a certificate or a bundle ID. Needs CERT_SERIAL and the
APP_STORE_CONNECT_* variables that asc_release.py reads.
"""
import base64
import os
import plistlib
import re
import sys

from asc_release import Api

BUNDLES = ("com.mustafanabil.rafe", "com.mustafanabil.rafe.rafewidget")
FOLDERS = ("~/Library/MobileDevice/Provisioning Profiles",
           "~/Library/Developer/Xcode/UserData/Provisioning Profiles")


def plain(serial):
    return (serial or "").lower().replace(":", "").lstrip("0")


def uuid_of(content):
    """The profile is a signed envelope around a property list."""
    found = re.search(rb"<\?xml.*?</plist>", content, re.S)
    return plistlib.loads(found.group(0))["UUID"]


def find_or_make(api, identifier, certificate):
    bundle = next((b for b in api.get_all(f"/bundleIds?filter[identifier]={identifier}&limit=200")
                   if b["attributes"]["identifier"] == identifier), None)
    if not bundle:
        sys.exit(f"::error::{identifier} is not registered with Apple")
    good = []
    for p in api.get_all(f"/bundleIds/{bundle['id']}/profiles?limit=200"):
        a = p["attributes"]
        if a.get("profileType") != "IOS_APP_STORE" or a.get("profileState") != "ACTIVE":
            continue
        holds = api.get_all(f"/profiles/{p['id']}/certificates?limit=200")
        if any(c["id"] == certificate["id"] for c in holds):
            good.append(p)
    if good:
        best = max(good, key=lambda p: p["attributes"].get("expirationDate") or "")
        return best, "found"
    made = api.call("POST", "/profiles", {"data": {
        "type": "profiles",
        "attributes": {"name": f"Rafe GitHub {identifier.rsplit('.', 1)[-1]}", "profileType": "IOS_APP_STORE"},
        "relationships": {
            "bundleId": {"data": {"type": "bundleIds", "id": bundle["id"]}},
            "certificates": {"data": [{"type": "certificates", "id": certificate["id"]}]}}}})
    return made["data"], "made"


def main():
    api = Api()
    wanted = plain(os.environ.get("CERT_SERIAL"))
    certificate = next((c for c in api.get_all("/certificates?limit=200")
                        if wanted and plain(c["attributes"].get("serialNumber")) == wanted), None)
    if not certificate:
        sys.exit("::error::The certificate in DIST_P12_B64 is not one of this Apple team's certificates "
                 "(another team's, or revoked)")
    for identifier in BUNDLES:
        profile, how = find_or_make(api, identifier, certificate)
        content = base64.b64decode(profile["attributes"]["profileContent"])
        for folder in FOLDERS:
            folder = os.path.expanduser(folder)
            os.makedirs(folder, exist_ok=True)
            with open(os.path.join(folder, uuid_of(content) + ".mobileprovision"), "wb") as fh:
                fh.write(content)
        print(f"{identifier}: {how} profile “{profile['attributes']['name']}”", flush=True)


if __name__ == "__main__":
    main()
