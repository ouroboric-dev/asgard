"""The icons pages of step 6f (brand tools spec §5.7): width first, then depth where the founder likes, as the typography pages.

    iconspage.py DIR [--stage taste|depth]

- taste: one card for each style group (line, rounded, solid), with the sets that start it, every set drawing the same
  twelve icons in the company's palette, corners and sizes. The founder says which the founder likes in each group, if any.
- depth: only the groups the founder liked, with the sets held back there, every icon of the minimum list in each of a set's
  styles; then the founder's set and its style, drawn on the components that carry icons, in light and dark.

A last card says what a paid collection or the company's own set needs: those are copied in by a person, not fetched.
The stage is the next one after the last saved, or --stage. The sets are Asgard's curated catalogue (icon-sets.json,
each set pinned by the SHA-256 of its release archive; ASGARD_ICON_SETS changes it): the icons are read from the pinned
archives (fetched once into ASGARD_ICONS_DIR) and embedded, cleaned to take the text colour, so no page needs a network.
"""
import html as htmllib
import json
import os
import sys

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import choicepage  # noqa: E402
import icons  # noqa: E402
import typepage  # noqa: E402

STEPS = {"taste": "icons-taste", "depth": "icons"}
CSS = """
.stage { display: grid; gap: 16px; }
.favs { border: 1px dashed var(--line); border-radius: 12px; padding: 10px 14px; display: flex; gap: 16px; flex-wrap: wrap; align-items: center; min-height: 2.4rem; }
.favs .none { color: var(--muted); font-size: .9rem; }
.favs .chip { display: inline-flex; gap: 6px; align-items: center; }
.card { background: var(--surface); border: 1px solid var(--line); border-radius: 12px; padding: 16px; display: grid; gap: 8px; }
[data-card][hidden] { display: none; }
.progress { color: var(--muted); font-size: .85rem; }
.tabs { display: flex; flex-wrap: wrap; gap: 8px; }
.tabs label { display: flex; gap: 6px; align-items: center; border: 1px solid var(--line); border-radius: 8px; padding: 6px 10px; background: var(--bg); cursor: pointer; }
.nav { display: flex; gap: 8px; }
.nav button { font: inherit; border-radius: 8px; padding: 6px 12px; cursor: pointer; border: 1px solid var(--accent); background: transparent; color: var(--accent-text); }
.sets { display: grid; grid-template-columns: repeat(auto-fit, minmax(300px, 1fr)); gap: 12px; }
.iset { border: 2px solid var(--line); border-radius: 12px; padding: 12px; background: var(--bg); display: grid; gap: 8px; }
.iset.liked { border-color: var(--accent); outline: 3px solid var(--accent); }
.iset .tag { color: var(--muted); font-size: .8rem; margin: 0; }
.iset h3 { margin: 0; font-size: 1rem; }
.modes { display: grid; grid-template-columns: 1fr; gap: 8px; }
@media (prefers-color-scheme: dark) { :root:not([data-theme="light"]) .mode[data-mode="light"] { display: none; } }
@media not (prefers-color-scheme: dark) { :root:not([data-theme="dark"]) .mode[data-mode="dark"] { display: none; } }
:root[data-theme="light"] .mode[data-mode="dark"] { display: none; }
:root[data-theme="dark"] .mode[data-mode="light"] { display: none; }
.mode { background: var(--p-bg); color: var(--p-text); border-radius: var(--p-radius); padding: 10px; display: grid; gap: 10px; }
.grid { display: flex; flex-wrap: wrap; gap: 10px; }
.ic { display: inline-flex; width: var(--ic, 24px); height: var(--ic, 24px); color: inherit; flex: none; }
.ic svg { width: 100%; height: 100%; display: block; }
.row { display: flex; gap: 8px; align-items: center; flex-wrap: wrap; }
.btn { display: inline-flex; gap: 6px; align-items: center; background: var(--p-accent); color: var(--p-on-accent); border-radius: var(--p-radius); padding: 6px 12px; font-weight: 600; font-size: .9rem; }
.field { display: inline-flex; gap: 6px; align-items: center; border: 1px solid var(--p-muted); border-radius: var(--p-radius); padding: 6px 10px; color: var(--p-muted); font-size: .9rem; min-width: 10rem; }
.chipx { display: inline-flex; gap: 4px; align-items: center; color: var(--p-accent-text); font-size: .9rem; }
.stylename { color: var(--p-muted); font-size: .75rem; margin: 0; }
.bring { margin: 0; padding-left: 1.2rem; }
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
  function set(id) { return d.sets.filter(function (s) { return s.id === id; })[0]; }
  function chips(ids) {
    var el = document.getElementById("favs");
    el.innerHTML = "";
    if (!ids.length) { var n = document.createElement("span"); n.className = "none"; n.textContent = "Nothing yet."; el.appendChild(n); return; }
    ids.forEach(function (id) {
      var s = set(id), c = document.createElement("span"), style = s.styles[0];
      c.className = "chip";
      ["check", "heart", "star"].forEach(function (n) { var i = document.createElement("span"); i.className = "ic"; i.setAttribute("data-icon", n); i.innerHTML = s.icons[style][n] || ""; c.appendChild(i); });
      c.appendChild(document.createTextNode(s.name));
      el.appendChild(c);
    });
  }
  function taste() {
    var likes = [], groups = [];
    d.groups.forEach(function (g) { var v = checked("like-" + g.id); if (v && v !== "none") { likes.push(v); groups.push(g.id); } });
    document.querySelectorAll(".iset").forEach(function (s) { s.classList.toggle("liked", likes.indexOf(s.getAttribute("data-set")) >= 0); });
    return { likes: likes, groups: groups };
  }
  function depth() {
    var s = set(checked("icon-set")) || d.sets[0];
    var inputs = Array.prototype.slice.call(document.querySelectorAll("input[name=icon-style]"));
    inputs.forEach(function (i) { i.disabled = s.styles.indexOf(i.value) < 0; });
    var now = inputs.filter(function (i) { return i.checked && !i.disabled; })[0];
    var prefer = s.styles.indexOf("outline") >= 0 ? "outline" : s.styles[0];
    if (!now) { inputs.forEach(function (i) { i.checked = i.value === prefer; }); }
    var style = checked("icon-style");
    document.querySelectorAll("#preview [data-icon], #current [data-icon]").forEach(function (el) { el.innerHTML = s.icons[style][el.getAttribute("data-icon")] || ""; });
    var words = s.name + ", " + style + " (" + s.licence + ", " + s.version + ")";
    document.getElementById("preview-name").textContent = words;
    document.getElementById("current-name").textContent = "Your set now: " + words;
    document.querySelectorAll(".iset").forEach(function (x) { x.classList.toggle("liked", x.getAttribute("data-set") === s.id); });
    return { set: s.id, name: s.name, style: style, path: "open", version: s.version, licence: s.licence, source: s.source };
  }
  function update() { if (d.mode === "taste") { chips(taste().likes); } else { depth(); } }
  window.__choiceResult = function () { return d.mode === "taste" ? taste() : depth(); };
  document.querySelectorAll("input[type=radio]").forEach(function (i) { i.addEventListener("change", update); });
  showCard(); update();
})();
"""
PREVIEW = ("menu", "sun", "moon", "search", "eye", "eye-off", "upload", "check", "alert", "info", "heart", "star", "share",
           "chevron-left", "chevron-right", "chevron-down", "user", "settings", "trash", "pencil", "close", "plus")


class Refused(Exception):
    pass


def pick_stage(company, wanted):
    if wanted:
        if wanted not in STEPS:
            raise Refused(f"the stage is taste or depth, not {wanted}")
        return wanted
    return "depth" if choicepage.saved_choice(company, "icons-taste") or choicepage.saved_choice(company, "icons") else "taste"


def look(company):
    """The company's palette (tokens.json, else the saved palette, else a neutral one), its corners and its sizes."""
    try:
        with open(os.path.join(company, "docs/7-branding/identity/tokens.json"), encoding="utf-8") as fh:
            tokens = json.load(fh)
    except (OSError, ValueError):
        tokens = {}
    saved = (choicepage.saved_choice(company, "palette") or {}).get("result") or {}
    keys = ("bg", "surface", "text", "muted", "accent", "accent-text", "on-accent")
    out = {}
    for mode in ("light", "dark"):
        base = {**typepage.NEUTRAL[mode], "accent-text": typepage.NEUTRAL[mode]["accent"]}
        for source in (saved.get(mode) or {}, tokens.get(mode) or {}):
            base.update({k: v.upper() for k, v in source.items() if k in keys and isinstance(v, str) and len(v) == 7 and v.startswith("#")})
        out[mode] = {k: base[k] for k in keys}
    radius = (tokens.get("radius") or {}).get("md") if isinstance(tokens.get("radius"), dict) else None
    out["radius"] = radius if isinstance(radius, (int, float)) and not isinstance(radius, bool) else 4
    typ = tokens.get("type") if isinstance(tokens.get("type"), dict) else {}
    sizes = typepage.scale_values(typ.get("scale"))["sizes"]
    body = sizes.get("body") if isinstance(sizes.get("body"), (int, float)) else 16
    h3 = sizes.get("h3") if isinstance(sizes.get("h3"), (int, float)) else 20
    out["sizes"] = [body, h3, round(body * 1.5)]
    return out


def read_icons(entry, styles, names):
    """{style: {name: cleaned SVG}} from the set's pinned archive."""
    path = icons.archive(entry["archive"]["url"], entry["archive"]["sha256"], entry["name"])
    arc = icons.Archive(path)
    out = {}
    for style in styles:
        out[style] = {}
        for n in names:
            try:
                out[style][n] = icons.clean(arc.read(icons.member(entry, style, n)))
            except icons.Refused as e:
                raise Refused(f"{entry['name']}: {style} {n}: {e}")
    return out


def build(company, wanted):
    if not os.path.isfile(os.path.join(company, ".ouroboric", "checks", "brand.py")):
        raise Refused(f"{company} is not a company folder: no .ouroboric/checks/brand.py")
    try:
        cat = icons.catalogue()
    except icons.Refused as e:
        raise Refused(str(e))
    stage = pick_stage(company, wanted)
    step = STEPS[stage]
    e = htmllib.escape
    saved = choicepage.saved_choice(company, step)
    choice = (saved or {}).get("choice") or {}
    lk = look(company)
    groups = cat.get("groups") or []
    by_group = {g["id"]: [s for s in cat["sets"] if s["group"] == g["id"]] for g in groups}
    if stage == "taste":
        shown_groups = [g for g in groups if any(s["tier"] == "start" for s in by_group[g["id"]])]
        sets = [s for g in shown_groups for s in by_group[g["id"]] if s["tier"] == "start"]
    else:
        taste = choicepage.saved_choice(company, "icons-taste")
        if not taste:
            raise Refused("the depth page needs the taste saved first: build and save the taste page (brand.sh icons-page DIR), "
                          "then run this again")
        result = taste.get("result") or {}
        likes = [i for i in result.get("likes") or [] if any(s["id"] == i for s in cat["sets"])]
        liked = [g for g in groups if g["id"] in (result.get("groups") or [])]
        shown_groups = liked or groups
        rest = [s for g in shown_groups for s in by_group[g["id"]] if s["id"] not in likes]
        sets = [s for i in likes for s in cat["sets"] if s["id"] == i] + rest
    if not sets:
        raise Refused("there are no icon sets to show: check the catalogue")
    rows = []
    for s in sets:
        styles = list(s["styles"])
        if stage == "taste":
            styles = ["outline"] if "outline" in styles else styles[:1]
        try:
            drawn = read_icons(s, styles, cat["taste"] if stage == "taste" else cat["minimum"])
        except icons.Refused as err:
            raise Refused(str(err))
        rows.append({"id": s["id"], "name": s["name"], "group": s["group"], "tier": s["tier"], "note": s.get("note", ""),
                     "version": s["version"], "licence": s["licence"]["spdx"], "source": s["source"],
                     "styles": list(s["styles"]) if stage == "depth" else styles, "icons": drawn})
    row = {r["id"]: r for r in rows}

    def panel(mode, inner):
        c = lk[mode]
        return (f'<div class="mode" data-mode="{mode}" style="--p-bg: {c["bg"]}; --p-text: {c["text"]}; --p-muted: {c["muted"]}; --p-accent: {c["accent"]}; '
                f'--p-accent-text: {c["accent-text"]}; --p-on-accent: {c["on-accent"]}; --p-radius: {lk["radius"]}px">{inner}</div>')

    def ic(svg, name, size=None):
        return f'<span class="ic" data-icon="{e(name)}"{f' style="--ic: {size}px"' if size else ""}>{svg}</span>'

    def specimen(r, mark=""):
        body = ""
        for style in r["styles"]:
            got = r["icons"][style]
            grid = "".join(ic(got[n], n, lk["sizes"][2]) for n in got)
            sample = (f'<div class="row"><span class="btn">{ic(got["check"], "check", lk["sizes"][0])} Done</span>'
                      f'<span class="chipx">{ic(got["heart"], "heart", lk["sizes"][1])} Saved</span></div>')
            label = f'<p class="stylename">{e(style.capitalize())}</p>' if len(r["styles"]) > 1 else ""
            body += f'{label}<div class="modes">{panel("light", "<div class=grid>" + grid + "</div>" + sample)}' \
                    f'{panel("dark", "<div class=grid>" + grid + "</div>" + sample)}</div>'
        return (f'<div class="iset" data-set="{e(r["id"])}"><h3>{e(r["name"])}{mark}</h3>'
                f'<p class="tag">{e(r["licence"])}, version {e(r["version"])}. {e(r["note"])}</p>{body}</div>')

    bring = ('<section class="card" data-card="bring" hidden><h2>A paid collection, or your own set</h2>'
             '<p>The sets here are open: free for the company\'s products, with a licence the company\'s checks know. You may '
             'instead bring one:</p><ul class="bring">'
             '<li><strong>A paid collection</strong> you buy: bring its files (SVG, one icon per file, every icon of the '
             f'minimum list) and the licence you bought them under. A person reads the licence before the company uses it. '
             f'The minimum list: {e(", ".join(cat["minimum"]))}.</li>'
             '<li><strong>Your own set</strong>, drawn for the company: on a 24 by 24 grid with 1 pixel clear at the edges, '
             'one stroke width for every icon (2 or 1.5 pixels), round or square ends and joins but not both, no colour of '
             'its own (it takes the text colour), one file per icon, named as the minimum list names it.</li></ul>'
             '<p>Tell your helper which, and hand over the files.</p></section>')
    cards = []
    data = {"mode": stage, "taste": cat["taste"], "minimum": cat["minimum"], "look": lk,
            "groups": [{"id": g["id"], "name": g["name"], "text": g["text"]} for g in shown_groups], "sets": rows}
    if stage == "taste":
        for g in shown_groups:
            mine = [r for r in rows if r["group"] == g["id"]]
            cur = choice.get("like-" + g["id"], "none")
            if cur not in [r["id"] for r in mine]:
                cur = "none"
            opts = "".join(f'<label><input type="radio" name="like-{e(g["id"])}" value="{e(r["id"])}"{" checked" if cur == r["id"] else ""}> '
                           f'{e(r["name"])}</label>' for r in mine)
            opts += f'<label><input type="radio" name="like-{e(g["id"])}" value="none"{" checked" if cur == "none" else ""}> None of these</label>'
            cards.append(f'<section class="card" data-card="like-{e(g["id"])}" hidden><h2>{e(g["name"])}</h2><p>{e(g["text"])}</p>'
                         f'<div class="sets">{"".join(specimen(r) for r in mine)}</div><p><strong>Which do you like?</strong></p>'
                         f'<fieldset data-option-group="like-{e(g["id"])}"><div class="tabs">{opts}</div></fieldset></section>')
        cards.append(bring)
        title, intro = ("What do you like?", "Look at one style of icons at a time, drawn in your colours. Say which set you "
                        "like in each; you do not have to like any. Later you can go deeper in the ones you liked.")
        live = '<div class="favs" id="favs" aria-live="polite"></div>'
    else:
        likes = [r["id"] for r in rows if r["id"] in ((choicepage.saved_choice(company, "icons-taste") or {}).get("result") or {}).get("likes", [])]
        for g in shown_groups:
            mine = [r for r in rows if r["group"] == g["id"]]
            if mine:
                cards.append(f'<section class="card" data-card="more-{e(g["id"])}" hidden><h2>{e(g["name"])}</h2><p>{e(g["text"])} '
                             'Every icon a product may name, in each style the set has.</p>'
                             f'<div class="sets">{"".join(specimen(r, " (you liked it)" if r["id"] in likes else "") for r in mine)}</div></section>')
        first = choice.get("icon-set") if choice.get("icon-set") in row else rows[0]["id"]
        prefer = "outline" if "outline" in row[first]["styles"] else row[first]["styles"][0]
        style = choice.get("icon-style") if choice.get("icon-style") in row[first]["styles"] else prefer
        set_opts = "".join(f'<label><input type="radio" name="icon-set" value="{e(r["id"])}"{" checked" if r["id"] == first else ""}> '
                           f'{e(r["name"])}</label>' for r in rows)
        style_opts = "".join(f'<label><input type="radio" name="icon-style" value="{s}"{" checked" if s == style else ""}'
                             f'{"" if s in row[first]["styles"] else " disabled"}> {s.capitalize()}</label>' for s in icons.STYLES)
        got = row[first]["icons"][style]
        pv = lambda n, size=None: ic(got.get(n, ""), n, size)  # noqa: E731
        sample = (f'<div class="row">{pv("menu")}<strong>Menu</strong> {pv("sun")}{pv("moon")} {pv("user")}{pv("settings")}</div>'
                  f'<div class="row"><span class="field">{pv("search", lk["sizes"][0])} Search</span>'
                  f'<span class="field">Password {pv("eye", lk["sizes"][0])}{pv("eye-off", lk["sizes"][0])}</span></div>'
                  f'<div class="row"><span class="btn">{pv("upload", lk["sizes"][0])} Upload</span>'
                  f'<span class="chipx">{pv("check", lk["sizes"][0])} Uploaded</span><span class="chipx">{pv("alert", lk["sizes"][0])} Too large</span>'
                  f'<span class="chipx">{pv("info", lk["sizes"][0])} About</span></div>'
                  f'<div class="row">{pv("heart")}{pv("star")}{pv("share")} {pv("chevron-left")}{pv("chevron-down")}{pv("chevron-right")} '
                  f'{pv("pencil")}{pv("trash")}{pv("plus")}{pv("close")}</div>')
        cards.append('<section class="card" data-card="choose" hidden><h2>Your icon set</h2><p>Choose the set and its style. '
                     'They are drawn here on the parts of a page that carry icons, in light and dark.</p>'
                     f'<p><strong>The set</strong></p><fieldset data-option-group="icon-set"><div class="tabs">{set_opts}</div></fieldset>'
                     f'<p><strong>The style</strong> (a set offers only the styles it has in full)</p>'
                     f'<fieldset data-option-group="icon-style"><div class="tabs">{style_opts}</div></fieldset>'
                     f'<p id="preview-name"></p><div id="preview" class="modes">{panel("light", sample)}{panel("dark", sample)}</div></section>')
        cards.append(bring)
        title, intro = ("Go deeper", "These are the styles of icons you liked, with every icon a product may name. Choose "
                        "your set and its style at the end.")
        live = ('<div class="favs" id="current" aria-live="polite">' + "".join(pv(n) for n in ("check", "heart", "star", "search", "menu", "user", "sun", "moon"))
                + '<span id="current-name"></span></div>')
    body = (f'<div class="stage" id="stage" data-preview>{live}<p class="progress" id="progress"></p>' + "".join(cards) +
            '<div class="nav"><button type="button" id="back">Back</button><button type="button" id="next">Next</button></div></div>')
    page = choicepage.skeleton(step, title, intro, body, data, saved, css=CSS, js=JS, company=company)
    out = os.path.join(company, choicepage.CHOICES)
    os.makedirs(out, exist_ok=True)
    with open(os.path.join(out, f"{step}.html"), "w", encoding="utf-8") as fh:
        fh.write(page)
    return stage, step


def main(argv):
    args, wanted = list(argv), None
    if "--stage" in args:
        i = args.index("--stage")
        if i + 1 >= len(args):
            print("usage: brand.sh icons-page DIR [--stage taste|depth]", file=sys.stderr)
            return 2
        wanted = args[i + 1]
        del args[i:i + 2]
    if len(args) != 1:
        print("usage: brand.sh icons-page DIR [--stage taste|depth]", file=sys.stderr)
        return 2
    try:
        stage, step = build(args[0], wanted)
    except Refused as err:
        print(f"brand.sh icons-page: {err}", file=sys.stderr)
        return 2
    print(f"The {stage} page is written: {choicepage.CHOICES}/{step}.html")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
