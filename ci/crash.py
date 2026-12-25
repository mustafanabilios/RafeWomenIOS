#!/usr/bin/env python3
"""Says why Rafe stopped: the newest crash report, in twenty lines."""
import json, pathlib, sys

seen_file = pathlib.Path(sys.argv[1])
seen = set(seen_file.read_text().split("\n")) if seen_file.exists() else set()
folder = pathlib.Path.home() / "Library/Logs/DiagnosticReports"
reports = sorted(folder.glob("RafeWomen*.ips"), key=lambda p: p.stat().st_mtime)
new = [p for p in reports if p.name not in seen]
seen_file.write_text("\n".join(p.name for p in reports))
if not new:
    sys.exit(0)
print(f"  RAFE STOPPED: {len(new)} new crash report(s)")
try:
    body = json.loads(new[-1].read_text().split("\n", 1)[1])
    print("  exception:", body.get("exception"), "termination:", body.get("termination", {}).get("indicator"))
    for where, notes in (body.get("asi") or {}).items():
        for note in notes:
            print(f"  {where}: {note[:600]}")
    thread = body["threads"][body.get("faultingThread", 0)]
    images = body.get("usedImages", [])
    for frame in thread["frames"][:22]:
        image = images[frame["imageIndex"]].get("name", "?") if frame.get("imageIndex") is not None else "?"
        place = f" {frame['sourceFile']}:{frame.get('sourceLine')}" if frame.get("sourceFile") else ""
        print(f"    {image}  {frame.get('symbol', '?')[:150]}{place}")
except Exception as problem:
    print("  could not read it:", problem)
