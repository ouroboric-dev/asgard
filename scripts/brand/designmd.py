#!/usr/bin/env python3
"""designmd.py -- DIR: writes DIR/docs/7-branding/DESIGN.md from the company's tokens and its README: the skeleton
the products copy once with brand-copy, then edit by hand. It validates the tokens first, and while a single
finding stands, nothing is written; every finding is refused on its own line. The front matter carries the name and
description from the root README and the four groups brand-copy reads (colors, typography, rounded, spacing); the
sizes and leading come from the flat type scale, and each role's weight is the one chosen for it, never an entry of
its shipped weights. Stdlib-only: it runs on any python3."""
import json
import math
import os
import sys

TOKENS = os.path.join("docs", "7-branding", "identity", "tokens.json")
README = "README.md"
DESIGN = os.path.join("docs", "7-branding", "DESIGN.md")
COLOURS = ("bg", "surface", "border", "text", "muted", "accent", "accent-text", "on-accent", "ok", "warn", "crit")
CORE_ROLES = ("wordmark", "display", "heading", "body", "ui", "mono")
OPTIONAL_ROLES = ("dropcap", "ornament")
ROLES = CORE_ROLES
SCALE_FOR = {"wordmark": ("display", "display"), "display": ("display", "display"), "heading": ("h2", "heading"),
             "body": ("body", "body"), "ui": ("small", "body"), "mono": ("small", "body"),
             "dropcap": ("display", "display"), "ornament": ("display", "display")}
RADIUS = ("sm", "md", "lg", "button")
ELEVATION = ("card", "overlay")
SIZES = ("small", "body", "h2", "display", "display-xl")
LEADING = ("body", "heading", "display")


def refuse(path, what):
    print(f"{path}: {what}", file=sys.stderr)
    return 2


def n(value):
    return f"{value:g}"


def step(findings, group, where, key):
    """One finding for a step of a map that must be present: the group itself, or one of its keys."""
    if not isinstance(group, dict) or key not in group:
        findings.append(f"{TOKENS}: {where}.{key} is missing")
    elif group[key] is None:
        findings.append(f"{TOKENS}: {where}.{key} is null")


def group(findings, doc, key, where):
    """One finding for a group the writer steps into: missing, null, or a value that is not an object. Returns the
    object when it stands, so its keys are stepped; otherwise None."""
    if key not in doc:
        findings.append(f"{TOKENS}: {where} is missing")
    elif doc[key] is None:
        findings.append(f"{TOKENS}: {where} is null")
    elif not isinstance(doc[key], dict):
        findings.append(f"{TOKENS}: {where} is not an object")
    else:
        return doc[key]


def num(findings, where, value):
    """One finding for a value the writer prints through n(): a finite int or float; a bool is not a number, and
    neither is an int too large for a float, where math.isfinite would overflow."""
    if isinstance(value, bool) or not isinstance(value, (int, float)):
        findings.append(f"{TOKENS}: {where} is not a number")
        return
    try:
        finite = math.isfinite(value)
    except OverflowError:
        finite = False
    if not finite:
        findings.append(f"{TOKENS}: {where} is not a number")


def findings_for(tokens):
    findings = []
    for key in ("languages", "accepted"):
        if key not in tokens:
            findings.append(f"{TOKENS}: {key} is missing")
        elif tokens[key] is None:
            findings.append(f"{TOKENS}: {key} is null")
        elif not isinstance(tokens[key], list):
            findings.append(f"{TOKENS}: {key} is not a list")
    for mode in ("light", "dark"):
        mode_group = group(findings, tokens, mode, mode)
        if mode_group is not None:
            for key in COLOURS:
                step(findings, mode_group, mode, key)
    type_ = tokens.get("type")
    if not isinstance(type_, dict):
        findings.append(f"{TOKENS}: type is missing")
    else:
        fonts = group(findings, type_, "fonts", "type.fonts")
        if fonts is not None:
            for role in CORE_ROLES:
                role_font = fonts.get(role)
                for field in ("family", "fallback", "weight"):
                    step(findings, role_font, f"type.fonts.{role}", field)
                if isinstance(role_font, dict) and role_font.get("weight") is not None:
                    num(findings, f"type.fonts.{role}.weight", role_font["weight"])
            for role in OPTIONAL_ROLES:  # optional: stepped only where the brand uses the role
                role_font = fonts.get(role)
                if isinstance(role_font, dict) and role_font.get("family"):
                    for field in ("family", "fallback", "weight"):
                        step(findings, role_font, f"type.fonts.{role}", field)
                    if role_font.get("weight") is not None:
                        num(findings, f"type.fonts.{role}.weight", role_font["weight"])
        scale = type_.get("scale")
        if not isinstance(scale, dict):
            findings.append(f"{TOKENS}: type.scale is missing")
        elif "sizes" not in scale and any(isinstance(value, dict) and "size" in value for value in scale.values()):
            # a flat scale with extra steps beside it (a display-xl) is still the flat shape: the extras pass
            # through in tokens.json and design-md reads only the flat keys
            findings.append(f"{TOKENS}: type.scale has the per-role shape; design-md reads the flat scale")
        else:
            for name, keys in (("sizes", SIZES), ("lineHeight", LEADING)):
                subgroup = scale.get(name)
                if not isinstance(subgroup, dict):
                    findings.append(f"{TOKENS}: type.scale.{name} is missing")
                    continue
                for key in keys:
                    step(findings, subgroup, f"type.scale.{name}", key)
                    if key in subgroup and subgroup[key] is not None:
                        num(findings, f"type.scale.{name}.{key}", subgroup[key])
    space = tokens.get("space")
    if space is None:
        findings.append(f"{TOKENS}: space is null" if "space" in tokens else f"{TOKENS}: space is missing")
    elif not isinstance(space, list):
        findings.append(f"{TOKENS}: space is not a list")
    elif not space:
        findings.append(f"{TOKENS}: space is empty")
    else:
        for index, value in enumerate(space):
            num(findings, f"space[{index}]", value)
    radius = tokens.get("radius")
    if not isinstance(radius, dict):
        findings.append(f"{TOKENS}: radius is missing")
    else:
        for key in RADIUS:
            step(findings, radius, "radius", key)
            if key in radius and radius[key] is not None:
                num(findings, f"radius.{key}", radius[key])
    elevation = group(findings, tokens, "elevation", "elevation")
    if elevation is not None:
        for key in ELEVATION:
            step(findings, elevation, "elevation", key)
    return findings


def readme_lines(company):
    with open(os.path.join(company, README), encoding="utf-8") as fh:
        lines = fh.read().splitlines()
    name = lines[0][2:].strip()
    prose = next((line for line in lines[1:] if line.strip() and not line.startswith("#")), None)
    return name, prose


def document(tokens, name, description):
    sizes = tokens["type"]["scale"]["sizes"]
    leading = tokens["type"]["scale"]["lineHeight"]
    fonts = tokens["type"]["fonts"]
    roles = list(CORE_ROLES) + [r for r in OPTIONAL_ROLES if (fonts.get(r) or {}).get("family")]
    lines = ["---", f"name: {json.dumps(name)}", f"description: {json.dumps(description)}", "colors:"]
    for mode in ("light", "dark"):
        lines.append(f"  {mode}:")
        for key in COLOURS:
            lines.append(f"    {key}: {json.dumps(tokens[mode][key])}")
    lines.append("typography:")
    for role in roles:
        size_key, lead_key = SCALE_FOR[role]
        lines.append(f"  {role}:")
        lines.append(f"    family: {json.dumps(fonts[role]['family'])}")
        lines.append(f"    fallback: {json.dumps(fonts[role]['fallback'])}")
        lines.append(f"    size: {n(sizes[size_key])}")
        lines.append(f"    weight: {n(fonts[role]['weight'])}")
        lines.append(f"    leading: {n(leading[lead_key])}")
    lines.append("rounded:")
    for key in RADIUS:
        lines.append(f"  {key}: {n(tokens['radius'][key])}")
    lines.append("spacing:")
    for value in tokens["space"]:
        lines.append(f"  - {n(value)}")
    lines.append("---")
    lines += ["", "## Overview", ""]
    lines += ["This is the skeleton Asgard writes from the company's brand tokens. The products copy it once with",
              "brand-copy, then edit it by hand: the values in the front matter are the tokens' own, and the prose",
              "below is a starting point, not the finished story.", ""]
    lines += ["## Colors", "", "| Name | Light | Dark |", "| --- | --- | --- |"]
    for key in COLOURS:
        lines.append(f"| {key} | {tokens['light'][key]} | {tokens['dark'][key]} |")
    lines += ["", "### Named Rules", ""]
    lines += ["## Typography", "", "| Role | Family | Fallback | Size | Weight | Leading |",
              "| --- | --- | --- | --- | --- | --- |"]
    for role in roles:
        size_key, lead_key = SCALE_FOR[role]
        lines.append(f"| {role} | {fonts[role]['family']} | {fonts[role]['fallback']} | {n(sizes[size_key])} | "
                     f"{n(fonts[role]['weight'])} | {n(leading[lead_key])} |")
    lines += ["", "### Named Rules", ""]
    lines += ["## Layout", "", f"The spacing steps are {', '.join(n(v) for v in tokens['space'])}.", "",
              "### Named Rules", ""]
    lines += ["## Elevation & Depth", ""]
    for key in ELEVATION:
        lines.append(f"- {key}: `{tokens['elevation'][key]}`")
    lines += ["", "### Named Rules", ""]
    lines += ["## Shapes", "", "| Step | Radius |", "| --- | --- |"]
    for key in RADIUS:
        lines.append(f"| {key} | {n(tokens['radius'][key])}px |")
    lines += ["", "### Named Rules", ""]
    lines += ["## Do's and Don'ts", "",
              "The products write the real do's and don'ts by hand after the copy; this is the placeholder.", ""]
    return "\n".join(lines)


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
    name, description = readme_lines(company)
    if description is None:
        return refuse(README, "no description line under the title")
    findings = findings_for(tokens)
    if findings:
        for line in findings:
            print(line, file=sys.stderr)
        return 2
    with open(os.path.join(company, DESIGN), "w", encoding="utf-8") as fh:
        fh.write(document(tokens, name, description))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
