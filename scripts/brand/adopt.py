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
    # Validate the shapes adopt reads before anything is copied: a refusal never leaves the folder half-adopted.
    typ = tokens.get("type")
    if typ is not None and not isinstance(typ, dict):
        return refuse(f"{argv[0]}'s {TOKENS} holds a type that is not an object: {typ!r}")
    fonts = typ.get("fonts") if typ else None
    if fonts is not None and not isinstance(fonts, dict):
        return refuse(f"{argv[0]}'s {TOKENS} holds a type.fonts that is not an object: {fonts!r}")
    checks_src = os.path.join(TEMPLATE, CHECKS)
    checks_dst = os.path.join(company, CHECKS)
    os.makedirs(checks_dst, exist_ok=True)
    added = updated = current = 0
    updated_names = []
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
            updated_names.append(name)
        else:
            added += 1
        shutil.copy2(src, dst)
    print(f"{argv[0]}: the checks are in place — {added} added, {updated} updated, {current} current"
          + (f"; updated: {', '.join(updated_names)}" if updated_names else ""))
    print("  note: brand.py runs anywhere; run.sh, names-check.sh and docs-check.py need a git checkout,"
          " and run.sh also needs .pre-commit-config.yaml, .markdownlint.yaml, .yamllint.yaml and .ouroboric/mkdocs.yml")
    missing = []
    if tokens.get("icons") is None:
        missing.append("no icon set is chosen (tokens.json: icons is null)")
    nameless = sorted(role for role, spec in (fonts or {}).items() if not (isinstance(spec, dict) and spec.get("family")))
    if nameless:
        missing.append("no font family chosen for " + ", ".join(nameless))
    scale = typ.get("scale") if typ else None
    # only a scale with no flat shape is the per-role shape; step records preserved beside a flat scale are fine
    if isinstance(scale, dict) and "sizes" not in scale and any(isinstance(v, dict) and "size" in v for v in scale.values()):
        missing.append("the type scale is in the per-role shape; the checks read the flat shape "
                       "(type.scale.base, type.scale.ratio, type.scale.minimum, type.scale.sizes, type.scale.lineHeight)")
    light = tokens.get("light")
    if not isinstance(light, dict) or not light or any(v is None for v in light.values()):
        missing.append("the palette is not filled in (tokens.json: light holds nulls)")
    for line in missing:
        print(f"  still missing: {line}")
    print("next: fill the tokens in, then the pages open: brand.sh icons-page DIR, brand.sh playground DIR")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
