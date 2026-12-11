"""The icon sets of step 6f (brand tools spec §5.7, §5.10): Asgard's curated catalogue, the pinned release archives and the
icons read from them. Shared by pin_icon_sets.py, the icons pages and the fetch.

The catalogue is `icon-sets.json` beside this file (ASGARD_ICON_SETS changes it): each set with the URL and SHA-256 of
its release archive, its licence file (in the archive, or pinned beside it), and for each style the path of an icon in
the archive, `{name}` standing for the set's own name of the icon (`names` maps a name of the minimum list to it).

An archive is downloaded once into ASGARD_ICONS_DIR (default the cache folder), refused and removed when its SHA-256
differs from the pin, and read in place: nothing of it runs and nothing is unpacked. An icon read from it is cleaned
(`clean`): only drawing elements and attributes are kept, and every colour becomes `currentColor`, so the icon takes the
colour of the text around it.
"""
import hashlib
import io
import json
import os
import re
import tarfile
import urllib.request
import zipfile
import xml.etree.ElementTree as ET

HERE = os.path.dirname(os.path.abspath(__file__))
LIMIT = 64 * 1024 * 1024
SVG_LIMIT = 256 * 1024
NAME = re.compile(r"^[a-z0-9][a-z0-9_-]*$")
SVG_NS = "http://www.w3.org/2000/svg"
DRAWING = {"svg", "g", "path", "circle", "ellipse", "line", "polyline", "polygon", "rect"}
ATTRIBUTES = {"d", "points", "x", "y", "x1", "y1", "x2", "y2", "cx", "cy", "r", "rx", "ry", "width", "height", "transform",
              "fill", "stroke", "stroke-width", "stroke-linecap", "stroke-linejoin", "stroke-miterlimit", "stroke-dasharray",
              "stroke-dashoffset", "fill-rule", "clip-rule", "opacity", "fill-opacity", "stroke-opacity"}
PAINT = ("fill", "stroke")
STYLES = ("outline", "filled")


class Refused(Exception):
    pass


def catalogue():
    path = os.environ.get("ASGARD_ICON_SETS") or os.path.join(HERE, "icon-sets.json")
    try:
        with open(path, encoding="utf-8") as fh:
            return json.load(fh)
    except (OSError, ValueError) as e:
        raise Refused(f"cannot read the icon catalogue {path} ({e})")


def find(cat, set_id):
    for s in cat.get("sets") or []:
        if s.get("id") == set_id:
            return s
    raise Refused(f"{set_id} is not a set of the catalogue: {', '.join(s['id'] for s in cat.get('sets') or [])}")


def downloads():
    return os.environ.get("ASGARD_ICONS_DIR") or os.path.join(
        os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "asgard", "icons")


def get(url, limit=LIMIT):
    """The bytes at an https:// or file:// address, at most `limit`."""
    if not url.startswith(("https://", "file://")):
        raise Refused(f"the address {url} is not https or a local file (file://)")
    req = urllib.request.Request(url, headers={"User-Agent": "asgard"})
    try:
        with urllib.request.urlopen(req, timeout=120) as r:
            data = r.read(limit + 1)
    except (OSError, ValueError) as e:
        raise Refused(f"could not fetch {url} ({e})")
    if len(data) > limit:
        raise Refused(f"{url} is over {limit // (1024 * 1024)} MB: refused")
    return data


def sha256(data):
    return hashlib.sha256(data).hexdigest()


def archive(url, pinned, name):
    """The path of the archive at `url` in the downloads folder: kept from an earlier run when its hash still matches,
    else fetched. A download whose SHA-256 differs from `pinned` is refused and removed."""
    folder = downloads()
    target = os.path.join(folder, f"{pinned}.archive")
    if os.path.isfile(target):
        with open(target, "rb") as fh:
            if sha256(fh.read()) == pinned:
                return target
        os.remove(target)
    data = get(url)
    if sha256(data) != pinned:
        raise Refused(f"{name}: the archive at {url} does not match its pinned SHA-256: refused, and nothing was kept")
    os.makedirs(folder, exist_ok=True)
    with open(target + ".part", "wb") as fh:
        fh.write(data)
    os.replace(target + ".part", target)
    return target


class Archive:
    """A zip or tar archive, read in place."""

    def __init__(self, path):
        if zipfile.is_zipfile(path):
            self.zip = zipfile.ZipFile(path)
            self.members = set(self.zip.namelist())
        else:
            try:
                self.tar = tarfile.open(path)
            except tarfile.TarError as e:
                raise Refused(f"{path} is not a zip or tar archive ({e})")
            self.zip = None
            self.members = {m.name for m in self.tar.getmembers() if m.isfile()}

    def has(self, member):
        return member in self.members

    def read(self, member, limit=LIMIT):
        if member not in self.members:
            raise Refused(f"the archive has no {member}")
        if self.zip:
            if self.zip.getinfo(member).file_size > limit:
                raise Refused(f"{member} is too large")
            return self.zip.read(member)
        info = self.tar.getmember(member)
        if info.size > limit:
            raise Refused(f"{member} is too large")
        return self.tar.extractfile(info).read()

    def count(self, pattern, others=()):
        """How many icons the archive holds in a style: the files of its folder that end as its pattern does, less those
        that end as another style's longer pattern in the same folder (Ionicons' `x.svg` and `x-outline.svg`)."""
        def split(p):
            head, tail = p.rsplit("{name}", 1)
            return head, tail
        head, tail = split(pattern)
        longer = [t for h, t in (split(o) for o in others) if h == head and len(t) > len(tail) and t.endswith(tail)]
        return len([m for m in self.members if m.startswith(head) and "/" not in m[len(head):] and m.endswith(tail)
                    and not any(m.endswith(t) for t in longer)])


def pattern(entry, style):
    """A style's path in the archive: a string in the source, `path` in the catalogue."""
    value = entry["styles"][style]
    return value["path"] if isinstance(value, dict) else value


def member(entry, style, name):
    """The archive member of an icon in a style, by the set's own name for it (`names`, else the name itself)."""
    return pattern(entry, style).replace("{name}", (entry.get("names") or {}).get(name, name))


def _local(tag):
    return tag.rsplit("}", 1)[-1]


def _paint(value):
    v = value.strip()
    return v if v.lower() == "none" else "currentColor"


def _attributes(el, root):
    out = {}
    style = el.get("style") or ""
    declared = {}
    for decl in style.split(";"):
        if ":" in decl:
            k, v = decl.split(":", 1)
            declared[k.strip().lower()] = v.strip()
    for k, v in list(el.attrib.items()) + list(declared.items()):
        k = _local(k)
        if root and k == "viewBox":
            out["viewBox"] = " ".join(v.replace(",", " ").split())
        elif k in ATTRIBUTES and not (root and k in ("width", "height", "x", "y")):
            if "url(" in v or "javascript:" in v.lower():
                continue
            out[k] = _paint(v) if k in PAINT else v
    return out


def clean(data):
    """An icon's SVG, cleaned: drawing elements only, no script, style, id, class or text, every colour `currentColor`,
    24 pixels square on its own viewBox. Refused when it is not an SVG drawing."""
    if len(data) > SVG_LIMIT:
        raise Refused("the icon is over 256 KB")
    text = data.decode("utf-8", "replace")
    if "<!DOCTYPE" in text.upper() or "<!ENTITY" in text.upper():
        raise Refused("the icon declares a document type or entities")
    try:
        root = ET.fromstring(text)
    except ET.ParseError as e:
        raise Refused(f"the icon is not well-formed XML ({e})")
    if _local(root.tag) != "svg":
        raise Refused("the icon is not an SVG")

    def walk(el, is_root=False):
        attrs = _attributes(el, is_root)
        inner = "".join(walk(c) for c in el if isinstance(c.tag, str) and _local(c.tag) in DRAWING and _local(c.tag) != "svg")
        if is_root:
            if "viewBox" not in attrs:
                w, h = el.get("width", "24").rstrip("px"), el.get("height", "24").rstrip("px")
                attrs["viewBox"] = f"0 0 {w} {h}"
            attrs.setdefault("fill", "currentColor")
            head = {"xmlns": SVG_NS, "viewBox": attrs.pop("viewBox"), "width": "24", "height": "24"}
            attrs = {**head, **attrs}
        body = " ".join(f'{k}="{_escape(v)}"' for k, v in attrs.items())
        tag = _local(el.tag)
        return f"<{tag} {body}>{inner}</{tag}>" if inner or tag in ("svg", "g") else f"<{tag} {body}/>"

    out = walk(root, True)
    if "<" not in out[4:-6]:
        raise Refused("the icon draws nothing")
    return out + "\n"


def _escape(v):
    return str(v).replace("&", "&amp;").replace("<", "&lt;").replace('"', "&quot;")


def view_box(svg):
    m = re.search(r'viewBox="([^"]*)"', svg)
    return m.group(1) if m else ""
