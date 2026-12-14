#!/usr/bin/env python3
"""adopt.py -- DIR: a brand Asgard did not create is adopted into a folder: the company checks are copied in (and
nothing else), and the folder's own tokens.json is validated and named for what it still lacks. Adopt never writes
the tokens: the brand is the folder's own. A folder whose checks are stale gets the current ones."""
import json
import os
import shutil
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
TEMPLATE = os.path.join(ROOT, "templates", "company", "core")
TOKENS = os.path.join("docs", "7-branding", "identity", "tokens.json")
CHECKS = os.path.join(".ouroboric", "checks")


def refuse(message):
    print(f"brand.sh adopt: {message}", file=sys.stderr)
    return 2


def main(argv):
    if len(argv) != 1:
        return refuse("usage: brand.sh adopt DIR")
    company = os.path.abspath(argv[0])
    if not os.path.isdir(company):
        return refuse(f"{argv[0]} is not a folder")
    tokens_path = os.path.join(company, TOKENS)
    if not os.path.isfile(tokens_path):
        return refuse(f"{argv[0]} has no {TOKENS}: a brand is adopted into a folder that holds one")
    try:
        with open(tokens_path, encoding="utf-8") as fh:
            tokens = json.load(fh)
    except ValueError:
        return refuse(f"{argv[0]}'s {TOKENS} is not valid JSON")
    if not isinstance(tokens, dict):
        return refuse(f"{argv[0]}'s {TOKENS} is not a token object")
    checks_src = os.path.join(TEMPLATE, CHECKS)
    checks_dst = os.path.join(company, CHECKS)
    os.makedirs(checks_dst, exist_ok=True)
    added = updated = current = 0
    for name in sorted(os.listdir(checks_src)):
        src = os.path.join(checks_src, name)
        if not os.path.isfile(src):
            continue
        dst = os.path.join(checks_dst, name)
        if os.path.isfile(dst):
            with open(src, "rb") as a, open(dst, "rb") as b:
                if a.read() == b.read():
                    current += 1
                    continue
            updated += 1
        else:
            added += 1
        shutil.copy2(src, dst)
    print(f"{argv[0]}: the checks are in place — {added} added, {updated} updated, {current} current")
    missing = []
    if tokens.get("icons") is None:
        missing.append("no icon set is chosen (tokens.json: icons is null)")
    fonts = (tokens.get("type") or {}).get("fonts") or {}
    nameless = sorted(role for role, spec in fonts.items() if not (isinstance(spec, dict) and spec.get("family")))
    if nameless:
        missing.append("no font family chosen for " + ", ".join(nameless))
    light = tokens.get("light")
    if not isinstance(light, dict) or not light or any(v is None for v in light.values()):
        missing.append("the palette is not filled in (tokens.json: light holds nulls)")
    for line in missing:
        print(f"  still missing: {line}")
    print("next: fill the tokens in, then the pages open: brand.sh icons-page DIR, brand.sh playground DIR")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
