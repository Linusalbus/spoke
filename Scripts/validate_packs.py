#!/usr/bin/env python3
"""Checks every packs/*/pack.json (or the paths given): required fields, one action per button, icons that exist.
Used by CI and by pack authors:  python3 Scripts/validate_packs.py [packs/mypack ...]"""
import json, sys, pathlib, re

ACTIONS = ["app", "open", "keys", "shell", "applescript", "items"]
KEYS = {"name", "subtitle", "icon", "color", "tile", "app", "open", "keys", "shell", "applescript", "items"}
errors = []

def err(pack, where, msg): errors.append(f"{pack}: {where}: {msg}")

def check_item(pack, d, it, where):
    if not isinstance(it, dict) or not isinstance(it.get("name"), str) or not it["name"].strip():
        return err(pack, where, "button needs a name")
    where = f"{where} > {it['name']}"
    for k in it:
        if k not in KEYS: err(pack, where, f"unknown field '{k}'")
    if it.get("color") and not re.fullmatch(r"#[0-9A-Fa-f]{6}", it["color"]): err(pack, where, "color must be #RRGGBB")
    if it.get("tile") not in (None, "light", "full", "none"): err(pack, where, "tile must be light, full or none")
    have = [a for a in ACTIONS if a in it and not (a == "app" and "open" in it)]
    if len(have) != 1: err(pack, where, f"needs exactly one action, found {have or 'none'} (app + open together count as one)")
    icons = it.get("icon", [])
    for ic in ([icons] if isinstance(icons, str) else icons):
        if ic.startswith("img:"):
            p = (d / ic[4:]).resolve()
            if d.resolve() not in p.parents: err(pack, where, f"icon {ic} leaves the pack folder")
            elif not p.exists() and "sf:" not in " ".join(icons) and "emoji:" not in " ".join(icons):
                err(pack, where, f"icon {ic} is missing and there is no fallback")
        elif not re.match(r"(sf|emoji|app):", ic): err(pack, where, f"unknown icon kind '{ic}'")
    for i, sub in enumerate(it.get("items") or []): check_item(pack, d, sub, where)

def check_pack(d):
    f = d / "pack.json"
    try: data = json.loads(f.read_text())
    except Exception as e: return err(d.name, "pack.json", f"not valid JSON: {e}")
    for k in ("id", "name", "wheels"):
        if k not in data: err(d.name, "pack.json", f"missing '{k}'")
    if not re.fullmatch(r"[a-z0-9][a-z0-9-]*", str(data.get("id", ""))): err(d.name, "id", "use lowercase letters, digits and dashes")
    for w in data.get("wheels", []):
        n = len(w.get("items", []))
        if not 2 <= n <= 12: err(d.name, f"wheel {w.get('id')}", f"has {n} buttons, wheels need 2 to 12")
        for it in w.get("items", []): check_item(d.name, d, it, f"wheel {w.get('id')}")
    if any("shell" in json.dumps(w) or "applescript" in json.dumps(w) for w in data.get("wheels", [])):
        print(f"note: {d.name} runs code (shell/applescript); users are asked before anything runs.")

root = pathlib.Path(__file__).resolve().parent.parent / "packs"
targets = [pathlib.Path(a) for a in sys.argv[1:]] or sorted(p for p in root.iterdir() if p.is_dir())
for t in targets: check_pack(t)
for e in errors: print("ERROR", e)
print(f"checked {len(targets)} pack(s): {'OK' if not errors else str(len(errors)) + ' problem(s)'}")
sys.exit(1 if errors else 0)
