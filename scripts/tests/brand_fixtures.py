"""Fixtures and probes for brand.test.sh, run with the brand tools' Python. No binary fixture is committed.

    brand_fixtures.py draw NAME PATH      draw the fixture PNG NAME at PATH
    brand_fixtures.py palette TOKENS      give tokens.json a full light and dark palette
    brand_fixtures.py accept TOKENS TRACE add trace.json's first proposed brand token to tokens.json as brand-1
    brand_fixtures.py trace TRACE EXPR    exit 0 when the Python expression EXPR is true of trace.json (as t)
    brand_fixtures.py dark3 TRACE         exit 0 when the first proposal's dark value reaches 3:1 on #121212
    brand_fixtures.py ico PATH            exit 0 when the ICO holds 16, 32 and 48 pixels
    brand_fixtures.py icons LOGO_DIR      exit 0 when both icons are opaque, with every mark pixel in the safe zone
    brand_fixtures.py font TOKENS DIR FAMILY FLAVOR   build an OFL font (FLAVOR ttf or woff2) in DIR, set the heading role
    brand_fixtures.py photo PATH SIZE     a sample photo, SIZE pixels on its long side
    brand_fixtures.py record IMAGERY FILE PERSON CONSENT   add a row to imagery.md's sample images table
    brand_fixtures.py ink PATH            exit 0 when the image holds more than one colour (something is drawn)
    brand_fixtures.py round PATH KIND     write a palette round of three presets (KIND: ok, light-fail, dark-fail, ...)
    brand_fixtures.py arcs PATH [flat]    a mark of three long arcs and a dot (anti-aliased on white, or flat)
    brand_fixtures.py trace-shades TRACE  write a trace.json with three shades of one token (a soft-edged logo)
    brand_fixtures.py states PAGE SELECTOR MOTION EXPR   hover and press the first match in the headless browser
                                          (MOTION: full, or reduce for a device that asks for reduced motion); exit 0
                                          when EXPR is true of d: base, hover and active, each as the browser draws it
    brand_fixtures.py iconsets DIR        icon set archives and a catalogue source naming them (file://), for the
                                          icon tools: five good sets in three groups and four that pin must refuse
"""
import json
import sys

from PIL import Image, ImageDraw

INK, PINK, LIGHT_INK = (26, 26, 26, 255), (194, 24, 91, 255), (237, 237, 237, 255)
CLEAR = (0, 0, 0, 0)


def canvas(w=1000, h=1000):
    im = Image.new("RGBA", (w, h), CLEAR)
    return im, ImageDraw.Draw(im)


def draw(name, path):
    if name == "mark":  # a two-colour mark that traces faithfully
        im, d = canvas()
        d.ellipse((120, 120, 880, 880), fill=INK)
        d.rectangle((350, 350, 650, 650), fill=PINK)
    elif name == "mark-dark":  # the same mark, drawn for dark backgrounds
        im, d = canvas()
        d.ellipse((120, 120, 880, 880), fill=LIGHT_INK)
        d.rectangle((350, 350, 650, 650), fill=PINK)
    elif name == "small-details":  # a 2 by 2 dot and a 2 by 2 hole: they stay faithful
        im, d = canvas()
        d.ellipse((120, 120, 880, 880), fill=INK)
        d.rectangle((60, 60, 61, 61), fill=INK)
        d.rectangle((300, 500, 301, 501), fill=CLEAR)
    elif name == "ring":  # a ring 2 pixels wide, which the trace breaks into 5 shapes: a gap
        im, d = canvas(1200, 1200)
        d.ellipse((150, 150, 1050, 1050), fill=INK)
        d.ellipse((60, 60, 1140, 1140), outline=INK, width=2)
    elif name == "wide":  # a wordmark much wider than tall
        im, d = canvas(2600, 1000)
        d.rectangle((100, 350, 2500, 650), fill=INK)
    elif name == "square":  # a square mark for the favicon
        im, d = canvas()
        d.rectangle((200, 200, 800, 800), fill=INK)
    elif name == "not-square":
        im, d = canvas(1000, 600)
        d.rectangle((100, 100, 900, 500), fill=INK)
    elif name == "gradient":  # many colours: gradients, not flat colours
        im, d = canvas()
        for i in range(20):
            d.rectangle((100 + i * 40, 100, 139 + i * 40, 900), fill=(i * 12, 30, 255 - i * 12, 255))
    elif name == "opaque":
        im = Image.new("RGBA", (1000, 1000), (255, 255, 255, 255))
        ImageDraw.Draw(im).ellipse((120, 120, 880, 880), fill=INK)
    elif name == "small":
        im, d = canvas(400, 400)
        d.ellipse((50, 50, 350, 350), fill=INK)
    elif name == "huge":
        im, d = canvas(8200, 600)
        d.rectangle((100, 100, 8100, 500), fill=INK)
    else:
        sys.exit(f"no fixture {name}")
    im.save(path)


GOOD = {
    "light": {"bg": "#FFFFFF", "surface": "#F5F5F5", "border": "#DDDDDD", "text": "#1A1A1A", "muted": "#555555",
              "accent": "#0B5FCC", "accent-text": "#0B5FCC", "on-accent": "#FFFFFF", "ok": "#1B6E20",
              "warn": "#8A5A00", "crit": "#B00020"},
    "dark": {"bg": "#121212", "surface": "#1E1E1E", "border": "#333333", "text": "#EDEDED", "muted": "#B0B0B0",
             "accent": "#6EA8FE", "accent-text": "#6EA8FE", "on-accent": "#121212", "ok": "#81C784",
             "warn": "#FFB74D", "crit": "#EF9A9A"},
}


def luminance(h):
    c = [int(h[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    c = [x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c]
    return 0.2126 * c[0] + 0.7152 * c[1] + 0.0722 * c[2]


def load(path):
    with open(path, encoding="utf-8") as fh:
        return json.load(fh)


def save(path, data):
    with open(path, "w", encoding="utf-8") as fh:
        json.dump(data, fh, indent=2)


def font(tokens, folder, family, flavor):
    import os

    from fontTools.fontBuilder import FontBuilder
    from fontTools.pens.ttGlyphPen import TTGlyphPen

    os.makedirs(folder, exist_ok=True)
    fb = FontBuilder(1000, isTTF=True)
    order = [".notdef"] + [chr(c) for c in range(0x41, 0x5B)] + [chr(c) for c in range(0x61, 0x7B)]
    fb.setupGlyphOrder(order)
    fb.setupCharacterMap({ord(g): g for g in order[1:]})
    glyphs, metrics = {}, {}
    for g in order:
        pen = TTGlyphPen(None)
        pen.moveTo((50, 0))
        pen.lineTo((300, 700))
        pen.lineTo((550, 0))
        pen.closePath()
        glyphs[g], metrics[g] = pen.glyph(), (600, 50)
    fb.setupGlyf(glyphs)
    fb.setupHorizontalMetrics(metrics)
    fb.setupHorizontalHeader(ascent=800, descent=-200)
    ps = family.replace(" ", "") + "-Regular"
    names = {"familyName": family, "styleName": "Regular"}
    if flavor != "bare":  # "bare": only the family and style names, a font the renderer cannot load
        names.update({"uniqueFontIdentifier": f"1.000;TEST;{ps}", "fullName": f"{family} Regular", "psName": ps,
                      "version": "Version 1.000"})
    fb.setupNameTable(names)
    fb.setupOS2(usWeightClass=400, fsType=0)
    fb.setupPost()
    if flavor == "woff2":
        fb.font.flavor = "woff2"
    fb.save(os.path.join(folder, f"Test-Regular.{'ttf' if flavor == 'bare' else flavor}"))
    with open(os.path.join(folder, "OFL.txt"), "w", encoding="utf-8") as fh:
        fh.write("SIL OPEN FONT LICENSE Version 1.1 - 26 February 2007\n")
    t = load(tokens)
    rel = os.path.relpath(folder, os.path.dirname(tokens))
    for role in ("wordmark", "display", "heading", "body", "ui", "mono"):
        t["type"]["fonts"][role].update({"family": family, "fallback": "serif", "weights": [400], "files": rel,
                                         "licence": "OFL-1.1", "source": "https://example.org/fonts"})
    save(tokens, t)


def face(folder, family, name, chars, weight, italic, axis, licence, shape="-"):
    """A font file and its licence file in `folder`, as the library publishes a family: `axis` is "wght" for a
    variable font with a weight axis from 300 to 700 (and "wght,ital" with an italic axis too), else "-"."""
    import os

    from fontTools.fontBuilder import FontBuilder
    from fontTools.pens.ttGlyphPen import TTGlyphPen

    os.makedirs(folder, exist_ok=True)
    chars = "".join(chr(int(c, 16)) for c in chars.split(",")) if chars != "-" else "ABCabc"
    order = [".notdef"] + ["g%04X" % ord(c) for c in chars]
    fb = FontBuilder(1000, isTTF=True)
    fb.setupGlyphOrder(order)
    fb.setupCharacterMap({ord(c): "g%04X" % ord(c) for c in chars})
    pen = TTGlyphPen(None)
    pen.moveTo((50, 0))
    pen.lineTo((300, 700))
    pen.lineTo((550, 0))
    pen.closePath()
    glyph = pen.glyph()
    glyphs = {g: glyph for g in order}
    if shape in ("ring", "narrow", "tall") and "g006F" in glyphs:  # the letter o with a counter: wide, or a narrow slot
        ring = TTGlyphPen(None)
        ring.moveTo((50, 0))
        ring.lineTo((50, 700))
        ring.lineTo((650, 700))
        ring.lineTo((650, 0))
        ring.closePath()
        inner = {"ring": (150, 100, 550, 600), "narrow": (320, 100, 380, 600), "tall": (220, 100, 480, 650)}[shape]
        ring.moveTo((inner[0], inner[1]))
        ring.lineTo((inner[2], inner[1]))
        ring.lineTo((inner[2], inner[3]))
        ring.lineTo((inner[0], inner[3]))
        ring.closePath()
        glyphs["g006F"] = ring.glyph()
    fb.setupGlyf(glyphs)
    fb.setupHorizontalMetrics({g: (700, 50) for g in order})
    fb.setupHorizontalHeader(ascent=800, descent=-200)
    style = "Italic" if italic == "1" else "Regular"
    ps = family.replace(" ", "") + "-" + style
    fb.setupNameTable({"familyName": family, "styleName": style, "uniqueFontIdentifier": f"1.000;TEST;{ps}",
                       "fullName": f"{family} {style}", "psName": ps, "version": "Version 1.000"})
    fb.setupOS2(usWeightClass=int(weight), fsType=0, fsSelection=1 if italic == "1" else 0x40)
    fb.setupPost()
    if italic == "1":
        fb.font["head"].macStyle = 2
    if axis != "-":
        axes = [("wght", 300, 400, 700, "Weight")] + ([("ital", 0, 0, 1, "Italic")] if "ital" in axis else [])
        fb.setupFvar(axes=axes, instances=[])
    fb.save(os.path.join(folder, name))
    text = {"ofl": "SIL OPEN FONT LICENSE Version 1.1 - 26 February 2007\n",
            "unknown": "Commercial font licence. One desktop seat.\n"}[licence]
    with open(os.path.join(folder, "OFL.txt"), "w", encoding="utf-8") as fh:
        fh.write(text)
def round_file(path, kind):
    """A palette round of three presets: `kind` says what is wrong with it (ok: nothing)."""
    import copy
    good = {m: dict(v) for m, v in GOOD.items()}
    calm, bold, pale = (copy.deepcopy(good) for _ in range(3))
    bold["light"].update({"accent": "#8A1C7C", "accent-text": "#8A1C7C"})
    bold["dark"].update({"accent": "#F0A0E6", "accent-text": "#F0A0E6"})
    pale["light"]["muted"] = "#999999" if kind == "light-fail" else good["light"]["muted"]
    pale["dark"]["muted"] = "#555555" if kind == "dark-fail" else good["dark"]["muted"]
    presets = [{"id": "calm", "name": "Calm blue", **calm}, {"id": "bold", "name": "Bold plum", **bold},
               {"id": "pale", "name": "Pale grey", **pale}]
    rnd = 1
    if kind == "five":
        presets += [{**copy.deepcopy(calm), "id": f"x{i}", "name": f"Extra {i}"} for i in range(2)]
    elif kind == "missing-key":
        del presets[0]["light"]["border"]
    elif kind == "bad-hex":
        presets[1]["dark"]["text"] = "white"
    elif kind == "dup":
        presets[1]["id"] = "calm"
    elif kind == "brand-half":
        presets[0]["light"]["brand-1"] = "#C2185B"
    elif kind == "round4":
        rnd = 4
    elif kind == "brand-ok":
        presets[0]["light"]["brand-1"] = "#C2185B"
        presets[0]["dark"]["brand-1"] = "#F06292"
    doc = {"round": rnd, "presets": presets}
    if kind in ("roles", "roles-fail"):
        presets[0]["mood"] = "Calm and clear, like a quiet morning"
        presets[1]["mood"] = "Confident, with a touch of drama"
        presets[2]["mood"] = "Soft and light"
        doc["roles"] = {
            "accent": [{"id": "deeper", "name": "Deeper", "light": "#0A4FA8", "dark": "#8FBBFF"},
                       {"id": "same", "name": "As the first preset has it", "light": good["light"]["accent"], "dark": good["dark"]["accent"]}],
            "muted": [{"id": "fainter", "name": "Fainter", "light": "#BBBBBB" if kind == "roles-fail" else "#666666",
                       "dark": "#9A9A9A"}]}
    save(path, doc)


def arcs(path, flat):
    """A mark of three long arcs and a dot, 1400 pixels square: anti-aliased on white (a logo as an image generator
    makes it), or `flat`: the same, flattened to three colours on a transparent background, but not enlarged."""
    k, size = 4, 1400
    big = Image.new("RGB", (size * k, size * k), (255, 255, 255))
    d = ImageDraw.Draw(big)
    c = size * k / 2
    for r, a0, a1 in ((0.42, 200, 520), (0.30, 20, 330), (0.18, 100, 400)):
        radius = r * size * k
        d.arc((c - radius, c - radius, c + radius, c + radius), a0, a1, fill=(26, 26, 26), width=80 * k)
    d.ellipse((c - 0.05 * size * k, c - 0.05 * size * k, c + 0.05 * size * k, c + 0.05 * size * k), fill=(194, 24, 91))
    im = big.resize((size, size), Image.LANCZOS)
    if flat:
        pal = Image.new("P", (1, 1))
        pal.putpalette([255, 255, 255, 26, 26, 26, 194, 24, 91] + [0] * (256 * 3 - 9))
        q = im.quantize(palette=pal, dither=Image.Dither.NONE)
        im = q.convert("RGB")
        im.putalpha(q.point([0] + [255] * 255, "L"))
    im.save(path)


def optionpage(path, kind, font_uri=""):
    """A small choice page built the way the shared module builds them, with options that do or do not change it."""
    import os
    import sys as _sys
    _sys.path.insert(0, os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "brand"))
    import choicepage
    rules = {"a": "color: #aa0000;", "b": "color: #0000aa;", "c": "color: #aa0000;" if kind == "dead" else "color: #00aa00;"}
    if kind == "dark-only":   # c looks like a in light mode, and differs in dark mode
        rules = {"a": "color: #aa0000;", "b": "color: #0000aa;", "c": "color: #aa0000;"}
    radios = "".join(f'<label><input type="radio" name="tone" value="{v}"{" checked" if v == "a" else ""}> {v}</label>'
                     for v in ("a", "b", "c"))
    css = "".join(f'[data-tone="{v}"] .sample {{ {r} }}' for v, r in rules.items())
    if kind == "dark-only":
        css += '@media (prefers-color-scheme: dark) { [data-tone="c"] .sample { color: #00aa00; } }'
    face_css = ""
    if kind in ("face-ok", "face-broken"):
        src = font_uri if kind == "face-ok" else "data:font/ttf;base64,AAAA"
        face_css = f"@font-face {{ font-family: 'Probe Face'; src: url({src}) format('truetype'); }}"
    style = 'style="font-family: "Probe Face", serif"' if kind == "double-quoted" else \
        f'style="font-family: {choicepage.quote_family("Probe Face")}, serif"'
    body = (f'<fieldset data-option-group="tone"><legend>Tone</legend>{radios}</fieldset>'
            f'<div data-preview data-tone="a" id="preview"><p class="sample" {style}>Sample text</p>'
            + ('<img alt="broken" src="data:image/png;base64,AAAA">' if kind == "broken-image" else "") + "</div>"
            "<script>document.querySelectorAll('input[name=tone]').forEach(function(r){r.addEventListener('change',function(){"
            "document.getElementById('preview').dataset.tone=r.value;});});</script>")
    saved = {"choice": {"tone": "b"}, "reason": "I like the blue"} if kind == "saved" else None
    if kind == "unrestored":
        saved = {"choice": {"tone": "b"}, "reason": "x"}
    html = choicepage.skeleton("playground", "Fixture", "A fixture.", body, {}, saved, css=css + face_css,
                               restore=(kind != "unrestored"))
    open(path, "w", encoding="utf-8").write(html)


def states(path, selector, reduce):
    """The first match of selector at rest, under the pointer and pressed: its computed style, the boxes it is drawn in
    (a transform that takes effect changes them; one on a run of text inside a line does not) and its pixels."""
    from playwright.sync_api import sync_playwright
    read = """el => { const s = getComputedStyle(el); return {
        filter: s.filter, transform: s.transform, line: s.textDecorationLine,
        property: s.transitionProperty, duration: s.transitionDuration, easing: s.transitionTimingFunction,
        motion: s.getPropertyValue("--motion-duration").trim(), curve: s.getPropertyValue("--motion-easing").trim(),
        width: el.getBoundingClientRect().width,
        boxes: [...el.getClientRects()].map(b => [b.x, b.y, b.width, b.height].map(v => Math.round(v * 10) / 10)) }; }"""
    settle = ("el => new Promise(done => requestAnimationFrame(() => requestAnimationFrame(() => "
              "Promise.all(el.getAnimations().map(a => a.finished)).then(() => done()))))")
    with sync_playwright() as p:
        browser = p.chromium.launch()
        page = browser.new_page(viewport={"width": 1280, "height": 900}, reduced_motion="reduce" if reduce else "no-preference")
        page.goto("file://" + path)
        page.wait_for_load_state("load")
        page.evaluate("document.fonts.ready.then(() => true)")
        el = page.locator(selector).first
        el.scroll_into_view_if_needed()

        def now():
            el.evaluate(settle)
            return {**el.evaluate(read), "pixels": el.screenshot()}

        d = {"base": now()}
        x, y = el.evaluate("""el => { const b = [...el.getClientRects()].sort((a, b) => b.width - a.width)[0];
            return [b.x + b.width / 2, b.y + b.height / 2]; }""")
        page.mouse.move(x, y)
        d["hover"] = now()
        page.mouse.down()
        d["active"] = now()
        browser.close()
    return d


MINIMUM = ("check", "lock", "sun", "moon", "heart", "trash", "pencil", "upload", "download", "eye", "eye-off", "search", "menu",
           "close", "plus", "chevron-left", "chevron-right", "chevron-down", "user", "settings", "image", "link", "share",
           "calendar", "star", "alert", "info", "minus", "fit", "monitor", "pause", "file")
TASTE = ["check", "close", "plus", "search", "menu", "user", "heart", "star", "sun", "moon", "trash", "settings"]
MIT = ("MIT License\n\nCopyright (c) 2026 Example Icons\n\nPermission is hereby granted, free of charge, to any person obtaining a "
       "copy of this software and associated documentation files (the \"Software\"), to deal in the Software without "
       "restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, "
       "and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the "
       "following conditions:\n\nThe above copyright notice and this permission notice shall be included in all copies or "
       "substantial portions of the Software.\n\nTHE SOFTWARE IS PROVIDED \"AS IS\", WITHOUT WARRANTY OF ANY KIND.\n")
ISC = ("ISC License\n\nCopyright (c) 2026 Example Icons\n\nPermission to use, copy, modify, and/or distribute this software for "
       "any purpose with or without fee is hereby granted, provided that the above copyright notice and this permission "
       "notice appear in all copies.\n\nTHE SOFTWARE IS PROVIDED \"AS IS\" AND THE AUTHOR DISCLAIMS ALL WARRANTIES.\n")
APACHE = ("\n                                 Apache License\n                           Version 2.0, January 2004\n"
          "                        http://www.apache.org/licenses/\n\n   TERMS AND CONDITIONS FOR USE, REPRODUCTION, AND "
          "DISTRIBUTION\n\n   Licensed under the Apache License, Version 2.0 (the \"License\").\n")


def icon_svg(k, i, style, colour):
    """One fixture icon: set k, icon i, in a style; each set, icon and style draws differently."""
    if style == "outline":
        return (f'<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="{colour}" '
                f'stroke-width="{1.5 + k * 0.25}"><circle cx="12" cy="12" r="{3 + (i % 8)}"/><path d="M{2 + k} 3 L21 {4 + i % 15}"/></svg>')
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><title>icon {i}</title>'
            f'<rect x="{2 + k}" y="{2 + i % 9}" width="{8 + i % 10}" height="{6 + k * 2}" rx="{k}"/><circle cx="17" cy="17" r="{2 + k}"/></svg>')


def ownicons(identity, tokens_path):
    """The company's own icon set, drawn for it: every icon of the minimum list in the text colour, and tokens.json naming it."""
    import os
    folder = os.path.join(identity, "icons")
    os.makedirs(folder, exist_ok=True)
    for i, n in enumerate(MINIMUM):
        with open(os.path.join(folder, n + ".svg"), "w", encoding="utf-8") as fh:
            fh.write(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2">'
                     f'<circle cx="12" cy="12" r="{3 + i % 8}"/><path d="M3 3 L21 {4 + i % 15}"/></svg>\n')
    t = load(tokens_path)
    t["icons"] = {"set": "Example Studio's own set", "path": "own", "version": "1", "style": "outline", "files": "icons",
                  "licence": "LicenseRef-own", "source": "drawn for Example Studio"}
    t.setdefault("components", {})["icons"] = "outline"
    with open(tokens_path, "w", encoding="utf-8") as fh:
        json.dump(t, fh, indent=2)


def iconsets(out):
    import hashlib
    import io
    import os
    import tarfile
    import zipfile
    os.makedirs(out, exist_ok=True)

    def archive(name, files, kind):
        path = os.path.join(out, name)
        if kind == "zip":
            with zipfile.ZipFile(path, "w") as z:
                for n, data in files.items():
                    z.writestr(n, data)
        else:
            with tarfile.open(path, "w:gz") as t:
                for n, data in files.items():
                    raw = data.encode()
                    info = tarfile.TarInfo(n)
                    info.size = len(raw)
                    t.addfile(info, io.BytesIO(raw))
        return path, hashlib.sha256(open(path, "rb").read()).hexdigest()

    def entry(k, sid, name, group, tier, licence, text, styles, kind="tgz", names=None, colour="currentColor", drop=(),
              licence_url=False, extra=("camera",)):
        names = names or {}
        prefix = "package/" if kind == "tgz" else ""
        files = {}
        patterns = {}
        for style, folder in styles.items():
            patterns[style] = prefix + folder + "/{name}.svg"
            for i, n in enumerate(list(MINIMUM) + list(extra)):
                if n in drop:
                    continue
                files[patterns[style].replace("{name}", names.get(n, n))] = icon_svg(k, i, style, colour)
        e = {"id": sid, "name": name, "group": group, "tier": tier, "version": f"{k}.0.0", "licence": licence,
             "source": f"https://example.com/{sid}/releases/{k}.0.0", "styles": patterns, "names": names,
             "note": f"{name}, a fixture set."}
        if licence_url:
            path = os.path.join(out, f"{sid}-LICENSE")
            open(path, "w").write(text)
            e["licence_url"] = "file://" + path
        else:
            files[prefix + "LICENSE"] = text
            e["licence_file"] = prefix + "LICENSE"
        path, sha = archive(f"{sid}.{'zip' if kind == 'zip' else 'tgz'}", files, kind)
        e["archive"] = "file://" + path
        e["sha256"] = sha
        return e

    groups = [{"id": "line", "name": "Line icons", "text": "Drawn with strokes, calm and precise."},
              {"id": "round", "name": "Rounded icons", "text": "Soft shapes, friendly."},
              {"id": "solid", "name": "Solid icons", "text": "Strong fills, many weights."}]
    good = [entry(1, "lineone", "Line One", "line", "start", "MIT", MIT, {"outline": "icons/outline", "filled": "icons/filled"},
                  names={"close": "x", "menu": "menu-2"}),
            entry(2, "linetwo", "Line Two", "line", "start", "ISC", ISC, {"outline": "icons"}, kind="zip", colour="#141B34"),
            entry(3, "roundone", "Round One", "round", "start", "Apache-2.0", APACHE, {"outline": "regular", "filled": "filled"}),
            entry(4, "roundtwo", "Round Two", "round", "deeper", "MIT", MIT, {"outline": "svg"}),
            entry(5, "solidone", "Solid One", "solid", "start", "MIT", MIT, {"filled": "svg/filled", "outline": "svg/regular"},
                  licence_url=True)]
    bad = [entry(6, "badhash", "Bad Hash", "line", "start", "MIT", MIT, {"outline": "icons"}),
           entry(7, "wronglicence", "Wrong Licence", "line", "start", "MIT", ISC, {"outline": "icons"}),
           entry(8, "limited", "Limited", "line", "start", "MIT",
                 MIT + "\nYou may not use the Icons as a logo, trademark or brand identity of a company.\n", {"outline": "icons"}),
           entry(9, "missing", "Missing", "line", "start", "MIT", MIT, {"outline": "icons"}, drop=("eye-off",))]
    bad[0]["sha256"] = "0" * 64
    save(os.path.join(out, "source.json"), {"taste": TASTE, "groups": groups, "sets": good})
    save(os.path.join(out, "source-bad.json"), {"taste": TASTE, "groups": groups, "sets": good[:1] + bad})


def main(args):
    cmd = args[0]
    if cmd == "draw":
        draw(args[1], args[2])
    elif cmd == "font":
        font(*args[1:5])
    elif cmd == "photo":
        size = int(args[2])
        im = Image.new("RGB", (size, size * 2 // 3), (120, 140, 160))
        ImageDraw.Draw(im).ellipse((size // 4, size // 8, size * 3 // 4, size // 2), fill=(200, 160, 120))
        im.save(args[1])
    elif cmd == "trace-shades":  # a trace.json whose dark shades all map to one token, as a real soft-edged logo gives
        shades = ["#2D2523", "#2E2524", "#2E2624"]
        light = [{"traced": s, "token": "text", "value": "#1A1A1A", "delta": 0.01} for s in shades]
        light.append({"traced": "#9C5650", "token": "accent", "value": "#0B5FCC", "delta": 0.0})
        dark = [{"token": "text", "value": "#EDEDED"} for _ in shades] + [{"token": "accent", "value": "#6EA8FE"}]
        save(args[1], {"inputs": {}, "tracer": {"name": "vtracer", "version": "0.6.15", "params": {}},
                       "modes": {"light": {"from": "given", "mismatch": 0.0, "shapes": [1, 1], "holes": [0, 0],
                                           "colour_delta": 0.0, "colours": light},
                                 "dark": {"from": "derived", "colours": dark}},
                       "proposed_brand_tokens": [], "gaps": [], "faithful": True})
    elif cmd == "face":  # face FOLDER FAMILY FILE CHARS(hex,hex|-) WEIGHT ITALIC(0|1) AXIS LICENCE [SHAPE]
        face(*args[1:10])
    elif cmd == "json-get":  # json-get FILE PYTHON-EXPRESSION: print the value
        print(eval(args[2], {"d": load(args[1])}))
    elif cmd == "round":  # round PATH KIND
        round_file(args[1], args[2])
    elif cmd == "json":  # json FILE PYTHON-EXPRESSION: exit 0 when the expression is true of d
        return 0 if eval(args[2], {"d": load(args[1])}) else 1
    elif cmd == "page":  # page HTML EXPRESSION: exit 0 when the expression is true of the page's data (as d)
        import re
        text = open(args[1], encoding="utf-8").read()
        data = json.loads(re.search(r'<script type="application/json" id="data">(.*?)</script>', text, re.S).group(1))
        return 0 if eval(args[2], {"d": data, "html": text}) else 1
    elif cmd == "has-colour":  # has-colour PNG HEX: some opaque pixel has exactly this colour
        want = tuple(int(args[2][i:i + 2], 16) for i in (1, 3, 5))
        im = Image.open(args[1]).convert("RGBA")
        return 0 if any(c[:3] == want and c[3] == 255 for _, c in im.getcolors(1 << 24)) else 1
    elif cmd == "fontdata":  # fontdata: print a small TTF as a data: URI
        import base64
        import io

        from fontTools.fontBuilder import FontBuilder
        from fontTools.pens.ttGlyphPen import TTGlyphPen
        fb = FontBuilder(1000, isTTF=True)
        fb.setupGlyphOrder([".notdef", "A"])
        fb.setupCharacterMap({65: "A"})
        pen = TTGlyphPen(None)
        pen.moveTo((0, 0))
        pen.lineTo((500, 700))
        pen.lineTo((1000, 0))
        pen.closePath()
        fb.setupGlyf({".notdef": pen.glyph(), "A": pen.glyph()})
        fb.setupHorizontalMetrics({".notdef": (1000, 0), "A": (1000, 0)})
        fb.setupHorizontalHeader(ascent=800, descent=-200)
        fb.setupNameTable({"familyName": "Probe Face", "styleName": "Regular"})
        fb.setupOS2()
        fb.setupPost()
        buf = io.BytesIO()
        fb.save(buf)
        print("data:font/ttf;base64," + base64.b64encode(buf.getvalue()).decode())
    elif cmd == "http":  # http METHOD URL [BODY [CONTENT-TYPE [TOKEN [HOST]]]]: print the status, then the body
        import urllib.error
        import urllib.request
        a = args[1:] + [""] * 6
        method, url, body, ctype, token, host = a[:6]
        headers = {}
        if ctype:
            headers["Content-Type"] = ctype
        if token:
            headers["X-Choice-Token"] = token
        if host:
            headers["Host"] = host
        data = body.encode() if body else None
        if body.startswith("@big"):
            data = b'{"choice": {"tone": "a"}, "reason": "' + b"x" * 70000 + b'"}'
        req = urllib.request.Request(url, data=data, method=method, headers=headers)
        try:
            with urllib.request.urlopen(req, timeout=10) as r:
                print(r.status)
                print(r.read().decode())
        except urllib.error.HTTPError as e:
            print(e.code)
            print(e.read().decode())
    elif cmd == "token":  # token URL: the token the served page carries
        import re
        import urllib.request
        text = urllib.request.urlopen(args[1], timeout=10).read().decode()
        print(re.search(r'window.__choiceToken = "([^"]*)"', text).group(1))
    elif cmd == "freeport":
        import socket
        sock = socket.socket()
        sock.bind(("127.0.0.1", 0))
        print(sock.getsockname()[1])
    elif cmd == "optionpage":  # optionpage PATH KIND: a choice page fixture for check-page (KIND: good, dead, dark-only, ...)
        optionpage(args[1], args[2], args[3] if len(args) > 3 else "")
    elif cmd == "browse":  # browse PAGE EXPRESSION [WIDTH]: open the page in the headless browser, 1280 pixels wide or WIDTH; exit 0 when the async expression is true
        from playwright.sync_api import sync_playwright
        with sync_playwright() as p:
            browser = p.chromium.launch()
            page = browser.new_page(viewport={"width": int(args[3]) if len(args) > 3 else 1280, "height": 900})
            page.goto("file://" + args[1])
            page.wait_for_load_state("load")
            ok = page.evaluate("async () => { return !!(" + args[2] + "); }")
            browser.close()
        return 0 if ok else 1
    elif cmd == "iconsets":  # iconsets DIR
        iconsets(args[1])
    elif cmd == "ownicons":  # ownicons IDENTITY TOKENS: the company's own icon set, named in tokens.json
        ownicons(args[1], args[2])
    elif cmd == "states":  # states PAGE SELECTOR MOTION(full|reduce) PYTHON-EXPRESSION
        d = states(args[1], args[2], args[3] == "reduce")
        ok = eval(args[4], {"d": d})
        if not ok:
            print({k: {n: v for n, v in s.items() if n != "pixels"} for k, s in d.items()})
        return 0 if ok else 1
    elif cmd == "arcs":  # arcs PATH [flat]
        arcs(args[1], len(args) > 2 and args[2] == "flat")
    elif cmd == "colours":  # colours PNG MAX: opaque pixels have at most MAX colours, and the alpha is 0 or 255
        im = Image.open(args[1]).convert("RGBA")
        found = {c[:3] for _, c in im.getcolors(1 << 24) if c[3] > 0}
        alphas = {c for _, c in im.getchannel("A").getcolors()}
        return 0 if len(found) <= int(args[2]) and alphas <= {0, 255} else 1
    elif cmd == "short":  # short PNG MIN: the short side is at least MIN pixels
        return 0 if min(Image.open(args[1]).size) >= int(args[2]) else 1
    elif cmd == "clear-corners":  # clear-corners PNG: the four corner pixels are transparent
        im = Image.open(args[1]).convert("RGBA")
        w, h = im.size
        return 0 if all(im.getpixel(p)[3] == 0 for p in ((0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1))) else 1
    elif cmd == "jpeg":  # jpeg PATH: a logo saved as a JPEG, on white
        im = Image.new("RGB", (900, 900), (255, 255, 255))
        d = ImageDraw.Draw(im)
        d.ellipse((100, 100, 800, 800), fill=(26, 26, 26))
        d.rectangle((330, 330, 570, 570), fill=(194, 24, 91))
        im.save(args[1], "JPEG", quality=70)
    elif cmd == "noisy":  # noisy PATH: a logo on a background that is not one flat colour
        im = Image.new("RGB", (800, 800))
        px = im.load()
        for y in range(800):
            for x in range(800):
                px[x, y] = ((x * 7) % 256, (y * 11) % 256, ((x + y) * 5) % 256)
        im.save(args[1])
    elif cmd == "blank":  # blank PATH: nothing but a flat background
        Image.new("RGB", (800, 800), (250, 250, 250)).save(args[1])
    elif cmd == "accepted":  # accepted TOKENS CHECK VALUE REASON
        t = load(args[1])
        t["accepted"].append({"check": args[2], "value": args[3], "reason": args[4], "by": "Alex", "date": "2026-10-28"})
        save(args[1], t)
    elif cmd == "message-colour":  # message-colour TOKENS HEX: the message colours become one distinctive colour
        t = load(args[1])
        for mode in ("light", "dark"):
            t[mode].update({"ok": args[2], "warn": args[2], "crit": args[2]})
        save(args[1], t)
    elif cmd == "lacks-colour":  # lacks-colour PNG HEX: no pixel has this colour
        im = Image.open(args[1]).convert("RGB")
        want = tuple(int(args[2][i:i + 2], 16) for i in (1, 3, 5))
        return 1 if any(c == want for _, c in (im.getcolors(1 << 24) or [])) else 0
    elif cmd == "half-width":  # half-width HTML PNG: the HTML shows the image at half its pixel width
        import re
        shown = int(re.search(r'width="(\d+)"', open(args[1], encoding="utf-8").read()).group(1))
        return 0 if Image.open(args[2]).width == 2 * shown else 1
    elif cmd == "width":  # width PNG N: the image is N pixels wide
        return 0 if Image.open(args[1]).width == int(args[2]) else 1
    elif cmd == "size":  # size PNG WxH
        return 0 if "x".join(map(str, Image.open(args[1]).size)) == args[2] else 1
    elif cmd == "ink":
        im = Image.open(args[1]).convert("RGB")
        return 0 if len(im.getcolors(1 << 24) or []) > 1 else 1
    elif cmd == "record":
        with open(args[1], "a", encoding="utf-8") as fh:
            fh.write(f"| {args[2]} | {args[3]} | {args[4]} |\n")
    elif cmd == "palette":
        t = load(args[1])
        for mode, values in GOOD.items():
            t[mode].update(values)
        save(args[1], t)
    elif cmd == "role":  # role TOKENS: the flat type.scale becomes the role shape the design's own tokens carry —
        # one record per role, each with a size (in rem) and a leading. The shape is embedded from the design's file.
        t = load(args[1])
        t["type"]["scale"] = {
            "display-xl": {"size": "3.5rem", "leading": 1.05, "weight": 700},
            "display": {"size": "2.5rem", "leading": 1.1, "weight": 700},
            "h2": {"size": "1.75rem", "leading": 1.2, "weight": 700},
            "h3": {"size": "1.375rem", "leading": 1.25, "weight": 700},
            "h4": {"size": "1.125rem", "leading": 1.3, "weight": 600},
            "body": {"size": "1.0625rem", "leading": 1.6, "weight": 400},
            "ui": {"size": "0.875rem", "leading": 1.45, "weight": 400},
            "caption": {"size": "0.75rem", "leading": 1.4, "weight": 400},
            "mono": {"size": "0.875em", "leading": 1.5, "weight": 400},
        }
        save(args[1], t)
    elif cmd == "accept":
        t = load(args[1])
        p = load(args[2])["proposed_brand_tokens"][0]
        t["light"]["brand-1"], t["dark"]["brand-1"] = p["light"], p["dark"]
        save(args[1], t)
    elif cmd == "trace":
        return 0 if eval(args[2], {"t": load(args[1])}) else 1
    elif cmd == "dark3":
        d = load(args[1])["proposed_brand_tokens"][0]["dark"]
        a, b = sorted((luminance(d), luminance("#121212")), reverse=True)
        return 0 if (a + 0.05) / (b + 0.05) >= 3 else 1
    elif cmd == "ico":
        sizes = set(Image.open(args[1]).info["sizes"])
        return 0 if {(16, 16), (32, 32), (48, 48)} <= sizes else 1
    elif cmd == "icons":
        for size in (192, 512):
            im = Image.open(f"{args[1]}/icon-{size}.png").convert("RGBA")
            if im.size != (size, size) or im.getchannel("A").getextrema() != (255, 255):
                return 1
            bg, c, r = im.getpixel((0, 0)), size / 2, 0.4 * size
            for y in range(size):
                for x in range(size):
                    if (x + 0.5 - c) ** 2 + (y + 0.5 - c) ** 2 > r * r and im.getpixel((x, y)) != bg:
                        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
