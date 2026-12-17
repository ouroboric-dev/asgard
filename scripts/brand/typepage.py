"""The typography pages of step 6c (brand tools spec §5.7): width first, then depth where the founder likes, then the roles.

    typepage.py DIR CANDIDATES.json [--stage taste|depth|roles]

A static page cannot fetch fonts, so the three guided pages are built one after the other, each from what the one before
saved in the company's docs/7-branding/identity/choices/:

- taste: one card for each style direction (geometric sans, old-style serif, a formal script, ...), with the two faces
  that start it, in the founder's own words. The founder says which the founder likes. Width: every direction, two faces each.
  The brand's own fonts, when the brand names any in its tokens.json, are always there first, marked as the brand's current fonts.
  A family it names that the curated list does not hold is fetched from the library's listing (ASGARD_FONTS_LISTING when it is set,
  else the library's API at the pool's ref); a family the library cannot offer — or one whose folder holds more font files than a
  face takes — is shown by name only, with the note for its reason, and the reason is said on stderr.
- depth: only the directions the founder liked, with the faces held back there. The founder picks the ones that go further.
- roles: a card for each role (wordmark, display, heading, body, interface, mono, and the optional dropcap and
  ornament), offering the founder's favourites that suit it.

The stage is the next one after the last saved, or --stage. CANDIDATES.json: {"languages": ["pt"], "sample": {"name", "tagline",
"about"}, "directions": [ids to offer; default all]}. The faces are Asgard's curated list (scripts/brand/faces.json, pinned by
SHA-256 at one commit of the library; ASGARD_FACES changes the list). Every fact the pages show is read from the font files, and
the faces are embedded, subset to the words shown, so no page needs a network.
"""
import base64
import json
import os
import re
import sys
import tempfile
import urllib.request

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import choicepage  # noqa: E402
import fonts as library  # noqa: E402

CORE_ROLES = ("wordmark", "display", "heading", "body", "ui", "mono")
# Optional roles: present only where the brand uses one (a drop cap in long writing, an ornament on banners);
# the founder may also say the brand does not use one, and then no font is chosen for it.
OPTIONAL_ROLES = ("dropcap", "ornament")
ROLES = CORE_ROLES + OPTIONAL_ROLES
# The weight each role is set in and its strong weight, as the recipes use them (the contract's defaults).
WEIGHTS = {"wordmark": [400, 400], "display": [400, 400], "heading": [400, 600], "body": [400, 700], "ui": [500, 600],
           "mono": [400, 600], "dropcap": [700, 700], "ornament": [400, 400]}
# The weights a role's preview shows, so the only ones offered: the others keep the default.
OFFERED = {"wordmark": ("weight",), "display": ("weight",), "heading": ("strong",), "body": ("weight", "strong"), "ui": ("weight", "strong"),
           "mono": ("weight", "strong"), "dropcap": ("weight",), "ornament": ("weight",)}
LADDER = (100, 200, 300, 400, 500, 600, 700, 800, 900)
ROLE_INFO = {
    "wordmark": ("Wordmark", "The company's name in the logo.", "The logo, the favicon set, the signature.",
                 "Everywhere, but always the same few words.", [400], False),
    "display": ("Display", "The few big words: a hero line, a title.", "The top of a page, large headlines, images shared on social media.",
                "Rarely, and large.", [400], False),
    "heading": ("Heading", "Section titles and card titles.", "Website sections, cards, documents.",
                "Often, at a medium size.", [600], False),
    "body": ("Body", "Everything people read: the about text, prices, terms.", "Website text, notes, contracts.",
             "All the time, and small.", [400, 700], True),
    "ui": ("Interface", "Buttons, labels, fields and menus.", "Navigation, forms, controls.",
           "All the time, and small.", [400, 500, 600], False),
    "mono": ("Mono", "Fixed-width text: code, commands, logs and figures that must line up.",
             "Code, terminals, data and identifiers.", "Wherever exactness matters, and small.", [400, 600], False),
    "dropcap": ("Drop cap", "A large decorative first letter that opens a piece of writing.",
                "Journal and article openings, stories.", "Rarely: at most one per piece, and never in reference text.",
                [400], False),
    "ornament": ("Ornament", "Decorative symbols and flourishes that are not words.",
                 "Banners, title pages and the mark's own company.", "Rarely, and never carrying meaning on its own.",
                 [400], False),
}
TITLES = {"wordmark": "Choose the wordmark", "display": "Choose the display face", "heading": "Choose the heading face",
          "body": "Choose the body face", "ui": "Choose the interface face", "mono": "Choose the mono face",
          "dropcap": "Choose the drop cap face", "ornament": "Choose the ornament face"}
FALLBACK = {"sans": "Helvetica, Arial, sans-serif", "serif": "Georgia, 'Times New Roman', serif", "script": "cursive",
            "mono": "ui-monospace, monospace"}
NEUTRAL = {"light": {"bg": "#FFFFFF", "surface": "#F5F5F5", "text": "#1A1A1A", "muted": "#555555", "accent": "#0B5FCC",
                     "on-accent": "#FFFFFF"},
           "dark": {"bg": "#121212", "surface": "#1E1E1E", "text": "#EDEDED", "muted": "#B0B0B0", "accent": "#6EA8FE",
                    "on-accent": "#121212"}}
# The two shapes the type scale travels in (B-462): a company's checks hold the flat shape — `sizes`, `base`,
# `ratio` and `lineHeight` — while the design's own tokens.json holds the role shape — one record per role, each
# with a `size` (often in rem) and a `leading`. px() and scale_values() read either shape into one.
def px(value):
    """A size to pixels: 14 as it is, "1.0625rem" as 17, "22px" as 22. Anything else (em, a colour, a null) is None."""
    if isinstance(value, bool):
        return None
    if isinstance(value, (int, float)):
        return int(value) if float(value).is_integer() else value
    if isinstance(value, str):
        m = re.fullmatch(r"\s*(\d+(?:\.\d+)?)\s*(rem|px)\s*", value)
        if m:
            n = float(m.group(1)) * (16 if m.group(2) == "rem" else 1)
            return int(n) if n.is_integer() else n
    return None


def scale_values(scale):
    """The scale in one shape: {"base", "ratio", "leading", "sizes"} from either shape. The flat shape carries
    base, ratio, sizes and lineHeight; the role shape carries one record per role with a size and a leading, and
    has no base or ratio — those stay None, and nothing is invented. `sizes` maps each role or size name to px."""
    scale = scale if isinstance(scale, dict) else {}
    # The flat shape is the one that carries sizes or base; the role shape carries neither.
    if "sizes" in scale or "base" in scale:
        line = scale.get("lineHeight") if isinstance(scale.get("lineHeight"), dict) else {}
        sizes = scale.get("sizes") if isinstance(scale.get("sizes"), dict) else {}
        return {"base": scale.get("base"), "ratio": scale.get("ratio"), "leading": line.get("body"),
                "sizes": {k: px(v) for k, v in sizes.items()}}
    roles = {k: v for k, v in scale.items() if isinstance(v, dict) and "size" in v}
    body = roles.get("body") if isinstance(roles.get("body"), dict) else {}
    leading = body.get("leading")
    return {"base": None, "ratio": None,
            "leading": leading if isinstance(leading, (int, float)) and not isinstance(leading, bool) else None,
            "sizes": {k: px(v.get("size")) for k, v in roles.items()}}
UI_WORDS = "Get in touch Work About Contact About us Bold for emphasis, italic for a title."
STEPS = {"taste": "type-taste", "depth": "type-depth", "roles": "type"}
CSS = """
.stage { display: grid; gap: 16px; }
.live { display: grid; grid-template-columns: repeat(auto-fit, minmax(320px, 1fr)); gap: 16px; }
.panel { border: 1px solid var(--line); border-radius: 12px; padding: 20px; background: var(--p-bg); color: var(--p-text); display: grid; gap: 10px; align-content: start; }
.panel .wm { font-weight: var(--w-wordmark, 400); font-family: var(--f-wordmark); font-size: 2rem; margin: 0; line-height: 1.1; }
.panel .disp { font-weight: var(--w-display, 400); font-family: var(--f-display); font-size: 1.9rem; margin: 0; line-height: 1.15; }
.panel .head { font-family: var(--f-heading); font-size: 1.25rem; font-weight: var(--w-heading-strong, 600); margin: 0; }
.panel .body { font-weight: var(--w-body, 400); font-family: var(--f-body); margin: 0; }
.panel .body strong { font-weight: var(--w-body-strong, 700); }
.panel .ui { font-weight: var(--w-ui, 500); font-family: var(--f-ui); display: flex; gap: 12px; align-items: center; flex-wrap: wrap; }
.panel .btn { background: var(--p-accent); color: var(--p-on-accent); border-radius: 6px; padding: 6px 14px; font-weight: var(--w-ui-strong, 600); }
.panel .small { color: var(--p-muted); font-size: .8rem; margin: 0; }
.panel .mono { font-family: var(--f-mono); font-weight: var(--w-mono, 400); font-size: .9rem; margin: 0; }
.panel .mono strong { font-weight: var(--w-mono-strong, 600); }
.panel .lede { margin: 0; }
.panel .drop { font-family: var(--f-dropcap); font-weight: var(--w-dropcap, 700); font-size: 2.4rem; line-height: .8; margin-right: .35rem; }
.panel .ornline { margin: 0; text-align: center; }
.panel .orn { font-family: var(--f-ornament); font-weight: var(--w-ornament, 400); font-size: 1.4rem; color: var(--p-accent); }
.favs { border: 1px dashed var(--line); border-radius: 12px; padding: 10px 14px; display: flex; gap: 12px; flex-wrap: wrap; align-items: baseline; min-height: 2.4rem; }
.favs .none { color: var(--muted); font-size: .9rem; }
.favs span.chip { font-size: 1.3rem; }
.specimens { display: grid; grid-template-columns: repeat(auto-fit, minmax(280px, 1fr)); gap: 12px; }
.spec { border: 2px solid var(--line); border-radius: 12px; padding: 14px; background: var(--bg); display: grid; gap: 4px; }
.spec.liked { border-color: var(--accent); outline: 3px solid var(--accent); }
.spec .nm { font-size: 1.8rem; margin: 0; line-height: 1.1; }
.spec .tg { font-size: 1.25rem; margin: 0; }
.spec .ab { margin: 0; }
.spec .tag, .tag { color: var(--muted); font-size: .8rem; margin: 0; }
[data-card][hidden], [data-view][hidden] { display: none; }
.card { background: var(--surface); border: 1px solid var(--line); border-radius: 12px; padding: 16px; display: grid; gap: 8px; }
.progress { color: var(--muted); font-size: .85rem; }
.tabs { display: flex; flex-wrap: wrap; gap: 8px; }
.tabs label { display: flex; gap: 6px; align-items: center; border: 1px solid var(--line); border-radius: 8px; padding: 6px 10px; background: var(--bg); cursor: pointer; }
.facts { margin: 0; padding-left: 1.2rem; font-size: .9rem; }
.nav { display: flex; gap: 8px; }
.nav button { font: inherit; border-radius: 8px; padding: 6px 12px; cursor: pointer; border: 1px solid var(--accent); background: transparent; color: var(--accent-text); }
#warnings { list-style: none; padding: 0; margin: 0; display: grid; gap: 4px; }
#warnings li { background: var(--warn-bg); color: var(--warn); border-radius: 6px; padding: 4px 8px; font-size: .85rem; }
"""
JS = """
(function () {
  var d = JSON.parse(document.getElementById("data").textContent);
  var cards = Array.prototype.slice.call(document.querySelectorAll("[data-card]")), at = 0;
  function showCard() {
    cards.forEach(function (c, i) { c.hidden = i !== at; });
    document.getElementById("progress").textContent = "Step " + (at + 1) + " of " + cards.length;
    document.getElementById("back").disabled = at === 0;
    document.getElementById("next").disabled = at === cards.length - 1;
  }
  document.getElementById("back").addEventListener("click", function () { if (at > 0) { at -= 1; showCard(); } });
  document.getElementById("next").addEventListener("click", function () { if (at < cards.length - 1) { at += 1; showCard(); } });
  function checked(name) { var r = document.querySelector('input[name="' + name + '"]:checked'); return r ? r.value : null; }
  function face(id) { return d.faces.filter(function (f) { return f.id === id; })[0]; }
  function stack(f) { return "'" + f.family + "', " + d.fallback[f.kind]; }
  function chips(ids) {
    var el = document.getElementById("favs");
    el.innerHTML = "";
    if (!ids.length) { var n = document.createElement("span"); n.className = "none"; n.textContent = "Nothing yet."; el.appendChild(n); return; }
    ids.forEach(function (id) { var f = face(id), s = document.createElement("span"); s.className = "chip"; s.style.fontFamily = stack(f); s.textContent = f.family; el.appendChild(s); });
  }
  var kept = {};
  function taste() {
    var likes = [], dirs = [];
    d.directions.forEach(function (x) {
      var v = checked("like-" + x.id), ids = v === "both" ? x.start : (v && v !== "neither" ? [v] : []);
      if (ids.length) { dirs.push(x.id); }
      ids.forEach(function (i) { likes.push(i); });
    });
    document.querySelectorAll(".spec").forEach(function (s) { s.classList.toggle("liked", likes.indexOf(s.getAttribute("data-face")) >= 0); });
    return { likes: likes, directions: dirs };
  }
  function depth() {
    var fav = d.likes.slice();
    d.directions.forEach(function (x) { var v = checked("more-" + x.id); if (v && v !== "none") { fav.push(v); } });
    document.querySelectorAll(".spec").forEach(function (s) { s.classList.toggle("liked", fav.indexOf(s.getAttribute("data-face")) >= 0); });
    return { favourites: fav };
  }
  function picks() { var o = {}; d.roles.forEach(function (r) { o[r] = checked("type-" + r); }); return o; }
  function has(f, w) { return f.weights.some(function (x) { return x.min <= w && w <= x.max; }); }
  function nearest(f, w) {
    var ok = d.ladder.filter(function (x) { return has(f, x); });
    return ok.length ? ok.reduce(function (a, b) { return Math.abs(b - w) < Math.abs(a - w) ? b : a; }) : w;
  }
  function weights(r, f, stage) {
    [["weight", "w-" + r], ["strong", "w-" + r + "-strong"]].forEach(function (g, i) {
      var inputs = Array.from(document.querySelectorAll('[data-option-group="' + g[0] + "-" + r + '"] input'));
      inputs.forEach(function (x) { x.disabled = !has(f, Number(x.value)); });
      var now = inputs.filter(function (x) { return x.checked; })[0];
      if (!now || now.disabled) {
        var want = nearest(f, now ? Number(now.value) : d.defaults[r][i]);
        inputs.forEach(function (x) { x.checked = Number(x.value) === want; });
      }
      var on = inputs.filter(function (x) { return x.checked; })[0];
      if (on) { stage.style.setProperty("--" + g[1], on.value); }
    });
  }
  function weightOf(g, r, f) { var v = checked(g + "-" + r); return v === null ? nearest(f, d.defaults[r][g === "weight" ? 0 : 1]) : Number(v); }
  function roles() {
    var p = picks(), stage = document.getElementById("stage");
    d.roles.forEach(function (r) {
      var f = face(p[r]);
      if (f) { stage.style.setProperty("--f-" + r, stack(f)); weights(r, f, stage); }
      else { stage.style.removeProperty("--f-" + r); stage.style.removeProperty("--w-" + r); stage.style.removeProperty("--w-" + r + "-strong"); }
      document.querySelectorAll('[data-view="face-' + r + '"]').forEach(function (v) { v.hidden = v.getAttribute("data-face") !== p[r]; });
    });
    var warn = document.getElementById("warnings");
    warn.innerHTML = "";
    function add(id, value, text) {
      var li = document.createElement("li"); li.textContent = text + " ";
      var lab = document.createElement("label"), cb = document.createElement("input"); cb.type = "checkbox"; cb.checked = !!kept[id + "=" + value];
      cb.addEventListener("change", function () { kept[id + "=" + value] = cb.checked; });
      lab.appendChild(cb); lab.appendChild(document.createTextNode(" keep it")); li.appendChild(lab); warn.appendChild(li);
    }
    d.roles.forEach(function (r) {
      var f = face(p[r]); if (!f) { return; }
      if (f.source === null) { return; }  // a name-only entry: no facts to warn from, and none are invented for it
      var need = d.needs[r];
      need.weights.forEach(function (w) {
        if (!f.weights.some(function (x) { return x.min <= w && w <= x.max; })) { add("type:" + r + ":weights", w, f.family + " has no weight " + w + ", which the " + d.names[r].toLowerCase() + " needs."); }
      });
      if (need.italic && !f.italic) { add("type:" + r + ":italic", f.family, f.family + " has no italic, which the " + d.names[r].toLowerCase() + " uses for emphasis. Emphasis would be in bold. Keep it only if you accept that."); }
      Object.keys(f.glyphs).forEach(function (lang) { if (f.glyphs[lang].covers === false) { add("type:" + r + ":glyphs", f.family, f.family + " lacks " + f.glyphs[lang].missing + " characters of " + lang + "."); } });
    });
  }
  function update() {
    if (d.mode === "taste") { chips(taste().likes); }
    else if (d.mode === "depth") { chips(depth().favourites); }
    else { roles(); }
  }
  window.__choiceResult = function () {
    if (d.mode === "taste") { return taste(); }
    if (d.mode === "depth") { return depth(); }
    var p = picks(), out = { fonts: {}, kept: Object.keys(kept).filter(function (k) { return kept[k]; }) };
    d.roles.forEach(function (r) { var f = face(p[r]); if (f) { out.fonts[r] = { id: f.id, family: f.family, licence: f.licence, source: f.source, files: f.files, weights: f.weights, weight: weightOf("weight", r, f), strong: weightOf("strong", r, f) }; } });
    return out;
  };
  document.querySelectorAll("input[type=radio]").forEach(function (i) { i.addEventListener("change", update); });
  showCard(); update();
})();
"""


class Refused(Exception):
    pass


def curated():
    path = os.environ.get("ASGARD_FACES") or os.path.join(os.path.dirname(os.path.abspath(__file__)), "faces.json")
    with open(path, encoding="utf-8") as fh:
        pool = json.load(fh)
    # A curated face's files must be the ones whose hashes were recorded: a file without a pin would slip past
    # gather()'s pin filter and build unverified. faces.json is curated and generated by pin_faces.py, so a face
    # missing a pin is a defect in the file, not something to work around.
    for f in pool["faces"]:
        for file in f["files"]:
            if "sha256" not in file:
                raise Refused(f"the curated pool is not fully pinned: {f.get('family') or f['id']} ({f['id']}) "
                              f"has file {file['name']} with no sha256; regenerate faces.json with pin_faces.py")
    # Two faces whose family names differ only in case would be matched arbitrarily by every case-insensitive family
    # match, so the pool is refused: faces.json is curated, and a collision is a defect in the file.
    by_family = {}
    for f in pool["faces"]:
        key = f["family"].strip().lower()
        if key in by_family:
            other = by_family[key]
            raise Refused(f"the curated pool has two faces with the family name {f['family']}: "
                          f"{other.get('family') or other['id']} ({other['id']}) and "
                          f"{f.get('family') or f['id']} ({f['id']}); regenerate faces.json with pin_faces.py")
        by_family[key] = f
    return pool


def pick_stage(company, wanted):
    if wanted:
        if wanted not in STEPS:
            raise Refused(f"the stage is taste, depth or roles, not {wanted}")
        return wanted
    saved = lambda step: choicepage.saved_choice(company, step)  # noqa: E731
    if saved("type") or saved("type-depth"):
        return "roles"
    return "depth" if saved("type-taste") else "taste"


def role_families(company):
    """The family each role's tokens.json names, in ROLES order: {role: family}, each stripped of surrounding
    whitespace. A role the tokens do not name, a null family and a family that is not text are skipped; a company
    without readable tokens has none."""
    path = os.path.join(company, "docs", "7-branding", "identity", "tokens.json")
    try:
        with open(path, encoding="utf-8") as fh:
            tokens = json.load(fh)
    except (OSError, ValueError):
        return {}
    typ = tokens.get("type") if isinstance(tokens, dict) else None
    fonts = typ.get("fonts") if isinstance(typ, dict) else None
    if not isinstance(fonts, dict):
        return {}
    out = {}
    for r in ROLES:
        entry = fonts.get(r)
        fam = entry.get("family") if isinstance(entry, dict) else None
        if isinstance(fam, str) and fam.strip():
            out[r] = fam.strip()
    return out


def brand_fonts(company):
    """The families the brand names for its own type roles, in ROLES order, each once: the families of role_families."""
    return list(dict.fromkeys(role_families(company).values()))


def note(text):
    """A line on stderr about a family the library cannot offer as a face: the build carries on, and the page shows the
    family by name only, with the note for its reason, unless resolve says it is LEFT_OUT."""
    print(f"NOTE: {text}", file=sys.stderr)


# The note a name-only specimen carries: a family the library cannot offer is still named on the page, never dropped
# in silence, but the page has no file to preview it with, and the brand keeps the family as it is.
NAME_ONLY_NOTE = "not available in the library — the page cannot preview it; it stays as the brand has it"
# The note an over-cap family's name-only specimen carries: the library holds the family, but its folder has more font
# files than a face takes, so the page cannot build one face from it; the brand keeps the family as it is.
OVERCAP_NOTE = "too heavy for a face — its library folder holds more font files than a face takes; it stays as the brand has it"
# resolve's reason when a family cannot be shown by name either: its name gives no library folder, or the folder is
# already a face on the page, where a second card under the same id would say nothing.
LEFT_OUT = "left out"
# resolve's reason when the library holds the family but its folder has more font files than a face takes.
TOO_HEAVY = "the folder holds more font files than a face takes"


def name_note(why):
    """The note a name-only specimen carries for a reason resolve returned: an over-cap family says it is too heavy
    for a face; every other reason says the library cannot offer it."""
    return OVERCAP_NOTE if why == TOO_HEAVY else NAME_ONLY_NOTE


def folder_of(family):
    """The library folder a family name gives: its letters and digits, lowercased."""
    return re.sub(r"[^a-z0-9]", "", family.lower())


def listing_from_api(ref):
    """The library's folder listing at one ref, as pin_faces.py reads it: {folder: [[name, bytes], ...]}."""

    def get(url):
        req = urllib.request.Request(url, headers={"User-Agent": "asgard", "Accept": "application/vnd.github+json"})
        with urllib.request.urlopen(req, timeout=120) as r:
            return r.read()

    root = json.loads(get(f"https://api.github.com/repos/google/fonts/git/trees/{ref}"))
    ofl = next(t for t in root["tree"] if t["path"] == "ofl")
    tree = json.loads(get(f"https://api.github.com/repos/google/fonts/git/trees/{ofl['sha']}?recursive=1"))
    if tree.get("truncated"):
        raise Refused("the library's listing was truncated")
    out = {}
    for t in tree["tree"]:
        if t["type"] == "blob" and t["path"].endswith(".ttf"):
            folder, _, name = t["path"].partition("/")
            out.setdefault(folder, []).append([name, t["size"]])
    return out


_LISTINGS = {}  # the API listing, fetched once per build and ref


def resolve(family, by_id, ref, base, pool_dirs=None):
    """A brand family the curated pool does not hold, as (candidate, None) with its files as the library lists them and no
    pinned hashes, or (None, reason) after a NOTE line when the library cannot offer it. The reason says why, and the
    taste page shows such a family by name only, with the note for its reason — unless the reason is LEFT_OUT, which are
    left out of the page. The listing is ASGARD_FONTS_LISTING when it is set, else the library's API at the pool's ref; a local
    library without a listing never calls the API. A listing the API cannot give — offline, rate-limited, an error body
    — is said on stderr and the family is shown by name only. A folder of more than four font files is not a face
    either, and the variable files of a family are the ones the face is built from. pool_dirs maps the pool faces'
    library folders to their ids, so a family whose folder is a pool face's folder is left out too."""
    folder = folder_of(family)
    if not folder:
        note(f"{family}: its name gives no library folder; the family is left out of the page")
        return None, LEFT_OUT
    if folder in by_id:
        note(f"{family}: its library folder {folder} is already a face on the page; the family is left out")
        return None, LEFT_OUT
    if pool_dirs and folder in pool_dirs:
        note(f"{family}: its library folder {folder} is the folder of {pool_dirs[folder]}, a face already on the page; "
             "the family is left out")
        return None, LEFT_OUT
    path = os.environ.get("ASGARD_FONTS_LISTING")
    if path:
        try:
            with open(path, encoding="utf-8") as fh:
                listing = json.load(fh)
        except (OSError, ValueError) as e:
            note(f"{family}: the listing {path} cannot be read ({e}); the family is shown by name only on the page")
            return None, "the listing cannot be read"
    elif base.startswith("https://"):
        # A failed fetch is cached per ref like a successful one, as the reason it failed: the API is not retried per
        # family, and the reason is said on stderr once, when the fetch fails; the families after it are shown by name
        # only with no second line, the page's note saying why for each.
        if ref not in _LISTINGS:
            try:
                _LISTINGS[ref] = listing_from_api(ref)
            except (OSError, ValueError, KeyError, StopIteration) as e:
                _LISTINGS[ref] = str(e)
                note(f"{family}: the library's listing could not be fetched ({e}); "
                     "the family is shown by name only on the page")
        if isinstance(_LISTINGS[ref], str):
            return None, "the listing could not be fetched"
        listing = _LISTINGS[ref]
    else:
        note(f"{family}: no listing is set (ASGARD_FONTS_LISTING) and the library is local ({base}); "
             "the family is shown by name only on the page")
        return None, "no listing is set and the library is local"
    names = sorted(n for n, _ in listing.get(folder, []) if isinstance(n, str) and n.endswith(".ttf"))
    if not names:
        note(f"{family}: the library has no {folder} folder with font files; the family is shown by name only on the page")
        return None, "the library has no folder with font files"
    if len(names) > 4:
        note(f"{family}: its library folder holds {len(names)} font files, more than the 4 a face takes; "
             "the family is shown by name only on the page")
        return None, TOO_HEAVY
    names = [n for n in names if "[wght]" in n] or names
    return {"id": folder, "family": family, "dir": folder, "files": [{"name": n} for n in names]}, None


def gather(brand, ids, by_id, ref, base, root, languages, keep, work):
    """Facts read from the files of the faces, and the @font-face rules that embed them."""
    rows, embeds = [], []
    for i in ids:
        c = by_id[i]
        # The pin filter is for resolved candidates, which carry no pins; a pool face always has them, curated()
        # having refused the pool when one is missing.
        cand = {"id": i, "family": c["family"], "dir": c["dir"], "files": [f["name"] for f in c["files"]],
                "sha256": {f["name"]: f["sha256"] for f in c["files"] if "sha256" in f}}
        try:
            facts = library.facts_for(brand, cand, base, root, languages)
        except library.Refused as e:
            raise Refused(str(e))
        rows.append({"id": i, "family": facts["family_in_file"], "kind": c.get("kind", "sans") if c.get("kind") in FALLBACK else "sans",
                     "direction": c.get("direction"), "tier": c.get("tier", "start"), "voices": c.get("voices", []),
                     "suits": c.get("suits", list(ROLES)), "note": c.get("note", ""), "weights": facts["weights"],
                     "italic": facts["italic"], "licence": facts["licence"].get("spdx") or "unknown",
                     "source": f"{curated().get('library', 'https://github.com/google/fonts')}/tree/{ref}/ofl/{c['dir']}",
                     "files": [f["name"] for f in facts["files"]], "glyphs": facts["glyphs"], "notes": facts["notes"]})
        for n, f in enumerate(facts["files"]):
            dst = os.path.join(work, f"{i}-{n}.woff2")
            brand.make_web_font(os.path.join(root, facts["dir"], f["name"]), dst, keep)
            with open(dst, "rb") as fh:
                uri = "data:font/woff2;base64," + base64.b64encode(fh.read()).decode()
            lo, hi = f["weights"]["min"], f["weights"]["max"]
            embeds.append(f"@font-face {{ font-family: {choicepage.quote_family(rows[-1]['family'])}; src: url({uri}) format('woff2'); "
                          f"font-weight: {lo:g}{'' if lo == hi else f' {hi:g}'}; font-style: {'italic' if f['italic'] else 'normal'}; "
                          "font-display: block; }")
    return rows, embeds


def build(company, candidates, wanted):
    import html as htmllib
    try:
        with open(candidates, encoding="utf-8") as fh:
            spec = json.load(fh)
    except (OSError, ValueError) as e:
        raise Refused(f"cannot read {candidates} as JSON ({e})")
    checks = os.path.join(company, ".ouroboric", "checks")
    if not os.path.isfile(os.path.join(checks, "brand.py")):
        raise Refused(f"{company} is not a company folder: no .ouroboric/checks/brand.py")
    sys.path.insert(0, os.path.abspath(checks))
    import brand
    stage = pick_stage(company, wanted)
    e = htmllib.escape
    pool = curated()
    ref = pool.get("ref", "")
    directions = [d for d in pool["directions"] if not spec.get("directions") or d["id"] in spec["directions"]]
    by_id = {f["id"]: f for f in pool["faces"]}
    pool_dirs = {f["dir"]: f["id"] for f in pool["faces"] if isinstance(f.get("dir"), str)}
    languages = [str(x) for x in spec.get("languages") or []] or ["en"]
    sample = {"name": "Your company name", "tagline": "What you do, in a line",
              "about": "A short paragraph about the company, in the words its clients read.", **(spec.get("sample") or {})}
    keep = set(sample["name"] + sample["tagline"] + sample["about"] + UI_WORDS)
    base = library.library() if os.environ.get("ASGARD_FONTS_BASE") else f"https://github.com/google/fonts/raw/{ref}/ofl"
    root = library.downloads()
    taste = choicepage.saved_choice(company, "type-taste") or {}
    depth = choicepage.saved_choice(company, "type-depth") or {}
    likes = (taste.get("result") or {}).get("likes") or []
    liked_dirs = (taste.get("result") or {}).get("directions") or []
    start = {d["id"]: [f["id"] for f in pool["faces"] if f.get("direction") == d["id"] and f.get("tier") == "start"] for d in directions}
    deeper = {d["id"]: [f["id"] for f in pool["faces"] if f.get("direction") == d["id"] and f.get("tier") == "deeper"] for d in directions}
    saved = choicepage.saved_choice(company, STEPS[stage])
    choice = (saved or {}).get("choice") or {}

    def specimen(row, mark=""):
        fam = f"font-family: {choicepage.quote_family(row['family'])}, {FALLBACK[row['kind']]}"
        return (f'<div class="spec" data-face="{e(row["id"])}"><p class="tag">{e(row["family"])}{mark}</p>'
                f'<p class="nm" style="{fam}">{e(sample["name"])}</p><p class="tg" style="{fam}">{e(sample["tagline"])}</p>'
                f'<p class="ab" style="{fam}">{e(sample["about"])}</p></div>')

    def name_only(f):
        # A brand family the library cannot offer: its name and the note, no preview — there is no file to set it in,
        # so the card sets no font-family and registers no font.
        return (f'<div class="spec" data-face="{e(f["id"])}"><p class="tag">{e(f["family"])} (the brand\'s current font)</p>'
                f'<p class="ab">{e(f["note"])}</p></div>')

    cards, data, ids = [], {"mode": stage, "fallback": FALLBACK}, []
    brand_ids, deferred = [], []  # deferred: brand families the library cannot offer, shown by name only
    deferred_ids = set()  # the folders already deferred: two family strings for one folder show one card, not two
    extra_body = ""
    if stage == "taste":
        shown = [d for d in directions if start[d["id"]]]
        ids = [i for d in shown for i in start[d["id"]]]
        for fam in brand_fonts(company):
            hit = next((f["id"] for f in pool["faces"] if f["family"].lower() == fam.strip().lower()), None)
            if not hit:
                # A family whose letters spell a pool face's library folder is that face: shown as it, marked as the
                # brand's — never left out of the page, never fetched a second time under its folder.
                hit = pool_dirs.get(folder_of(fam))
            if hit:
                if hit not in brand_ids:
                    brand_ids.append(hit)
                continue
            cand, why = resolve(fam, by_id, ref, base, pool_dirs)  # a family the pool does not hold: its library folder, if the library has one
            if cand:
                by_id[cand["id"]] = cand
                brand_ids.append(cand["id"])
            elif why != LEFT_OUT and folder_of(fam) not in deferred_ids:
                # No face for it, but never dropped in silence: the page names it with the note, as no face — it has
                # no facts, no files and no @font-face, and gather() and the refusal below never see it.
                deferred_ids.add(folder_of(fam))
                deferred.append({"id": folder_of(fam), "family": fam, "kind": "sans", "note": name_note(why)})
        if brand_ids:
            ids = list(dict.fromkeys(brand_ids + ids))
    elif stage == "depth":
        if not taste:
            raise Refused("the depth page needs the taste saved first: build and save the taste page (brand.sh type-page DIR CANDIDATES), "
                          "then run this again")
        shown = [d for d in directions if d["id"] in liked_dirs]
        # A brand font liked on taste carries into depth: the brand's families are resolved again here, from the
        # same listing the taste page used, so a liked brand face joins the map and shows with facts read from its
        # files, like any liked face. A family the library cannot offer was never loadable, so it carries nothing
        # and no facts are invented for it.
        pool_fams = {f["family"] for f in pool["faces"]}
        for fam in brand_fonts(company):
            if fam in pool_fams or folder_of(fam) not in likes:
                continue
            cand, _ = resolve(fam, by_id, ref, base, pool_dirs)  # a liked family the library offers: its face joins the map
            if cand and cand["id"] not in by_id:
                by_id[cand["id"]] = cand
        ids = list(dict.fromkeys([i for i in likes if i in by_id] + [i for d in shown for i in deeper[d["id"]]]))
    else:
        favourites = (depth.get("result") or {}).get("favourites") or likes
        allstart = [f["id"] for f in pool["faces"] if f.get("tier") == "start"]
        # The roles page offers the brand's current fonts (type-brand-T005): every role whose tokens.json names a family
        # offers that face first, and starts on it, unless a saved choice names the role. The family resolves as the
        # taste page resolved it — a pool face by its family name, else its library folder from the same listing — and a
        # family the library cannot offer is a name-only entry: the full record a role's pick needs, but no facts
        # invented for it, and gather() never sees it. A role with no brand face keeps today's behaviour.
        seen, taken, brand_of = {}, set(), {}
        for r, fam in role_families(company).items():
            if fam in seen:
                brand_of[r] = seen[fam]
                continue
            hit = next((f["id"] for f in pool["faces"] if f["family"].lower() == fam.strip().lower()), None)
            if not hit:
                # A family whose letters spell a pool face's library folder is that face: offered as it, marked as the
                # brand's — never left out, never fetched a second time under its folder.
                hit = pool_dirs.get(folder_of(fam))
            if hit:
                seen[fam] = hit
                brand_of[r] = hit
                continue
            cand, why = resolve(fam, by_id, ref, base, pool_dirs)
            if cand and cand["id"] not in taken:
                by_id[cand["id"]] = cand
                seen[fam] = cand["id"]
                brand_of[r] = cand["id"]
            elif why != LEFT_OUT and folder_of(fam) not in taken:
                # No face for it, but never dropped in silence: the role still offers the brand's font, by name only.
                # resolve already said why on stderr.
                taken.add(folder_of(fam))
                seen[fam] = folder_of(fam)
                brand_of[r] = folder_of(fam)
                deferred.append({"id": folder_of(fam), "family": fam, "kind": "sans", "note": name_note(why),
                                 "glyphs": {}, "weights": [], "files": [], "licence": "unknown", "source": None})
        # The filter runs after the brand loop, not before: a face the founder liked on taste that is not a pool face
        # — one the loop fetched from the library for a brand family — is not dropped for being unknown to the pool
        # when the loop resolved it, and joins the offering of every role it suits.
        favourites = [i for i in dict.fromkeys(favourites) if i in by_id]
        offered, fallback = {}, {}
        for r in ROLES:
            # A face the library fetched for a brand family carries no curated suits, and suits every role as gather()
            # already defaults it; a pool face keeps its own suits.
            liked = [i for i in favourites if r in by_id[i].get("suits", list(ROLES))]
            head = brand_of.get(r)
            # The brand's face for a role and one the founder liked can be the same face: offered once, the brand's first.
            mine = list(dict.fromkeys(([head] if head else []) + liked))
            if not liked:
                # No liked face suits this role, so the start-tier faces that do are offered — even when the role has a
                # brand face: the offering gains the brand face, it does not replace the rest.
                fallback[r] = True
                mine += [i for i in allstart if r in by_id[i].get("suits", []) and i not in mine]
            offered[r] = mine
        ids = list(dict.fromkeys(i for r in ROLES for i in offered[r] if i in by_id))
        shown = []
    if not ids:
        raise Refused("there are no faces to show: check the candidates file's directions")
    with tempfile.TemporaryDirectory() as work:
        rows, embeds = gather(brand, ids, by_id, ref, base, root, languages, keep, work)
    row = {r["id"]: r for r in rows}
    if stage == "taste":
        data["directions"] = [{"id": d["id"], "start": start[d["id"]]} for d in shown]
        if brand_ids or deferred:
            cards.append(f'<section class="card" data-card="brand" hidden><h2>The brand\'s own fonts</h2>'
                         f'<p>These are the fonts the brand uses today, shown beside the styles to choose from. '
                         f'The ones the library cannot offer — or holds more font files for — are shown by name only, without a preview.</p>'
                         f'<div class="specimens">{"".join(specimen(row[i], " (the brand\'s current font)") for i in brand_ids)}'
                         f'{"".join(name_only(f) for f in deferred)}</div></section>')
        for d in shown:
            faces = [row[i] for i in start[d["id"]]]
            cur = choice.get("like-" + d["id"], "neither")
            if cur not in [f["id"] for f in faces] + ["both", "neither"]:
                cur = "neither"
            option = lambda value, text: (f'<label><input type="radio" name="like-{e(d["id"])}" value="{e(value)}"'
                                          f'{" checked" if cur == value else ""}> {e(text)}</label>')
            opts = "".join(option(f["id"], f["family"]) for f in faces)
            both = option("both", "Both") if len(faces) > 1 else ""
            neither = option("neither", "Neither")
            cards.append(f'<section class="card" data-card="like-{e(d["id"])}" hidden><h2>{e(d["name"])}</h2><p>{e(d["text"])}</p>'
                         f'<div class="specimens">{"".join(specimen(f) for f in faces)}</div><p><strong>Which do you like?</strong></p>'
                         f'<fieldset data-option-group="like-{e(d["id"])}"><div class="tabs">{opts}{both}{neither}</div></fieldset></section>')
        intro = ("Look at one style at a time, in your own words. Say which you like; you do not have to like any. "
                 "Later you can go deeper in the styles you liked.")
        title = "What do you like?"
        step = "type-taste"
    elif stage == "depth":
        data["directions"] = [{"id": d["id"], "deeper": deeper[d["id"]]} for d in shown]
        data["likes"] = [i for i in likes if i in by_id]
        for d in shown:
            if not deeper[d["id"]]:
                continue
            mine = [row[i] for i in likes if i in row and row[i]["direction"] == d["id"]]
            more = [row[i] for i in deeper[d["id"]]]
            chosen = choice.get("more-" + d["id"], "none")
            opts = ('<label><input type="radio" name="more-%s" value="none"%s> None of these</label>' % (e(d["id"]), "" if chosen != "none" else " checked")) + "".join(
                f'<label><input type="radio" name="more-{e(d["id"])}" value="{e(f["id"])}"{" checked" if chosen == f["id"] else ""}> {e(f["family"])}</label>' for f in more)
            cards.append(f'<section class="card" data-card="more-{e(d["id"])}" hidden><h2>More {e(d["name"].lower())}</h2>'
                         f'<p>You liked this direction. Here are the faces that go further in it, next to the ones you liked.</p>'
                         f'<div class="specimens">{"".join(specimen(f, " (you liked it)") for f in mine)}{"".join(specimen(f) for f in more)}</div>'
                         f'<p><strong>Do any of these go further?</strong></p><fieldset data-option-group="more-{e(d["id"])}"><div class="tabs">{opts}</div></fieldset></section>')
        intro = "These are the styles you liked, with the faces that were held back. Pick one that goes further, if any does."
        title = "Go deeper"
        step = "type-depth"
        if not likes:
            intro = "You did not pick a face on the taste page. Go back to it, or go on to the roles with the faces to start with."
    else:
        allrow = {**row, **{f["id"]: f for f in deferred}}  # a name-only entry stands in for the face it is not
        data.update({"roles": list(ROLES), "names": {r: ROLE_INFO[r][0] for r in ROLES},
                     "needs": {r: {"weights": ROLE_INFO[r][4], "italic": ROLE_INFO[r][5]} for r in ROLES},
                     "ladder": list(LADDER), "defaults": WEIGHTS, "offered": {r: list(OFFERED[r]) for r in ROLES},
                     "roleFaces": {r: [{"id": i} for i in offered[r]] for r in ROLES}})
        picks = {}
        for r in ROLES:
            want = choice.get(f"type-{r}")
            if r in OPTIONAL_ROLES:
                picks[r] = want if want in offered[r] else "none"
            else:
                picks[r] = want if want in offered[r] else offered[r][0]
            name, job, where, seen, _, _ = ROLE_INFO[r]
            radios = "".join(f'<label><input type="radio" name="type-{r}" value="{e(i)}"{" checked" if i == picks[r] else ""}> {e(allrow[i]["family"])}</label>' for i in offered[r])
            if r in OPTIONAL_ROLES:
                radios += (f'<label><input type="radio" name="type-{r}" value="none"{" checked" if picks[r] == "none" else ""}> '
                           f'The brand does not use one</label>')
            def view(i):
                f = allrow[i]
                head = (f'<div data-view="face-{r}" data-face="{e(i)}"{"" if i == picks[r] else " hidden"}>'
                        f'<h3>{e(f["family"])}</h3><p>{e(f["note"])}</p>')
                if i not in row:
                    # A name-only pick: its name and the note, no facts — there is no file to read them from, and none
                    # are invented for it.
                    return head + "</div>"
                return (head + f'<ul class="facts"><li>Weights: {", ".join(("%g" % w["min"]) if w["min"] == w["max"] else ("%g to %g" % (w["min"], w["max"])) for w in f["weights"])}</li>'
                        f'<li>Italic: {"yes" if f["italic"] else "no"}</li><li>Licence: {e(f["licence"])}</li>'
                        + "".join(f'<li>{e(l)}: {"covers every character" if g["covers"] else ("not checked" if g["covers"] is None else str(g["missing"]) + " characters missing")}</li>'
                                  for l, g in f["glyphs"].items()) + '</ul></div>')
            views = "".join(view(i) for i in offered[r])
            def ladder(kind, i):
                want = choice.get(f"{kind}-{r}")
                face = allrow[picks[r]]
                near = lambda w: min((x for x in LADDER if any(a["min"] <= x <= a["max"] for a in face["weights"])), key=lambda x: (abs(x - w), x), default=w)
                keep = int(want) if str(want).isdigit() and int(want) in LADDER and near(int(want)) == int(want) else near(WEIGHTS[r][i])
                return "".join(f'<label><input type="radio" name="{kind}-{r}" value="{x}"{" checked" if x == keep else ""}> {x}</label>' for x in LADDER)
            asked = {"weight": ('Regular weight: what the text of this role is set in.', 0), "strong": ('Strong weight: for emphasis and headings.', 1)}
            weight_groups = "" if picks[r] == "none" else "".join(
                f'<p>{asked[k][0]}</p><fieldset data-option-group="{k}-{r}"><div class="tabs">{ladder(k, asked[k][1])}</div></fieldset>'
                for k in OFFERED[r])
            note = ('<p class="tag">None of your favourites suit this role, so these are faces that do.</p>' if fallback.get(r) else "")
            cards.append(f'<section class="card" data-card="role-{r}" hidden><h2>{e(TITLES[r])}</h2><p><strong>{e(job)}</strong></p>'
                         f'<p>Where it appears: {e(where)} How often the founder sees it: {e(seen)}</p>{note}'
                         f'<fieldset data-option-group="type-{r}"><div class="tabs">{radios}</div></fieldset>{views}{weight_groups}</section>')
        cards.append('<section class="card" data-card="summary" hidden><h2>Your typefaces</h2><p>These are the faces as you have them now. '
                     'Anything a role needs and a face does not have is listed; you may keep it, and it is written down with your reason.</p>'
                     '<ul id="warnings"></ul></section>')
        intro = "Choose how the company sounds on the page, one role at a time, from the faces you liked."
        title = "Your typefaces"
        step = "type"
    # The deferred entries are name-only: brand families the library cannot offer or holds too heavy for a face, no
    # facts invented for them. On taste they carry four keys; on roles they carry the full record a role's pick needs,
    # with empty files and weights, licence unknown and source null. Fetched by no one either way.
    data["faces"] = rows + deferred
    palette = ((choicepage.saved_choice(company, "palette") or {}).get("result") or {})
    colours = {m: {**NEUTRAL[m], **{k: v for k, v in (palette.get(m) or {}).items() if k in NEUTRAL[m]}} for m in ("light", "dark")}
    style = ""
    live = ""
    if stage == "roles":
        style = "; ".join(f"--f-{r}: {choicepage.quote_family(row[picks[r]]['family'])}, {FALLBACK[row[picks[r]]['kind']]}"
                          for r in ROLES if picks[r] in row)
        style += "; " + "; ".join(f"--w-{r}: {WEIGHTS[r][0]}; --w-{r}-strong: {WEIGHTS[r][1]}" for r in ROLES if picks[r] in row)
        panel = lambda mode: (f'<div class="panel" style="--p-bg: {colours[mode]["bg"]}; --p-text: {colours[mode]["text"]}; '
                              f'--p-muted: {colours[mode]["muted"]}; --p-accent: {colours[mode]["accent"]}; '
                              f'--p-on-accent: {colours[mode]["on-accent"]}"><p class="wm">{e(sample["name"])}</p>'
                              f'<p class="disp">{e(sample["tagline"])}</p><p class="head">About us</p>'
                              f'<p class="body">{e(sample["about"])} <strong>Bold for emphasis,</strong> <em>italic for a title.</em></p>'
                              f'<div class="ui"><span class="btn">Get in touch</span><span>Work</span><span>About</span><span>Contact</span></div>'
                              f'<p class="mono"><strong>run 4217</strong> · 0123456789</p>'
                               f'<p class="lede"><span class="drop">A</span>A short opening, in the way long writing begins.</p>'
                               f'<p class="ornline"><span class="orn">✦ ✦ ✦</span></p>'
                               f'<p class="small">{mode.capitalize()}</p></div>')
        live = f'<div class="live">{panel("light")}{panel("dark")}</div>'
    else:
        live = '<div class="favs" id="favs" aria-live="polite"></div>'
    body = (f'<div class="stage" id="stage" data-preview style="{style}">{live}<p class="progress" id="progress"></p>' + "".join(cards) +
            '<div class="nav"><button type="button" id="back">Back</button><button type="button" id="next">Next</button></div></div>')
    page = choicepage.skeleton(step, title, intro, body, data, saved, css=CSS + "".join(embeds), js=JS, company=company)
    out = os.path.join(company, choicepage.CHOICES)
    os.makedirs(out, exist_ok=True)
    with open(os.path.join(out, f"{step}.html"), "w", encoding="utf-8") as fh:
        fh.write(page)
    return stage, step


def main(argv):
    args, wanted = list(argv), None
    if "--stage" in args:
        i = args.index("--stage")
        try:
            wanted = args[i + 1]
            del args[i:i + 2]
        except IndexError:
            print("usage: brand.sh type-page DIR CANDIDATES.json [--stage taste|depth|roles]", file=sys.stderr)
            return 2
    if len(args) != 2:
        print("usage: brand.sh type-page DIR CANDIDATES.json [--stage taste|depth|roles]", file=sys.stderr)
        return 2
    try:
        stage, step = build(args[0], args[1], wanted)
    except Refused as e:
        print(f"brand.sh type-page: {e}", file=sys.stderr)
        return 2
    print(f"The {stage} page is written: {choicepage.CHOICES}/{step}.html")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
