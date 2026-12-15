"""Copy an open icon set into the company (brand tools spec §3.2, §5.10).

    iconfetch.py fetch DIR SET    the minimum list of a catalogue set, from its pinned release, with its licence file
    iconfetch.py add DIR ROLE [NAME]
                                  one more icon of the company's set, from the same pinned release, filed under ROLE

`fetch` reads the set's release archive (refused, and the download removed, when its SHA-256 differs from the pin),
cleans each icon to take the text colour, and writes them as identity/icons/<name>.svg, named as the minimum list names
them, with the licence file as LICENSE. The style is the one the founder saved on the icons page for this set, else
`components.icons` when the set has it, else outline. It then writes the set into tokens.json's `icons` and sets
`components.icons` to the style: the known `icons` keys are updated in place rather than replacing the entry, so
keys a person added inside `icons` survive, and tokens.json is written back at the file's own indentation (B-469).
Icons added earlier with `add` are kept when the new set has them. Nothing is written
until every icon has been read. A paid or own set is copied in by a person: the tools fetch only the catalogue's sets.

`add` files its icon under the role the founder gives, reading the set's own name for that role (the third argument
when the set's name differs from the role, else the role resolved through the set's `names` map), and records
role → that name in `roles.json` beside the files (B-468). A product therefore names the role however the set calls
the drawing, and a later fetch keeps an added icon by that role: through the new set's names map when it has the
role, else by the name recorded beside the files, else it is dropped.
Exit 0 done, 2 refused.
"""
import json
import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import choicepage  # noqa: E402
import icons  # noqa: E402

IDENTITY = "docs/7-branding/identity"
FOLDER = "icons"
ROLES = "roles.json"
KEEP = ("README.md",)


def tokens_path(company):
    return os.path.join(company, IDENTITY, "tokens.json")


def load_tokens(company):
    try:
        with open(tokens_path(company), encoding="utf-8") as fh:
            return json.load(fh)
    except (OSError, ValueError) as e:
        raise icons.Refused(f"cannot read {IDENTITY}/tokens.json ({e})")


def file_indent(company):
    """The indentation tokens.json was written at: the first nested line's leading whitespace (spaces or a tab), else 2."""
    try:
        with open(tokens_path(company), encoding="utf-8") as fh:
            lines = fh.read().splitlines()
    except OSError:
        return 2
    for line in lines:
        if line.strip() and not line.startswith("{"):
            stripped = line.lstrip(" \t")
            return line[:len(line) - len(stripped)] or 2
    return 2


def write_tokens(company, tokens, indent=2):
    with open(tokens_path(company), "w", encoding="utf-8") as fh:
        json.dump(tokens, fh, indent=indent, ensure_ascii=False)
        fh.write("\n")


def licence_text(entry, arc):
    lic = entry["licence"]
    data = icons.get(lic["url"], 1024 * 1024) if lic.get("url") else arc.read(lic["file"], 1024 * 1024)
    if icons.sha256(data) != lic["sha256"]:
        raise icons.Refused(f"{entry['name']}: its licence file does not match its pinned SHA-256: refused")
    return data


def style_for(company, entry, tokens, wanted=None):
    if wanted:
        if wanted not in entry["styles"]:
            raise icons.Refused(f"{entry['name']} has no {wanted} style: it has {', '.join(sorted(entry['styles']))}")
        return wanted
    saved = (choicepage.saved_choice(company, "icons") or {}).get("result") or {}
    if saved.get("set") == entry["id"] and saved.get("style") in entry["styles"]:
        return saved["style"]
    chosen = (tokens.get("components") or {}).get("icons") if isinstance(tokens.get("components"), dict) else None
    if chosen in entry["styles"]:
        return chosen
    return "outline" if "outline" in entry["styles"] else sorted(entry["styles"])[0]


def write_icons(folder, files, replace):
    """Write the icons and the licence; with `replace`, first remove the icons and licence files of the set before."""
    os.makedirs(folder, exist_ok=True)
    if replace:
        for n in os.listdir(folder):
            if n in KEEP:
                continue
            if n.endswith(".svg") or n.upper().startswith(("LICENSE", "LICENCE", "NOTICE")):
                os.remove(os.path.join(folder, n))
    for n, data in files.items():
        with open(os.path.join(folder, n), "wb") as fh:
            fh.write(data)


def load_roles(folder):
    """The role map beside the files: each added role → the set's own name it was added under (B-468)."""
    path = os.path.join(folder, ROLES)
    if not os.path.isfile(path):
        return {}
    try:
        with open(path, encoding="utf-8") as fh:
            roles = json.load(fh)
    except (OSError, ValueError) as e:
        raise icons.Refused(f"cannot read {FOLDER}/{ROLES} ({e})")
    if not isinstance(roles, dict) or not all(isinstance(k, str) and isinstance(v, str) for k, v in roles.items()):
        raise icons.Refused(f"{FOLDER}/{ROLES} is not a role map (each role to its set's own name): refused")
    return roles


def write_roles(folder, roles):
    path = os.path.join(folder, ROLES)
    if not roles:
        if os.path.isfile(path):
            os.remove(path)
        return
    with open(path, "w", encoding="utf-8") as fh:
        json.dump(roles, fh, indent=2, sort_keys=True)
        fh.write("\n")


def archive_name(pattern, member):
    """The set's own name inside an archive member path of a style's pattern."""
    head, tail = pattern.split("{name}", 1)
    return member[len(head):-len(tail)] if tail else member[len(head):]


def fetch(company, set_id, style=None):
    """Copy the set; `style` (the playground's apply) overrides the saved choice."""
    cat = icons.catalogue()
    entry = icons.find(cat, set_id)
    tokens = load_tokens(company)
    style = style_for(company, entry, tokens, style)
    folder = os.path.join(company, IDENTITY, FOLDER)
    current = tokens.get("icons") if isinstance(tokens.get("icons"), dict) else {}
    extra = []
    if os.path.isdir(folder):
        extra = sorted(n[:-4] for n in os.listdir(folder) if n.endswith(".svg") and n[:-4] not in cat["minimum"])
    arc = icons.Archive(icons.archive(entry["archive"]["url"], entry["archive"]["sha256"], entry["name"]))
    roles = load_roles(folder)
    files, dropped, kept = {}, [], {}
    for n in cat["minimum"]:
        files[f"{n}.svg"] = icons.clean(arc.read(icons.member(entry, style, n))).encode()
    pattern = icons.pattern(entry, style)
    for n in extra:
        candidates = [icons.member(entry, style, n)]
        if roles.get(n):
            named = pattern.replace("{name}", roles[n])
            if named not in candidates:
                candidates.append(named)
        for m in candidates:
            if arc.has(m):
                files[f"{n}.svg"] = icons.clean(arc.read(m)).encode()
                kept[n] = archive_name(pattern, m)
                break
        else:
            dropped.append(n)
    files["LICENSE"] = licence_text(entry, arc)
    write_icons(folder, files, replace=True)
    write_roles(folder, kept)
    known = {"set": entry["id"], "path": "open", "version": entry["version"], "style": style, "files": FOLDER,
             "licence": entry["licence"]["spdx"], "source": entry["source"]}
    tokens["icons"] = {**current, **known}
    tokens.setdefault("components", {})["icons"] = style
    write_tokens(company, tokens, file_indent(company))
    print(f"{entry['name']} {entry['version']}, {style}: {len(files) - 1} icons and the licence ({entry['licence']['spdx']}) "
          f"are in {IDENTITY}/{FOLDER}/; tokens.json names the set"
          + (f" (it replaced {current.get('set')})" if current.get("set") and current.get("set") != entry["id"] else ""))
    if dropped:
        print(f"not in {entry['name']}, so left out: {', '.join(dropped)}")
    return 0


def add(company, role, set_name=None):
    if not icons.NAME.match(role):
        raise icons.Refused(f"{role!r} is not an icon name: lower-case letters, digits, - and _")
    if set_name is not None and not icons.NAME.match(set_name):
        raise icons.Refused(f"{set_name!r} is not an icon name: lower-case letters, digits, - and _")
    tokens = load_tokens(company)
    spec = tokens.get("icons") if isinstance(tokens.get("icons"), dict) else None
    if not spec:
        raise icons.Refused("the company has no icon set yet: choose one (brand.sh icons-page), then brand.sh icons-fetch DIR SET")
    if spec.get("path") != "open":
        raise icons.Refused(f"the company's set is {spec.get('path')}: the tools add only to a set of the catalogue; "
                            "a person copies the icon in, from the same collection")
    cat = icons.catalogue()
    entry = icons.find(cat, spec.get("set"))
    if entry["version"] != spec.get("version"):
        raise icons.Refused(f"the company has {entry['name']} {spec.get('version')}, the catalogue pins {entry['version']}: "
                            f"an icon must come from the release the others came from. Run brand.sh icons-fetch DIR "
                            f"{entry['id']} to move the whole set, then add the icon")
    style = spec.get("style")
    if style not in entry["styles"]:
        raise icons.Refused(f"{entry['name']} has no {style} style")
    folder = os.path.join(company, IDENTITY, spec.get("files") or FOLDER)
    roles = load_roles(folder)
    arc = icons.Archive(icons.archive(entry["archive"]["url"], entry["archive"]["sha256"], entry["name"]))
    if set_name is None:
        set_name = (entry.get("names") or {}).get(role, role)
        m = icons.member(entry, style, role)
    else:
        m = icons.pattern(entry, style).replace("{name}", set_name)
    if not arc.has(m):
        raise icons.Refused(f"{entry['name']} {entry['version']} has no {style} icon {set_name}")
    roles[role] = set_name
    write_icons(folder, {f"{role}.svg": icons.clean(arc.read(m)).encode()}, replace=False)
    write_roles(folder, roles)
    print(f"{set_name} is added from {entry['name']} {entry['version']}, {style}, as {role}: "
          f"{IDENTITY}/{spec.get('files') or FOLDER}/{role}.svg")
    return 0


def main(argv):
    if argv[0] not in ("fetch", "add") or (argv[0] == "fetch" and len(argv) != 3) or (argv[0] == "add" and len(argv) not in (3, 4)):
        print("usage: brand.sh icons-fetch DIR SET | icons-add DIR ROLE [NAME]", file=sys.stderr)
        return 2
    command, company, arg = argv[0], argv[1], argv[2]
    if not os.path.isfile(tokens_path(company)):
        print(f"brand.sh icons-{command}: {company} is not a company folder: no {IDENTITY}/tokens.json", file=sys.stderr)
        return 2
    try:
        return fetch(company, arg) if command == "fetch" else add(company, arg, argv[3] if len(argv) > 3 else None)
    except icons.Refused as e:
        print(f"brand.sh icons-{command}: {e}", file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
