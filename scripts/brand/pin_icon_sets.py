"""Pin the curated icon sets: turn icon-sets-source.json into icon-sets.json (a maintainer's tool, not the agent's).

    pin_icon_sets.py SOURCE OUT

Fetches each set's release archive (https, or file:// for a local one) and records its SHA-256 and size; a source that
gives a set's `sha256` (the hash of the archive its reviewer read) refuses an archive that differs. Every fact is read
from the archive, never from a package's metadata, which can lag behind a licence change: the licence file's text (in
the archive, `licence_file`, or pinned beside it, `licence_url`) must be the licence the set claims, and must not limit
use; every style must hold every icon of the minimum list, and each icon must be a clean SVG drawing. A set that fails
is refused, named and left out. Prints a review table (group, tier, licence read, version, styles, icons, grid, size).
The minimum list and the licence knowledge are the company check's (brand.py), so the catalogue and the check agree.
Exit 0 when every set is pinned, 1 when one was refused (the others are written), 2 when the source cannot be read.
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "..", "..", "templates", "company", "core", ".ouroboric", "checks"))
sys.dont_write_bytecode = True
import brand  # noqa: E402
import icons  # noqa: E402

KEYS = ("id", "name", "group", "tier", "version", "source", "note", "names")


def pin(entry, taste):
    """The catalogue entry of one source set, and its review row. Raises icons.Refused."""
    name = entry.get("name", entry.get("id"))
    data = icons.get(entry["archive"])
    digest = icons.sha256(data)
    if entry.get("sha256") and entry["sha256"] != digest:
        raise icons.Refused(f"the archive's SHA-256 is {digest}, not the {entry['sha256']} its source pins")
    tmp = os.path.join(os.environ.get("TMPDIR", "/tmp"), f"pin-icons-{digest[:16]}.archive")
    with open(tmp, "wb") as fh:
        fh.write(data)
    try:
        arc = icons.Archive(tmp)
        if entry.get("licence_url"):
            licence = icons.get(entry["licence_url"], 1024 * 1024)
            where = {"url": entry["licence_url"]}
        else:
            licence = arc.read(entry["licence_file"], 1024 * 1024)
            where = {"file": entry["licence_file"]}
        text = licence.decode("utf-8", "replace")
        found = brand.icon_licences(text)
        if entry["licence"] not in found:
            raise icons.Refused(f"its licence file is {' and '.join(found) or 'not a licence the check knows'}, not {entry['licence']}")
        limits = brand.icon_limits(text)
        if limits:
            raise icons.Refused(f"its licence limits use: {', '.join(repr(w) for w in limits)}")
        styles = {}
        for style in sorted(entry["styles"]):
            if style not in icons.STYLES:
                raise icons.Refused(f"the style {style} is not one of {', '.join(icons.STYLES)}")
            missing = [n for n in brand.ICON_MINIMUM if not arc.has(icons.member(entry, style, n))]
            if missing:
                raise icons.Refused(f"its {style} style lacks {', '.join(missing)} of the minimum list")
            grids = set()
            for n in brand.ICON_MINIMUM:
                try:
                    grids.add(icons.view_box(icons.clean(arc.read(icons.member(entry, style, n)))))
                except icons.Refused as e:
                    raise icons.Refused(f"its {style} icon {n}: {e}")
            styles[style] = {"path": icons.pattern(entry, style), "icons": arc.count(icons.pattern(entry, style), [icons.pattern(entry, o) for o in entry["styles"] if o != style]),
                             "viewBox": sorted(grids)[0] if len(grids) == 1 else "mixed"}
    finally:
        os.remove(tmp)
    out = {k: entry[k] for k in KEYS if k in entry}
    out["names"] = entry.get("names") or {}
    out["archive"] = {"url": entry["archive"], "sha256": digest, "bytes": len(data)}
    out["licence"] = {"spdx": entry["licence"], **where, "sha256": icons.sha256(licence), "also": [x for x in found if x != entry["licence"]]}
    out["styles"] = styles
    row = (f"| {entry['group']} | {entry['tier']} | {name} | {' and '.join([entry['licence']] + out['licence']['also'])} | "
           f"{entry['version']} | {', '.join(styles)} | {max(s['icons'] for s in styles.values())} | "
           f"{', '.join(sorted({s['viewBox'] for s in styles.values()}))} | {len(data) // 1024} |")
    return out, row


def main(argv):
    if len(argv) != 2:
        print("usage: pin_icon_sets.py SOURCE OUT", file=sys.stderr)
        return 2
    try:
        with open(argv[0], encoding="utf-8") as fh:
            source = json.load(fh)
    except (OSError, ValueError) as e:
        print(f"pin_icon_sets: cannot read {argv[0]} ({e})", file=sys.stderr)
        return 2
    taste = source.get("taste") or []
    if len(taste) != 12 or not set(taste) <= set(brand.ICON_MINIMUM):
        print("pin_icon_sets: taste must be twelve names of the minimum list", file=sys.stderr)
        return 2
    sets, rows, refused = [], [], []
    for entry in source.get("sets") or []:
        try:
            pinned, row = pin(entry, taste)
        except (icons.Refused, KeyError) as e:
            refused.append(f"refused: {entry.get('name', entry.get('id'))}: {e}")
            continue
        sets.append(pinned)
        rows.append(row)
    with open(argv[1], "w", encoding="utf-8") as fh:
        json.dump({"minimum": list(brand.ICON_MINIMUM), "taste": taste, "groups": source.get("groups") or [], "sets": sets},
                  fh, indent=2, ensure_ascii=False)
        fh.write("\n")
    print("| group | tier | set | licence read | version | styles | icons | grid | KB |")
    print("| --- | --- | --- | --- | --- | --- | --- | --- | --- |")
    print("\n".join(rows))
    for line in refused:
        print(line)
    print(f"pinned {len(sets)} sets in {len(source.get('groups') or [])} groups: {argv[1]}")
    return 1 if refused else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
