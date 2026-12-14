#!/usr/bin/env python3
"""designmd.py -- DIR: writes DIR/docs/7-branding/DESIGN.md from the company's tokens: the skeleton the products
copy once with brand-copy, then edit by hand. For now the writer is not written yet: every refusal of the design-md
task lands here, and a fully valid company is refused, naming the missing writer. Stdlib-only: it runs on any
python3."""
import json
import os
import sys

TOKENS = os.path.join("docs", "7-branding", "identity", "tokens.json")
README = "README.md"
DESIGN = os.path.join("docs", "7-branding", "DESIGN.md")


def refuse(path, what):
    print(f"{path}: {what}", file=sys.stderr)
    return 2


def main(argv):
    if len(argv) != 1:
        return refuse("usage", "brand.sh design-md DIR")
    company = os.path.abspath(argv[0])
    if not os.path.isdir(company):
        return refuse(argv[0], "is not a folder")
    tokens_path = os.path.join(company, TOKENS)
    if not os.path.isfile(tokens_path):
        return refuse(TOKENS, "missing; not a company")
    try:
        with open(tokens_path, encoding="utf-8") as fh:
            tokens = json.load(fh)
    except ValueError:
        return refuse(TOKENS, "not valid JSON")
    if not isinstance(tokens, dict):
        return refuse(TOKENS, "not an object")
    readme_path = os.path.join(company, README)
    if not os.path.isfile(readme_path):
        return refuse(README, "missing")
    with open(readme_path, encoding="utf-8") as fh:
        first = fh.readline()
    if not first.startswith("# "):
        return refuse(README, "no title")
    if os.path.exists(os.path.join(company, DESIGN)):
        return refuse(DESIGN, "exists; it is written once, then edited by hand")
    return refuse(TOKENS, "design-md is not written yet")


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
