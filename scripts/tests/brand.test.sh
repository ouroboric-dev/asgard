#!/usr/bin/env bash
# Tests for brand.sh: setup, logo processing and the brand board.   scripts/tests/brand.test.sh
# (needs Python 3.12 or 3.13 for the brand tools, curl, the network for the first setup; mkdocs with the Material theme)
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
NEW="$HERE/../new-company.sh"
BRAND="$HERE/../brand.sh"
T="$(mktemp -d)"
trap 'rm -rf -- "$T"' EXIT
fail=0
# SHARD=a,b runs only those sections (CI runs one job for each); unset runs them all; an unknown name fails.
shard() { [ -z "${SHARD:-}" ] || [[ ",$SHARD," == *",$1,"* ]]; }
# SHARD=dm is the fast cycle for the design-md block alone: the scaffold and the tools setup above still run,
# the logo mass before the tools shard and the tools checks before design-md are skipped.
# `SHARD=dm bash scripts/tests/brand.test.sh` while building design-md; CI runs the full suite.
dm_only() { [ "${SHARD:-}" = "dm" ]; }
# A SHARD name that matches no section fails, naming what was asked for and what is available; the setup
# checks below the scaffold run on every path, so without this an unknown name would pass on those alone.
SECTIONS="tools fonts proposals choice pages playground dm"
if [ -n "${SHARD:-}" ]; then
  IFS=, read -r -a wanted <<<"$SHARD"
  for s in "${wanted[@]}"; do
    case " $SECTIONS " in
      *" $s "*) ;;
      *) echo "SHARD=$SHARD: no section '$s'; available sections: $SECTIONS" >&2; exit 2 ;;
    esac
  done
fi
checks=0
ID_REL=docs/7-branding/identity
REALPY="$(python3 -c 'import sys; print(sys.executable)')"
check() { checks=$((checks + 1)); local d="$1"; shift; if "$@"; then echo "ok   $d"; else echo "FAIL $d"; fail=1; fi; }
# says FILE PATTERN greps with a basic regex (no -E or -F): patterns are regexes, so e.g. space[0] is a character class, not a literal.
# shellcheck disable=SC2329 # these run through check
says() { grep -q -- "$2" "$1"; }
# shellcheck disable=SC2329
lacks_text() { ! grep -q -- "$2" "$1"; }
# shellcheck disable=SC2329
says_all() { local f="$1" p; shift; for p in "$@"; do grep -q -- "$p" "$f" || return 1; done; }

"$NEW" --name "Example Studio" --date 2026-10-27 "$T/a" >/dev/null 2>&1
git -C "$T/a" init -q -b main
git -C "$T/a" -c user.name=t -c user.email=t@example.com add -A
git -C "$T/a" -c user.name=t -c user.email=t@example.com commit -q -m scaffold

# Setup (spec §3.2). The shared cache keeps the first run's download for the next runs.
"$BRAND" setup >"$T/setup.out" 2>&1
check "setup builds the tools' environment" [ $? -eq 0 ]
"$BRAND" setup >"$T/setup2.out" 2>&1
check "a second setup with the same pins does nothing" says "$T/setup2.out" "up to date"
XDG_CACHE_HOME="$T/empty" "$BRAND" logo "$T/a" >"$T/nosetup.out" 2>&1
check "logo refuses to run without the environment, with code 2" [ $? -eq 2 ]
check "and names setup" says "$T/nosetup.out" "brand.sh setup"
XDG_CACHE_HOME="$T/empty" "$BRAND" board "$T/a" >/dev/null 2>&1
check "board refuses to run without the environment" [ $? -eq 2 ]

# A resvg binary whose SHA-256 differs from resvg.lock is refused.
mkdir -p "$T/copy/brand"
cp "$BRAND" "$T/copy/"
cp "$HERE/../brand/"* "$T/copy/brand/"
sed -i 's/^\(linux-x86_64 [^ ]*\) [0-9a-f]*$/\1 0000000000000000000000000000000000000000000000000000000000000000/' \
  "$T/copy/brand/resvg.lock"
XDG_CACHE_HOME="$T/bad" "$T/copy/brand.sh" setup >"$T/bad.out" 2>&1
check "setup refuses a resvg binary whose SHA-256 differs" [ $? -ne 0 ]
check "and says why" says "$T/bad.out" "SHA-256"
check "and leaves no environment behind" [ -z "$(find "$T/bad" -name .complete 2>/dev/null)" ]

"$BRAND" nonsense >/dev/null 2>&1
check "it refuses an unknown command" [ $? -eq 2 ]

# Logo processing (spec §5.3, with the change of 2026-10-27: the detail limit counts shapes and holes).
# Each case works in its own fresh copy of the scaffold; nothing is reset between cases.
PY="$(sed -n 's/.*(\(.*\))$/\1/p' "$T/setup2.out")/venv/bin/python"
FX="$HERE/brand_fixtures.py"
TLIBDIR="$T/typelib"; export TLIBDIR
PLAYWRIGHT_BROWSERS_PATH="$(dirname "$(dirname "$(dirname "$PY")")")/browsers"; export PLAYWRIGHT_BROWSERS_PATH
fx() { "$PY" -I "$FX" "$@"; }
# use NAME: a fresh copy of the scaffold at $T/NAME; sets C, L (its logo folder) and SRC (the founder's PNGs).
use() { C="$T/$1"; cp -R "$T/a" "$C"; L="$C/docs/7-branding/identity/logo"; SRC="$L/source"; mkdir -p "$SRC"; }
logo() { "$BRAND" logo "$C" >"$C.out" 2>&1; echo $? >"$C.code"; }
if ! dm_only; then
# shellcheck disable=SC2329 # these run through check
lcode() { [ "$(cat "$C.code")" = "$1" ]; }
# shellcheck disable=SC2329
trace() { fx trace "$L/trace.json" "$1"; }
# shellcheck disable=SC2329
svg_clean() { local f; for f in "$@"; do
  grep -q 'viewBox=' "$f" || return 1
  ! grep -q '<!--' "$f" || return 1
  ! grep -o '<[a-zA-Z][a-zA-Z]*' "$f" | sort -u | grep -qvxE '<(svg|path|style)' || return 1
done; }
# shellcheck disable=SC2329
only_logo_changed() { ! git -C "$1" status --porcelain | grep -qv 'docs/7-branding/identity/logo/'; }
# shellcheck disable=SC2329
only_choices_changed() { ! git -C "$1" status --porcelain | grep -qv 'identity/choices/'; }
# shellcheck disable=SC2329
names_pass() { (cd "$1" && .ouroboric/checks/names-check.sh); }
logo_sums() { (cd "$L" && find . -type f ! -path './source/*' -exec sha256sum {} + | sort); }

ID_REL=docs/7-branding/identity
board() { "$BRAND" board "$C" >"$C.board.out" 2>&1; echo $? >"$C.board.code"; }
# shellcheck disable=SC2329 # these run through check
bcode() { [ "$(cat "$C.board.code")" = "$1" ]; }
# shellcheck disable=SC2329
board_fresh() { "$BRAND" board --check "$C" >/dev/null 2>&1; }
# shellcheck disable=SC2329
company_fresh() { (cd "$C" && python3 .ouroboric/checks/brand.py board-fresh >/dev/null); }
# shellcheck disable=SC2329
board_stale() { ! board_fresh; }
# shellcheck disable=SC2329
company_stale() { ! company_fresh; }
# shellcheck disable=SC2329
in_order() { local f="$1" last=0 n; shift; for h in "$@"; do
  n="$(grep -n -m1 -- "^## $h" "$f" | cut -d: -f1)"; [ -n "$n" ] && [ "$n" -gt "$last" ] || return 1; last="$n"; done; }
# shellcheck disable=SC2329
brand_check_passes() { (cd "$1" && python3 .ouroboric/checks/brand.py check >"$1.bc.out" 2>&1) || { cat "$1.bc.out"; return 1; }; }
# shellcheck disable=SC2329
no_html() { ! grep -vE '^<!--.*-->$' "$1" | grep -qE '<[a-zA-Z/]'; }
# shellcheck disable=SC2329
local_only() { ! grep -qE 'https?://|\]\(/|<script' "$1"; }
# shellcheck disable=SC2329
board_images_clean() { local f; for f in "$1"/*; do
  case "$f" in
    *.png) ;;
    *.svg) ! grep -o '<[a-zA-Z][a-zA-Z]*' "$f" | sort -u | grep -qvxE '<(svg|path|rect|g|text)' || return 1 ;;
    *) return 1 ;;
  esac; done; }
# shellcheck disable=SC2329
builds() { (cd "$1" && mkdocs build --strict --quiet --config-file .ouroboric/mkdocs.yml); }
# shellcheck disable=SC2329
docs_pass() { (cd "$1" && python3 .ouroboric/checks/docs-check.py); }
board_sums() { (cd "$C/$ID_REL" && sha256sum board.md board/* applications/*); }
# shellcheck disable=SC2329
no_pycache() { [ -z "$(find "$1" -name __pycache__)" ]; }
# shellcheck disable=SC2329
no_message_swatch() { ! grep -qE '>(ok|warn|crit)</text>' "$1"; }
# shellcheck disable=SC2329
no_message_pairs() { ! grep -qE '^\| (ok|warn|crit) on ' "$1"; }
# shellcheck disable=SC2329
one_row_per_token() {   # the logo's colour table: one row for each mode and token
  [ -z "$(grep -E '^\| (light|dark) \|' "$1" | awk -F'|' '{gsub(/ /, "", $2); gsub(/ /, "", $4); print $2 "/" $4}' | sort | uniq -d)" ]; }

# The fake type library the typography and playground sections share.
TLIB="$T/typelib"; TDL="$T/typedl"
ALL="$(python3 -c 'print(",".join("%x" % c for c in range(0x20, 0x7f)))')"
fx face "$TLIB/plainface" "Plain Face" "PlainFace-Regular.ttf" "$ALL" 400 0 - ofl
fx face "$TLIB/slantface" "Slant Face" "SlantFace[wght].ttf" "$ALL" 400 0 wght ofl
fx face "$TLIB/slantface" "Slant Face" "SlantFace-Italic[wght].ttf" "$ALL" 400 1 wght ofl
fx face "$TLIB/boldface" "Bold Face" "BoldFace-Regular.ttf" "$ALL" 700 0 - ofl ring
fx face "$TLIB/penface" "Pen Face" "PenFace-Regular.ttf" "$ALL" 400 0 - ofl tall
fx face "$TLIB/softface" "Soft Face" "SoftFace-Regular.ttf" "$ALL" 400 0 - ofl narrow
fx face "$TLIB/roundface" "Round Face" "RoundFace-Regular.ttf" "$ALL" 500 0 - ofl ring
fx face "$TLIB/inkface" "Ink Face" "InkFace-Regular.ttf" "$ALL" 400 0 - ofl narrow
python3 - "$T/faces.json" "$TLIB" <<'PY'
import hashlib, json, os, sys
out, lib = sys.argv[1:]
def face(i, fam, kind, direction, tier, suits, files):
    return {"id": i, "family": fam, "dir": i + "face", "kind": kind, "direction": direction, "tier": tier, "voices": ["calm"], "suits": suits,
            "note": f"{fam} for the test.", "licence": "OFL-1.1",
            "files": [{"name": n, "sha256": hashlib.sha256(open(os.path.join(lib, i + "face", n), "rb").read()).hexdigest()} for n in files]}
SANS, SERIF, SCRIPT = ["body", "heading", "ui", "mono"], ["body", "heading", "display", "dropcap"], ["wordmark", "display", "ornament"]
json.dump({"library": "test", "ref": "0" * 40,
  "directions": [{"id": "clean", "name": "Clean sans", "text": "Plain and neutral.", "voices": ["calm"], "suits": SANS},
                 {"id": "book", "name": "Book serif", "text": "Warm and classic.", "voices": ["warm"], "suits": SERIF},
                 {"id": "pen", "name": "Pen script", "text": "Written by hand.", "voices": ["personal"], "suits": SCRIPT}],
  "faces": [face("plain", "Plain Face", "sans", "clean", "start", SANS, ["PlainFace-Regular.ttf"]),
            face("round", "Round Face", "sans", "clean", "start", SANS, ["RoundFace-Regular.ttf"]),
            face("slant", "Slant Face", "serif", "book", "start", SERIF + ["ui", "mono"], ["SlantFace[wght].ttf", "SlantFace-Italic[wght].ttf"]),
            face("bold", "Bold Face", "serif", "book", "start", SERIF, ["BoldFace-Regular.ttf"]),
            face("soft", "Soft Face", "serif", "book", "deeper", SERIF, ["SoftFace-Regular.ttf"]),
            face("pen", "Pen Face", "script", "pen", "start", SCRIPT, ["PenFace-Regular.ttf"]),
            face("ink", "Ink Face", "script", "pen", "start", SCRIPT, ["InkFace-Regular.ttf"])]}, open(out, "w"))
PY
python3 - "$T/type-cands.json" <<'PY'
import json, sys
json.dump({"languages": ["en"], "sample": {"name": "Example Studio", "tagline": "Portraits that feel like you", "about": "We photograph families the way they are, laughing and a little messy."}}, open(sys.argv[1], "w"))
PY
check_page() { "$BRAND" check-page "$C" "$1" >"$C.cp.out" 2>&1 || { cat "$C.cp.out"; return 1; }; }

# The logo proposals' fake library and candidates, shared by the proposals and the choice sections.
PLIB="$T/proplib"; PDL="$T/propdl"
LET="$(python3 -c 'print(",".join("%x" % c for c in list(range(0x41, 0x5b)) + list(range(0x61, 0x7b)) + [0x20]))')"
fx face "$PLIB/plainface" "Plain Face" "PlainFace-Regular.ttf" "$LET" 400 0 - ofl
fx face "$PLIB/ringface" "Ring Face" "RingFace-Regular.ttf" "$LET" 400 0 - ofl ring
fx face "$PLIB/narrowface" "Narrow Face" "NarrowFace-Regular.ttf" "$LET" 400 0 - ofl narrow
fx face "$PLIB/scriptface" "Script Face" "ScriptFace-Regular.ttf" "$LET" 400 0 - ofl tall
fx face "$PLIB/partface" "Part Face" "PartFace-Regular.ttf" "41,42,43" 400 0 - ofl
python3 - "$T/prop-fonts.json" <<'PY'
import json, sys
def c(i, name, group, **kw):
    return {"id": i, "family": name, "dir": i + "face", "files": [name.replace(" ", "") + "-Regular.ttf"], "group": group, **kw}
json.dump({"languages": ["en"], "candidates": [c("plain", "Plain Face", "serious"), c("ring", "Ring Face", "serious"),
    c("narrow", "Narrow Face", "serious"), c("script", "Script Face", "stylised", joined=True),
    c("part", "Part Face", "stylised")]}, open(sys.argv[1], "w"))
PY
python3 - "$T/prop.json" <<'PY'
import json, sys
json.dump({"name": "Example Studio", "faces": ["plain", "ring", "narrow", "script", "part"], "alternatives": [
    {"id": "drawn", "name": "As drawn", "strength": "Keeps the concept exactly", "risk": "The lettering is not a real typeface",
     "fails_at": 24, "image": "docs/7-branding/identity/choices/concept/wide.png", "mark": "docs/7-branding/identity/choices/concept/mark.png", "lettering": False},
    {"id": "named", "name": "Mark beside the name", "strength": "The mark works alone as the favicon",
     "risk": "The name is long at small sizes", "fails_at": 32, "mark": "docs/7-branding/identity/choices/concept/mark.png",
     "lettering": True, "layout": "beside", "symbol_in": "o"},
    {"id": "swap", "name": "Mark above the name", "strength": "Compact", "risk": "A letter is replaced by the mark",
     "mark": "docs/7-branding/identity/choices/concept/mark.png", "lettering": True, "layout": "above", "replaces_letter": "i",
     "poor_fit": {"ring": "The agent's own note about this pairing"}}]}, open(sys.argv[1], "w"))
PY
# shellcheck disable=SC2329
proposals() { ASGARD_FONTS_DIR="$PDL" "$BRAND" logo-proposals "$@" >"$C.prop.out" 2>&1; echo $? >"$C.prop.code"; }
# shellcheck disable=SC2329
ppcode() { [ "$(cat "$C.prop.code")" = "$1" ]; }
fi

if shard tools || dm_only; then
if ! dm_only; then
# Setup takes Python 3.12 or 3.13 only: a pinned package needs 3.12 or later, VTracer crashes on 3.14. On a PATH that
# holds only older interpreters, it refuses before it downloads anything. The fake python3 reports 3.11.15 and runs
# the script's own version test against that number.
OLD="$T/oldpy"; mkdir -p "$OLD"
for t in bash env cat sha256sum cut dirname uname awk mkdir; do ln -s "$(command -v "$t")" "$OLD/$t"; done
REALPY="$(python3 -c 'import sys; print(sys.executable)')"
for v in 3.11 3.10; do printf '#!/bin/sh\necho "Python %s.0"\n' "$v" >"$OLD/python$v"; done
cat >"$OLD/python3" <<SH
#!/bin/sh
[ "\$1" = -V ] && { echo "Python 3.11.15"; exit 0; }
exec "$REALPY" -I -c 'import sys; sys.version_info = (3, 11, 15); exec(sys.argv[1])' "\$2"
SH
chmod +x "$OLD/python3.11" "$OLD/python3.10" "$OLD/python3"
PATH="$OLD" XDG_CACHE_HOME="$T/oldcache" "$BRAND" setup >"$T/oldpy.out" 2>&1
check "setup refuses a machine with only Python older than 3.12, with code 2" [ $? -eq 2 ]
check "and names the versions it takes" says "$T/oldpy.out" "Python 3.12 or 3.13"
check "and downloads nothing" [ ! -e "$T/oldcache" ]
# CI asks for one of those versions, so its tools never rest on whatever else the runner happens to have.
CIPY="$(sed -n 's/^ *python-version: "\(.*\)"$/\1/p' "$HERE/../../.github/workflows/ci.yml")"
check "CI asks for a Python that setup takes" grep -qxE '3\.1[23]' <<<"$CIPY"

# The zip branch of setup (a macOS host) must run on the Python brand.sh found, not a bare python3 that a host
# with only python3.12 lacks (B-462). The farm fakes a macOS host — uname says so, curl serves a stand-in
# archive, sha256sum repeats the pin — and the only interpreter is python3.12; its venv stub stops setup after
# the extraction and the mark holds every call the branch makes.
ZF="$T/zipfarm"; mkdir -p "$ZF"
for t in bash env cat cut cp dirname awk mkdir mktemp chmod rm; do ln -s "$(command -v "$t")" "$ZF/$t"; done
LOCKSUM="$(awk '$1 == "macos-aarch64" { print $3 }' "$HERE/../brand/resvg.lock")"
cat >"$ZF/sha256sum" <<SH
#!/bin/sh
[ \$# -eq 0 ] && cat >/dev/null
printf '%s  -\n' "$LOCKSUM"
SH
cat >"$ZF/uname" <<'SH'
#!/bin/sh
case "$1" in -s) echo Darwin ;; *) echo arm64 ;; esac
SH
cat >"$ZF/curl" <<SH
#!/bin/sh
out=""
while [ \$# -gt 0 ]; do
  case "\$1" in -o) out="\$2"; shift 2 ;; *) shift ;; esac
done
cp "$T/zipstandin" "\$out"
SH
cat >"$ZF/python3.12" <<SH
#!/bin/sh
printf '%s\n' "\$*" >>"$T/zipcalls"
if [ "\$1" = "-m" ] && [ "\$2" = "venv" ]; then exit 42; fi
exec "$REALPY" "\$@"
SH
chmod +x "$ZF/sha256sum" "$ZF/uname" "$ZF/curl" "$ZF/python3.12"
"$PY" - "$T/zipstandin" <<'PY'
import sys, zipfile
with zipfile.ZipFile(sys.argv[1], "w") as z:
    z.writestr("resvg", "#!/bin/sh\nexit 0\n")
PY
: >"$T/zipcalls"
PATH="$ZF" XDG_CACHE_HOME="$T/zipcache" "$BRAND" setup >"$T/zip.out" 2>&1; echo $? >"$T/zip.code"
check "setup's zip branch runs on the Python it found, not a bare python3" says "$T/zipcalls" "zipfile"
check "and reaches the venv, stopping at the farm's stub instead of 127" [ "$(cat "$T/zip.code")" = 42 ]
check "with no command-not-found anywhere" lacks_text "$T/zip.out" "command not found"

use none; logo
check "logo refuses a company with no logo PNG, with code 2" lcode 2
check "and says where to put it" says "$C.out" "logo/source/logo.png"
use notpng; printf 'not a png' >"$SRC/logo.png"; logo
check "it refuses a file that is not a PNG, by its first bytes" lcode 2
use small; fx draw small "$SRC/logo.png"; logo
check "it refuses a PNG under 512 pixels on its short side" lcode 2
use huge; fx draw huge "$SRC/logo.png"; logo
check "it refuses a PNG over 8192 pixels on a side" lcode 2
use opaque; fx draw opaque "$SRC/logo.png"; logo
check "it refuses a PNG with no transparent background" lcode 2
check "and says what to bring" says "$C.out" "transparent background"
use notsquare; fx draw mark "$SRC/logo.png"; fx draw not-square "$SRC/mark.png"; logo
check "it refuses a mark that is not roughly square" lcode 2

# The trace and its faithfulness (5.3.2 to 5.3.5).
use faithful; fx palette "$C/docs/7-branding/identity/tokens.json"
git -C "$C" -c user.name=t -c user.email=t@example.com commit -qam palette
fx draw mark "$SRC/logo.png"; logo
check "a two-colour mark is processed" lcode 0
check "trace.json says it is faithful" trace 't["faithful"] is True and t["gaps"] == []'
check "it records the tracer, its version and its fixed settings (5.3.2)" \
  trace 't["tracer"]["name"] == "vtracer" and t["tracer"]["version"] == "0.6.15" and t["tracer"]["params"]["hierarchical"] == "stacked"'
check "it records the shape, detail and colour results (5.3.3)" \
  trace '{"mismatch", "shapes", "holes", "colour_delta"} <= t["modes"]["light"].keys()'
check "the SVGs hold only svg and path, a viewBox and no comment (5.3.11, 5.3.12)" svg_clean "$L/logo.svg" "$L/logo-dark.svg"
check "a traced colour maps to the nearest token" trace 'any(c["token"] == "text" for c in t["modes"]["light"]["colours"])'
check "with one PNG, the dark version is derived (5.3.6)" trace 't["modes"]["dark"]["from"] == "derived"'
check "the dark version uses the tokens' dark values" grep -qi 'fill="#EDEDED"' "$L/logo-dark.svg"
check "a colour no token holds is proposed as a brand token (5.3.9)" \
  trace 'len(t["proposed_brand_tokens"]) == 1 and t["proposed_brand_tokens"][0]["light"].upper() == "#C2185B"'
check "the proposal's dark value reaches 3:1 on the dark background" fx dark3 "$L/trace.json"
check "logo writes nothing outside logo/, tokens.json included (5.3.10, 5.3.16)" only_logo_changed "$C"
check "the company passes the names check after logo (5.4.6)" names_pass "$C"
sum1="$(logo_sums)"; logo
check "a second run writes byte-identical files (5.3.15)" [ "$(logo_sums)" = "$sum1" ]
fx accept "$C/docs/7-branding/identity/tokens.json" "$L/trace.json"; logo
check "once the brand token is in the palette, the colour maps to it" \
  trace 't["proposed_brand_tokens"] == [] and any(c["token"] == "brand-1" for c in t["modes"]["light"]["colours"])'

use details; fx draw small-details "$SRC/logo.png"; logo
check "a 2 by 2 dot and a 2 by 2 hole stay faithful" trace 't["faithful"] is True'
use ring; fx draw ring "$SRC/logo.png"; logo
check "a thin ring that the trace breaks apart is a gap (5.3.4)" trace 't["faithful"] is False and len(t["gaps"]) > 0'
check "and still exits 0: a gap is not a failure" lcode 0
check "the gap image shows where the trace differs" [ -f "$L/trace-light.png" ]
check "the gap is printed for the agent" says "$C.out" "gap"
use gradient; fx draw gradient "$SRC/logo.png"; logo
check "a PNG with many colours is a gap (gradients or a photo)" trace 'any("colours" in g["what"] for g in t["gaps"])'
use two; fx palette "$C/docs/7-branding/identity/tokens.json"; fx draw mark "$SRC/logo.png"
fx draw mark-dark "$SRC/logo-dark.png"; logo
check "with two PNGs, no mode is derived (5.3.7)" trace 't["modes"]["dark"]["from"] == "given"'

# Exports (5.3.8, 5.3.13, 5.3.14).
use wide; fx palette "$C/docs/7-branding/identity/tokens.json"; fx draw wide "$SRC/logo.png"; logo
check "a wide logo with no mark gives a favicon gap" trace 'any("favicon" in g["what"] for g in t["gaps"])'
use withmark; fx palette "$C/docs/7-branding/identity/tokens.json"; fx draw wide "$SRC/logo.png"
fx draw square "$SRC/mark.png"; logo
check "with a mark, the favicon comes from it and the gap goes (5.3.8)" trace 'not any("favicon" in g["what"] for g in t["gaps"])'
check "the mark is traced for both modes" test -f "$L/mark-dark.svg"
check "favicon.svg switches to the dark colours" says "$L/favicon.svg" "prefers-color-scheme: dark"
check "favicon.svg holds only svg, path and style" svg_clean "$L/favicon.svg"
check "favicon.ico holds 16, 32 and 48 pixels (5.3.13)" fx ico "$L/favicon.ico"
check "the icons are opaque, with the mark inside the safe-zone circle (5.3.14)" fx icons "$L"

# The brand board (spec §5.4, with the founder's answers of 2026-10-27: plain Markdown and generated images).
use bempty; board
check "board runs on a company with nothing chosen yet" bcode 0
check "and writes the board with its five parts in order (5.4.1)" \
  in_order "$C/$ID_REL/board.md" Palette Type Logo "Sample images" "Open items"
check "board --check passes right after board" board_fresh

# The board reads a type that is a font family, not the contract's shape, as the company's own: it writes the
# board with no font chosen instead of crashing on the shape (the same guard as the pages, B-462).
use btype; fx palette "$C/$ID_REL/tokens.json"; fx draw mark "$SRC/logo.png"; logo
check "the logo is processed while the type is still the contract's shape" lcode 0
python3 - "$C/$ID_REL/tokens.json" <<'PY'
import json, sys
t = json.load(open(sys.argv[1])); t["type"] = "Inter"
json.dump(t, open(sys.argv[1], "w"))
PY
board
check "board runs on a company whose type is a font family, not the contract's shape" bcode 0
check "and writes the board with no font chosen" says "$C/$ID_REL/board.md" "No font is chosen yet."
check "the applications are still made from the logo" says "$C/$ID_REL/board.md" "email-signature.html"

use bfull; TK="$C/$ID_REL/tokens.json"; fx palette "$TK"; fx font "$TK" "$C/$ID_REL/fonts/test" "Test Serif" ttf
fx draw mark "$SRC/logo.png"; fx draw square "$SRC/mark.png"
mkdir -p "$C/docs/7-branding/imagery"
fx photo "$C/docs/7-branding/imagery/portrait.png" 1200; fx photo "$C/docs/7-branding/imagery/detail.png" 800
fx record "$C/docs/7-branding/imagery.md" portrait.png yes "confirmed by the founder, 2026-10-27"
(cd "$C" && "$PY" -I .ouroboric/checks/brand.py tokens --write >/dev/null)
logo; board
B="$C/$ID_REL/board.md"
check "a full board is written" bcode 0
check "its five parts are in order (5.4.1)" in_order "$B" Palette Type Logo "Sample images" "Open items"
check "it shows the light and the dark palette at the same time (5.4.2)" \
  says_all "$B" "board/palette-light.svg" "board/palette-dark.svg"
check "each contrast result is in words (5.4.3)" says "$B" "passes"
check "the board holds no HTML element (5.4.9)" no_html "$B"
check "no script, no external URL and no absolute link (5.4.4)" local_only "$B"
check "its images are SVGs of the allowed elements, or PNGs (5.4.10)" board_images_clean "$C/$ID_REL/board"
check "the heading font has a type specimen, with the text drawn" fx ink "$C/$ID_REL/board/type-heading.png"
check "the logo is shown on each background" test -f "$C/$ID_REL/board/logo-on-dark.svg"
check "a sample image with no record is an open item" says "$B" "detail.png"
check "a proposed brand token is an open item" says "$B" "#C2185B"
check "the pages build strictly after board (5.4.5)" builds "$C"
check "the docs check passes after board" docs_pass "$C"
check "the names check passes after board (5.4.6)" names_pass "$C"
sums="$(board_sums)"; board
check "a second board writes byte-identical files" [ "$(board_sums)" = "$sums" ]
check "board --check passes while nothing changed" board_fresh
fx record "$C/docs/7-branding/imagery.md" detail.png no ""
check "board --check fails when an input changed (5.4.7)" board_stale
check "and so does the company's freshness check" company_stale
# The logo's lettering is drawn once: when the wordmark role is another face than the one it was drawn in, the board says so.
mkdir -p "$C/$ID_REL/choices"; LJ="$C/$ID_REL/choices/logo.json"
printf '{"step": "logo", "alternative": "named", "face": "other", "wordmark": {"family": "Other Face", "licence": "OFL-1.1"}}' >"$LJ"
board
check "a logo drawn in another face than the wordmark role is an open item" says "$B" "drawn in Other Face"
check "which names the wordmark role's face and the command that draws it again" \
  says_all "$B" "wordmark role is Test Serif" "logo-proposals CANDIDATES --choose named:FACE"
printf '{"step": "logo", "alternative": "named", "face": "test", "wordmark": {"family": "Test Serif", "licence": "OFL-1.1"}}' >"$LJ"
check "the board is stale when the logo's choice record changes" board_stale
board
check "a logo drawn in the wordmark role's face is not an open item" lacks_text "$B" "drawn in"
check "the board leaves no Python cache in the company" no_pycache "$C"
check "the palette panels show the brand colours, not the message colours" no_message_swatch "$C/$ID_REL/board/palette-light.svg"
check "the contrast tables leave the message colours out" no_message_pairs "$B"
check "and the board says where the message colours are" says "$B" "message colours"
# The icons (icon set tasks IS-T04): once the company has a set, the board draws its icons, and they are an input.
board; before="$(sha256sum <"$C/$ID_REL/board/components-light.png")"
fx ownicons "$C/$ID_REL" "$TK"
check "the board is stale when the company gets its icons" board_stale
board
check "the board draws the company's icons on the components" [ "$(sha256sum <"$C/$ID_REL/board/components-light.png")" != "$before" ]
check "and names the set and its style" says "$B" "Example Studio's own set, outline"
check "and where its icons are" says "$B" "icons/README.md"
printf '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="currentColor"><path d="M2 2h20v20H2z"/></svg>\n' >"$C/$ID_REL/icons/star.svg"
check "the board is stale when an icon changes" board_stale
board
check "the images are still of the allowed elements" board_images_clean "$C/$ID_REL/board"
check "and the company's freshness check agrees" company_fresh

use bshades; fx palette "$C/$ID_REL/tokens.json"; fx trace-shades "$L/trace.json"; board
check "a logo whose soft edges trace as several shades of one token gets one row per mode and token" \
  one_row_per_token "$C/$ID_REL/board.md"

use bwoff; TK="$C/$ID_REL/tokens.json"; fx palette "$TK"; fx font "$TK" "$C/$ID_REL/fonts/test" "Test Serif" woff2
board
check "a WOFF2 font is converted for its specimen (the change of 2026-10-27)" fx ink "$C/$ID_REL/board/type-heading.png"

use bbare; TK="$C/$ID_REL/tokens.json"; fx palette "$TK"; fx font "$TK" "$C/$ID_REL/fonts/test" "Test Serif" bare
board
check "a font the renderer cannot load gets no blank specimen" test ! -f "$C/$ID_REL/board/type-heading.png"
check "it is shown in words and listed as an open item" says "$C/$ID_REL/board.md" "could not be drawn"

use bmany; mkdir -p "$C/docs/7-branding/imagery"
for i in 1 2 3 4 5 6 7; do fx photo "$C/docs/7-branding/imagery/p$i.png" 600; done; board
check "board refuses more than six sample images (5.4.11)" bcode 2
use bbig; mkdir -p "$C/docs/7-branding/imagery"; fx photo "$C/docs/7-branding/imagery/big.png" 2000; board
check "board refuses a sample image over 1600 pixels (5.4.11)" bcode 2

# The design system on the board (design system tasks DS-T09; spec §5.4).
use bsystem; TK="$C/$ID_REL/tokens.json"; fx palette "$TK"; fx font "$TK" "$C/$ID_REL/fonts/test" "Test Serif" ttf
fx message-colour "$TK" "#FF00FF"
fx accepted "$TK" "type:body:italic" "Test Serif" "No italics; emphasis in bold."
fx accepted "$TK" "target" "20" "Small icons on the dense toolbar."
fx draw mark "$SRC/logo.png"; fx draw square "$SRC/mark.png"
(cd "$C" && "$PY" -I .ouroboric/checks/brand.py tokens --write >/dev/null)
logo; board
B="$C/$ID_REL/board.md"; BD="$C/$ID_REL/board"; AP="$C/$ID_REL/applications"
check "the board with the design system is written" bcode 0
check "its parts stay in order, the new ones before the open items" \
  in_order "$B" Palette Type Logo "Sample images" Foundations Components Applications "Accepted exceptions" "Open items"
for r in wordmark display heading body ui mono; do
  check "the $r role has a specimen drawn from its font" fx ink "$BD/type-$r.png"
done
check "each role is shown at its scale size" says_all "$B" "Set at 39 px" "Set at 25 px" "Set at 16 px" "Set at 14 px"
check "the foundations are listed with their values" \
  says_all "$B" "Spacing" "8 px" "64 px" "Corner radius" "Elevation" "Motion" "240 ms" "Focus" "Touch target" "44 px" "Breakpoints" "640 px"
check "with pictures of the spacing, the corners and the depth" \
  test -f "$BD/foundations-space.svg" -a -f "$BD/foundations-radius.svg" -a -f "$BD/foundations-elevation.png"
for c in button link field card message navigation image icon; do
  check "the component sheet lists the $c and its recipe" says "$B" "^| $c | "
done
check "the chosen variants are named" says_all "$B" "| button | filled |" "| card | bordered |" "| message | tint |" "| navigation | left |"
check "the component sheet is drawn in light" fx ink "$BD/components-light.png"
check "and in dark" fx ink "$BD/components-dark.png"
check "and leaves the message colours out" fx lacks-colour "$BD/components-light.png" "#FF00FF"
check "also in dark" fx lacks-colour "$BD/components-dark.png" "#FF00FF"
check "logo usage: the clear space is stated" says_all "$B" "Clear space" "width of the mark"
check "and drawn" test -f "$BD/logo-clear-space.svg"
check "the minimum sizes are stated" says "$B" "Minimum size"
check "and drawn for the logo and the mark" test -f "$BD/logo-minimum-light.png"
for m in stretched rotated recoloured low-contrast; do
  check "the misuse '$m' has its own tile" test -f "$BD/misuse-$m.svg"
done
check "the misuses are listed in words" says_all "$B" "Do not stretch" "Do not rotate" "Do not recolour" "Do not place"
check "the board images stay SVGs of the allowed elements, or PNGs" board_images_clean "$BD"
check "the kept exceptions are listed with their reasons" says_all "$B" "No italics; emphasis in bold." "Small icons on the dense toolbar." "type:body:italic"
check "the profile picture is square, 1080 pixels" fx size "$AP/profile-picture.png" 1080x1080
check "the link preview is 1200 by 630" fx size "$AP/link-preview.png" 1200x630
check "the email signature has a double-resolution logo" test -f "$AP/email-signature.html" -a -f "$AP/signature-logo@2x.png"
check "and the HTML shows it at half its width" fx half-width "$AP/email-signature.html" "$AP/signature-logo@2x.png"
check "the board shows the applications" says_all "$B" "applications/profile-picture.png" "applications/link-preview.png" "email-signature.html"
check "the board still holds no HTML" no_html "$B"
check "the pages build strictly with the applications" builds "$C"
check "the docs check passes" docs_pass "$C"
check "the names check passes" names_pass "$C"
sums="$(board_sums)"; board
check "a second board writes byte-identical files, applications included" [ "$(board_sums)" = "$sums" ]

use bnone; board
check "a board with no logo and no exceptions says so, and still writes" bcode 0
check "no exception is stated" says "$C/$ID_REL/board.md" "No exception is kept"

# Adoption (B-462): a brand Asgard did not create is adopted by copying the company checks — and nothing else —
# into the folder. The tokens stay the folder's own; adopt names what they still lack.
use adopted; sumbefore="$(sha256sum "$C/$ID_REL/tokens.json")"; rm -rf "$C/.ouroboric"
"$BRAND" adopt "$C" >"$C.ad.out" 2>&1; echo $? >"$C.ad.code"
check "adopt copies the checks into a company that has none" [ "$(cat "$C.ad.code")" = 0 ]
# shellcheck disable=SC2329 # invoked through check
four_checks() { [ -x "$1/.ouroboric/checks/names-check.sh" ] && [ -x "$1/.ouroboric/checks/run.sh" ] && [ -f "$1/.ouroboric/checks/brand.py" ] && [ -f "$1/.ouroboric/checks/docs-check.py" ]; }
check "the four checks are there, executable as the template holds them" four_checks "$C"
check "and nothing else is copied: the checks and nothing else" [ "$(find "$C/.ouroboric" -type f | wc -l)" = 4 ]
check "the tokens are the folder's own: adopt leaves tokens.json alone" [ "$(sha256sum "$C/$ID_REL/tokens.json")" = "$sumbefore" ]
check "and says what the tokens still lack" says_all "$C.ad.out" "no icon set is chosen" "no font family chosen" "the palette is not filled in"
check "and the note names what the copied checks still need: a git checkout, and run.sh's own settings" \
  says "$C.ad.out" "need a git checkout, and run.sh also needs .pre-commit-config.yaml"
"$BRAND" adopt "$C" >"$C.ad2.out" 2>&1
check "a second adopt changes nothing and says the checks are current" says "$C.ad2.out" "0 added, 0 updated, 4 current"
printf '# stale\n' >"$C/.ouroboric/checks/brand.py"
"$BRAND" adopt "$C" >"$C.ad3.out" 2>&1
check "a stale check is updated to the template's" says "$C.ad3.out" "1 updated"
check "and names the file it updated" says "$C.ad3.out" "updated: brand.py"
check "and the updated check is the template's own" cmp -s "$C/.ouroboric/checks/brand.py" "$HERE/../../templates/company/core/.ouroboric/checks/brand.py"
"$BRAND" adopt "$T/nope" >/dev/null 2>&1
check "adopt refuses a folder that is not there" [ $? -eq 2 ]
use notokens; rm -rf "$C/.ouroboric" "$C/$ID_REL/tokens.json"
"$BRAND" adopt "$C" >"$C.ad4.out" 2>&1; echo $? >"$C.ad4.code"
check "and a folder without tokens.json, naming the file" says "$C.ad4.out" "tokens.json"
check "with code 2" [ "$(cat "$C.ad4.code")" = 2 ]
printf 'not json' >"$C/$ID_REL/tokens.json"
"$BRAND" adopt "$C" >/dev/null 2>&1
check "and invalid JSON" [ $? -eq 2 ]
printf '[]' >"$C/$ID_REL/tokens.json"
"$BRAND" adopt "$C" >/dev/null 2>&1
check "and tokens that are not an object" [ $? -eq 2 ]

# A valid token object with a malformed nested shape is refused too, before anything is copied: the folder is never
# left half-adopted by a crash (B-462).
printf '{"type": "Inter"}' >"$C/$ID_REL/tokens.json"
"$BRAND" adopt "$C" >"$C.ad5.out" 2>&1; echo $? >"$C.ad5.code"
check "and a type that is not an object, naming the shape" says "$C.ad5.out" "not an object"
check "with code 2" [ "$(cat "$C.ad5.code")" = 2 ]
check "and no checks copied into the folder" [ ! -e "$C/.ouroboric" ]
printf '{"type": {"fonts": ["body"]}}' >"$C/$ID_REL/tokens.json"
"$BRAND" adopt "$C" >"$C.ad6.out" 2>&1; echo $? >"$C.ad6.code"
check "and a type.fonts that is not an object" says "$C.ad6.out" "type.fonts"
check "with code 2" [ "$(cat "$C.ad6.code")" = 2 ]
check "and still nothing copied" [ ! -e "$C/.ouroboric" ]

# The role-shaped scale: the copied checks read the flat shape, so adopt names that gap instead of telling the brand
# the checks are in place while run.sh will fail on the scale (B-462).
use roley; fx palette "$C/$ID_REL/tokens.json"; fx role "$C/$ID_REL/tokens.json"
"$BRAND" adopt "$C" >"$C.ad7.out" 2>&1
check "adopt names the type scale the checks cannot read: the per-role shape" says "$C.ad7.out" "per-role shape"
python3 - "$C/$ID_REL/tokens.json" <<'PY'
import json, sys
p = sys.argv[1]; t = json.load(open(p))
t["type"]["scale"] = {"base": 16, "ratio": 1.25, "minimum": 16,
                     "sizes": {"small": 14, "body": 16, "h3": 20, "h2": 25, "h1": 31, "display": 39, "display-xl": 49},
                     "lineHeight": {"body": 1.5, "heading": 1.25, "display": 1.1},
                     "display-xl": {"size": "3.5rem", "leading": 1.05, "role": "display"}}
json.dump(t, open(p, "w"), indent=2)
PY
"$BRAND" adopt "$C" >"$C.ad8.out" 2>&1
check "adopt does not call a flat scale with a preserved step record the per-role shape" [ "$(grep -c 'per-role shape' "$C.ad8.out")" = 0 ]

# The two shapes of the scale, read the way the pages read them (B-462): the flat shape carries sizes — or base, when
# it holds no sizes — and the role shape carries neither; nothing is invented for the role shape.
check "the flat shape keeps its base without sizes, and the role shape keeps none" python3 - "$HERE/../brand" <<'PY'
import sys
sys.path.insert(0, sys.argv[1])
import typepage
flat = typepage.scale_values({"base": 18, "ratio": 1.25, "lineHeight": {"body": 1.5}})
assert flat == {"base": 18, "ratio": 1.25, "leading": 1.5, "sizes": {}}, flat
roles = typepage.scale_values({"body": {"size": 16, "leading": 1.5}})
assert roles == {"base": None, "ratio": None, "leading": 1.5, "sizes": {"body": 16}}, roles
PY

# The interpreter refusal: adopt runs before setup, on the system python brand.sh finds; a host with no Python at all
# is refused instead of dying with the shell's 127 (B-462). A host whose python3 is outside the tools' 3.12/3.13 range
# is not refused: adopt.py is stdlib-only and runs on it, so brand.sh falls back to that python3 (B-462).
mkdir -p "$T/nopy"
for b in bash dirname cat sha256sum cut; do ln -sf "$(command -v "$b")" "$T/nopy/$b"; done
env -i PATH="$T/nopy" HOME="$HOME" "$BRAND" adopt "$C" >"$C.ad8.out" 2>&1; echo $? >"$C.ad8.code"
check "adopt refuses on a host with no Python 3.12 or 3.13, instead of dying with 127" [ "$(cat "$C.ad8.code")" = 2 ]
check "and says what it needs" says "$C.ad8.out" "Python"
fi

# The fallback: a host whose only python3 is outside the tools' 3.12/3.13 range still runs adopt, through that
# python3 (B-462). The fake python3 reports 3.14.0 and fakes that version for the version test, then runs the real
# interpreter for everything else.
NEWPY="$T/newpy"; mkdir -p "$NEWPY"
for t in bash dirname cat sha256sum cut; do ln -s "$(command -v "$t")" "$NEWPY/$t"; done
cat >"$NEWPY/python3" <<SH
#!/bin/sh
[ "\$1" = -V ] && { echo "Python 3.14.0"; exit 0; }
if [ "\$1" = -c ]; then exec "$REALPY" -I -c 'import sys; sys.version_info = (3, 14, 0); exec(sys.argv[1])' "\$2"; fi
exec "$REALPY" "\$@"
SH
chmod +x "$NEWPY/python3"
if ! dm_only; then
rm -rf "$C/.ouroboric"
env -i PATH="$NEWPY" HOME="$HOME" "$BRAND" adopt "$C" >"$C.ad9.out" 2>&1; echo $? >"$C.ad9.code"
check "adopt runs on a host whose python3 is outside the tools' range, instead of refusing" [ "$(cat "$C.ad9.code")" = 0 ]
check "and copies the checks into the folder" [ -x "$C/.ouroboric/checks/run.sh" ]

# The company check outside a git checkout (B-462): a folder adopted into the tree is not a git repo yet; the
# check runs from its own place and reads the folder's tokens.
use nogit; rm -rf "$C/.git" "$C/.ouroboric"; "$BRAND" adopt "$C" >/dev/null 2>&1
(cd "$T" && python3 "$C/.ouroboric/checks/brand.py" icons >"$C.ng.out" 2>&1); echo $? >"$C.ng.code"
check "the company check runs outside a git checkout" [ "$(cat "$C.ng.code")" = 0 ]
check "and reads the folder's own tokens: no icon set is chosen yet" says "$C.ng.out" "No icon set is chosen yet"
rm "$C/$ID_REL/tokens.json"
(cd "$T" && python3 "$C/.ouroboric/checks/brand.py" icons >"$C.ng2.out" 2>&1); echo $? >"$C.ng2.code"
check "a folder that is not a company is still refused, as before" [ "$(cat "$C.ng2.code")" = 2 ]
check "with the same words" says "$C.ng2.out" "not inside the company's repository"
fi

# design-md: dispatch, and the refusals that keep the folder clean. The writer (design-md-T002) checks the company's
# tokens and README, then writes docs/7-branding/DESIGN.md: the front matter brand-copy reads (name, description and
# the four groups it carries into the products) and the brand's sections, from the flat type scale. Every finding is
# refused on its own line, and while a single one stands, nothing is written. It runs before setup, on any python3.
use dm0
"$BRAND" design-md >"$C.dm0.out" 2>&1; echo $? >"$C.dm0.code"
check "design-md refuses a missing argument, with code 2" [ "$(cat "$C.dm0.code")" = 2 ]
check "and says its usage" [ "$(cat "$C.dm0.out")" = "brand.sh: usage: brand.sh design-md DIR" ]
"$BRAND" design-md "$C" extra >"$C.dm1.out" 2>&1; echo $? >"$C.dm1.code"
check "design-md refuses a second argument" [ "$(cat "$C.dm1.code")" = 2 ]
check "with the same usage" [ "$(cat "$C.dm1.out")" = "brand.sh: usage: brand.sh design-md DIR" ]
use dm1; rm "$C/$ID_REL/tokens.json"; snap="$(git -C "$C" status --porcelain)"
"$BRAND" design-md "$C" >"$C.dm.out" 2>&1; echo $? >"$C.dm.code"
check "design-md refuses a folder that is not a company" [ "$(cat "$C.dm.code")" = 2 ]
check "and names the missing tokens" [ "$(cat "$C.dm.out")" = "docs/7-branding/identity/tokens.json: missing; not a company" ]
check "and writes nothing, changing nothing" [ "$(git -C "$C" status --porcelain)" = "$snap" ]
use dm2; printf 'not json\n' >"$C/$ID_REL/tokens.json"
"$BRAND" design-md "$C" >"$C.dm.out" 2>&1; echo $? >"$C.dm.code"
check "design-md refuses tokens that are not valid JSON" [ "$(cat "$C.dm.code")" = 2 ]
check "and names them" [ "$(cat "$C.dm.out")" = "docs/7-branding/identity/tokens.json: not valid JSON" ]
printf '[]' >"$C/$ID_REL/tokens.json"
"$BRAND" design-md "$C" >"$C.dm.out" 2>&1; echo $? >"$C.dm.code"
check "and tokens that are not an object" [ "$(cat "$C.dm.code")" = 2 ]
check "naming the shape" [ "$(cat "$C.dm.out")" = "docs/7-branding/identity/tokens.json: not an object" ]
use dm3; printf 'no title here\n' >"$C/README.md"
"$BRAND" design-md "$C" >"$C.dm.out" 2>&1; echo $? >"$C.dm.code"
check "design-md refuses a README without a title" [ "$(cat "$C.dm.code")" = 2 ]
check "and names it" [ "$(cat "$C.dm.out")" = "README.md: no title" ]
use dm4; printf 'old\n' >"$C/docs/7-branding/DESIGN.md"; snap="$(git -C "$C" status --porcelain)"
"$BRAND" design-md "$C" >"$C.dm.out" 2>&1; echo $? >"$C.dm.code"
check "design-md refuses an existing DESIGN.md" [ "$(cat "$C.dm.code")" = 2 ]
check "and says it is written once, then edited by hand" [ "$(cat "$C.dm.out")" = "docs/7-branding/DESIGN.md: exists; it is written once, then edited by hand" ]
check "and leaves the existing file and the folder alone" [ "$(git -C "$C" status --porcelain)" = "$snap" ]
# The writer: a fully valid company gets DESIGN.md, and nothing else. dmvalid gives the tokens a full palette and
# six complete core font roles (the chosen weight, heading's 700, beside the shipped [400] list), so each break below is
# the only finding of its class.
dmvalid() {
  fx palette "$C/$ID_REL/tokens.json"
  python3 - "$C/$ID_REL/tokens.json" <<'PY'
import json, sys
t = json.load(open(sys.argv[1], encoding="utf-8"))
for role, weight in (("wordmark", 700), ("display", 700), ("heading", 700), ("body", 400), ("ui", 400), ("mono", 400)):
    t["type"]["fonts"][role].update({"family": "Probe", "fallback": "serif", "weights": [400], "weight": weight})
json.dump(t, open(sys.argv[1], "w", encoding="utf-8"), indent=2)
PY
}
# dmset STATEMENT: edit $C's tokens with the Python statement, where t is the document.
dmset() { python3 -c 'import json, sys; t = json.load(open(sys.argv[1], encoding="utf-8")); exec(sys.argv[2]); json.dump(t, open(sys.argv[1], "w", encoding="utf-8"))' "$C/$ID_REL/tokens.json" "$1"; }
use dm5; dmvalid
git -C "$C" -c user.name=t -c user.email=t@example.com commit -qam tokens
XDG_CACHE_HOME="$T/empty" "$BRAND" design-md "$C" >"$C.dm.out" 2>&1; echo $? >"$C.dm.code"
check "design-md writes the document brand-copy reads" python3 -c '
import sys
lines = open(sys.argv[1], encoding="utf-8").read().splitlines()
assert lines[0] == "---"
fm = lines[1:lines.index("---", 1)]
top = [l for l in fm if l and not l[0].isspace()]
assert [l.split(":")[0] for l in top] == ["name", "description", "colors", "typography", "rounded", "spacing"]
assert top[0] == "name: \"Example Studio\""
assert top[1].startswith("description: \"This repository holds the company")
def sub(name):
    out, started = [], False
    for l in fm:
        if not started and l == name + ":":
            started = True
            continue
        if started and l and not l[0].isspace():
            break
        if started:
            out.append(l)
    return out
def levels(block):
    d, cur = {}, None
    for l in block:
        if not l:
            continue
        if len(l) - len(l.lstrip()) == 2:
            cur = l.strip().rstrip(":")
            d[cur] = {}
        else:
            k, v = l.strip().split(": ", 1)
            d[cur][k] = v
    return d
c = levels(sub("colors"))
assert list(c) == ["light", "dark"]
keys = ["bg", "surface", "border", "text", "muted", "accent", "accent-text", "on-accent", "ok", "warn", "crit"]
assert list(c["light"]) == keys and list(c["dark"]) == keys
assert c["light"]["accent"] == "\"#0B5FCC\""
assert c["dark"]["accent"] == "\"#6EA8FE\"" and c["light"]["crit"] == "\"#B00020\"" and c["dark"]["bg"] == "\"#121212\""
t = levels(sub("typography"))
assert list(t) == ["wordmark", "display", "heading", "body", "ui", "mono"]
for r in t:
    assert list(t[r]) == ["family", "fallback", "size", "weight", "leading"], r
assert t["wordmark"]["size"] == "39" and t["display"]["size"] == "39"
assert t["heading"]["size"] == "25" and t["body"]["size"] == "16" and t["ui"]["size"] == "14" and t["mono"]["size"] == "14"
assert t["wordmark"]["leading"] == "1.1" and t["heading"]["leading"] == "1.25"
assert t["body"]["leading"] == "1.5" and t["ui"]["leading"] == "1.5" and t["mono"]["leading"] == "1.5"
assert t["heading"]["weight"] == "700" and t["body"]["weight"] == "400"
assert t["heading"]["family"] == "\"Probe\""
rounded = dict(l.strip().split(": ", 1) for l in sub("rounded") if l)
assert list(rounded) == ["sm", "md", "lg", "button"] and rounded == {"sm": "2", "md": "4", "lg": "6", "button": "4"}
assert [l.strip().lstrip("- ") for l in sub("spacing") if l] == ["8", "12", "16", "24", "32", "48", "64"]
body = lines[lines.index("---", 1) + 1:]
heads = [l for l in body if l.startswith("## ")]
assert heads[0] == "## Overview"
assert heads[:6] == ["## Overview", "## Colors", "## Typography", "## Layout", "## Elevation & Depth", "## Shapes"]
assert len(heads) == 7 and heads[6].startswith("## Do")
assert sum(1 for l in body if l == "### Named Rules") == 5
assert not any(l.startswith("## Components") or l.startswith("## Brand") or l.startswith("## Motion") for l in body)
assert not any(l.startswith("# ") for l in body)
' "$C/docs/7-branding/DESIGN.md"
check "design-md writes nothing but DESIGN.md" [ "$(git -C "$C" status --porcelain)" = "?? docs/7-branding/DESIGN.md" ]
check "design-md runs with no tools environment" lacks_text "$C.dm.out" "not set up"
"$BRAND" design-md "$C" >"$C.dm2.out" 2>&1; echo $? >"$C.dm2.code"
check "design-md refuses again once DESIGN.md exists" [ "$(cat "$C.dm2.code")" = 2 ]
check "with the written-once words" [ "$(cat "$C.dm2.out")" = "docs/7-branding/DESIGN.md: exists; it is written once, then edited by hand" ]
# And the refusals of the tokens and the README: every finding on its own line, nothing written while one stands.
use dm6; dmvalid; fx role "$C/$ID_REL/tokens.json"; snap="$(git -C "$C" status --porcelain)"
"$BRAND" design-md "$C" >"$C.dm.out" 2>&1; echo $? >"$C.dm.code"
check "design-md refuses the per-role scale" [ "$(cat "$C.dm.code")" = 2 ]
check "naming the per-role shape" [ "$(cat "$C.dm.out")" = "docs/7-branding/identity/tokens.json: type.scale has the per-role shape; design-md reads the flat scale" ]
check "and writes nothing" [ "$(git -C "$C" status --porcelain)" = "$snap" ]
use dm7; dmvalid; dmset 'del t["languages"]'; snap="$(git -C "$C" status --porcelain)"
"$BRAND" design-md "$C" >"$C.dm.out" 2>&1; echo $? >"$C.dm.code"
check "design-md refuses tokens with no languages" [ "$(cat "$C.dm.code")" = 2 ]
check "naming the key" says "$C.dm.out" "languages is missing"
check "and writes nothing" [ "$(git -C "$C" status --porcelain)" = "$snap" ]
use dm8; dmvalid; dmset 't["light"]["accent"] = None; t["dark"]["crit"] = None'; snap="$(git -C "$C" status --porcelain)"
"$BRAND" design-md "$C" >"$C.dm.out" 2>&1; echo $? >"$C.dm.code"
check "design-md refuses null palette values, naming each" [ "$(cat "$C.dm.code")" = 2 ]
check "one line per nulled value" says_all "$C.dm.out" "light.accent is null" "dark.crit is null"
check "and nothing else" [ "$(wc -l <"$C.dm.out")" = 2 ]
check "and writes nothing" [ "$(git -C "$C" status --porcelain)" = "$snap" ]
use dm9; dmvalid; dmset 'del t["type"]["fonts"]["heading"]["family"]'; snap="$(git -C "$C" status --porcelain)"
"$BRAND" design-md "$C" >"$C.dm.out" 2>&1; echo $? >"$C.dm.code"
check "design-md refuses a role without a family" [ "$(cat "$C.dm.code")" = 2 ]
check "naming the role and the gap" says "$C.dm.out" "type.fonts.heading.family is missing"
check "and writes nothing" [ "$(git -C "$C" status --porcelain)" = "$snap" ]
use dm10; dmvalid; dmset 'del t["type"]["fonts"]["heading"]["weight"]'; snap="$(git -C "$C" status --porcelain)"
"$BRAND" design-md "$C" >"$C.dm.out" 2>&1; echo $? >"$C.dm.code"
check "design-md refuses a role without a chosen weight" [ "$(cat "$C.dm.code")" = 2 ]
check "naming the role and the gap" says "$C.dm.out" "type.fonts.heading.weight is missing"
check "and writes nothing" [ "$(git -C "$C" status --porcelain)" = "$snap" ]
use dm11; dmvalid; dmset 'del t["accepted"]'; snap="$(git -C "$C" status --porcelain)"
"$BRAND" design-md "$C" >"$C.dm.out" 2>&1; echo $? >"$C.dm.code"
check "design-md refuses tokens with no accepted list" [ "$(cat "$C.dm.code")" = 2 ]
check "naming the key" says "$C.dm.out" "accepted is missing"
check "and writes nothing" [ "$(git -C "$C" status --porcelain)" = "$snap" ]
use dm12; dmvalid; dmset 't["space"] = None'; snap="$(git -C "$C" status --porcelain)"
"$BRAND" design-md "$C" >"$C.dm.out" 2>&1; echo $? >"$C.dm.code"
check "design-md refuses a null spacing" [ "$(cat "$C.dm.code")" = 2 ]
check "naming it" says "$C.dm.out" "space is null"
check "and writes nothing" [ "$(git -C "$C" status --porcelain)" = "$snap" ]
use dm13; dmvalid; dmset 'del t["radius"]["lg"]'; snap="$(git -C "$C" status --porcelain)"
"$BRAND" design-md "$C" >"$C.dm.out" 2>&1; echo $? >"$C.dm.code"
check "design-md refuses a missing radius" [ "$(cat "$C.dm.code")" = 2 ]
check "naming the step" says "$C.dm.out" "radius.lg is missing"
check "and writes nothing" [ "$(git -C "$C" status --porcelain)" = "$snap" ]
use dm14; dmvalid; dmset 'del t["elevation"]["overlay"]'; snap="$(git -C "$C" status --porcelain)"
"$BRAND" design-md "$C" >"$C.dm.out" 2>&1; echo $? >"$C.dm.code"
check "design-md refuses a missing elevation level" [ "$(cat "$C.dm.code")" = 2 ]
check "naming the level" says "$C.dm.out" "elevation.overlay is missing"
check "and writes nothing" [ "$(git -C "$C" status --porcelain)" = "$snap" ]
use dm15; dmvalid; dmset 'del t["type"]["scale"]["sizes"]["h2"]'; snap="$(git -C "$C" status --porcelain)"
"$BRAND" design-md "$C" >"$C.dm.out" 2>&1; echo $? >"$C.dm.code"
check "design-md refuses a missing scale step" [ "$(cat "$C.dm.code")" = 2 ]
check "naming the step" says "$C.dm.out" "type.scale.sizes.h2 is missing"
check "and writes nothing" [ "$(git -C "$C" status --porcelain)" = "$snap" ]
use dm16; dmvalid; printf '# Example Studio\n' >"$C/README.md"; snap="$(git -C "$C" status --porcelain)"
"$BRAND" design-md "$C" >"$C.dm.out" 2>&1; echo $? >"$C.dm.code"
check "design-md refuses a README with no description line" [ "$(cat "$C.dm.code")" = 2 ]
check "naming it" [ "$(cat "$C.dm.out")" = "README.md: no description line under the title" ]
check "and writes nothing" [ "$(git -C "$C" status --porcelain)" = "$snap" ]
use dm17; dmvalid; rm "$C/README.md"; snap="$(git -C "$C" status --porcelain)"
"$BRAND" design-md "$C" >"$C.dm.out" 2>&1; echo $? >"$C.dm.code"
check "design-md refuses a missing README" [ "$(cat "$C.dm.code")" = 2 ]
check "naming it" [ "$(cat "$C.dm.out")" = "README.md: missing" ]
check "and writes nothing" [ "$(git -C "$C" status --porcelain)" = "$snap" ]
# A present value that is not a finite number would crash the writer with a traceback; it is named on its own line
# instead, and a bool is not a number either.
use dm18; dmvalid; dmset 't["radius"]["sm"] = "4px"'; snap="$(git -C "$C" status --porcelain)"
"$BRAND" design-md "$C" >"$C.dm.out" 2>&1; echo $? >"$C.dm.code"
check "design-md refuses a string-valued radius, naming it" [ "$(cat "$C.dm.out")" = "docs/7-branding/identity/tokens.json: radius.sm is not a number" ]
check "with code 2" [ "$(cat "$C.dm.code")" = 2 ]
check "and writes nothing" [ "$(git -C "$C" status --porcelain)" = "$snap" ]
use dm19; dmvalid; dmset 't["type"]["fonts"]["body"]["weight"] = "bold"'; snap="$(git -C "$C" status --porcelain)"
"$BRAND" design-md "$C" >"$C.dm.out" 2>&1; echo $? >"$C.dm.code"
check "and a string-valued weight, naming it" [ "$(cat "$C.dm.out")" = "docs/7-branding/identity/tokens.json: type.fonts.body.weight is not a number" ]
check "with code 2" [ "$(cat "$C.dm.code")" = 2 ]
check "and writes nothing" [ "$(git -C "$C" status --porcelain)" = "$snap" ]
use dm20; dmvalid; dmset 't["type"]["scale"]["sizes"]["small"] = "14px"'; snap="$(git -C "$C" status --porcelain)"
"$BRAND" design-md "$C" >"$C.dm.out" 2>&1; echo $? >"$C.dm.code"
check "and a string-valued scale size, naming it" [ "$(cat "$C.dm.out")" = "docs/7-branding/identity/tokens.json: type.scale.sizes.small is not a number" ]
check "with code 2" [ "$(cat "$C.dm.code")" = 2 ]
check "and writes nothing" [ "$(git -C "$C" status --porcelain)" = "$snap" ]
use dm21; dmvalid; dmset 't["type"]["scale"]["lineHeight"]["body"] = "1.5px"'; snap="$(git -C "$C" status --porcelain)"
"$BRAND" design-md "$C" >"$C.dm.out" 2>&1; echo $? >"$C.dm.code"
check "and a string-valued line height, naming it" [ "$(cat "$C.dm.out")" = "docs/7-branding/identity/tokens.json: type.scale.lineHeight.body is not a number" ]
check "with code 2" [ "$(cat "$C.dm.code")" = 2 ]
check "and writes nothing" [ "$(git -C "$C" status --porcelain)" = "$snap" ]
use dm22; dmvalid; dmset 't["space"][0] = "8px"'; snap="$(git -C "$C" status --porcelain)"
"$BRAND" design-md "$C" >"$C.dm.out" 2>&1; echo $? >"$C.dm.code"
check "and a string-valued spacing step, naming it" [ "$(cat "$C.dm.out")" = "docs/7-branding/identity/tokens.json: space[0] is not a number" ]
check "with code 2" [ "$(cat "$C.dm.code")" = 2 ]
check "and writes nothing" [ "$(git -C "$C" status --porcelain)" = "$snap" ]
use dm23; dmvalid; dmset 't["radius"]["button"] = True'; snap="$(git -C "$C" status --porcelain)"
"$BRAND" design-md "$C" >"$C.dm.out" 2>&1; echo $? >"$C.dm.code"
check "and a boolean radius, naming it" [ "$(cat "$C.dm.out")" = "docs/7-branding/identity/tokens.json: radius.button is not a number" ]
check "with code 2" [ "$(cat "$C.dm.code")" = 2 ]
check "and writes nothing" [ "$(git -C "$C" status --porcelain)" = "$snap" ]
# A whole group that is missing or not an object is reported once, not one line per key; a present-but-null
# languages or accepted says is null, matching space.
use dm24; dmvalid; dmset 'del t["radius"]'; snap="$(git -C "$C" status --porcelain)"
"$BRAND" design-md "$C" >"$C.dm.out" 2>&1; echo $? >"$C.dm.code"
check "design-md refuses a missing radius group, naming it once" [ "$(cat "$C.dm.out")" = "docs/7-branding/identity/tokens.json: radius is missing" ]
check "with code 2" [ "$(cat "$C.dm.code")" = 2 ]
check "and writes nothing" [ "$(git -C "$C" status --porcelain)" = "$snap" ]
use dm25; dmvalid; dmset 'del t["type"]["scale"]'; snap="$(git -C "$C" status --porcelain)"
"$BRAND" design-md "$C" >"$C.dm.out" 2>&1; echo $? >"$C.dm.code"
check "and a missing scale, naming it once" [ "$(cat "$C.dm.out")" = "docs/7-branding/identity/tokens.json: type.scale is missing" ]
check "with code 2" [ "$(cat "$C.dm.code")" = 2 ]
check "and writes nothing" [ "$(git -C "$C" status --porcelain)" = "$snap" ]
use dm26; dmvalid; dmset 'del t["type"]["scale"]["sizes"]'; snap="$(git -C "$C" status --porcelain)"
"$BRAND" design-md "$C" >"$C.dm.out" 2>&1; echo $? >"$C.dm.code"
check "and a missing sizes group, naming it once" [ "$(cat "$C.dm.out")" = "docs/7-branding/identity/tokens.json: type.scale.sizes is missing" ]
check "with code 2" [ "$(cat "$C.dm.code")" = 2 ]
check "and writes nothing" [ "$(git -C "$C" status --porcelain)" = "$snap" ]
use dm27; dmvalid; dmset 't["languages"] = None'; snap="$(git -C "$C" status --porcelain)"
"$BRAND" design-md "$C" >"$C.dm.out" 2>&1; echo $? >"$C.dm.code"
check "design-md refuses a null languages, naming it" [ "$(cat "$C.dm.out")" = "docs/7-branding/identity/tokens.json: languages is null" ]
check "with code 2" [ "$(cat "$C.dm.code")" = 2 ]
check "and writes nothing" [ "$(git -C "$C" status --porcelain)" = "$snap" ]
use dm28; dmvalid; dmset 't["accepted"] = None'; snap="$(git -C "$C" status --porcelain)"
"$BRAND" design-md "$C" >"$C.dm.out" 2>&1; echo $? >"$C.dm.code"
check "and a null accepted, naming it" [ "$(cat "$C.dm.out")" = "docs/7-branding/identity/tokens.json: accepted is null" ]
check "with code 2" [ "$(cat "$C.dm.code")" = 2 ]
check "and writes nothing" [ "$(git -C "$C" status --porcelain)" = "$snap" ]
# The per-role shape is detected positively, as adopt does: a flat scale that has lost its sizes and its line
# heights is not the per-role shape; it falls through to the group findings.
use dm29; dmvalid; dmset 'del t["type"]["scale"]["sizes"]; del t["type"]["scale"]["lineHeight"]'; snap="$(git -C "$C" status --porcelain)"
"$BRAND" design-md "$C" >"$C.dm.out" 2>&1; echo $? >"$C.dm.code"
check "design-md does not call a flat scale without sizes the per-role shape" [ "$(cat "$C.dm.code")" = 2 ]
check "naming both groups, once each" says_all "$C.dm.out" "type.scale.sizes is missing" "type.scale.lineHeight is missing"
check "and nothing else" [ "$(wc -l <"$C.dm.out")" = 2 ]
check "and writes nothing" [ "$(git -C "$C" status --porcelain)" = "$snap" ]
# An empty spacing list would write a spacing block with no items; it is refused.
use dm30; dmvalid; dmset 't["space"] = []'; snap="$(git -C "$C" status --porcelain)"
"$BRAND" design-md "$C" >"$C.dm.out" 2>&1; echo $? >"$C.dm.code"
check "design-md refuses an empty spacing, naming it" [ "$(cat "$C.dm.out")" = "docs/7-branding/identity/tokens.json: space is empty" ]
check "with code 2" [ "$(cat "$C.dm.code")" = 2 ]
check "and writes nothing" [ "$(git -C "$C" status --porcelain)" = "$snap" ]
# A quote in the README title is escaped in the front matter it writes: a valid YAML double-quoted scalar.
use dm31; dmvalid; printf '# The "Studio"\n\nA probe company.\n' >"$C/README.md"
"$BRAND" design-md "$C" >"$C.dm.out" 2>&1; echo $? >"$C.dm.code"
check "design-md writes the design of a company whose title holds a quote" [ "$(cat "$C.dm.code")" = 0 ]
check "escaping the name line" grep -qxF -- 'name: "The \"Studio\""' "$C/docs/7-branding/DESIGN.md"
# A quote in a token value is escaped the same way in the front matter it writes: every hand-quoted scalar (a colour,
# a family, a fallback) goes through the same escape as the name and the description, not a raw interpolation.
use dm33; dmvalid; dmset 't["type"]["fonts"]["heading"]["family"] = "Head\"ing"'
"$BRAND" design-md "$C" >"$C.dm.out" 2>&1; echo $? >"$C.dm.code"
check "design-md writes the design of a company whose family holds a quote" [ "$(cat "$C.dm.code")" = 0 ]
check "escaping the family line" grep -qxF -- '    family: "Head\"ing"' "$C/docs/7-branding/DESIGN.md"
use dm34; dmvalid; dmset 't["dark"]["accent"] = "#6E\"A8FE"; t["type"]["fonts"]["body"]["fallback"] = "ser\"if"'
"$BRAND" design-md "$C" >"$C.dm.out" 2>&1; echo $? >"$C.dm.code"
check "design-md writes the design of a company whose colour and fallback hold quotes" [ "$(cat "$C.dm.code")" = 0 ]
check "escaping the colour line" grep -qxF -- '    accent: "#6E\"A8FE"' "$C/docs/7-branding/DESIGN.md"
check "escaping the fallback line" grep -qxF -- '    fallback: "ser\"if"' "$C/docs/7-branding/DESIGN.md"
# An integer too large for a float would overflow math.isfinite with a traceback: a named finding instead.
use dm35; dmvalid; dmset 't["radius"]["sm"] = 10**400'; snap="$(git -C "$C" status --porcelain)"
"$BRAND" design-md "$C" >"$C.dm.out" 2>&1; echo $? >"$C.dm.code"
check "design-md refuses a radius too large for a float, naming it" [ "$(cat "$C.dm.out")" = "docs/7-branding/identity/tokens.json: radius.sm is not a number" ]
check "with code 2" [ "$(cat "$C.dm.code")" = 2 ]
check "and writes nothing" [ "$(git -C "$C" status --porcelain)" = "$snap" ]
# A whole group (a colour mode, the fonts, the elevation) that is missing is reported once, not one line per key; a
# present-but-null one says is null; a value of the wrong shape is named instead of crashing.
use dm36; dmvalid; dmset 'del t["light"]'; snap="$(git -C "$C" status --porcelain)"
"$BRAND" design-md "$C" >"$C.dm.out" 2>&1; echo $? >"$C.dm.code"
check "design-md refuses a missing light group, naming it once" [ "$(cat "$C.dm.out")" = "docs/7-branding/identity/tokens.json: light is missing" ]
check "with code 2" [ "$(cat "$C.dm.code")" = 2 ]
check "and writes nothing" [ "$(git -C "$C" status --porcelain)" = "$snap" ]
use dm37; dmvalid; dmset 'del t["dark"]'; snap="$(git -C "$C" status --porcelain)"
"$BRAND" design-md "$C" >"$C.dm.out" 2>&1; echo $? >"$C.dm.code"
check "and a missing dark group, naming it once" [ "$(cat "$C.dm.out")" = "docs/7-branding/identity/tokens.json: dark is missing" ]
check "with code 2" [ "$(cat "$C.dm.code")" = 2 ]
check "and writes nothing" [ "$(git -C "$C" status --porcelain)" = "$snap" ]
use dm38; dmvalid; dmset 'del t["type"]["fonts"]'; snap="$(git -C "$C" status --porcelain)"
"$BRAND" design-md "$C" >"$C.dm.out" 2>&1; echo $? >"$C.dm.code"
check "and a missing fonts group, naming it once" [ "$(cat "$C.dm.out")" = "docs/7-branding/identity/tokens.json: type.fonts is missing" ]
check "with code 2" [ "$(cat "$C.dm.code")" = 2 ]
check "and writes nothing" [ "$(git -C "$C" status --porcelain)" = "$snap" ]
use dm39; dmvalid; dmset 'del t["elevation"]'; snap="$(git -C "$C" status --porcelain)"
"$BRAND" design-md "$C" >"$C.dm.out" 2>&1; echo $? >"$C.dm.code"
check "and a missing elevation group, naming it once" [ "$(cat "$C.dm.out")" = "docs/7-branding/identity/tokens.json: elevation is missing" ]
check "with code 2" [ "$(cat "$C.dm.code")" = 2 ]
check "and writes nothing" [ "$(git -C "$C" status --porcelain)" = "$snap" ]
use dm40; dmvalid; dmset 't["light"] = None'; snap="$(git -C "$C" status --porcelain)"
"$BRAND" design-md "$C" >"$C.dm.out" 2>&1; echo $? >"$C.dm.code"
check "and a null light group, naming it null" [ "$(cat "$C.dm.out")" = "docs/7-branding/identity/tokens.json: light is null" ]
check "with code 2" [ "$(cat "$C.dm.code")" = 2 ]
check "and writes nothing" [ "$(git -C "$C" status --porcelain)" = "$snap" ]
use dm41; dmvalid; dmset 't["dark"] = None'; snap="$(git -C "$C" status --porcelain)"
"$BRAND" design-md "$C" >"$C.dm.out" 2>&1; echo $? >"$C.dm.code"
check "and a null dark group, naming it null" [ "$(cat "$C.dm.out")" = "docs/7-branding/identity/tokens.json: dark is null" ]
check "with code 2" [ "$(cat "$C.dm.code")" = 2 ]
check "and writes nothing" [ "$(git -C "$C" status --porcelain)" = "$snap" ]
use dm42; dmvalid; dmset 't["type"]["fonts"] = None'; snap="$(git -C "$C" status --porcelain)"
"$BRAND" design-md "$C" >"$C.dm.out" 2>&1; echo $? >"$C.dm.code"
check "and a null fonts group, naming it null" [ "$(cat "$C.dm.out")" = "docs/7-branding/identity/tokens.json: type.fonts is null" ]
check "with code 2" [ "$(cat "$C.dm.code")" = 2 ]
check "and writes nothing" [ "$(git -C "$C" status --porcelain)" = "$snap" ]
use dm43; dmvalid; dmset 't["elevation"] = None'; snap="$(git -C "$C" status --porcelain)"
"$BRAND" design-md "$C" >"$C.dm.out" 2>&1; echo $? >"$C.dm.code"
check "and a null elevation group, naming it null" [ "$(cat "$C.dm.out")" = "docs/7-branding/identity/tokens.json: elevation is null" ]
check "with code 2" [ "$(cat "$C.dm.code")" = 2 ]
check "and writes nothing" [ "$(git -C "$C" status --porcelain)" = "$snap" ]
use dm44; dmvalid; dmset 't["elevation"] = "card"'; snap="$(git -C "$C" status --porcelain)"
"$BRAND" design-md "$C" >"$C.dm.out" 2>&1; echo $? >"$C.dm.code"
check "and a wrong-shape elevation group, naming it instead of crashing" [ "$(cat "$C.dm.out")" = "docs/7-branding/identity/tokens.json: elevation is not an object" ]
check "with code 2" [ "$(cat "$C.dm.code")" = 2 ]
check "and writes nothing" [ "$(git -C "$C" status --porcelain)" = "$snap" ]
# The dispatch fallback, as adopt's: a host whose only python3 is outside the tools' 3.12/3.13 range still runs
# design-md, through that python3.
use dm32; dmvalid
env -i PATH="$NEWPY" HOME="$HOME" XDG_CACHE_HOME="$T/empty" "$BRAND" design-md "$C" >"$C.dm.out" 2>&1; echo $? >"$C.dm.code"
check "design-md runs on a host whose python3 is outside the tools' range, instead of refusing" [ "$(cat "$C.dm.code")" = 0 ]
check "and writes DESIGN.md" [ -f "$C/docs/7-branding/DESIGN.md" ]

fi
if shard fonts; then
# files. The library is a folder here, reached through file://; nothing is fetched from the network.
use fonts1
LIB="$T/library"; DL="$T/downloads"; FACTS="$C/docs/7-branding/identity/choices/fonts-facts.json"
PTX="e1,e0,e2,e3,e7,e9,ea,ed,f3,f4,f5,fa,fc,c1,c0,c2,c3,c7,c9,ca,cd,d3,d4,d5,da,dc"
fx face "$LIB/plainsans" "Plain Sans" "PlainSans-Regular.ttf" "-" 400 0 - ofl
fx face "$LIB/slantserif" "Slant Serif" "SlantSerif-Regular.ttf" "-" 400 0 - ofl
fx face "$LIB/slantserif" "Slant Serif" "SlantSerif-Italic.ttf" "-" 400 1 - ofl
fx face "$LIB/flexsans" "Flex Sans" "FlexSans[wght].ttf" "$PTX" 400 0 wght ofl
fx face "$LIB/closedsans" "Closed Sans" "ClosedSans-Regular.ttf" "-" 400 0 - unknown
python3 - "$T/candidates.json" <<'PY'
import json, sys
json.dump({"languages": ["pt"], "candidates": [
    {"id": "plain", "family": "Plain Sans", "dir": "plainsans", "files": ["PlainSans-Regular.ttf"], "italic": True, "group": "serious"},
    {"id": "slant", "family": "Slant Serif", "dir": "slantserif", "files": ["SlantSerif-Regular.ttf", "SlantSerif-Italic.ttf"], "italic": False},
    {"id": "flex", "family": "Flex Sans", "dir": "flexsans", "files": ["FlexSans[wght].ttf"]},
    {"id": "closed", "family": "Closed Sans", "dir": "closedsans", "files": ["ClosedSans-Regular.ttf"]}]},
    open(sys.argv[1], "w"))
PY
fontsrun() { ASGARD_FONTS_BASE="file://$LIB" ASGARD_FONTS_DIR="$DL" "$BRAND" fonts "$C" "$T/candidates.json" >"$C.fonts.out" 2>&1; echo $? >"$C.fonts.code"; }
# shellcheck disable=SC2329
fcode() { [ "$(cat "$C.fonts.code")" = "$1" ]; }
XDG_CACHE_HOME="$T/empty" "$BRAND" fonts "$C" "$T/candidates.json" >/dev/null 2>&1
check "fonts refuses to run without the environment" [ $? -eq 2 ]
fontsrun
check "fonts fetches the candidates and writes their facts" fcode 0
check "the facts are in the company's choices folder" test -f "$FACTS"
check "each candidate's files and licence are downloaded, unchanged" test -f "$DL/plainsans/PlainSans-Regular.ttf" -a -f "$DL/plainsans/OFL.txt"
# shellcheck disable=SC2329
hash_matches() {
  [ "$(fx json-get "$FACTS" 'd["candidates"][0]["files"][0]["sha256"]')" = "$(sha256sum "$DL/plainsans/PlainSans-Regular.ttf" | cut -d' ' -f1)" ]
}
check "the file's hash is recorded and matches the download" hash_matches
check "a face with no italic file is reported without italic, whatever the candidates file says" \
  fx json "$FACTS" 'd["candidates"][0]["italic"] is False'
check "and the disagreement is noted" fx json "$FACTS" 'any("italic" in x for x in d["candidates"][0]["notes"])'
check "a face with an italic file is reported with it, and the file is named" \
  fx json "$FACTS" 'd["candidates"][1]["italic"] is True and d["candidates"][1]["italic_from"] == "SlantSerif-Italic.ttf"'
check "even when the candidates file says it has none" fx json "$FACTS" 'any("italic" in x for x in d["candidates"][1]["notes"])'
check "a variable font's weights come from its axis" \
  fx json "$FACTS" 'd["candidates"][2]["weights"] == [{"min": 300, "max": 700}]'
check "a static font's weight comes from the file" \
  fx json "$FACTS" 'd["candidates"][0]["weights"] == [{"min": 400, "max": 400}]'
check "the glyphs of each language are counted from the font" \
  fx json "$FACTS" 'd["candidates"][0]["glyphs"]["pt"]["covers"] is False and d["candidates"][0]["glyphs"]["pt"]["missing"] > 50'
check "a font that covers the language is reported as covering it" \
  fx json "$FACTS" 'd["candidates"][2]["glyphs"]["pt"]["missing"] < d["candidates"][0]["glyphs"]["pt"]["missing"]'
check "the family name is read from the file" fx json "$FACTS" 'd["candidates"][0]["family_in_file"] == "Plain Sans"'
check "a known open licence is named by its SPDX id" fx json "$FACTS" 'd["candidates"][0]["licence"]["spdx"] == "OFL-1.1"'
check "a licence the tool does not know has no id, and is flagged for a person" \
  fx json "$FACTS" 'd["candidates"][3]["licence"]["spdx"] is None and any("licence" in x for x in d["candidates"][3]["notes"])'
check "the candidates file's own fields travel with the facts" fx json "$FACTS" 'd["candidates"][0]["group"] == "serious"'
check "the library folder to copy from is named" fx json "$FACTS" 'd["candidates"][0]["dir"] == "plainsans"'
check "the facts hold no path of this machine" lacks_text "$FACTS" "$DL"
check "fonts writes nothing else in the company" only_choices_changed "$C"
check "the names check passes after fonts" names_pass "$C"
sum1="$(sha256sum "$FACTS")"; fontsrun
check "a second run writes the same facts" [ "$(sha256sum "$FACTS")" = "$sum1" ]
ASGARD_FONTS_BASE="file://$T/nowhere" ASGARD_FONTS_DIR="$DL" "$BRAND" fonts "$C" "$T/candidates.json" >"$C.fonts.out" 2>&1; echo $? >"$C.fonts.code"
check "a second run needs no library: the downloads are kept" fcode 0

use fonts2; FACTS="$C/docs/7-branding/identity/choices/fonts-facts.json"
python3 - "$T/candidates-bad.json" <<'PY'
import json, sys
json.dump({"candidates": [{"id": "a", "family": "Plain Sans", "dir": "plainsans", "files": ["PlainSans-Regular.ttf"]},
                          {"id": "b", "family": "Gone", "dir": "gone", "files": ["Gone-Regular.ttf"]}]}, open(sys.argv[1], "w"))
PY
DL2="$T/downloads2"
ASGARD_FONTS_BASE="file://$LIB" ASGARD_FONTS_DIR="$DL2" "$BRAND" fonts "$C" "$T/candidates-bad.json" >"$C.fonts.out" 2>&1; echo $? >"$C.fonts.code"
check "a file the library does not have refuses the run, with code 2" fcode 2
check "and names the file" says "$C.fonts.out" "Gone-Regular.ttf"
check "and writes no facts" test ! -f "$FACTS"
python3 - "$T/candidates-evil.json" <<'PY'
import json, sys
json.dump({"candidates": [{"id": "a", "family": "X", "dir": "../x", "files": ["a.ttf"]}]}, open(sys.argv[1], "w"))
PY
ASGARD_FONTS_BASE="file://$LIB" ASGARD_FONTS_DIR="$DL2" "$BRAND" fonts "$C" "$T/candidates-evil.json" >"$C.fonts.out" 2>&1; echo $? >"$C.fonts.code"
check "a folder name that leaves the library is refused" fcode 2
python3 - "$T/candidates-evil2.json" <<'PY'
import json, sys
json.dump({"candidates": [{"id": "a", "family": "X", "dir": "plainsans", "files": ["../../secret.ttf"]}]}, open(sys.argv[1], "w"))
PY
ASGARD_FONTS_BASE="file://$LIB" ASGARD_FONTS_DIR="$DL2" "$BRAND" fonts "$C" "$T/candidates-evil2.json" >"$C.fonts.out" 2>&1; echo $? >"$C.fonts.code"
check "a file name that leaves the folder is refused" fcode 2
ASGARD_FONTS_BASE="http://example.org/ofl" ASGARD_FONTS_DIR="$DL2" "$BRAND" fonts "$C" "$T/candidates.json" >"$C.fonts.out" 2>&1; echo $? >"$C.fonts.code"
check "a library address that is not https or a local folder is refused" fcode 2
check "fonts without a candidates file is refused" [ "$("$BRAND" fonts "$C" >/dev/null 2>&1; echo $?)" -eq 2 ]
# Palette rounds (design system tasks DS-T06): every preset is checked with the company's contrast rules before it is shown.
use rounds; RF="$C/docs/7-branding/identity/choices/palette-round-1.json"; ROUND="$T/round.json"
paletteround() { "$BRAND" palette "$C" "$ROUND" >"$C.round.out" 2>&1; echo $? >"$C.round.code"; }
# shellcheck disable=SC2329
rcode() { [ "$(cat "$C.round.code")" = "$1" ]; }
# shellcheck disable=SC2329
blames_only_pale() { ! grep "^  warning:" "$C.round.out" | grep -q "calm\|bold"; }
fx round "$ROUND" light-fail; paletteround
check "a round with one failing preset is written, not refused" rcode 0
check "the failing preset is named" says "$C.round.out" "pale"
check "with the mode, the pair, the ratio and the minimum" says "$C.round.out" "light: muted on bg is 2.84:1, under the minimum 4.5:1"
check "the passing presets are not blamed" blames_only_pale
check "and the round is written where the page reads it" test -f "$RF"
check "the failing preset carries its result in words" fx json "$RF" 'any(p["result"] == "fails" for p in d["presets"])'
check "the run says the founder decides, as an accepted exception" says "$C.round.out" "accepted exception"
fx round "$ROUND" dark-fail; paletteround
check "a preset that fails only in dark mode is written too" rcode 0
check "and says dark" says "$C.round.out" "dark: muted on bg"
fx round "$ROUND" ok; paletteround
check "a round whose presets all pass is accepted" rcode 0
check "and writes the round where the pages read it" test -f "$RF"
check "each preset carries its contrast rows" fx json "$RF" 'len(d["presets"]) == 3 and all(len(p["contrast"]) > 10 for p in d["presets"])'
check "and its result in words" fx json "$RF" 'all(p["result"] == "passes" for p in d["presets"])'
check "the round number and the presets' names are kept" fx json "$RF" 'd["round"] == 1 and d["presets"][1]["name"] == "Bold plum"'
check "the message colours are checked with the rest" fx json "$RF" 'any(r["fg"] == "crit" for r in d["presets"][0]["contrast"])'
check "the run says each preset passes" says "$C.round.out" "calm: passes"
check "the round writes nothing else in the company" only_choices_changed "$C"
check "the names check passes after the round" names_pass "$C"
sum1="$(sha256sum "$RF")"; paletteround
check "a second run writes the same file" [ "$(sha256sum "$RF")" = "$sum1" ]
fx round "$ROUND" brand-ok; paletteround
check "a brand token with a light and a dark value is accepted" rcode 0
for kind in five missing-key bad-hex dup brand-half round4; do
  fx round "$ROUND" "$kind"; paletteround
  check "a round with a bad shape ($kind) is refused with code 2" rcode 2
done
fx round "$ROUND" missing-key; paletteround
check "a missing colour is named with its preset and mode" says "$C.round.out" "calm: light: border is not set"
fx round "$ROUND" bad-hex; paletteround
check "a value that is not #RRGGBB is named" says "$C.round.out" "bold: dark: text is 'white', not #RRGGBB"
fx round "$ROUND" brand-half; paletteround
check "a brand token without its other mode is named" says "$C.round.out" "calm: brand-1 has no dark value"
fx round "$ROUND" five; paletteround
check "more than four presets are refused" says "$C.round.out" "four presets"
fx round "$ROUND" round4; paletteround
check "a fourth round is refused: the agent asks what is missing" says "$C.round.out" "three rounds"
check "palette without a round file is refused" [ "$("$BRAND" palette "$C" >/dev/null 2>&1; echo $?)" -eq 2 ]

# Logo preparation (design system tasks DS-T07): cut out, flatten, enlarge.
use prep; PREP="$C/docs/7-branding/identity/choices/logo-prep"
prep() { local flag=(); if [ "$1" = "--mark" ]; then flag=(--mark); shift; fi
  "$BRAND" logo-prep ${flag[@]+"${flag[@]}"} "$C" "$1" >"$C.prep.out" 2>&1; echo $? >"$C.prep.code"; }
# shellcheck disable=SC2329
pcode() { [ "$(cat "$C.prep.code")" = "$1" ]; }
fx draw opaque "$T/opaque.png"; prep "$T/opaque.png"
check "logo-prep takes an image on an opaque flat background and writes a prepared PNG" pcode 0
check "in the choices folder, named after the image" test -f "$PREP/opaque.png"
check "the background is cut out: the corners are transparent" fx clear-corners "$PREP/opaque.png"
check "the short side is at least 1000 pixels" fx short "$PREP/opaque.png" 1000
fx arcs "$T/arcs.png"; prep "$T/arcs.png"
check "an anti-aliased image is flattened to its flat colours, with a binary alpha" fx colours "$PREP/arcs.png" 2
check "its facts are written beside it, with the colours found" fx json "$PREP/arcs.json" 'len(d["colours"]) == 2 and d["background"]["from"] == "removed"'
check "and the scale used" fx json "$PREP/arcs.json" 'd["scale"] >= 1 and d["output"]["short_side"] >= 1000'
sum1="$(sha256sum "$PREP/arcs.png")"; prep "$T/arcs.png"
check "a second run writes the same image" [ "$(sha256sum "$PREP/arcs.png")" = "$sum1" ]
fx draw mark "$T/transparent.png"; prep "$T/transparent.png"
check "an image that is already transparent keeps its transparency" fx clear-corners "$PREP/transparent.png"
check "and says its background was given" fx json "$PREP/transparent.json" 'd["background"]["from"] == "given"'
fx jpeg "$T/photo.jpg"; prep "$T/photo.jpg"
check "a JPEG is accepted, by its first bytes" pcode 0
check "and its compression noise is flattened away" fx colours "$PREP/photo.png" 2
fx photo "$T/small.png" 200; prep "$T/small.png"
check "an image under 256 pixels is refused, with code 2" pcode 2
fx noisy "$T/noisy.png"; prep "$T/noisy.png"
check "a background that is not one flat colour is refused" pcode 2
check "and says so" says "$C.prep.out" "flat colour"
fx blank "$T/blank.png"; prep "$T/blank.png"
check "an image with nothing but a background is refused" pcode 2
printf 'not an image' >"$T/text.png"; prep "$T/text.png"
check "a file that is not an image is refused" pcode 2
fx draw huge "$T/huge.png"; prep "$T/huge.png"
check "an image over 8192 pixels is refused" pcode 2
check "logo-prep without an image is refused" [ "$("$BRAND" logo-prep "$C" >/dev/null 2>&1; echo $?)" -eq 2 ]
check "logo-prep writes nothing outside the choices folder" only_choices_changed "$C"
# a mark of long arcs: at 1400 pixels the trace cuts them short; prepared at 2400 or more, it is faithful
use arcs1400; fx arcs "$SRC/logo.png" flat; logo
check "a mark of long arcs at 1400 pixels is not traced faithfully" trace 't["modes"]["light"]["mismatch"] > 0.01'
use arcsprep; PREP="$C/docs/7-branding/identity/choices/logo-prep"; fx arcs "$T/arcs-mark.png"; prep --mark "$T/arcs-mark.png"
check "a mark is enlarged to at least 2400 pixels on its short side" fx short "$PREP/arcs-mark.png" 2400
cp "$PREP/arcs-mark.png" "$SRC/logo.png"; logo
check "the same mark, prepared, traces faithfully" trace 't["modes"]["light"]["mismatch"] <= 0.01'

fi
if shard proposals; then
use props; PD="$C/docs/7-branding/identity/choices"; PAGE="$PD/logo-proposals.html"; FACTSF="$PD/fonts-facts.json"
ASGARD_FONTS_BASE="file://$PLIB" ASGARD_FONTS_DIR="$PDL" "$BRAND" fonts "$C" "$T/prop-fonts.json" >/dev/null 2>&1
mkdir -p "$PD/concept"; fx draw mark "$PD/concept/mark.png"; fx draw wide "$PD/concept/wide.png"
proposals "$C" "$T/prop.json"
check "logo-proposals writes the review page" ppcode 0
check "in the choices folder" test -f "$PAGE"
check "with a panel for each alternative, with its name, strength and risk" \
  fx page "$PAGE" 'all(a["id"] in html and a["name"] in html and a["strength"] in html and a["risk"] in html for a in d["alternatives"])'
check "the page says where each alternative fails, when it does" fx page "$PAGE" '"24" in html and "fails" in html'
check "it has a lettering picker with a serious and a stylised group" \
  fx page "$PAGE" '"Serious" in html and "Stylised" in html and len(d["faces"]) == 5'
check "each face shows its licence" fx page "$PAGE" 'all(f["licence"] == "OFL-1.1" for f in d["faces"])'
check "each alternative has the logo in a light and a dark row at four sizes" \
  fx page "$PAGE" 'all(len(d["images"][a["id"]][f["id"]]["light"]) > 100 and len(d["images"][a["id"]][f["id"]]["dark"]) > 100 for a in d["alternatives"] for f in d["faces"])'
check "and the mark at its sizes, with the enlarged 16" fx page "$PAGE" 'all(len(d["marks"][a["id"]]["light"]) > 100 for a in d["alternatives"])'
check "the page needs no network: no address in it" fx page "$PAGE" '"http" not in html'
check "a pairing the face cannot set carries a note: the characters it lacks" \
  fx page "$PAGE" 'any("lacks" in n for n in d["notes"]["named"]["part"])'
check "a symbol in the counter of a narrow o carries a note" \
  fx page "$PAGE" 'any("counter" in n for n in d["notes"]["named"]["narrow"])'
check "and a wide counter does not" fx page "$PAGE" 'not any("counter" in n for n in d["notes"]["named"]["ring"])'
check "a letter replaced in a joined face carries a note" \
  fx page "$PAGE" 'any("joined" in n for n in d["notes"]["swap"]["script"])'
check "the agent's own note for a pairing is shown" fx page "$PAGE" 'any("own note" in n for n in d["notes"]["swap"]["ring"])'
check "an alternative with no lettering has no pairing notes" fx page "$PAGE" 'all(d["notes"]["drawn"][f["id"]] == [] for f in d["faces"])'
check "a pairing with a note is not hidden: the picker still offers the face" fx page "$PAGE" 'any(f["id"] == "part" for f in d["faces"])'
check "the page passes the page check: every option changes it, every image decodes" check_page "$PAGE"
check "each face's facts are read from its file when the page is built" \
  fx page "$PAGE" 'all("weights" in f and f["italic"] is False for f in d["faces"])'
check "the page is written only in the choices folder" only_choices_changed "$C"
check "the names check passes" names_pass "$C"
check "the generated page is not committed: the company's ignore file holds it back" git -C "$C" check-ignore -q "$PAGE"
check "the pages build strictly with the choices in the docs" builds "$C"
check "and the docs check passes" docs_pass "$C"
sum1="$(sha256sum "$PAGE")"; proposals "$C" "$T/prop.json"
check "a second run writes the same page" [ "$(sha256sum "$PAGE")" = "$sum1" ]
cp "$T/prop.json" "$T/prop-bad.json"; sed -i 's/"ring", "narrow"/"ring", "ghost"/' "$T/prop-bad.json"; proposals "$C" "$T/prop-bad.json"
check "a face that is not in the fonts' facts is refused" ppcode 2
check "and named, with the command that makes the facts" says "$C.prop.out" "ghost"
python3 - "$FACTSF" <<'PY'
import json, sys
d = json.load(open(sys.argv[1])); d["candidates"][0]["italic"] = True; d["candidates"][0]["weights"] = [{"min": 900, "max": 900}]
json.dump(d, open(sys.argv[1], "w"))
PY
proposals "$C" "$T/prop.json"
check "facts typed by hand do not reach the page: it shows what the file says" \
  fx page "$PAGE" 'd["faces"][0]["italic"] is False and d["faces"][0]["weights"] == [{"min": 400, "max": 400}]'
printf 'x' >>"$PDL/plainface/PlainFace-Regular.ttf"; proposals "$C" "$T/prop.json"
check "a font file that changed since its facts were read is refused" ppcode 2
check "and the run to repeat is named" says "$C.prop.out" "brand.sh fonts"
ASGARD_FONTS_BASE="file://$PLIB" ASGARD_FONTS_DIR="$PDL" "$BRAND" fonts "$C" "$T/prop-fonts.json" >/dev/null 2>&1
sed 's#docs/7-branding/identity/choices/concept/mark.png#../../../etc/passwd#' "$T/prop.json" >"$T/prop-evil.json"; proposals "$C" "$T/prop-evil.json"
check "an image outside the company folder is refused" ppcode 2
python3 - "$T/prop.json" "$T/prop-noname.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1])); del d["alternatives"][0]["strength"]; json.dump(d, open(sys.argv[2], "w"))
PY
proposals "$C" "$T/prop-noname.json"
check "an alternative without its strength is refused" ppcode 2
check "logo-proposals without a candidates file is refused" [ "$("$BRAND" logo-proposals "$C" >/dev/null 2>&1; echo $?)" -eq 2 ]
fi
if shard choice; then
# The chosen design becomes the logo's source PNGs, in the palette's text and accent colours.
use props2; PD="$C/docs/7-branding/identity/choices"; PAGE="$PD/logo-proposals.html"; TK="$C/$ID_REL/tokens.json"; fx palette "$TK"
mkdir -p "$PD/concept"; fx draw mark "$PD/concept/mark.png"; fx draw wide "$PD/concept/wide.png"
ASGARD_FONTS_BASE="file://$PLIB" ASGARD_FONTS_DIR="$PDL" "$BRAND" fonts "$C" "$T/prop-fonts.json" >/dev/null 2>&1
proposals "$C" "$T/prop.json" --choose named:ring
check "--choose writes the chosen design as source PNGs" ppcode 0
check "the logo for light backgrounds" test -f "$SRC/logo.png"
check "and for dark backgrounds" test -f "$SRC/logo-dark.png"
check "and the mark" test -f "$SRC/mark.png"
check "each reaches 1000 pixels on its short side" fx short "$SRC/logo.png" 1000
check "the light logo is drawn in the palette's text colour" fx has-colour "$SRC/logo.png" "#1A1A1A"
check "and its accent colour" fx has-colour "$SRC/logo.png" "#0B5FCC"
check "the dark logo is drawn in the dark palette's text colour" fx has-colour "$SRC/logo-dark.png" "#EDEDED"
check "the choice is recorded, with the typeface for the wordmark role" \
  fx json "$PD/logo.json" 'd["alternative"] == "named" and d["face"] == "ring" and d["wordmark"]["family"] == "Ring Face" and d["wordmark"]["licence"] == "OFL-1.1"'
logo
check "brand.sh logo takes the chosen design" lcode 0
proposals "$C" "$T/prop.json" --choose drawn
check "an alternative with no lettering is chosen without a face" ppcode 0
proposals "$C" "$T/prop.json" --choose named
check "a lettered alternative needs a face" ppcode 2
proposals "$C" "$T/prop.json" --choose ghost:ring
check "an alternative that does not exist is refused" ppcode 2
proposals "$C" "$T/prop.json" --choose named:ghost
check "and so is a face that does not" ppcode 2
proposals "$C" "$T/prop.json" --choose saved
check "--choose saved with nothing saved is refused" ppcode 2
check "and says what is missing" says "$C.prop.out" "no choice saved"
check "a refused --choose refuses before rendering anything" lacks_text "$C.prop.out" "review page is written"
python3 - "$PD/logo.json" <<'PY'
import json, sys
json.dump({"step": "logo", "choice": {"alternative": "swap", "face": "ring"}, "reason": "Calm and compact", "date": "2026-10-28"}, open(sys.argv[1], "w"))
PY
proposals "$C" "$T/prop.json"
check "a saved choice is embedded in the page it builds" fx page "$PAGE" '"Calm and compact" in html'
check_page "$PAGE"
# shellcheck disable=SC2329
says_saved() { says "$C.cp.out" "reopens on the saved choice"; }
check "and the page reopens on it, proved in the browser" says_saved
proposals "$C" "$T/prop.json" --choose saved
check "--choose saved applies the saved choice" ppcode 0
check "and records the chosen proposal beside the founder's reason" \
  fx json "$PD/logo.json" 'd["alternative"] == "swap" and d["face"] == "ring" and d["reason"] == "Calm and compact" and d["choice"]["face"] == "ring"'

fi
if shard choice; then
# The icon catalogue (icon set tasks IS-T01): the curated list is made from a source list by fetching each set's
# release archive, hashing it, and reading its licence and its icons from the archive. Nothing comes from metadata.
ILIB="$T/iconlib"; fx iconsets "$ILIB"
pinicons() { "$PY" -I "$HERE/../brand/pin_icon_sets.py" "$@" >"$T/pinicons.out" 2>&1; echo $? >"$T/pinicons.code"; }
# shellcheck disable=SC2329
picode() { [ "$(cat "$T/pinicons.code")" = "$1" ]; }
pinicons "$ILIB/source.json" "$T/icon-sets.json"
check "the pin script writes the icon catalogue from the source" picode 0
check "with every set of the source, in its group and tier" \
  fx json "$T/icon-sets.json" '[(s["id"], s["group"], s["tier"]) for s in d["sets"]] == [("lineone", "line", "start"), ("linetwo", "line", "start"), ("roundone", "round", "start"), ("roundtwo", "round", "deeper"), ("solidone", "solid", "start")]'
check "each pinned by the SHA-256 of its archive, as the archive has it" \
  fx json "$T/icon-sets.json" 'd["sets"][0]["archive"]["sha256"] == __import__("hashlib").sha256(open(d["sets"][0]["archive"]["url"][7:], "rb").read()).hexdigest() and d["sets"][0]["archive"]["bytes"] > 0'
check "its licence read from the archive's licence file, with that file's hash" \
  fx json "$T/icon-sets.json" 'd["sets"][1]["licence"]["spdx"] == "ISC" and d["sets"][1]["licence"]["file"] == "LICENSE" and len(d["sets"][1]["licence"]["sha256"]) == 64 and d["sets"][2]["licence"]["spdx"] == "Apache-2.0"'
check "or from a licence file pinned beside the archive, for a set whose archive has none" \
  fx json "$T/icon-sets.json" 'd["sets"][4]["licence"]["url"].endswith("solidone-LICENSE") and d["sets"][4]["licence"]["spdx"] == "MIT"'
check "each style with the icons the archive holds and the grid its icons are drawn on" \
  fx json "$T/icon-sets.json" 'd["sets"][0]["styles"]["outline"]["icons"] == 33 and d["sets"][0]["styles"]["outline"]["viewBox"] == "0 0 24 24" and sorted(d["sets"][0]["styles"]) == ["filled", "outline"]'
check "the set's own name for an icon of the minimum list is kept" fx json "$T/icon-sets.json" 'd["sets"][0]["names"]["close"] == "x"'
check "the minimum list and the twelve icons of the taste page travel with the list" \
  fx json "$T/icon-sets.json" 'len(d["minimum"]) == 32 and {"minus", "fit", "monitor", "pause", "file"} <= set(d["minimum"]) and "eye-off" in d["minimum"] and len(d["taste"]) == 12 and set(d["taste"]) <= set(d["minimum"])'
check "the review table shows each set's group, tier, licence and styles" says "$T/pinicons.out" "| line | start | Line One | MIT | 1.0.0 | filled, outline |"
pinicons "$ILIB/source-bad.json" "$T/icon-sets-bad.json"
check "a source with a refused set exits 1" picode 1
check "a set whose archive does not match its hash is refused" says "$T/pinicons.out" "refused: Bad Hash: .*SHA-256"
check "a set whose licence text is not the one it claims is refused" says "$T/pinicons.out" "refused: Wrong Licence: .*not MIT"
check "a set whose licence limits use is refused, with the words that limit it" says "$T/pinicons.out" "refused: Limited: .*logo"
check "a set missing an icon of the minimum list is refused, naming it" says "$T/pinicons.out" "refused: Missing: .*eye-off"
check "the sets that pass are written, the refused ones are not" fx json "$T/icon-sets-bad.json" '[s["id"] for s in d["sets"]] == ["lineone"]'
CAT="$HERE/../brand/icon-sets.json"
check "Asgard's catalogue holds the ten sets of the proposal" \
  fx json "$CAT" 'sorted(s["id"] for s in d["sets"]) == sorted(["lucide", "tabler", "iconoir", "phosphor", "hugeicons", "mingcute", "ionicons", "material-symbols", "fluent", "carbon"])'
check "in the three style groups, two or three sets to start with in each" \
  fx json "$CAT" '[g["id"] for g in d["groups"]] == ["line", "rounded", "solid"] and all(2 <= len([s for s in d["sets"] if s["group"] == g["id"] and s["tier"] == "start"]) <= 3 for g in d["groups"])'
check "each pinned by the SHA-256 of its archive and of its licence, under a licence the company check knows" \
  fx json "$CAT" 'all(len(s["archive"]["sha256"]) == 64 and len(s["licence"]["sha256"]) == 64 and s["licence"]["spdx"] in ("MIT", "ISC", "Apache-2.0") for s in d["sets"])'
check "each with the styles it has in full: outline or filled" \
  fx json "$CAT" 'all(s["styles"] and set(s["styles"]) <= {"outline", "filled"} for s in d["sets"])'
check "the catalogue's minimum list is the company check's" \
  "$PY" -I -B -c 'import json, sys; sys.path.insert(0, sys.argv[2]); import brand; sys.exit(0 if json.load(open(sys.argv[1]))["minimum"] == list(brand.ICON_MINIMUM) else 1)' "$CAT" "$T/a/.ouroboric/checks"

# The icons pages (icon set tasks IS-T03): taste first (a style group at a time, the same twelve icons in every set), then
# depth in the groups the founder liked, with every icon of the minimum list and each set's styles. Built from the fixture catalogue.
use iconpage; CH="$C/$ID_REL/choices"; mkdir -p "$CH"; fx palette "$C/$ID_REL/tokens.json"
icpage() { ASGARD_ICON_SETS="$T/icon-sets.json" ASGARD_ICONS_DIR="$T/icondl" "$BRAND" icons-page "$@" >"$C.ip.out" 2>&1; echo $? >"$C.ip.code"; }
# shellcheck disable=SC2329
ipcode() { [ "$(cat "$C.ip.code")" = "$1" ]; }
icpage "$C"
ITASTE="$CH/icons-taste.html"
check "with nothing saved, icons-page builds the first page: the taste page" ipcode 0
check "which is written in the choices folder, ignored by git" test -f "$ITASTE"
check "and says which page it is" says "$C.ip.out" "taste"
check "the taste page passes the page check: every icon loads, every option changes it" check_page "$ITASTE"
check "the page check counts the icons it saw drawn" says "$C.cp.out" "icons: [0-9]* drawn"
check "one card for each style group, with its name and what it feels like" \
  fx page "$ITASTE" '[g["id"] for g in d["groups"]] == ["line", "round", "solid"] and all(x in html for x in ("Line icons", "Soft shapes, friendly.", "Solid icons"))'
check "only the sets that start a group are on it: width before depth" \
  fx page "$ITASTE" 'sorted(s["id"] for s in d["sets"]) == ["lineone", "linetwo", "roundone", "solidone"]'
check "every set draws the same twelve icons, in one style" \
  fx page "$ITASTE" 'len(d["taste"]) == 12 and all(len(s["icons"]) == 1 and sorted(list(s["icons"].values())[0]) == sorted(d["taste"]) for s in d["sets"])'
check "in the company's palette, corners and sizes" \
  fx page "$ITASTE" 'd["look"]["light"]["text"] == "#1A1A1A" and d["look"]["dark"]["bg"] == "#121212" and d["look"]["radius"] == 4 and d["look"]["sizes"] == [16, 20, 24]'
check "every icon takes the text colour: no colour of a set is left in the page" fx page "$ITASTE" '"#141B34" not in html and "#141b34" not in html'
check "a set's facts are read from the catalogue's pins: licence and version" \
  fx page "$ITASTE" '[(s["id"], s["licence"], s["version"]) for s in d["sets"]][:2] == [("lineone", "MIT", "1.0.0"), ("linetwo", "ISC", "2.0.0")]'
check "one card is shown at a time" fx browse "$ITASTE" 'Array.from(document.querySelectorAll("[data-card]")).filter(c => getComputedStyle(c).display !== "none").length === 1'
check "what the founder likes is gathered as the founder chooses" \
  fx browse "$ITASTE" '(() => { document.querySelector("input[name=like-line][value=lineone]").click(); document.querySelector("input[name=like-round][value=roundone]").click(); const r = window.__choiceResult(); return r.likes.join() === "lineone,roundone" && r.groups.join() === "line,round"; })()'
check "and shown in a strip that is always on the page" \
  fx browse "$ITASTE" '(() => { document.querySelector("input[name=like-solid][value=solidone]").click(); return document.getElementById("favs").textContent.includes("Solid One"); })()'
check "so the page fetches nothing" fx page "$ITASTE" '"src=\"http" not in html and "url(http" not in html'
check "a paid collection and the company's own set are a card that says what to bring" \
  fx page "$ITASTE" 'all(x in html for x in ("A paid collection", "Your own set", "the licence", "24 by 24"))'
icpage "$C" --stage depth
check "the depth page needs the taste saved first" ipcode 2
check "and says what to do" says "$C.ip.out" "taste"
printf '{"step": "icons-taste", "choice": {"like-line": "lineone", "like-round": "roundone", "like-solid": "none"}, "reason": "Light and soft", "result": {"likes": ["lineone", "roundone"], "groups": ["line", "round"]}}' >"$CH/icons-taste.json"
icpage "$C"
IDEPTH="$CH/icons.html"
check "with the taste saved, icons-page builds the depth page" ipcode 0
check "which says so" says "$C.ip.out" "depth"
check "the depth page passes the page check" check_page "$IDEPTH"
check "it opens only the groups the founder liked, with the sets held back there" \
  fx page "$IDEPTH" 'sorted(s["id"] for s in d["sets"]) == ["lineone", "linetwo", "roundone", "roundtwo"]'
check "every set shows every icon of the minimum list, in each of its styles" \
  fx page "$IDEPTH" 'all(sorted(s["icons"]) == sorted(s["styles"]) and all(len(v) == 32 for v in s["icons"].values()) for s in d["sets"])'
check "every set draws the tool minimum too: minus, fit, monitor, pause, file (B-467)" \
  fx page "$IDEPTH" 'all(all({"minus", "fit", "monitor", "pause", "file"} <= set(v) for v in s["icons"].values()) for s in d["sets"])'
check "the sets the founder liked come first" fx page "$IDEPTH" '[s["id"] for s in d["sets"]][:2] == ["lineone", "roundone"]'
check "a style the set lacks cannot be chosen: it is offered but disabled" \
  fx browse "$IDEPTH" '(() => { document.querySelector("input[name=icon-set][value=linetwo]").click(); return document.querySelector("input[name=icon-style][value=filled]").disabled && document.querySelector("input[name=icon-style][value=outline]").checked; })()'
check "the preview draws the chosen set in the chosen style" \
  fx browse "$IDEPTH" '(() => { document.querySelector("input[name=icon-set][value=roundone]").click(); document.querySelector("input[name=icon-style][value=filled]").click(); const d = JSON.parse(document.getElementById("data").textContent); const t = document.createElement("span"); t.innerHTML = d.sets.filter(s => s.id === "roundone")[0].icons.filled.check; return document.querySelector("#preview [data-icon=check]").innerHTML === t.innerHTML; })()'
check "the final choice names the set, its style, version, licence and source" \
  fx browse "$IDEPTH" '(() => { document.querySelector("input[name=icon-set][value=roundone]").click(); document.querySelector("input[name=icon-style][value=filled]").click(); const r = window.__choiceResult(); return r.set === "roundone" && r.style === "filled" && r.version === "3.0.0" && r.licence === "Apache-2.0" && r.source.endsWith("/roundone/releases/3.0.0"); })()'
check "a specimen is drawn in the chosen mode only, the other panel one switch away (B-465)" \
  fx browse "$IDEPTH" '(() => { const vis = m => Array.from(document.querySelectorAll(".mode[data-mode=" + m + "]")).filter(e => getComputedStyle(e).display !== "none").length; document.querySelector("[data-theme-choice=dark]").click(); const d = vis("dark") > 0 && vis("light") === 0; document.querySelector("[data-theme-choice=light]").click(); return d && vis("light") > 0 && vis("dark") === 0; })()'
check "and both panels are still in the page, drawn but not shown" fx page "$IDEPTH" '"data-mode=\"light\"" in html and "data-mode=\"dark\"" in html'
printf '{"step": "icons", "choice": {"icon-set": "roundone", "icon-style": "filled"}, "reason": "Soft and solid", "result": {"set": "roundone", "style": "filled"}}' >"$CH/icons.json"
icpage "$C" --stage depth
check "a saved final choice is restored on the depth page" check_page "$IDEPTH"
check "and says so" says "$C.cp.out" "reopens on the saved choice"
check "the pages build strictly with the docs and the names check passes" builds "$C"
check "and the names check" names_pass "$C"
ASGARD_ICON_SETS="$T/icon-sets.json" ASGARD_ICONS_DIR="$T/icondl" "$BRAND" icons-page "$C" --stage nonsense >/dev/null 2>&1
check "a stage that is not taste or depth is refused" [ $? -eq 2 ]

# A brand Asgard did not create (B-462): the design's own tokens carry the type scale as one record per role,
# each with a size in rem. The pages read it in that shape and draw at the sizes the tokens hold.
use rolepage; CH="$C/$ID_REL/choices"; mkdir -p "$CH"; fx palette "$C/$ID_REL/tokens.json"; fx role "$C/$ID_REL/tokens.json"
icpage "$C"
check "the icons page opens on a folder whose tokens carry the role-shaped scale" ipcode 0
check "and draws the icons at the sizes the tokens hold: 1.0625rem body is 17 px, 1.375rem h3 is 22 px" \
  fx page "$CH/icons-taste.html" 'd["look"]["sizes"] == [17, 22, 26]'

# A brand Asgard did not create (B-462): a tokens.json whose type is a font family, not a scale, is read as the
# company's own — the page opens on the fallback sizes instead of crashing.
use iconstring; CH="$C/$ID_REL/choices"; mkdir -p "$CH"; fx palette "$C/$ID_REL/tokens.json"; fx role "$C/$ID_REL/tokens.json"
python3 - "$C/$ID_REL/tokens.json" <<'PY'
import json, sys
t = json.load(open(sys.argv[1])); t["type"] = "Inter"
json.dump(t, open(sys.argv[1], "w"))
PY
icpage "$C"
check "the icons page opens on a folder whose tokens carry a font family as the type, not a scale" ipcode 0

# icons-fetch and icons-add (icon set tasks IS-T03): the minimum list of a catalogue set, from its pinned release, with
# its licence, into the company's identity; one more icon from the same release.
use iconfetch; ICD="$C/$ID_REL/icons"; TK="$C/$ID_REL/tokens.json"
icfetch() { ASGARD_ICON_SETS="${ICAT:-$T/icon-sets.json}" ASGARD_ICONS_DIR="${ICDL:-$T/icondl2}" "$BRAND" icons-fetch "$@" >"$C.if.out" 2>&1; echo $? >"$C.if.code"; }
icadd() { ASGARD_ICON_SETS="${ICAT:-$T/icon-sets.json}" ASGARD_ICONS_DIR="${ICDL:-$T/icondl2}" "$BRAND" icons-add "$@" >"$C.ia.out" 2>&1; echo $? >"$C.ia.code"; }
# shellcheck disable=SC2329
ifcode() { [ "$(cat "$C.if.code")" = "$1" ]; }
# shellcheck disable=SC2329
iacode() { [ "$(cat "$C.ia.code")" = "$1" ]; }
# shellcheck disable=SC2329
svgs_in() { find "$1" -maxdepth 1 -name '*.svg' | wc -l; }
# shellcheck disable=SC2329
icon_check_passes() { (cd "$1" && python3 .ouroboric/checks/brand.py icons >"$1.ic.out" 2>&1) || { cat "$1.ic.out"; return 1; }; }
icfetch "$C" linetwo
check "icons-fetch copies a catalogue set into the company's identity" ifcode 0
check "only the minimum list: 32 icons, not the whole set" [ "$(svgs_in "$ICD")" -eq 32 ]
# shellcheck disable=SC2016
check "and the tool minimum rides along: minus, fit, monitor, pause, file (B-467)" bash -c 'for n in minus fit monitor pause file; do [ -f "$1/$n.svg" ] || exit 1; done' _ "$ICD"
check "with the set's licence file" says "$ICD/LICENSE" "Permission to use, copy, modify"
check "each icon cleaned to take the text colour: the set's fixed colour is gone" lacks_text "$ICD/heart.svg" "#141B34"
check "tokens.json records the set, its release, style, licence and source" \
  fx json "$TK" 'd["icons"] == {"set": "linetwo", "path": "open", "version": "2.0.0", "style": "outline", "files": "icons", "licence": "ISC", "source": "https://example.com/linetwo/releases/2.0.0"} and d["components"]["icons"] == "outline"'
check "and the company's icon check passes" icon_check_passes "$C"
# shellcheck disable=SC2329
only_icons_changed() { ! git -C "$1" status --porcelain | grep -v 'identity/icons/\|identity/tokens.json' | grep -q .; }
check "nothing outside the identity's icons and tokens.json changed" only_icons_changed "$C"
CH="$C/$ID_REL/choices"; mkdir -p "$CH"
printf '{"step": "icons", "choice": {"icon-set": "lineone", "icon-style": "filled"}, "reason": "Solid", "result": {"set": "lineone", "style": "filled"}}' >"$CH/icons.json"
icfetch "$C" lineone
check "a second fetch replaces the set, in the style the founder saved" ifcode 0
check "the icons are named by the minimum list, not by the set's own names" test -f "$ICD/close.svg"
check "still only the minimum list" [ "$(svgs_in "$ICD")" -eq 32 ]
check "tokens.json follows" fx json "$TK" 'd["icons"]["set"] == "lineone" and d["icons"]["style"] == "filled" and d["components"]["icons"] == "filled" and d["icons"]["licence"] == "MIT"'
check "and the icon check passes" icon_check_passes "$C"
icadd "$C" camera
check "icons-add adds one icon from the same pinned release" iacode 0
check "beside the others, cleaned" test -f "$ICD/camera.svg"
check "and the icon check still passes" icon_check_passes "$C"
icadd "$C" ghost
check "an icon the set does not have is refused" iacode 2
check "and says so" says "$C.ia.out" "ghost"
icadd "$C" "../escape"
check "a name that is not a plain icon name is refused" iacode 2
icfetch "$C" lineone
check "a fetch of the same set keeps the icons added to it" test -f "$ICD/camera.svg"
icadd "$C" view camera
check "icons-add files an added icon under its role, not the set's name (B-468)" iacode 0
check "and the file is the role's name" test -f "$ICD/view.svg"
check "and the pairing is recorded beside the files" fx json "$ICD/roles.json" 'd == {"camera": "camera", "view": "camera"}'
check "and the icon check still passes" icon_check_passes "$C"
icadd "$C" snap ghost
check "icons-add refuses a set name the release does not have (B-468)" iacode 2
check "and writes nothing for it" test ! -f "$ICD/snap.svg"
icadd "$C" menu
check "icons-add with one name resolves it through the names map (B-468)" iacode 0
check "and records the set's own name beside the files" fx json "$ICD/roles.json" 'd == {"camera": "camera", "menu": "menu-2", "view": "camera"}'
icfetch "$C" roundone
check "a fetch of another set keeps the added icon under its role name (B-468)" test -f "$ICD/view.svg"
check "and the role map follows the kept extras" fx json "$ICD/roles.json" 'd == {"camera": "camera", "view": "camera"}'
icadd "$C" view camera
check "the same role added in a second set ends under the one role name (B-468)" iacode 0
python3 - "$TK" <<'PY'
import json, sys
p = sys.argv[1]
d = json.load(open(p))
d["icons"]["sizes"] = {"small": 16}
d["x-company-note"] = "written by hand"
open(p, "w").write(json.dumps(d, indent=4) + "\n")
PY
# shellcheck disable=SC2329
indent_of() { python3 - "$TK" <<'PY'
import sys
for l in open(sys.argv[1]).read().splitlines():
    if l.strip() and not l.startswith("{"):
        print(len(l) - len(l.lstrip()))
        break
PY
}
# shellcheck disable=SC2329
rest_matches() { python3 - "$TK" "$C.b469rest.json" <<'PY'
import json, sys
def rest(p):
    d = json.load(open(p))
    for k in ("set", "path", "version", "style", "files", "licence", "source"):
        d["icons"].pop(k, None)
    d["components"].pop("icons", None)
    return d
sys.exit(0 if rest(sys.argv[1]) == rest(sys.argv[2]) else 1)
PY
}
python3 - "$TK" "$C.b469rest.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
for k in ("set", "path", "version", "style", "files", "licence", "source"):
    d["icons"].pop(k, None)
d["components"].pop("icons", None)
json.dump(d, open(sys.argv[2], "w"), sort_keys=True)
PY
icfetch "$C" roundone
check "a second fetch keeps a person's key inside icons (B-469)" fx json "$TK" 'd["icons"].get("sizes") == {"small": 16}'
check "and a hand-written top-level key (B-469)" fx json "$TK" 'd.get("x-company-note") == "written by hand"'
check "and writes back at the file's own indentation (B-469)" [ "$(indent_of)" -eq 4 ]
check "fetching twice changes nothing but its two keys (B-469)" rest_matches
icfetch "$C" nosuchset
check "a set that is not in the catalogue is refused" ifcode 2
python3 - "$T/icon-sets.json" "$T/icon-sets-badpin.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1])); d["sets"][2]["archive"]["sha256"] = "0" * 64; json.dump(d, open(sys.argv[2], "w"))
PY
sumbefore="$(sha256sum "$TK")"
ICAT="$T/icon-sets-badpin.json" ICDL="$T/icondl3" icfetch "$C" roundone
check "an archive whose SHA-256 differs from its pin is refused" ifcode 2
check "and says why" says "$C.if.out" "SHA-256"
check "and nothing is written: tokens.json is as it was" [ "$(sha256sum "$TK")" = "$sumbefore" ]
check "and no download is kept" [ -z "$(find "$T/icondl3" -type f 2>/dev/null)" ]
tweak_tokens() { python3 - "$TK" "$1" <<'PY'
import json, sys
t = json.load(open(sys.argv[1])); exec(sys.argv[2]); json.dump(t, open(sys.argv[1], "w"), indent=2)
PY
}
tweak_tokens "t['icons']['version'] = '0.9.0'"; icadd "$C" camera
check "icons-add takes only the release the company has: another version is refused" iacode 2
check "and says to fetch the set again" says "$C.ia.out" "icons-fetch"
tweak_tokens "t['icons']['path'] = 'own'; t['icons']['version'] = '1.0.0'"; icadd "$C" camera
check "and the tools add nothing to a paid or own set" iacode 2
fi
if shard pages; then
use pages; CH="$C/$ID_REL/choices"; mkdir -p "$CH"
FONTURI="$(fx fontdata)"
pagecheck() { "$BRAND" check-page "$C" "$1" >"$C.page.out" 2>&1; echo $? >"$C.page.code"; }
# shellcheck disable=SC2329
pgcode() { [ "$(cat "$C.page.code")" = "$1" ]; }
fx optionpage "$CH/good.html" good; pagecheck "$CH/good.html"
check "a page whose every option changes it passes the page check" pgcode 0
check "and says what it proved" says_all "$C.page.out" "tone" "light" "dark" "390" "820" "1280"
fx optionpage "$CH/dead.html" dead; pagecheck "$CH/dead.html"
check "an option that changes nothing makes the check fail (rule 4)" pgcode 1
check "and names the group and the two options" says "$C.page.out" "tone: the options a and c do not change what the page shows"
fx optionpage "$CH/dark.html" dark-only; pagecheck "$CH/dark.html"
check "an option that differs from another only in dark mode is a visible change: it passes" pgcode 0
fx optionpage "$CH/face.html" face-ok "$FONTURI"; pagecheck "$CH/face.html"
check "a page whose face loads passes the font check (rule 3)" pgcode 0
check "and lists the face as loaded" says "$C.page.out" "Probe Face: loaded"
fx optionpage "$CH/broken.html" face-broken; pagecheck "$CH/broken.html"
check "a face that does not load makes the check fail" pgcode 1
check "and names the family" says "$C.page.out" "Probe Face: did not load"
fx optionpage "$CH/image.html" broken-image; pagecheck "$CH/image.html"
check "an image that does not decode makes the check fail" pgcode 1
fx optionpage "$CH/quote.html" double-quoted; pagecheck "$CH/quote.html"
check "a font name in double quotes inside a style attribute is refused (the attribute would break)" pgcode 1
check "and says so" says "$C.page.out" "single-quoted"
fx optionpage "$CH/saved.html" saved; pagecheck "$CH/saved.html"
check "a page reopens on the saved choice (rule 1)" pgcode 0
check "and says it did" says "$C.page.out" "reopens on the saved choice"
fx optionpage "$CH/unrestored.html" unrestored; pagecheck "$CH/unrestored.html"
check "a page that does not restore the saved choice fails" pgcode 1
check "and says what differs" says "$C.page.out" "tone: saved b, the page shows a"
pagecheck "$CH/nothere.html"
check "check-page of a file that is not there is refused, with code 2" pgcode 2
check "check-page without a page is refused" [ "$("$BRAND" check-page "$C" >/dev/null 2>&1; echo $?)" -eq 2 ]
mkdir -p "$C/.ouroboric"; printf '{"executable": "/nonexistent/browser"}\n' >"$C/.ouroboric/browser.json"; pagecheck "$CH/good.html"
check "a browser set in the company's own settings is used" pgcode 2
check "and a missing one is named" says "$C.page.out" "/nonexistent/browser"

# The local server (design system tasks DS-T12): serves the pages on 127.0.0.1 and saves a choice into the company's files.
use served; CH="$C/$ID_REL/choices"; mkdir -p "$CH"; fx optionpage "$CH/playground.html" good
PORT="$(fx freeport)"; BASEURL="http://127.0.0.1:$PORT"
"$BRAND" serve "$C" --port "$PORT" >"$C.serve.out" 2>&1 &
SERVER=$!
for _ in $(seq 1 50); do grep -q "127.0.0.1" "$C.serve.out" 2>/dev/null && break; sleep 0.2; done
# shellcheck disable=SC2329
# Both helpers consume the whole response: under pipefail an early-closed pipe (`head -1`, `grep -q`) breaks the
# writer's pipe and fails the check on a match.
status_is() { [ "$(fx http "${@:2}" | sed -n '1p')" = "$1" ]; }
# shellcheck disable=SC2329
body_has() { fx http GET "$1" | grep -- "$2" >/dev/null; }
# shellcheck disable=SC2329
stopped() { ! kill -0 "$SERVER" 2>/dev/null; }
check "serve says where it listens, on 127.0.0.1 only" says "$C.serve.out" "http://127.0.0.1:$PORT/"
check "the index lists the pages" body_has "$BASEURL/" playground
check "a page is served" status_is 200 GET "$BASEURL/page/playground"
check "with the token filled in" [ "$(fx token "$BASEURL/page/playground" | wc -c)" -gt 20 ]
TOKEN="$(fx token "$BASEURL/page/playground")"
BODY='{"choice": {"tone": "b"}, "reason": "I like the blue"}'
check "a choice with the token is saved" status_is 200 POST "$BASEURL/save/playground" "$BODY" application/json "$TOKEN"
SAVEDF="$CH/playground.json"
check "in the design system's choices folder" test -f "$SAVEDF"
check "with the choice, the reason and the date" \
  fx json "$SAVEDF" 'd["choice"] == {"tone": "b"} and d["reason"] == "I like the blue" and d["step"] == "playground" and len(d["date"]) == 10'
check "and the saved choice is read back" status_is 200 GET "$BASEURL/choices/playground.json"
check "the served page reopens on it" body_has "$BASEURL/page/playground" "I like the blue"
check "a choice saved with the mode the founder is viewing in keeps that mode (B-465)" status_is 200 POST "$BASEURL/save/playground" '{"choice": {"tone": "b"}, "reason": "I like the blue", "theme": "dark"}' application/json "$TOKEN"
check "and the saved file names the mode" fx json "$SAVEDF" 'd.get("theme") == "dark" and d["choice"] == {"tone": "b"}'
check "a mode that is not light, dark or system is saved without a mode" status_is 200 POST "$BASEURL/save/playground" '{"choice": {"tone": "b"}, "reason": "x", "theme": "purple"}' application/json "$TOKEN"
check "and the saved file then has no theme" fx json "$SAVEDF" '"theme" not in d'
sumsaved="$(sha256sum "$SAVEDF")"
check "no token is refused" status_is 403 POST "$BASEURL/save/playground" "$BODY" application/json ""
check "a wrong token is refused" status_is 403 POST "$BASEURL/save/playground" "$BODY" application/json "nope"
check "a body that is not JSON by its type is refused" status_is 415 POST "$BASEURL/save/playground" "$BODY" text/plain "$TOKEN"
check "a step that is not one of the design's steps is refused" status_is 404 POST "$BASEURL/save/nothing" "$BODY" application/json "$TOKEN"
check "a step that leaves the folder is refused" status_is 404 POST "$BASEURL/save/..%2Fsecret" "$BODY" application/json "$TOKEN"
check "a choice that is not an object is refused" status_is 400 POST "$BASEURL/save/playground" '{"choice": "b", "reason": ""}' application/json "$TOKEN"
check "a reason that is not text is refused" status_is 400 POST "$BASEURL/save/playground" '{"choice": {"tone": "a"}, "reason": 5}' application/json "$TOKEN"
check "a body over 64 KB is refused" status_is 413 POST "$BASEURL/save/playground" "@big" application/json "$TOKEN"
check "a request for another host name is refused (DNS rebinding)" status_is 421 GET "$BASEURL/page/playground" "" "" "" "evil.example"
check "a page that is not there is a 404" status_is 404 GET "$BASEURL/page/nothing"
check "a file outside the pages is not served" status_is 404 GET "$BASEURL/page/..%2F..%2Ftokens"
check "refused requests changed nothing" [ "$(sha256sum "$SAVEDF")" = "$sumsaved" ]
kill "$SERVER" 2>/dev/null; wait "$SERVER" 2>/dev/null
check "serve stops when it is told to" stopped
check "serve wrote nothing but the choice" only_choices_changed "$C"
check "serve without a company folder is refused" [ "$("$BRAND" serve >/dev/null 2>&1; echo $?)" -eq 2 ]

# The palette page (design system tasks DS-T14): step 6b, one option at a time.
use palpage; CH="$C/$ID_REL/choices"; TK="$C/$ID_REL/tokens.json"; fx palette "$TK"; fx draw mark "$SRC/logo.png"
PG="$CH/palette.html"; ROUNDF="$T/pal-round.json"
palpage() { "$BRAND" palette-page "$C" >"$C.pp.out" 2>&1; echo $? >"$C.pp.code"; }
# shellcheck disable=SC2329
ppgcode() { [ "$(cat "$C.pp.code")" = "$1" ]; }
palpage
check "palette-page without a checked round is refused" ppgcode 2
check "and names the command that makes one" says "$C.pp.out" "brand.sh palette"
fx round "$ROUNDF" roles-fail; "$BRAND" palette "$C" "$ROUNDF" >/dev/null 2>&1; palpage
check "palette-page writes the page from the latest checked round" ppgcode 0
check "in the choices folder" test -f "$PG"
check "the page is not committed: it is ignored" git -C "$C" check-ignore -q "$PG"
check "the page passes the page check: every preset and every candidate colour changes it" check_page "$PG"
check "each preset is a card of its own, shown one at a time, with its mood" \
  fx page "$PG" 'len(d["presets"]) == 3 and all(p["mood"] in html for p in d["presets"]) and html.count("data-view=\"preset\"") == 3'
check "each colour role has its own card with an explanation in plain words" \
  fx page "$PG" 'all(r in html for r in ("The page background", "Text on a plain background", "The brand colour", "Text on a brand-colour fill"))'
check "and the card of one role is shown at a time" fx browse "$PG" 'Array.from(document.querySelectorAll("[data-card]")).filter(c => getComputedStyle(c).display !== "none").length === 1'
check "the contrast results are in words, with the ratio and the minimum" \
  fx page "$PG" '"passes" in html and "needs at least 4.5:1" in html'
check "the logo is shown recoloured by the palette, through masks of its own colours" \
  fx page "$PG" '"mask-image" in html and "--logo-0" in html and len(d["logo"]["layers"]) == 2'
check "the page's live rules give brand.py's ratio and result for every pair of every preset" \
  fx browse "$PG" 'window.__rules && __data().presets.every(p => { const r = window.__rules.rows(p.light, p.dark); return r.length === p.contrast.length && r.every((x, i) => x.result === p.contrast[i].result && Math.abs(x.ratio - p.contrast[i].ratio) < 0.001); })'
check "a candidate equal to the first preset's own value is left out, so it is not an option that changes nothing" \
  fx page "$PG" 'not any(c["id"] == "same" for c in d["roles"].get("accent", []))'
check "and the build says so" says "$C.pp.out" "same"
check "a candidate colour that breaks a rule shows a warning in words" \
  fx browse "$PG" '(() => { document.querySelector("input[name=role-muted][value=fainter]").click(); return document.getElementById("warnings").textContent.includes("muted on bg"); })()'
check "the final palette is what the agent reads: a result with both modes" \
  fx browse "$PG" 'window.__choiceResult && window.__choiceResult().light.bg && window.__choiceResult().dark.bg'
check "each message colour has its own card and its own value to set, like every other colour" \
  fx page "$PG" 'all(k in d["keys"] for k in ("ok", "warn", "crit")) and "data-choice-field=\"custom-warn\"" in html and "data-option-group=\"role-ok\"" in html'
check "and a message colour set by hand lands in the palette it hands back" \
  fx browse "$PG" '(() => { const f = document.querySelector("input[data-choice-field=custom-warn]"); f.value = "#916100 | #D29922"; f.dispatchEvent(new Event("input", {bubbles: true})); return window.__choiceResult().light.warn === "#916100" && window.__choiceResult().dark.warn === "#D29922"; })()'
check "the page builds strictly with the choices in the docs" builds "$C"
check "the names check passes" names_pass "$C"
fx round "$ROUNDF" ok; "$BRAND" palette "$C" "$ROUNDF" >/dev/null 2>&1; palpage
check "a round without candidates still gives a page" ppgcode 0
printf '{"step": "palette", "choice": {"preset": "bold", "role-accent": "keep"}, "reason": "Plum feels like us"}' >"$CH/palette.json"; palpage
check "a saved choice is restored in the page" check_page "$PG"
check "and says so" says "$C.cp.out" "reopens on the saved choice"

# The typography pages (design system tasks DS-T15): width first (a direction at a time), then depth in the directions the founder
# likes, then the roles. Each page is built from what the one before saved.
use typage; CH="$C/$ID_REL/choices"
typage() { ASGARD_FACES="$T/faces.json" ASGARD_FONTS_BASE="file://$TLIB" ASGARD_FONTS_DIR="$TDL" "$BRAND" type-page "$@" >"$C.tp.out" 2>&1; echo $? >"$C.tp.code"; }
# shellcheck disable=SC2329
tpcode() { [ "$(cat "$C.tp.code")" = "$1" ]; }
typage "$C"
check "type-page without a candidates file is refused" tpcode 2
typage "$C" "$T/type-cands.json"
check "with nothing saved, type-page builds the first page: the taste page" tpcode 0
TASTE="$CH/type-taste.html"
check "which is written in the choices folder, ignored by git" test -f "$TASTE"
check "and says which page it is" says "$C.tp.out" "taste"
check "the taste page passes the page check: every face loads, every option changes it" check_page "$TASTE"
check "every direction has its own card, with its name and what it feels like" \
  fx page "$TASTE" 'all(x in html for x in ("Clean sans", "Plain and neutral.", "Book serif", "Warm and classic.", "Pen script", "Written by hand."))'
check "only the faces to start with are on it: width before depth" \
  fx page "$TASTE" 'sorted(f["id"] for f in d["faces"]) == ["bold", "ink", "pen", "plain", "round", "slant"]'
check "one card is shown at a time" fx browse "$TASTE" 'Array.from(document.querySelectorAll("[data-card]")).filter(c => getComputedStyle(c).display !== "none").length === 1'
check "a face is shown in the founder's own words, in its own font" fx page "$TASTE" '"Portraits that feel like you" in html and html.count("data:font/woff2;base64") >= 6'
check "the faces are subset to the words shown, so the page stays small" fx page "$TASTE" 'len(html) < 400000'
check "so the page fetches nothing" fx page "$TASTE" '"src=\"http" not in html and "url(http" not in html'
check "a face's facts are read from its file: the face with no italic is shown without one" \
  fx page "$TASTE" 'all(f["italic"] is False for f in d["faces"] if f["id"] == "plain") and all(f["italic"] is True for f in d["faces"] if f["id"] == "slant")'
check "what the founder likes is gathered as the founder chooses" \
  fx browse "$TASTE" '(() => { document.querySelector("input[name=like-clean][value=plain]").click(); document.querySelector("input[name=like-book][value=both]").click(); const r = window.__choiceResult(); return r.likes.join() === "plain,slant,bold" && r.directions.join() === "clean,book"; })()'
check "and shown in a strip that is always on the page" \
  fx browse "$TASTE" '(() => { document.querySelector("input[name=like-pen][value=ink]").click(); return document.getElementById("favs").textContent.includes("Ink Face"); })()'
check "nothing liked gives an empty result" fx browse "$TASTE" 'window.__choiceResult().likes.length === 0'
# The brand's own fonts on the taste page (type-brand-T001): every family the brand names in its tokens.json is shown
# there, marked as the brand's current font; a company with no fonts of its own is unchanged. Each works in its own
# fresh copy; $C and $CH go back to the typography company so the checks below run on it.
TP_C="$C"; TP_CH="$CH"
use brandfonts
python3 - "$C/$ID_REL/tokens.json" <<'PY'
import json, sys
p = sys.argv[1]
d = json.load(open(p))
d["type"]["fonts"]["wordmark"]["family"] = "Soft Face"
d["type"]["fonts"]["display"]["family"] = "Plain Face"
json.dump(d, open(p, "w"), indent=2)
PY
typage "$C" "$T/type-cands.json"
TBF="$C/$ID_REL/choices/type-taste.html"
check "with the brand's fonts in its tokens the taste page builds" tpcode 0
check "the brand's own fonts are always on the taste page, marked" \
  fx page "$TBF" "\"The brand's own fonts\" in html and html.count(\"the brand's current font\") == 2 and html.index('data-card=\"brand\"') < html.index('data-card=\"like-')"
check "a deeper pool font the brand uses appears too" \
  fx page "$TBF" "\"soft\" in [f[\"id\"] for f in d[\"faces\"]]"
check "and the taste page still passes the page check" check_page "$TBF"
use brandnone
typage "$C" "$T/type-cands.json"
check "a company with no fonts of its own is unchanged" \
  fx page "$C/$ID_REL/choices/type-taste.html" "\"The brand's own fonts\" not in html and sorted(f[\"id\"] for f in d[\"faces\"]) == [\"bold\", \"ink\", \"pen\", \"plain\", \"round\", \"slant\"]"
C="$TP_C"; CH="$TP_CH"
# Round-1 fixes (spec-1, quality-3): a brand family that differs from a pool family only in case or spacing still
# matches the pool face. Round-2 (spec-6): a brand family whose library folder is a pool face's folder is shown as that
# pool face, marked as the brand's current font — never left out, never fetched and shown under a second id. Each works
# in its own fresh copy; $C and $CH go back to the typography company.
TP_C="$C"; TP_CH="$CH"
use brandcase
python3 - "$C/$ID_REL/tokens.json" <<'PY'
import json, sys
p = sys.argv[1]
d = json.load(open(p))
d["type"]["fonts"]["display"]["family"] = "  PLAIN FACE  "
json.dump(d, open(p, "w"), indent=2)
PY
typage "$C" "$T/type-cands.json"
TCF="$C/$ID_REL/choices/type-taste.html"
check "a brand family that differs from a pool family only in case and spacing matches the pool face" tpcode 0
check "and is shown as the brand's current font, not fetched and shown a second time under its folder" \
  fx page "$TCF" "\"The brand's own fonts\" in html and html.count(\"the brand's current font\") == 1 and \"plain\" in [f[\"id\"] for f in d[\"faces\"]] and not any(f[\"id\"] == \"plainface\" for f in d[\"faces\"])"
check "and no NOTE is said about it" lacks_text "$C.tp.out" "PLAIN FACE"
check "and the taste page still passes the page check" check_page "$TCF"
typage "$C" "$T/type-cands.json" --stage roles
check "the roles page matches it too, and offers the pool face to its role first" \
  fx page "$C/$ID_REL/choices/type.html" '[f["id"] for f in d["roleFaces"]["display"]][0] == "plain" and not any(f["id"] == "plainface" for f in d["faces"])'
use brandcollision
python3 - "$C/$ID_REL/tokens.json" <<'PY'
import json, sys
p = sys.argv[1]
d = json.load(open(p))
d["type"]["fonts"]["display"]["family"] = "Plainface"
json.dump(d, open(p, "w"), indent=2)
PY
typage "$C" "$T/type-cands.json"
TCO="$C/$ID_REL/choices/type-taste.html"
check "a brand family whose library folder is a pool face's folder is shown as that pool face, marked as the brand's current font, and never fetched under a second id" \
  fx page "$TCO" "\"The brand's own fonts\" in html and html.count(\"the brand's current font\") == 1 and \"plain\" in [f[\"id\"] for f in d[\"faces\"]] and \"Plainface\" not in html and not any(f[\"id\"] == \"plainface\" for f in d[\"faces\"])"
check "and no note is said about it, the pool face standing in for the family" lacks_text "$C.tp.out" "Plainface"
typage "$C" "$T/type-cands.json" --stage roles
check "and the roles page offers the pool face to its role first" \
  fx page "$C/$ID_REL/choices/type.html" '[f["id"] for f in d["roleFaces"]["display"]][0] == "plain" and not any(f["id"] == "plainface" for f in d["faces"])'
C="$TP_C"; CH="$TP_CH"
typage "$C" "$T/type-cands.json" --stage depth
check "the depth page needs the taste saved first" tpcode 2
check "and says what to do" says "$C.tp.out" "taste"
printf '{"step": "type-taste", "choice": {"like-clean": "plain", "like-book": "both", "like-pen": "neither"}, "reason": "Calm and warm", "result": {"likes": ["plain", "slant", "bold"], "directions": ["clean", "book"]}}' >"$CH/type-taste.json"
typage "$C" "$T/type-cands.json"
DEPTH="$CH/type-depth.html"
check "with the taste saved, type-page builds the depth page" tpcode 0
check "which says so" says "$C.tp.out" "depth"
check "the depth page passes the page check" check_page "$DEPTH"
check "it opens only the directions the founder liked" fx page "$DEPTH" 'sorted(x["id"] for x in d["directions"]) == ["book", "clean"]'
check "and offers the faces held back there: the held-back face of the liked direction" \
  fx page "$DEPTH" '[f["id"] for f in d["faces"] if f["tier"] == "deeper"] == ["soft"]'
check "but none of the direction the founder did not like" fx page "$DEPTH" 'not any(f["id"] in ("pen", "ink") for f in d["faces"])'
check "the founder's favourites so far are kept: the faces the founder liked are on the page" \
  fx page "$DEPTH" 'all(i in [f["id"] for f in d["faces"]] for i in ("plain", "slant", "bold"))'
check "a face chosen in depth joins the founder's favourites" \
  fx browse "$DEPTH" '(() => { document.querySelector("input[name=more-book][value=soft]").click(); return window.__choiceResult().favourites.join() === "plain,slant,bold,soft"; })()'
printf '{"step": "type-depth", "choice": {"more-book": "soft"}, "reason": "Softer", "result": {"favourites": ["plain", "slant", "bold", "soft"]}}' >"$CH/type-depth.json"
typage "$C" "$T/type-cands.json"
ROLES="$CH/type.html"
check "with the depth saved, type-page builds the roles page" tpcode 0
check "which says so" says "$C.tp.out" "roles"
check "the roles page passes the page check" check_page "$ROLES"
check "each role offers the weights its preview shows: regular for the wordmark and display, strong for headings, both for body, interface and mono, regular for the optional drop cap and ornament" \
  fx page "$ROLES" 'd["offered"] == {"wordmark": ["weight"], "display": ["weight"], "heading": ["strong"], "body": ["weight", "strong"], "ui": ["weight", "strong"], "mono": ["weight", "strong"], "dropcap": ["weight"], "ornament": ["weight"]} and all(("data-option-group=\"%s-%s\"" % (k, r)) in html for r in ("wordmark", "display", "heading", "body", "ui", "mono") for k in d["offered"][r]) and "data-option-group=\"weight-dropcap\"" not in html and "data-option-group=\"weight-ornament\"" not in html'
check "they start at the contract's weights, lowered to the face's, and the result carries both" \
  fx browse "$ROLES" '(() => { const f = window.__choiceResult().fonts; return Object.values(f).every(x => Number.isInteger(x.weight) && x.strong >= x.weight) && f.wordmark.weight === 400 && f.display.weight === 400; })()'
check "a weight the face lacks cannot be chosen: it is offered but disabled" \
  fx browse "$ROLES" '(() => { const f = window.__choiceResult().fonts.wordmark; const g = document.querySelector("[data-option-group=weight-wordmark]"); return Array.from(g.querySelectorAll("input")).every(i => i.disabled === !f.weights.some(w => w.min <= Number(i.value) && Number(i.value) <= w.max)); })()'
check "what a role needs from its face is what the recipes use, not any one company's choice: regular for the wordmark and display" \
  fx page "$ROLES" 'd["needs"]["wordmark"]["weights"] == [400] and d["needs"]["display"]["weights"] == [400]'
check "semibold for headings, regular and bold with an italic for the body, regular, medium and semibold for the interface" \
  fx page "$ROLES" 'd["needs"]["heading"]["weights"] == [600] and d["needs"]["body"] == {"weights": [400, 700], "italic": True} and d["needs"]["ui"]["weights"] == [400, 500, 600]'
check "regular and semibold for mono, one weight for the optional drop cap and ornament" \
  fx page "$ROLES" 'd["needs"]["mono"]["weights"] == [400, 600] and d["needs"]["dropcap"]["weights"] == [400] and d["needs"]["ornament"]["weights"] == [400]'
check "every role has its own card, with its job, where it appears and how often it is seen" \
  fx page "$ROLES" 'all(x in html for x in ("name in the logo", "The few big words", "Section titles", "Everything people read", "Buttons, labels", "Fixed-width text", "large decorative first letter", "Decorative symbols"))'
check "an optional role starts unused, and says the brand may not use one" \
  fx page "$ROLES" 'html.count("does not use one") == 2 and d["roles"] == ["wordmark", "display", "heading", "body", "ui", "mono", "dropcap", "ornament"]'
check "with nothing picked for them, the optional roles are absent from the result and mono is present" \
  fx browse "$ROLES" '(() => { const f = window.__choiceResult().fonts; return !("dropcap" in f) && !("ornament" in f) && !!f.mono && !!f.mono.id; })()'
check "and picking a face for an optional role puts it in the result" \
  fx browse "$ROLES" '(() => { document.querySelector("input[name=type-dropcap][value=slant]").click(); document.querySelector("input[name=type-ornament][value=pen]").click(); const f = window.__choiceResult().fonts; return f.dropcap.family === "Slant Face" && f.ornament.family === "Pen Face"; })()'
check "a role is offered the founder's favourites that suit it: the script face the founder did not like is not offered" \
  fx page "$ROLES" 'sorted(f["id"] for f in d["roleFaces"]["wordmark"]) == sorted(set(f["id"] for f in d["roleFaces"]["wordmark"]))'
check "the body is offered the faces that suit it" fx page "$ROLES" '"plain" in [f["id"] for f in d["roleFaces"]["body"]] and "pen" not in [f["id"] for f in d["roleFaces"]["body"]]'
check "a role none of the founder's favourites suit says so, and offers faces that do" \
  fx page "$ROLES" '"of your favourites suit this role" in html and len(d["roleFaces"]["wordmark"]) >= 1'
check "a face without the italic the body needs says so, in words" \
  fx browse "$ROLES" '(() => { document.querySelector("input[name=type-body][value=plain]").click(); return document.getElementById("warnings").textContent.includes("Plain Face has no italic"); })()'
check "and the face that has it does not" \
  fx browse "$ROLES" '(() => { document.querySelector("input[name=type-body][value=slant]").click(); return !document.getElementById("warnings").textContent.includes("no italic"); })()'
check "the final choice names each role's family, licence and files" \
  fx browse "$ROLES" '(() => { document.querySelector("input[name=type-body][value=slant]").click(); const b = window.__choiceResult().fonts.body; return b.family === "Slant Face" && b.licence === "OFL-1.1" && b.files.length === 2; })()'
check "the pages build strictly with the docs and the names check passes" builds "$C"
check "and the names check" names_pass "$C"
python3 - "$T/faces.json" "$T/faces-bad.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1])); d["faces"][0]["files"][0]["sha256"] = "0" * 64; json.dump(d, open(sys.argv[2], "w"))
PY
ASGARD_FACES="$T/faces-bad.json" ASGARD_FONTS_BASE="file://$TLIB" ASGARD_FONTS_DIR="$T/typedl2" "$BRAND" type-page "$C" "$T/type-cands.json" --stage taste >"$C.tp.out" 2>&1; echo $? >"$C.tp.code"
check "a face whose file does not match its pinned hash is refused" tpcode 2
check "and named" says "$C.tp.out" "Plain Face"
# Round-1 fix (quality-5): a curated pool face whose file has no pinned hash is refused by name, not built unverified:
# gather()'s pin filter must not turn a missing pin — a hand-edited faces.json — into a silent unverified fetch.
python3 - "$T/faces.json" "$T/faces-nopin.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1])); del d["faces"][0]["files"][0]["sha256"]; json.dump(d, open(sys.argv[2], "w"))
PY
ASGARD_FACES="$T/faces-nopin.json" ASGARD_FONTS_BASE="file://$TLIB" ASGARD_FONTS_DIR="$TDL" \
  "$BRAND" type-page "$C" "$T/type-cands.json" --stage taste >"$C.tp.out" 2>&1; echo $? >"$C.tp.code"
check "a curated face whose file has no pinned hash is refused" tpcode 2
check "and the face is named in the refusal" says "$C.tp.out" "Plain Face"
# Round-2 fix (quality-9): a curated pool whose two faces share a family name apart from case is refused, not matched
# arbitrarily — the case-insensitive family match would silently pick one of them at every stage.
python3 - "$T/faces.json" "$T/faces-dupfam.json" <<'PY'
import json, sys
d = json.load(open(sys.argv[1])); d["faces"][1]["family"] = "plain face"; json.dump(d, open(sys.argv[2], "w"))
PY
ASGARD_FACES="$T/faces-dupfam.json" ASGARD_FONTS_BASE="file://$TLIB" ASGARD_FONTS_DIR="$TDL" \
  "$BRAND" type-page "$C" "$T/type-cands.json" --stage taste >"$C.tp.out" 2>&1; echo $? >"$C.tp.code"
check "a curated pool whose two faces share a family name apart from case is refused" tpcode 2
check "and both faces are named in the refusal" says_all "$C.tp.out" "Plain Face" "(round)"
# The brand's fonts the curated pool does not hold (type-brand-T002): a family the brand names in its tokens.json but
# the pool has not reviewed is fetched from the library through a listing (ASGARD_FONTS_LISTING) and shown on the taste
# page with facts read from its files; a family the library cannot offer is shown by name only with a note, and said so.
# Each works in its own fresh copy; $C and $CH go back to the typography company so the checks below run on it.
TP_C="$C"; TP_CH="$CH"
fx face "$TLIB/fjallaone" "Fjalla One" "FjallaOne-Regular.ttf" "$ALL" 400 0 - ofl
fx face "$TLIB/heavyone" "Heavy One" "HeavyOne-Regular.ttf" "$ALL" 400 0 - ofl
fx face "$TLIB/heavyone" "Heavy One" "HeavyOne-Bold.ttf" "$ALL" 700 0 - ofl
fx face "$TLIB/heavyone" "Heavy One" "HeavyOne-Light.ttf" "$ALL" 300 0 - ofl
fx face "$TLIB/heavyone" "Heavy One" "HeavyOne-Extra.ttf" "$ALL" 800 0 - ofl
fx face "$TLIB/heavyone" "Heavy One" "HeavyOne-Black.ttf" "$ALL" 900 0 - ofl
python3 - "$T/brand-listing.json" "$TLIB" <<'PY'
import json, os, sys
listing, lib = sys.argv[1:]
json.dump({d: [[n, os.path.getsize(os.path.join(lib, d, n))] for n in sorted(os.listdir(os.path.join(lib, d))) if n.endswith(".ttf")]
           for d in sorted(os.listdir(lib)) if os.path.isdir(os.path.join(lib, d))}, open(listing, "w"))
PY
use branddyn
python3 - "$C/$ID_REL/tokens.json" <<'PY'
import json, sys
p = sys.argv[1]
d = json.load(open(p))
d["type"]["fonts"]["display"]["family"] = "Fjalla One"
json.dump(d, open(p, "w"), indent=2)
PY
ASGARD_FONTS_LISTING="$T/brand-listing.json" typage "$C" "$T/type-cands.json"
TDF="$C/$ID_REL/choices/type-taste.html"
check "a brand font not in the curated pool is fetched from the library and offered" \
  fx page "$TDF" '"fjallaone" in [f["id"] for f in d["faces"]] and "Fjalla One" in html'
check "its facts are read from the fetched files" \
  fx page "$TDF" 'any(f["id"] == "fjallaone" and f["weights"] == [{"min": 400, "max": 400}] and f["italic"] is False for f in d["faces"])'
check "it is embedded in the page, and the page fetches nothing" \
  fx page "$TDF" "\"font-family: 'Fjalla One'\" in html and \"src=\\\"http\" not in html and \"url(http\" not in html"
check "and the taste page passes the page check" check_page "$TDF"
python3 - "$C/$ID_REL/tokens.json" <<'PY'
import json, sys
p = sys.argv[1]
d = json.load(open(p))
d["type"]["fonts"]["display"]["family"] = "Heavy One"
json.dump(d, open(p, "w"), indent=2)
PY
ASGARD_FONTS_LISTING="$T/brand-listing.json" typage "$C" "$T/type-cands.json"
check "the listing caps a heavy family" says_all "$C.tp.out" "Heavy One" "font files"
check "and shows it name-only on a page that still builds, with a note that says it is too heavy, not that the library lacks it" \
  fx page "$TDF" 'any(f == {"id": "heavyone", "family": "Heavy One", "kind": "sans", "note": "too heavy for a face — its library folder holds more font files than a face takes; it stays as the brand has it"} for f in d["faces"]) and "Heavy One" in html'
check "and the name-only card registers no font" check_page "$TDF"
python3 - "$C/$ID_REL/tokens.json" <<'PY'
import json, sys
p = sys.argv[1]
d = json.load(open(p))
d["type"]["fonts"]["display"]["family"] = "Fjalla One"
json.dump(d, open(p, "w"), indent=2)
PY
typage "$C" "$T/type-cands.json"
check "with no listing set and a local library, the family is shown name-only, and said so" \
  says_all "$C.tp.out" "Fjalla One" "listing"
check "and the page names it without a face" \
  fx page "$TDF" 'any(f == {"id": "fjallaone", "family": "Fjalla One", "kind": "sans", "note": "not available in the library — the page cannot preview it; it stays as the brand has it"} for f in d["faces"]) and "Fjalla One" in html'
C="$TP_C"; CH="$TP_CH"
# Round-1 fix (quality-1): when the library's API cannot be reached — offline, rate-limited, an error body — the
# build does not die with a traceback: it says so on stderr and shows the family name-only, as the listing file's
# failure does. The proxy points at a dead port, so the call fails at once without touching the network.
TP_C="$C"; TP_CH="$CH"
use brandapi
python3 - "$C/$ID_REL/tokens.json" <<'PY'
import json, sys
p = sys.argv[1]
d = json.load(open(p))
d["type"]["fonts"]["display"]["family"] = "Fjalla One"
json.dump(d, open(p, "w"), indent=2)
PY
ASGARD_FACES="$T/faces.json" ASGARD_FONTS_BASE="https://127.0.0.1:1/" ASGARD_FONTS_DIR="$TDL" \
  https_proxy="http://127.0.0.1:1/" http_proxy="http://127.0.0.1:1/" \
  "$BRAND" type-page "$C" "$T/type-cands.json" >"$C.tp.out" 2>&1; echo $? >"$C.tp.code"
check "a brand family whose listing the API cannot give still builds the page" tpcode 0
check "no traceback is said" lacks_text "$C.tp.out" "Traceback"
check "and the family is said on stderr, and shown name-only on the page" \
  says_all "$C.tp.out" "Fjalla One" "could not be fetched"
check "the page names it without a face" \
  fx page "$C/$ID_REL/choices/type-taste.html" \
  'any(f == {"id": "fjallaone", "family": "Fjalla One", "kind": "sans", "note": "not available in the library — the page cannot preview it; it stays as the brand has it"} for f in d["faces"]) and "Fjalla One" in html'
C="$TP_C"; CH="$TP_CH"
# Round-2 fix (quality-8): a failed listing fetch is cached per ref like a successful one — the API is not retried
# per family, and the reason is said on stderr once; every such family is still shown by name only. The dead port
# fails at once, so the count of the reason lines is what the check reads.
TP_C="$C"; TP_CH="$CH"
use brandapifail
python3 - "$C/$ID_REL/tokens.json" <<'PY'
import json, sys
p = sys.argv[1]
d = json.load(open(p))
d["type"]["fonts"]["display"]["family"] = "Fjalla One"
d["type"]["fonts"]["body"]["family"] = "Nope Sans"
json.dump(d, open(p, "w"), indent=2)
PY
ASGARD_FACES="$T/faces.json" ASGARD_FONTS_BASE="https://127.0.0.1:1/" ASGARD_FONTS_DIR="$TDL" \
  https_proxy="http://127.0.0.1:1/" http_proxy="http://127.0.0.1:1/" \
  "$BRAND" type-page "$C" "$T/type-cands.json" >"$C.tp.out" 2>&1; echo $? >"$C.tp.code"
check "two brand families the API cannot give a listing for still build the page" tpcode 0
check "the failed listing is not retried per family: the reason is said once on stderr" \
  [ "$(grep -c 'could not be fetched' "$C.tp.out")" = 1 ]
check "and every such family is still shown by name only on the page" \
  fx page "$C/$ID_REL/choices/type-taste.html" \
  '{"id": "fjallaone", "family": "Fjalla One", "kind": "sans", "note": "not available in the library — the page cannot preview it; it stays as the brand has it"} in d["faces"] and {"id": "nopesans", "family": "Nope Sans", "kind": "sans", "note": "not available in the library — the page cannot preview it; it stays as the brand has it"} in d["faces"]'
C="$TP_C"; CH="$TP_CH"
# A brand font the library cannot provide (type-brand-T003): the family the brand names but the listing does not hold
# is shown on the taste card as a name-only specimen with a note, never dropped in silence, and it is no face: no
# @font-face, no facts. Each works in its own fresh copy; $C and $CH go back to the typography company so the checks
# below run on it.
TP_C="$C"; TP_CH="$CH"
use branddefer
python3 - "$C/$ID_REL/tokens.json" <<'PY'
import json, sys
p = sys.argv[1]
d = json.load(open(p))
fonts = d.setdefault("type", {}).setdefault("fonts", {})
if isinstance(fonts.get("body"), dict):
    fonts["body"]["family"] = "Nope Sans"
else:
    fonts["body"] = {"family": "Nope Sans"}
json.dump(d, open(p, "w"), indent=2)
PY
ASGARD_FONTS_LISTING="$T/brand-listing.json" typage "$C" "$T/type-cands.json"
TNF="$C/$ID_REL/choices/type-taste.html"
check "a brand font the library cannot provide is shown with a note, not dropped" tpcode 0
check "the page names it with the note, as a name-only entry of the brand's fonts and no face" \
  fx page "$TNF" '"Nope Sans" in html and "not available in the library — the page cannot preview it; it stays as the brand has it" in html and {"id": "nopesans", "family": "Nope Sans", "kind": "sans", "note": "not available in the library — the page cannot preview it; it stays as the brand has it"} in d["faces"] and not any(f["id"] == "nopesans" and "weights" in f for f in d["faces"])'
check "the name-only card registers no font: the page still passes the page check" check_page "$TNF"
check "and the build says why on stderr, naming the family and its folder" says_all "$C.tp.out" "Nope Sans" "nopesans"
typage "$C" "$T/type-cands.json"
check "with no listing set it is shown name-only too, and the page still builds" tpcode 0
check "and the page still names it with the note" \
  fx page "$TNF" '"Nope Sans" in html and "not available in the library" in html'
C="$TP_C"; CH="$TP_CH"
# Round-1 fix (quality-4): two family strings that normalize to the same folder are shown once, not twice: the taste
# page registers each deferred folder, so "Fjalla One" and "fjalla one" — one folder, both unresolvable — add one
# name-only card and one face, not two cards under the same id. It works in its own fresh copy; $C and $CH go back to
# the typography company so the checks below run on it.
TP_C="$C"; TP_CH="$CH"
use brandtwice
python3 - "$C/$ID_REL/tokens.json" <<'PY'
import json, sys
p = sys.argv[1]
d = json.load(open(p))
d["type"]["fonts"]["display"]["family"] = "Fjalla One"
d["type"]["fonts"]["body"]["family"] = "fjalla one"
json.dump(d, open(p, "w"), indent=2)
PY
typage "$C" "$T/type-cands.json"
check "two family strings that normalize to one folder are both said on stderr" says_all "$C.tp.out" "Fjalla One" "fjalla one"
check "and the deferred folder is shown once on the page, not twice" \
  fx page "$C/$ID_REL/choices/type-taste.html" \
  '[f["id"] for f in d["faces"]].count("fjallaone") == 1 and html.count("data-face=\"fjallaone\"") == 1'
C="$TP_C"; CH="$TP_CH"
# A brand font liked on taste carries into depth (type-brand-T004): the depth stage resolves the brand's families
# again, as the taste stage did, so a liked brand font — the brand's own pool face or one fetched from the library —
# shows on the depth page with facts read from its files, like any liked face. A family the library cannot offer was
# never loadable, so it carries nothing and no facts are invented for it. It works in its own fresh copy; $C and $CH
# go back to the typography company so the checks below run on it.
TP_C="$C"; TP_CH="$CH"
use brandcarry
python3 - "$C/$ID_REL/tokens.json" <<'PY'
import json, sys
p = sys.argv[1]
d = json.load(open(p))
fonts = d.setdefault("type", {}).setdefault("fonts", {})
if isinstance(fonts.get("display"), dict):
    fonts["display"]["family"] = "Fjalla One"
else:
    fonts["display"] = {"family": "Fjalla One"}
json.dump(d, open(p, "w"), indent=2)
PY
mkdir -p "$C/$ID_REL/choices"
printf '{"step": "type-taste", "choice": {"like-clean": "plain"}, "reason": "Calm and warm", "result": {"likes": ["plain", "fjallaone"], "directions": ["clean"]}}' >"$C/$ID_REL/choices/type-taste.json"
ASGARD_FONTS_LISTING="$T/brand-listing.json" typage "$C" "$T/type-cands.json"
BCD="$C/$ID_REL/choices/type-depth.html"
check "with the taste saved, the depth page builds" tpcode 0
check "a brand font liked on taste carries into depth" \
  fx page "$BCD" '"fjallaone" in [f["id"] for f in d["faces"]]'
check "with facts read from its fetched files, like any face" \
  fx page "$BCD" 'any(f["id"] == "fjallaone" and f["family"] == "Fjalla One" and f["weights"] == [{"min": 400, "max": 400}] and f["italic"] is False for f in d["faces"])'
check "and it counts among the founder's liked faces" \
  fx page "$BCD" '"fjallaone" in d["likes"] and "Fjalla One" in html'
check "the depth page passes the page check" check_page "$BCD"
C="$TP_C"; CH="$TP_CH"
# The roles page offers the brand's current fonts (type-brand-T005): every role whose tokens.json names a family offers
# that face first — a pool face, one fetched from the library, or a name-only entry when the library cannot offer it —
# and starts on it, unless a saved choice names the role. A name-only entry carries no invented facts: no files, no
# weights, licence unknown, no source. Each works in its own fresh copy; $C and $CH go back to the typography company
# so the checks below run on it.
TP_C="$C"; TP_CH="$CH"
use brandroles
CH="$C/$ID_REL/choices"; mkdir -p "$CH"
python3 - "$C/$ID_REL/tokens.json" <<'PY'
import json, sys
p = sys.argv[1]
d = json.load(open(p))
d["type"]["fonts"]["display"]["family"] = "Fjalla One"
d["type"]["fonts"]["body"]["family"] = "Round Face"
d["type"]["fonts"]["wordmark"]["family"] = "Heavy One"
json.dump(d, open(p, "w"), indent=2)
PY
ASGARD_FONTS_LISTING="$T/brand-listing.json" typage "$C" "$T/type-cands.json" --stage roles
R5="$C/$ID_REL/choices/type.html"
check "the roles page builds with the brand's fonts in its tokens" tpcode 0
check "each role offers the brand's current font, preselected" \
  fx browse "$R5" '(() => { const d = JSON.parse(document.getElementById("data").textContent); const el = document.querySelector("input[name=type-display]:checked"); const r = window.__choiceResult(); return d.roleFaces.display.map(f => f.id).includes("fjallaone") && el && el.value === "fjallaone" && r.fonts.display.family === "Fjalla One"; })()'
check "and it is offered first, for every role the tokens name one" \
  fx page "$R5" '[f["id"] for f in d["roleFaces"]["display"]][0] == "fjallaone" and [f["id"] for f in d["roleFaces"]["body"]][0] == "round" and [f["id"] for f in d["roleFaces"]["wordmark"]][0] == "heavyone"'
check "the body role starts on the brand's font too — a face the pool would not offer first on its own, so the check proves the brand font leads" \
  fx browse "$R5" 'window.__choiceResult().fonts.body.family === "Round Face"'
check "a role whose brand font the library cannot offer shows it by name only, with the note and no invented facts" \
  fx page "$R5" 'any(f["id"] == "heavyone" and f["family"] == "Heavy One" and f["files"] == [] and f["weights"] == [] and f["licence"] == "unknown" and f["source"] is None and "too heavy for a face" in f["note"] for f in d["faces"]) and "too heavy for a face" in html'
check "and its record in the result has no facts invented for it" \
  fx browse "$R5" '(() => { const w = window.__choiceResult().fonts.wordmark; return w.id === "heavyone" && w.family === "Heavy One" && w.files.length === 0 && w.weights.length === 0 && w.licence === "unknown" && w.source === null; })()'
check "the name-only face raises no weight or italic warning it cannot back with facts" \
  fx browse "$R5" '(() => { const t = document.getElementById("warnings").textContent; return !t.includes("Heavy One has no weight") && !t.includes("Heavy One has no italic"); })()'
check "and the roles page passes the page check" check_page "$R5"
printf '{"step": "type-taste", "choice": {"like-book": "slant"}, "reason": "Warm", "result": {"likes": ["slant"], "directions": ["book"]}}' >"$CH/type-taste.json"
printf '{"step": "type", "choice": {"type-display": "slant"}, "reason": "Warm", "result": {"fonts": {}}}' >"$CH/type.json"
ASGARD_FONTS_LISTING="$T/brand-listing.json" typage "$C" "$T/type-cands.json" --stage roles
check "a saved choice still overrides it" \
  fx browse "$R5" '(() => { const d = JSON.parse(document.getElementById("data").textContent); const el = document.querySelector("input[name=type-display]:checked"); const r = window.__choiceResult(); return d.roleFaces.display.map(f => f.id).includes("fjallaone") && el && el.value === "slant" && r.fonts.display.family === "Slant Face"; })()'
check "and the page still passes the page check" check_page "$R5"
C="$TP_C"; CH="$TP_CH"
# Round-1 fix (quality-2): a face the founder liked on taste that is not a pool face — one the library fetched for a
# brand family — is not dropped from the roles page: the favourites filter runs after the brand loop has resolved the
# brand's families, so a liked fetched face joins the offering of every role it suits. It works in its own fresh
# copy; $C and $CH go back to the typography company so the checks below run on it.
TP_C="$C"; TP_CH="$CH"
use brandfav
python3 - "$C/$ID_REL/tokens.json" <<'PY'
import json, sys
p = sys.argv[1]
d = json.load(open(p))
d["type"]["fonts"]["display"]["family"] = "Fjalla One"
json.dump(d, open(p, "w"), indent=2)
PY
mkdir -p "$C/$ID_REL/choices"
printf '{"step": "type-taste", "choice": {"like-clean": "plain"}, "reason": "Calm", "result": {"likes": ["plain", "fjallaone"], "directions": ["clean"]}}' >"$C/$ID_REL/choices/type-taste.json"
ASGARD_FONTS_LISTING="$T/brand-listing.json" typage "$C" "$T/type-cands.json" --stage roles
check "a face the founder liked on taste, fetched from the library for a brand family, is offered on the roles page" tpcode 0
check "and it joins the body role's offering, not only the role the tokens name a family for" \
  fx page "$C/$ID_REL/choices/type.html" '"fjallaone" in [f["id"] for f in d["roleFaces"]["body"]]'
# The brand's face for a role and one the founder liked are the same face: offered once, the brand's first, never twice.
check "no role offers the same face twice when the brand's face is also one the founder liked" \
  fx page "$C/$ID_REL/choices/type.html" 'all(len(ids) == len(set(ids)) for ids in ([f["id"] for f in d["roleFaces"][r]] for r in d["roles"]))'
C="$TP_C"; CH="$TP_CH"
# Round-2 fix (spec-5): a role the tokens name a brand face for, and none of the founder's favourites suit, is still
# offered the start-tier faces that do — the offering gains the brand face, it does not replace the rest (plan T005).
# It works in its own fresh copy; $C and $CH go back to the typography company so the checks below run on it.
TP_C="$C"; TP_CH="$CH"
use brandr2
python3 - "$C/$ID_REL/tokens.json" <<'PY'
import json, sys
p = sys.argv[1]
d = json.load(open(p))
d["type"]["fonts"]["body"]["family"] = "Round Face"
json.dump(d, open(p, "w"), indent=2)
PY
mkdir -p "$C/$ID_REL/choices"
typage "$C" "$T/type-cands.json" --stage roles
check "a role with the brand's face and no liked face suited to it still offers the start-tier faces that do, the brand's first" \
  fx page "$C/$ID_REL/choices/type.html" '[f["id"] for f in d["roleFaces"]["body"]][0] == "round" and "plain" in [f["id"] for f in d["roleFaces"]["body"]] and len(d["roleFaces"]["body"]) >= 2'
check "and the brand's face is preselected on it" \
  fx browse "$C/$ID_REL/choices/type.html" '(() => { const el = document.querySelector("input[name=type-body]:checked"); const r = window.__choiceResult(); return el.value === "round" && r.fonts.body.family === "Round Face"; })()'
check "the page says none of the favourites suit the role" \
  fx page "$C/$ID_REL/choices/type.html" '"of your favourites suit this role" in html'
check "and the roles page passes the page check" check_page "$C/$ID_REL/choices/type.html"
C="$TP_C"; CH="$TP_CH"
use typage2; CH="$C/$ID_REL/choices"; mkdir -p "$CH"
printf '{"step": "type", "choice": {"type-body": "slant"}, "reason": "Warm", "result": {"fonts": {}}}' >"$CH/type.json"; typage "$C" "$T/type-cands.json" --stage roles
check "a saved final choice is restored on the roles page" check_page "$CH/type.html"
check "and says so" says "$C.cp.out" "reopens on the saved choice"
printf '{"step": "type", "choice": {"type-body": "slant", "type-ui": "slant", "type-mono": "slant"}, "reason": "Warm", "result": {"fonts": {}}}' >"$CH/type.json"; typage "$C" "$T/type-cands.json" --stage roles
check "the roles page with a multi-weight face for interface and mono passes the page check" check_page "$CH/type.html"

# The pin script (design system tasks DS-T15): the curated list is made from a source list by fetching and hashing the files.
python3 - "$T/pin-source.json" "$T/pin-listing.json" "$TLIB" <<'PY'
import json, os, sys
src, listing, lib = sys.argv[1:]
json.dump({"directions": [{"id": "clean", "name": "Clean", "text": "Plain.", "voices": ["calm"], "suits": ["body"],
                           "start": [["plainface", "Plain Face", "A plain face."]],
                           "deeper": [["slantface", "Slant Face", "Two files."], ["ghostface", "Ghost Face", "Not in the library."]]}]}, open(src, "w"))
json.dump({d: [[n, os.path.getsize(os.path.join(lib, d, n))] for n in sorted(os.listdir(os.path.join(lib, d))) if n.endswith(".ttf")]
           for d in os.listdir(lib)}, open(listing, "w"))
PY
pin() { ASGARD_FONTS_BASE="file://$TLIB" "$PY" -I "$HERE/../brand/pin_faces.py" --ref 0000000000000000000000000000000000000000 --listing "$T/pin-listing.json" "$@" >"$T/pin.out" 2>&1; echo $? >"$T/pin.code"; }
# shellcheck disable=SC2329
pincode() { [ "$(cat "$T/pin.code")" = "$1" ]; }
pin "$T/pin-source.json" "$T/pin-out.json"
check "the pin script writes the list from the source" pincode 0
check "with the directions and each face's tier" fx json "$T/pin-out.json" 'd["directions"][0]["id"] == "clean" and [(f["id"], f["tier"]) for f in d["faces"]] == [("plainface", "start"), ("slantface", "deeper")]'
check "and the hash of each file as the library has it" \
  fx json "$T/pin-out.json" '__import__("hashlib").sha256(open(__import__("os").environ["TLIBDIR"] + "/plainface/PlainFace-Regular.ttf", "rb").read()).hexdigest() == d["faces"][0]["files"][0]["sha256"]'
check "a face that is not in the library is left out, and said so" says "$T/pin.out" "Ghost Face: not in the library"
pin --max-files 1 "$T/pin-source.json" "$T/pin-out2.json"
check "a face with more files than allowed is left out, and said so" says "$T/pin.out" "Slant Face: 2 files"
check "the review table shows the weights, the italic and the glyphs a language lacks (the fixture lacks the typographic ones)" says_all "$T/pin.out" "| clean | start | Plain Face | 1 |" "| 400 | no |" "en:-"
check "a face with no italic is shown so in the review table" says "$T/pin.out" "| 1 | .* | 400 | no |"

# The foundations page (design system tasks DS-T16): step 6e, one foundation at a time, each shown and not described.
use found; CH="$C/$ID_REL/choices"; mkdir -p "$CH"; FP="$CH/foundations.html"
foundpage() { "$BRAND" foundations-page "$@" >"$C.fp.out" 2>&1; echo $? >"$C.fp.code"; }
# shellcheck disable=SC2329
fpcode() { [ "$(cat "$C.fp.code")" = "$1" ]; }
foundpage "$C"
check "foundations-page builds the page with its own default candidates" fpcode 0
check "in the choices folder, ignored by git" test -f "$FP"
check "the page passes the page check: every candidate of every foundation changes it, light and dark" check_page "$FP"
check "each foundation has its own card, with why it matters in plain words" \
  fx page "$FP" 'all(x in html for x in ("Body size", "Type scale", "Line height", "Spacing", "Corners", "Depth", "Motion", "Focus", "Pointer size", "Touch size", "Breakpoints"))'
check "and the cards are shown one at a time" fx browse "$FP" 'Array.from(document.querySelectorAll("[data-card]")).filter(c => getComputedStyle(c).display !== "none").length === 1'
check "every candidate is shown on the page at once, not described: the body size changes the text" \
  fx browse "$FP" '(() => { const s = () => getComputedStyle(document.querySelector("#sample-body")).fontSize; const a = s(); document.querySelector("input[name=f-base][value=\"18\"]").click(); return a !== s(); })()'
check "the corners change the card and the button" \
  fx browse "$FP" '(() => { const r = () => getComputedStyle(document.querySelector("#sample-card")).borderTopLeftRadius; const a = r(); document.querySelector("input[name=f-radius][value=round]").click(); return a !== r(); })()'
check "motion is played, and the page says what it does in numbers" \
  fx browse "$FP" '(() => { document.querySelector("input[name=f-motion][value=lively]").click(); return document.getElementById("motion-words").textContent.includes("320 ms") && document.querySelector("#motion-ball").getAnimations().length > 0; })()'
check "where the device asks for reduced motion, it is still" fx page "$FP" '"prefers-reduced-motion: reduce" in html'
check "the breakpoints are a ruler with the usual devices marked and a width slider" \
  fx browse "$FP" '(() => { document.querySelector("input[name=f-breakpoints][value=fine]").click(); return document.getElementById("ruler").textContent.includes("1440") && document.getElementById("width-slider").type === "range"; })()'
check "a look sets every foundation at once" \
  fx browse "$FP" '(() => { document.querySelector("input[name=look][value=playful]").click(); return document.querySelector("input[name=f-radius][value=round]").checked && document.querySelector("input[name=f-motion][value=lively]").checked; })()'
check "a look sets the answers of a tool at once: sharp, hairline, precise, a 24 px pointer and a 44 px touch size" \
  fx browse "$FP" '(() => { document.querySelector("input[name=look][value=tool]").click(); return document.querySelector("input[name=f-radius][value=sharp]").checked && document.querySelector("input[name=f-elevation][value=hairline]").checked && document.querySelector("input[name=f-motion][value=precise]").checked && document.querySelector("input[name=f-target][value=\"24\"]").checked && document.querySelector("input[name=f-target-touch][value=\"44\"]").checked; })()'
check "a tool may pick the WCAG floor for a value button: 24 px is offered, and the result carries both sizes" \
  fx browse "$FP" '(() => { document.querySelector("input[name=f-target][value=\"24\"]").click(); const r = window.__choiceResult(); return r.target === 24 && r["target-touch"] === 44; })()'
check "the final choice has the keys of the token contract" \
  fx browse "$FP" '(() => { const r = window.__choiceResult(); return Array.isArray(r.space) && r.radius.button !== undefined && r.elevation.card !== undefined && r.motion.duration > 0 && r.focus.width >= 2 && r.target >= 24 && r["target-touch"] >= 44 && Array.isArray(r.breakpoints) && r.type.scale.sizes.body >= 16 && r.type.scale.lineHeight.body >= 1.5; })()'
check "the type scale sizes follow the base and the ratio" \
  fx browse "$FP" '(() => { document.querySelector("input[name=f-base][value=\"16\"]").click(); document.querySelector("input[name=f-ratio][value=\"1.25\"]").click(); const s = window.__choiceResult().type.scale.sizes; return s.body === 16 && s.h3 === 20 && s.h2 === 25; })()'
printf '{"foundations": {"base": [{"id": "15", "name": "15 px", "note": "Too small.", "v": 15}, {"id": "16", "name": "16 px", "note": "The usual.", "v": 16}]}}' >"$T/found-cands.json"; foundpage "$C" "$T/found-cands.json"
check "candidates of the agent replace the defaults of a foundation" fpcode 0
check "a body size under the minimum is warned about, in words" \
  fx browse "$FP" '(() => { document.querySelector("input[name=f-base][value=\"15\"]").click(); return document.getElementById("warnings").textContent.includes("body text is 15 px, under the minimum 16"); })()'
check "and the founder may keep it: the result says what the founder kept" \
  fx browse "$FP" '(() => { document.querySelector("input[name=f-base][value=\"15\"]").click(); document.querySelector("#warnings input[type=checkbox]").click(); return window.__choiceResult().kept.includes("type:body:size"); })()'
python3 - "$C/$ID_REL/tokens.json" <<'PY'
import json, sys
p = sys.argv[1]
d = json.load(open(p))
d["light"]["accent"] = "#FF4F00"
d["dark"]["accent"] = "#FF4F00"
json.dump(d, open(p, "w"), indent=2)
PY
foundpage "$C"
check "with no saved palette, the sample uses the tokens palette, not the defaults (adopted brand)" \
  fx browse "$FP" '(() => getComputedStyle(document.querySelector(".sample .btn")).backgroundColor === "rgb(255, 79, 0)")()'
printf '{"step": "palette", "choice": {}, "reason": "", "result": {"light": {"bg": "#FFFFFF", "surface": "#F5F5F5", "text": "#1A1A1A", "muted": "#555555", "accent": "#E8E8E8", "on-accent": "#111111"}, "dark": {"bg": "#121212", "surface": "#1E1E1E", "text": "#EDEDED", "muted": "#B0B0B0", "accent": "#6EA8FE", "on-accent": "#121212"}}}' >"$CH/palette.json"; foundpage "$C"
check "the saved palette is used: a focus ring too faint against it is warned about" \
  fx browse "$FP" '(() => { document.querySelector("input[name=f-focus][value=accent]").click(); return document.getElementById("warnings").textContent.includes("light: the focus colour accent on bg"); })()'
printf '{"step": "palette", "choice": {}, "reason": "", "result": {"light": {"bg": "#FFFFFF", "surface": "#F5F5F5", "text": "#1A1A1A", "muted": "#555555", "accent": "#0B5FCC", "on-accent": "#FFFFFF"}, "dark": {"bg": "#121212", "surface": "#1E1E1E", "text": "#EDEDED", "muted": "#B0B0B0", "accent": "#6EA8FE", "on-accent": "#121212"}}}' >"$CH/palette.json"; foundpage "$C"
check "an accent ring that passes the page colours is warned about on the accent fill (B-464)" \
  fx browse "$FP" '(() => { document.querySelector("input[name=f-focus][value=accent]").click(); const w = document.getElementById("warnings").textContent; return w.includes("light: the focus colour accent on accent") && w.includes("dark: the focus colour accent on accent") && !w.includes("focus colour accent on bg"); })()'
check "and the founder may keep it: the kept list names the failing pair" \
  fx browse "$FP" '(() => { document.querySelector("input[name=f-base][value=\"16\"]").click(); document.querySelector("input[name=f-focus][value=accent]").click(); document.querySelector("#warnings input[type=checkbox]").click(); return window.__choiceResult().kept.includes("focus:light:accent"); })()'
printf '{"step": "palette", "choice": {}, "reason": "", "result": {"light": {"bg": "#FFFFFF", "surface": "#F5F5F5", "text": "#1A1A1A", "muted": "#555555", "accent": "#0B5FCC", "on-accent": "#FFFFFF", "ok": "#1B6E20", "warn": "#8A5A00", "crit": "#B00020"}, "dark": {"bg": "#121212", "surface": "#1E1E1E", "text": "#EDEDED", "muted": "#B0B0B0", "accent": "#6EA8FE", "on-accent": "#121212", "ok": "#81C784", "warn": "#FFB74D", "crit": "#EF9A9A"}}}' >"$CH/palette.json"; foundpage "$C"
check "and the message fills are warned about too, as brand.py tests them: the ring on a message fill" \
  fx browse "$FP" '(() => { document.querySelector("input[name=f-focus][value=accent]").click(); const w = document.getElementById("warnings").textContent; return w.includes("light: the focus colour accent on ok") && w.includes("dark: the focus colour accent on warn") && w.includes("light: the focus colour accent on crit"); })()'
check "the summary lists every chosen foundation in words, then the breaks (B-466)" \
  fx browse "$FP" '(() => { for (let i = 0; i < 12; i++) { document.getElementById("next").click(); } const items = Array.from(document.querySelectorAll("#chosen li")).map(x => x.textContent); const w = document.getElementById("warnings"); return items.length === 11 && items.some(x => x.includes("Body size:")) && items.some(x => x.includes("Pointer size:")) && items.some(x => x.includes("Touch size:")) && items.every(x => x.includes(": ")) && (document.getElementById("chosen").compareDocumentPosition(w) & 4) !== 0; })()'
check "the summary card stays in place and sticks while it is read (B-466)" \
  fx browse "$FP" '(() => { for (let i = 0; i < 12; i++) { document.getElementById("next").click(); } return getComputedStyle(document.querySelector("[data-card=summary]")).position === "sticky"; })()'
check "the pages build strictly and the names check passes" builds "$C"
check "and the names check" names_pass "$C"
python3 - "$C/$ID_REL/tokens.json" <<'PY'
import json, sys
p = sys.argv[1]; t = json.load(open(p))
t["space"] = [8, 16, 24, 32, 48, 72, 96]; t["radius"] = {"sm": 6, "md": 10, "lg": 16, "button": 10}
t["target-touch"] = 48; t["type"]["scale"]["lineHeight"]["heading"] = 1.2; t["type"]["scale"]["lineHeight"]["display"] = 1.05
json.dump(t, open(p, "w"), indent=2)
PY
foundpage "$C"
check "with no saved choice, the candidate the tokens already hold opens checked, and the seeded leadings carry through" \
  fx browse "$FP" '(() => { const r = window.__choiceResult(); return document.querySelector("input[name=f-space][value=roomy]").checked && document.querySelector("input[name=f-radius][value=soft]").checked && document.querySelector("input[name=f-target-touch][value=\"48\"]").checked && r.type.scale.lineHeight.heading === 1.2 && r.type.scale.lineHeight.display === 1.05; })()'
printf '{"step": "foundations", "choice": {"f-radius": "round", "f-motion": "lively"}, "reason": "Playful"}' >"$CH/foundations.json"; foundpage "$C"
check "a saved choice is restored" check_page "$FP"
check "and says so" says "$C.cp.out" "reopens on the saved choice"
check "the page offers the shared mode switch: light, dark, system (B-465)" \
  fx browse "$FP" 'Array.from(document.querySelectorAll("[data-theme-choice]")).map(b => b.getAttribute("data-theme-choice")).join(",") === "light,dark,system"'
check "choosing dark forces the attribute and keeps the choice in the browser; system removes it" \
  fx browse "$FP" '(() => { const q = s => document.querySelector("[data-theme-choice=" + s + "]"); q("dark").click(); const a = document.documentElement.getAttribute("data-theme") === "dark" && localStorage.getItem("brand-theme") === "dark" && q("dark").getAttribute("aria-pressed") === "true"; q("system").click(); return a && document.documentElement.getAttribute("data-theme") === null && localStorage.getItem("brand-theme") === "system" && q("system").getAttribute("aria-pressed") === "true"; })()'
check "the sample colours carry a forced-dark rule, as a product's tokens.css does" fx page "$FP" '":root[data-theme=\"dark\"]" in html'

# The page chrome takes the company's palette (the founder's report, running the adopt-brand flow on a brand whose
# accent is orange): the shared skeleton's focus ring, mode switch, save button, checked dot and selected states were
# the tool's blue on every choice page, whatever palette the company had saved. The saved palette wins over the tokens
# palette, as the playground's own palette does; with no palette anywhere the tool's default look stays.
use chromepal; CH="$C/$ID_REL/choices"; TK="$C/$ID_REL/tokens.json"; FP="$CH/foundations.html"; mkdir -p "$CH"
python3 - "$CH" "$TK" <<'PY'
import json, sys
ch, tk = sys.argv[1], sys.argv[2]
t = json.load(open(tk))
t["light"].update({"accent": "#1240FF", "accent-text": "#0B2FBF", "on-accent": "#FFFFFF"})
t["dark"].update({"accent": "#3D7BFF", "accent-text": "#7AA5FF", "on-accent": "#000000"})
json.dump(t, open(tk, "w"), indent=2)
good = {"light": {"bg": "#FFFFFF", "surface": "#F5F5F5", "border": "#DDDDDD", "text": "#1A1A1A", "muted": "#555555", "accent": "#FF4F00", "accent-text": "#B33A00", "on-accent": "#FFFFFF", "ok": "#1B6E20", "warn": "#8A5A00", "crit": "#B00020"},
        "dark": {"bg": "#121212", "surface": "#1E1E1E", "border": "#333333", "text": "#EDEDED", "muted": "#B0B0B0", "accent": "#FF7A33", "accent-text": "#FFA366", "on-accent": "#121212", "ok": "#81C784", "warn": "#FFB74D", "crit": "#EF9A9A"}}
json.dump({"step": "palette", "choice": {"preset": "calm"}, "reason": "Calm", "result": {"preset": "calm", **good, "kept": []}}, open(ch + "/palette.json", "w"))
PY
foundpage "$C"
check "foundations-page builds for a company with a saved palette" fpcode 0
check "the chrome variables carry the saved palette in both modes, and the tool's blue is gone from the page" \
  fx page "$FP" '"--accent: #FF4F00" in html and "--accent: #FF7A33" in html and "--accent-text: #B33A00" in html and "#0b5fcc" not in html.lower() and "#6ea8fe" not in html.lower()'
check "the focus ring, the mode switch, the save button, the nav buttons and the checked dot are the saved accent in light, and the dark saved accent in dark" \
  fx browse "$FP" '(() => { const a = () => getComputedStyle(document.documentElement).getPropertyValue("--accent").trim(); document.querySelector("[data-theme-choice=light]").click(); const save = document.querySelector("#save"); save.focus(); const light = a() === "#FF4F00" && getComputedStyle(save).backgroundColor === "rgb(255, 79, 0)" && getComputedStyle(save).outlineColor === "rgb(255, 79, 0)" && getComputedStyle(document.querySelector("[data-theme-choice=light]")).borderTopColor === "rgb(255, 79, 0)" && getComputedStyle(document.querySelector("[data-theme-choice=light]")).color === "rgb(179, 58, 0)" && getComputedStyle(document.querySelector("#next")).color === "rgb(179, 58, 0)" && getComputedStyle(document.querySelector("#next")).borderTopColor === "rgb(255, 79, 0)" && getComputedStyle(document.querySelector("input[type=radio]")).accentColor === "rgb(255, 79, 0)"; document.querySelector("[data-theme-choice=dark]").click(); const dark = a() === "#FF7A33" && getComputedStyle(save).backgroundColor === "rgb(255, 122, 51)" && getComputedStyle(document.querySelector("input[type=radio]")).accentColor === "rgb(255, 122, 51)"; return light && dark; })()'
typage "$C" "$T/type-cands.json"
check "type-page builds for the same company" tpcode 0
TF="$CH/type-taste.html"
check "its chrome is the saved palette too: the checked dot and a liked face's selected outline are the saved accent" \
  fx browse "$TF" '(() => { document.querySelector("[data-theme-choice=light]").click(); document.querySelector("input[name=like-clean][value=plain]").click(); const spec = document.querySelector(".spec[data-face=plain]"); return getComputedStyle(document.documentElement).getPropertyValue("--accent").trim() === "#FF4F00" && spec.classList.contains("liked") && getComputedStyle(spec).borderTopColor === "rgb(255, 79, 0)" && getComputedStyle(document.querySelector("input[type=radio]")).accentColor === "rgb(255, 79, 0)"; })()'
check "the foundations page still passes the page check with the palette chrome" check_page "$FP"
check "and the type page does too" check_page "$TF"
rm "$CH/palette.json"; foundpage "$C"
check "with no saved palette, the chrome takes the tokens palette" \
  fx browse "$FP" '(() => { const a = () => getComputedStyle(document.documentElement).getPropertyValue("--accent").trim(); document.querySelector("[data-theme-choice=light]").click(); const light = a() === "#1240FF" && getComputedStyle(document.querySelector("#save")).backgroundColor === "rgb(18, 64, 255)"; document.querySelector("[data-theme-choice=dark]").click(); return light && a() === "#3D7BFF"; })()'
python3 - "$TK" <<'PY'
import json, sys
p = sys.argv[1]; t = json.load(open(p))
for m in ("light", "dark"):
    for k in ("accent", "accent-text", "on-accent"):
        t[m][k] = None
json.dump(t, open(p, "w"), indent=2)
PY
foundpage "$C"
check "with no palette anywhere, the chrome keeps the tool's default look" \
  fx browse "$FP" '(() => { document.querySelector("[data-theme-choice=light]").click(); return getComputedStyle(document.documentElement).getPropertyValue("--accent").trim() === "#0b5fcc" && getComputedStyle(document.querySelector("#save")).backgroundColor === "rgb(11, 95, 204)"; })()'

fi
if shard playground; then
use ref; REFD="$C/$ID_REL/reference"; TK="$C/$ID_REL/tokens.json"; fx palette "$TK"; fx font "$TK" "$C/$ID_REL/fonts/test" "Test Serif" ttf; fx draw mark "$SRC/logo.png"
(cd "$C" && "$PY" -I .ouroboric/checks/brand.py tokens --write >/dev/null); logo
refp() { "$BRAND" reference "$C" >"$C.ref.out" 2>&1; echo $? >"$C.ref.code"; }
# shellcheck disable=SC2329
refcode() { [ "$(cat "$C.ref.code")" = "$1" ]; }
# shellcheck disable=SC2329
only_variables() { ! grep -vE '^\s*(/\*|\*)' "$1" | grep -qiE '#[0-9a-f]{3,8}\b|rgba?\(|hsla?\(|font-family: *[^v ]|font-family: *"'; }
# shellcheck disable=SC2329
sizes_are_recipe_constants() { ! grep -vE '^\s*(/\*|\*)' "$1" | grep -oE '[0-9]+(\.[0-9]+)?px' | grep -vxE '0px|1px|1\.5px|3px|22px' | grep -q .; }
# shellcheck disable=SC2329
vars_are_defined() { python3 - "$1" "$2" <<'PY'
import re, sys
css, tokens = (open(p, encoding="utf-8").read() for p in sys.argv[1:])
used = set(re.findall(r"var\((--[a-z0-9-]+)", css)); local = set(re.findall(r"(--[a-z0-9-]+)\s*:", css)); defined = set(re.findall(r"(--[a-z0-9-]+)\s*:", tokens))
missing = sorted(used - defined - local); print("missing:", missing) if missing else None; sys.exit(1 if missing else 0)
PY
}
refp
check "reference writes the component stylesheet, the page and the screenshots" refcode 0
# The page's own text is set in its role's weight, not the browser's (700 for a heading or bold, 400 for the rest).
PG="$REFD/playground.html"
check "the page sets body text and its strong text in the body weights" says "$PG" "^body {.*font-weight: var(--weight-body);"
check "and strong text" says "$PG" "^strong {.*font-weight: var(--weight-body-strong);"
check "the page sets its section headings in the heading weight" says "$PG" "^h2 {.*font-weight: var(--weight-heading);"
check "the page sets the display sample in the display weight" says "$PG" "font-family: var(--font-display);[^\"]*font-weight: var(--weight-display)\">Display"
check "the page sets the interface sample in the interface weight" says "$PG" "font-family: var(--font-ui);[^\"]*font-weight: var(--weight-ui)\">Interface text"
# One source for the component recipes: a rule added to recipes.css reaches the reference and the playground.
RC="$T/rcopy"; mkdir -p "$RC/brand"; cp "$BRAND" "$RC/"; cp "$HERE/../brand/"* "$RC/brand/" 2>/dev/null
printf '.ds-btn { --one-source: marker; }\n' >>"$RC/brand/recipes.css"
"$RC/brand.sh" reference "$C" >/dev/null 2>&1
check "a rule added to the one recipes file reaches the reference stylesheet" says "$REFD/components.css" "one-source: marker"
refp
check "components.css holds no literal colour and no font name: only variables of tokens.css" only_variables "$REFD/components.css"
check "and no weight number: a role's weights are the properties of tokens.css" lacks_text "$REFD/components.css" 'font-weight: [0-9]'
cp "$TK" "$T/tk.keep"
python3 - "$TK" <<'PY2'
import json, sys
t = json.load(open(sys.argv[1])); t["type"]["fonts"]["ui"].update({"weights": [400, 700], "weight": 400, "strong": 700})
json.dump(t, open(sys.argv[1], "w"), indent=2)
PY2
(cd "$C" && "$PY" -I .ouroboric/checks/brand.py tokens --write >/dev/null); refp
check "a button's label follows the ui role's strong weight" \
  fx browse "$REFD/playground.html" 'getComputedStyle(document.querySelector(".ds-btn")).fontWeight === "700"'
cp "$T/tk.keep" "$TK"; (cd "$C" && "$PY" -I .ouroboric/checks/brand.py tokens --write >/dev/null); refp
check "and no size but the recipes' own constants (a 1 px border, a 3 px bar, a 22 px icon)" sizes_are_recipe_constants "$REFD/components.css"
check "every variable it uses is one that tokens.css defines" vars_are_defined "$REFD/components.css" "$C/$ID_REL/tokens.css"
for v in 'data-variant="filled"' 'data-variant="outlined"' 'data-variant="soft"' 'data-variant="underlined"' 'data-variant="colour"' 'data-variant="bordered"' 'data-variant="raised"' 'data-variant="tint"' 'data-variant="bar"' 'data-variant="centre"' 'data-variant="framed"' 'data-variant="rounded"'; do
  check "components.css has the variant $v" says "$REFD/components.css" "$v"
done
check "and each component's states: hover, active, focus-visible, disabled" says_all "$REFD/components.css" ":hover" ":active" ":focus-visible" '\[aria-disabled="true"\]'
check "the stylesheet says it is generated and must not be edited" says "$REFD/components.css" "Generated from tokens.json"
# Layout (change 2026-12-07-ui-design-quality, UI-Q02): a page, a stack, a row and a grid, made of the spacing scale only.
# A product reads the classes from the stylesheet (every name after a dot) and the steps from its data-gap selectors.
# shellcheck disable=SC2329 # these run through check
layout() { python3 - "$REFD/components.css" "$C/$ID_REL/tokens.css" "$1" <<'PY'
import re, sys
css, tokens, what = open(sys.argv[1], encoding="utf-8").read(), open(sys.argv[2], encoding="utf-8").read(), sys.argv[3]
css = re.sub(r"/\*.*?\*/", "", css, flags=re.S)
names = ("ds-page", "ds-stack", "ds-row", "ds-grid")
if what == "classes":
    bad = [c for c in names if c not in re.findall(r"\.([A-Za-z_][A-Za-z0-9_-]*)", css)]
elif what == "spacing-only":
    rules = [(s.strip(), b) for s, b in re.findall(r"([^{}]+)\{([^{}]*)\}", css) if re.search(r"\.ds-(page|stack|row|grid)\b", s)]
    bad = [f"no rule for {c}" for c in names if not any(re.search(rf"\.{c}\b", s) for s, _ in rules)]
    for selector, block in rules:
        bad += [f"{selector}: {v}" for v in re.findall(r"var\((--[a-z0-9-]+)", block) if not re.fullmatch(r"--space-[0-9]+|--target|--target-touch", v)]
        bad += [f"{selector}: {p}" for p in re.findall(r"(?:^|;)\s*([a-z-]+)\s*:", block) if re.search(r"color|background|font", p)]
elif what == "gaps":
    steps = sorted(set(re.findall(r"--space-([0-9]+)\s*:", tokens)), key=int)
    listed = re.findall(r'\[data-gap="([^"]*)"\]\s*\{\s*gap:\s*var\(--space-([0-9]+)\)', css)
    bad = [] if steps and [a for a, _ in listed] == steps and all(a == b for a, b in listed) else [f"the scale has the steps {steps}; data-gap takes {listed}"]
print("\n".join(bad)) if bad else None
sys.exit(1 if bad else 0)
PY
}
check "components.css holds the four layout classes: ds-page, ds-stack, ds-row and ds-grid" layout classes
check "their rules name the spacing scale and the targets only: no colour, face, weight or text size" layout spacing-only
check "data-gap takes each step of the spacing scale, and no other" layout gaps
LAY="$T/layout.html"
cat >"$LAY" <<HTML
<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><title>Example Studio</title>
<link rel="stylesheet" href="file://$C/$ID_REL/tokens.css"><link rel="stylesheet" href="file://$REFD/components.css">
<style>body { margin: 0; font: var(--text-body)/var(--leading-body) sans-serif; }</style></head><body>
<main class="ds-page" id="page">
<section id="plain"><h2>Example Studio</h2><p id="para">Example Studio makes pictures of people at work, and this sentence is long enough to need more than one line on a wide screen, so that its width can be measured there.</p><ul><li>One</li><li>Two</li></ul><figure><span class="ds-image" data-variant="borderless">A picture</span><figcaption>A caption</figcaption></figure><div><p>First</p><p>Second</p></div></section>
<section id="next"><h2>Prices</h2><p>From the first hour.</p></section>
<div class="ds-stack" id="stack"><p>First</p><p>Second</p><p>Third</p></div>
<div class="ds-row" id="row"><a class="ds-btn" data-variant="filled" href="#a">Start</a><a class="ds-link" data-variant="underlined" href="#a" id="alone">Log in</a></div>
<div class="ds-row" id="tight" style="width: 200px"><a class="ds-btn" data-variant="outlined" href="#a">One button</a><a class="ds-btn" data-variant="outlined" href="#a">Two buttons</a><a class="ds-btn" data-variant="outlined" href="#a">Three buttons</a></div>
<div class="ds-grid" id="grid"><div class="ds-card" data-variant="bordered"><h3>One</h3><p>A card.</p></div><div class="ds-card" data-variant="bordered"><h3>Two</h3><p>A card.</p></div><div class="ds-card" data-variant="bordered"><h3>Three</h3><p>A card.</p></div></div>
<div id="place" style="width: 200px"><label class="ds-field" id="field">Your name<input type="text" size="60"></label></div>
<label class="ds-field" id="check"><input type="checkbox">Remember me</label>
<label class="ds-field" id="radio"><input type="radio" name="by">By email</label>
<section id="loose"><a class="ds-btn" data-variant="filled" href="#a">Sign up</a><a class="ds-link" data-variant="underlined" href="#a">Log in</a></section>
<div id="loose-check"><input type="checkbox" id="keep"><label for="keep">Keep me signed in</label></div>
<div class="ds-grid" id="fields"><label class="ds-field">Your name<input type="text"></label><label class="ds-field">Your email<input type="email" aria-invalid="true"><span class="ds-error">Check the address.</span></label></div>
</main>
<div class="ds-page" data-width="narrow" id="narrow"><p>A page of fields.</p></div>
<p><input type="checkbox" id="bare-checkbox"><input type="radio" id="bare-radio"></p>
<script>
const q = s => document.querySelector(s), box = s => q(s).getBoundingClientRect(), root = getComputedStyle(document.documentElement);
const steps = [], target = parseFloat(root.getPropertyValue("--target-touch"));
for (let i = 1; root.getPropertyValue("--space-" + i); i++) { steps.push(parseFloat(root.getPropertyValue("--space-" + i))); }
const isStep = d => steps.includes(Math.round(d * 10) / 10);
const apart = s => { const k = Array.from(q(s).children).map(c => c.getBoundingClientRect()); return k.slice(1).map((r, i) => r.top - k[i].bottom); };
const beside = s => { const c = box(s + " input"), r = document.createRange(); r.selectNode(q(s).lastChild); const w = r.getBoundingClientRect(); return w.left >= c.right && w.top < c.bottom && w.bottom > c.top; };
const sameSize = (a, b) => box(a).width === box(b).width && box(a).height === box(b).height;
</script></body></html>
HTML
PADDED='box("#page").left === 0 && box("#page").right === innerWidth && isStep(box("#plain").left - box("#page").left) && isStep(box("#page").right - box("#plain").right)'
check "a page gives its content side padding from the spacing scale, at a phone's width" fx browse "$LAY" "$PADDED" 390
check "and at a wide window, where it has a largest width and sits in the middle" fx browse "$LAY" \
  'box("#page").width < innerWidth && Math.abs(box("#page").left - (innerWidth - box("#page").right)) < 1 && isStep(box("#plain").left - box("#page").left)'
check "a narrow page, for fields, has a smaller largest width" fx browse "$LAY" 'box("#narrow").width < box("#page").width && isStep(box("#narrow p").left - box("#narrow").left)'
check "a paragraph in a page is 65 characters wide at most" fx browse "$LAY" \
  '(() => { const probe = document.createElement("span"); probe.style.cssText = "display: inline-block; width: 65ch"; q("#para").appendChild(probe); const w = probe.getBoundingClientRect().width; probe.remove(); return Math.abs(box("#para").width - w) < 1 && box("#para").width < box("#plain").width; })()'
check "plain content in a page does not touch: a heading, a paragraph, a list, a figure and a block are a step of the scale apart" \
  fx browse "$LAY" 'apart("#plain").length === 4 && apart("#plain").every(isStep) && apart("#plain > div").every(isStep) && apart("#plain figure").every(isStep)'
check "and so are two sections" fx browse "$LAY" 'isStep(box("#next").top - box("#plain").bottom)'
check "a link that follows a button, in a block with no class, is a step of the scale after it" fx browse "$LAY" 'isStep(box("#loose .ds-link").left - box("#loose .ds-btn").right)'
check "a checkbox and its label, in a block with no class, stay side by side" \
  fx browse "$LAY" 'box("#loose-check label").left >= box("#loose-check input").right && box("#loose-check label").top < box("#loose-check input").bottom'
check "a stack sets its children one below the other, a step of the scale apart by default" \
  fx browse "$LAY" 'apart("#stack").length === 2 && apart("#stack").every(d => isStep(d) && d === parseFloat(getComputedStyle(q("#stack")).rowGap))'
check "data-gap gives a stack, a row and a grid each step of the scale" fx browse "$LAY" \
  '["ds-stack", "ds-row", "ds-grid"].every(c => steps.every((v, i) => { const d = document.createElement("div"); d.className = c; d.dataset.gap = i + 1; document.body.appendChild(d); const g = getComputedStyle(d); return parseFloat(g.rowGap) === v && parseFloat(g.columnGap) === v; }))'
check "a row sets its children side by side, a step of the scale apart" fx browse "$LAY" \
  'isStep(box("#alone").left - box("#row .ds-btn").right) && box("#alone").top < box("#row .ds-btn").bottom && box("#alone").bottom > box("#row .ds-btn").top'
check "and wraps when they do not fit" fx browse "$LAY" 'box("#tight a:last-child").top >= box("#tight a:first-child").bottom && box("#tight a:last-child").right <= box("#tight").right'
check "a link that stands alone in a row has the target height" fx browse "$LAY" 'box("#alone").height >= target'
check "a grid sets equal columns side by side at a wide window" fx browse "$LAY" \
  '(() => { const k = Array.from(q("#grid").children).map(c => c.getBoundingClientRect()); return k.every(r => r.top === k[0].top && Math.abs(r.width - k[0].width) < 0.5) && isStep(k[1].left - k[0].right); })()'
check "and wraps them at a phone's width" fx browse "$LAY" \
  '(() => { const k = Array.from(q("#grid").children).map(c => c.getBoundingClientRect()); return k.every((r, i) => r.left === k[0].left && r.right <= innerWidth && (i === 0 || isStep(r.top - k[i - 1].bottom))); })()' 390
check "a field in a page is never wider than its place" fx browse "$LAY" 'box("#field").width <= 200 && box("#field input").right <= box("#place").right'
check "and its control is still as high as the target" fx browse "$LAY" 'box("#field input").height >= target'
check "a field beside a higher one in a grid keeps the height of its control" \
  fx browse "$LAY" 'box("#fields label:first-child input").height === box("#fields label:last-child input").height'
check "a checkbox in a field keeps its own size, beside its label" fx browse "$LAY" 'sameSize("#check input", "#bare-checkbox") && beside("#check")'
check "and so does a radio button" fx browse "$LAY" 'sameSize("#radio input", "#bare-radio") && beside("#radio")'
check "the row of a checkbox or a radio button and its label is as high as the target" fx browse "$LAY" 'box("#check").height >= target && box("#radio").height >= target'
# Hover and press (spec §5.5, "States for every pressable part"), as a real pointer finds them in the browser.
# shellcheck disable=SC2329 # these run through check
st() { fx states "$@"; }
HOVERS='d["hover"]["filter"] == "brightness(0.93)" and d["hover"]["pixels"] != d["base"]["pixels"]'
SCALES='abs(d["active"]["width"] / d["base"]["width"] - 0.97) < 0.002'
ANIMATES='d["base"]["property"] == "filter, transform" and float(d["base"]["motion"].removesuffix("ms")) > 0 and all(abs(float(x.removesuffix("s")) * 1000 - float(d["base"]["motion"].removesuffix("ms"))) < 0.01 for x in d["base"]["duration"].split(", ")) and d["base"]["easing"].replace(" ", "").replace("0.", ".").startswith(d["base"]["curve"].replace(" ", "").replace("0.", "."))'
STILL='set(d["base"]["duration"].split(", ")) == {"0s"} and d["active"]["transform"] == "none" and d["active"]["boxes"] == d["base"]["boxes"]'
# shellcheck disable=SC2329 # these run through check
pressable() {   # PAGE SELECTOR: hover and press take effect, animated, and neither moves for reduced motion
  st "$1" "$2" full "$HOVERS" && st "$1" "$2" full "$SCALES" && st "$1" "$2" full "$ANIMATES" &&
    st "$1" "$2" reduce "$HOVERS" && st "$1" "$2" reduce "$STILL"
}
RP="$REFD/playground.html"
check "a button answers hover and press" pressable "$RP" '.ds-row .ds-btn[data-variant="filled"]'
check "an underlined link answers hover and press" pressable "$RP" '.ds-row .ds-link[data-variant="underlined"]'
check "a colour-only link answers hover and press" pressable "$RP" '.ds-row .ds-link[data-variant="colour"]'
check "and still gains its underline on hover" st "$RP" '.ds-row .ds-link[data-variant="colour"]' full 'd["base"]["line"] == "none" and d["hover"]["line"] == "underline"'
check "a navigation link answers hover and press" pressable "$RP" 'nav.ds-nav[data-variant="left"] a:not([aria-current])'
check "and so does the current page's link" pressable "$RP" 'nav.ds-nav[data-variant="centre"] a[aria-current="page"]'
# A link that runs inside a sentence is not a box of its own: CSS gives it no transform, so it stays as it wraps.
SENT="$T/sentence.html"
printf '<!doctype html><link rel="stylesheet" href="file://%s"><link rel="stylesheet" href="file://%s"><p style="width:260px;font:20px sans-serif">Some words before <a class="ds-link" data-variant="underlined" href="#a">a rather long link that has to wrap over several lines</a> and after.</p>\n' "$C/$ID_REL/tokens.css" "$REFD/components.css" >"$SENT"
check "a link inside a sentence wraps with it" st "$SENT" '.ds-link' full 'len(d["base"]["boxes"]) > 1'
check "answers hover there too" st "$SENT" '.ds-link' full "$HOVERS"
check "and keeps its lines when pressed" st "$SENT" '.ds-link' full 'd["hover"]["boxes"] == d["base"]["boxes"] and d["active"]["boxes"] == d["base"]["boxes"]'
# The reference page is laid out with the layout classes, not with rules of its own.
check "the reference page sits in a page, with stacks, rows and grids" says_all "$RP" '<main class="ds-page"' 'class="ds-stack"' 'class="ds-row"' 'class="ds-grid"'
check "and keeps no rule of its own for a section, a row or a grid" lacks_text "$RP" '^\(main\|section\|\.row\|\.grid\) {'
check "it passes the page check: its faces load and its images decode" check_page "$RP"
check "nothing on it is wider than a phone's window" fx browse "$RP" 'document.documentElement.scrollWidth <= innerWidth' 390
check "and its content keeps a step of the spacing scale from the window's side" fx browse "$RP" \
  'Array.from(document.querySelectorAll("main > section > *")).every(el => el.getBoundingClientRect().left >= parseFloat(getComputedStyle(document.documentElement).getPropertyValue("--space-1")))' 390
check "it loads nothing from the network" lacks_text "$REFD/playground.html" 'src="http'
check "it has no way to save: the choice is made, the page is for looking" lacks_text "$REFD/playground.html" "Save my choice"
check "the logo follows a forced dark mode too, as the colours do (B-465)" says "$REFD/playground.html" ':root\[data-theme="dark"\] .logo-light'
check "it shows every variant of every component" fx browse "$REFD/playground.html" 'document.querySelectorAll("[data-variant]").length >= 20'
check "its fonts load" fx browse "$REFD/playground.html" 'document.fonts.ready.then(() => Array.from(document.fonts).every(f => f.status === "loaded"))'
for m in light dark; do for w in 390 820 1280; do
  check "the screenshot $m at $w pixels is there and has something drawn" fx ink "$REFD/screenshots/$m-$w.png"
done; done
check "the 1280 screenshot is 1280 pixels wide" fx width "$REFD/screenshots/light-1280.png" 1280
check "the generated files name no tool" names_pass "$C"
check "the pages build strictly with the reference in the docs" builds "$C"
brand_ref() { (cd "$C" && "$PY" -I .ouroboric/checks/brand.py reference-fresh >"$C.rf.out" 2>&1); echo $? >"$C.rf.code"; }
# shellcheck disable=SC2329
rfcode() { [ "$(cat "$C.rf.code")" = "$1" ]; }
brand_ref
check "brand.py finds the reference fresh right after it is made" rfcode 0
sums="$(cd "$REFD" && sha256sum components.css playground.html)"; refp
check "a second run writes byte-identical stylesheet and page" [ "$(cd "$REFD" && sha256sum components.css playground.html)" = "$sums" ]
python3 - "$TK" <<'PY'
import json, sys
t = json.load(open(sys.argv[1])); t["radius"]["lg"] = 12; t["space"].append(96); json.dump(t, open(sys.argv[1], "w"), indent=2)
PY
(cd "$C" && "$PY" -I .ouroboric/checks/brand.py tokens --write >/dev/null); brand_ref
check "when a token changes, brand.py reports the reference stale" rfcode 1
check "and says to make it again" says "$C.rf.out" "reference: out of date with its inputs"
refp; brand_ref
check "making it again makes it fresh" rfcode 0
check "data-gap follows the company's scale: with an eighth step, it takes eight" layout gaps
check "and the eighth is listed" says "$REFD/components.css" '\[data-gap="8"\] { gap: var(--space-8); }'
check "the company's own check runs the reference freshness too" says "$C.rf.out" "reference"
# The icons (icon set tasks IS-T04): once the company has a set, the reference shows its icons, and they are an input.
fx ownicons "$C/$ID_REL" "$TK"; (cd "$C" && "$PY" -I .ouroboric/checks/brand.py tokens --write >/dev/null); refp; brand_ref
check "with the company's icons, the reference is made fresh" rfcode 0
check "and shows the company's icons, in the text colour" says "$REFD/playground.html" 'class="ds-icon" data-icon="check"'
check "not a drawn star of its own" lacks_text "$REFD/playground.html" 'svg class="ds-icon"'
check "and every icon it shows draws something" \
  fx browse "$REFD/playground.html" '[...document.querySelectorAll("[data-icon] svg")].length >= 12 && [...document.querySelectorAll("[data-icon] svg")].every(x => x.getBBox().width > 0)'
printf '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="currentColor"><path d="M2 2h20v20H2z"/></svg>\n' >"$C/$ID_REL/icons/check.svg"
brand_ref
check "when an icon changes, the reference is stale" rfcode 1
use refnone; (cd "$C" && python3 .ouroboric/checks/brand.py reference-fresh >"$C.rf.out" 2>&1); echo $? >"$C.rf.code"
check "a company with no reference yet passes: there is nothing to compare" rfcode 0
check "reference refuses a company with no palette, with code 2" [ "$("$BRAND" reference "$C" >/dev/null 2>&1; echo $?)" -eq 2 ]
# A stylesheet never names a step the company's scale does not have.
use refshort; fx palette "$C/$ID_REL/tokens.json"
python3 - "$C/$ID_REL/tokens.json" <<'PY'
import json, sys
t = json.load(open(sys.argv[1])); t["space"] = t["space"][:3]; json.dump(t, open(sys.argv[1], "w"), indent=2)
PY
(cd "$C" && "$PY" -I .ouroboric/checks/brand.py tokens --write >/dev/null); refp
check "reference refuses a spacing scale with fewer steps than the stylesheet names, with code 2" refcode 2
check "and says how many steps it has" says "$C.ref.out" "the spacing scale has 3 steps"
check "and writes no stylesheet" [ ! -e "$C/$ID_REL/reference/components.css" ]

# The playground (design system tasks DS-T11): the last look at everything together, then the export that brand.py validates.
play() { ASGARD_FACES="$T/faces.json" ASGARD_FONTS_BASE="file://$TLIB" ASGARD_FONTS_DIR="$TDL" "$BRAND" playground "$@" >"$C.pl.out" 2>&1; echo $? >"$C.pl.code"; }
# shellcheck disable=SC2329
plcode() { [ "$(cat "$C.pl.code")" = "$1" ]; }
use playbare; play "$C"
check "the playground without a saved palette or a palette in the tokens is refused" plcode 2
check "and says what to do first" says "$C.pl.out" "palette"
use play; CH="$C/$ID_REL/choices"; TK="$C/$ID_REL/tokens.json"; PGP="$CH/playground.html"; mkdir -p "$CH"; fx draw mark "$SRC/logo.png"
python3 - "$CH" "$TK" <<'PY'
import json, sys
ch, tk = sys.argv[1], sys.argv[2]
good = {"light": {"bg": "#FFFFFF", "surface": "#F5F5F5", "border": "#DDDDDD", "text": "#1A1A1A", "muted": "#555555", "accent": "#0B5FCC", "accent-text": "#0B5FCC", "on-accent": "#FFFFFF", "ok": "#1B6E20", "warn": "#8A5A00", "crit": "#B00020"},
        "dark": {"bg": "#121212", "surface": "#1E1E1E", "border": "#333333", "text": "#EDEDED", "muted": "#B0B0B0", "accent": "#6EA8FE", "accent-text": "#6EA8FE", "on-accent": "#121212", "ok": "#81C784", "warn": "#FFB74D", "crit": "#EF9A9A"}}
json.dump({"step": "palette", "choice": {"preset": "calm"}, "reason": "Calm", "result": {"preset": "calm", **good, "kept": []}}, open(ch + "/palette.json", "w"))
fonts = {r: {"id": i} for r, i in (("wordmark", "pen"), ("display", "slant"), ("heading", "slant"), ("body", "slant"), ("ui", "plain"),
                                  ("mono", "slant"), ("dropcap", "slant"), ("ornament", "pen"))}
fonts["body"].update({"weight": 400, "strong": 600})
json.dump({"step": "type-depth", "choice": {}, "reason": "", "result": {"favourites": ["plain", "slant", "bold", "pen"]}}, open(ch + "/type-depth.json", "w"))
json.dump({"step": "type", "choice": {}, "reason": "", "result": {"fonts": fonts, "kept": []}}, open(ch + "/type.json", "w"))
t = json.load(open(tk)); t["type"]["fonts"]["signature"] = {"family": "Pen Face", "fallback": "cursive", "weights": [400]}
t["type"]["scale"]["display-xl"] = {"size": "3.5rem", "leading": 1.05, "role": "display"}
t["focus"]["on-accent-role"] = "on-accent"
t["type"]["scale"].setdefault("lineHeight", {}).update({"heading": 1.2, "display": 1.05})
json.dump(t, open(tk, "w"), indent=2)
PY
play "$C"
check "with the choices saved, the playground is built" plcode 0
check "in the choices folder, ignored by git" test -f "$PGP"
ASGARD_FACES="$T/faces.json" ASGARD_FONTS_BASE="file://$TLIB" ASGARD_FONTS_DIR="$TDL" "$RC/brand.sh" playground "$C" >/dev/null 2>&1
check "and the same rule reaches the playground's sample site" says "$PGP" "one-source: marker"
check "which holds no recipe of its own: no rule keyed to a container's button choice" lacks_text "$PGP" 'data-button="filled"'
play "$C"
check "the page passes the page check: every option of every tab changes it, in both modes" check_page "$PGP"
check "the sample follows the shared mode switch, not a button of its own (B-465)" \
  fx browse "$PGP" '(() => { if (document.getElementById("mode-button")) { return false; } const bg = () => document.getElementById("stage").style.getPropertyValue("--m-bg"); document.querySelector("[data-theme-choice=light]").click(); const l = bg(); document.querySelector("[data-theme-choice=dark]").click(); return l !== "" && bg() !== l && document.documentElement.getAttribute("data-theme") === "dark"; })()'
check "and the shared switch is on the playground page" fx page "$PGP" '"data-theme-choice=\"dark\"" in html'
check "it has a tab for the palette, the type, the foundations, the components and the checks" \
  fx page "$PGP" 'all(x in html for x in ("data-tab=\"palette\"", "data-tab=\"type\"", "data-tab=\"foundations\"", "data-tab=\"components\"", "data-tab=\"checks\""))'
check "the sample site has a navigation, a hero, a grid of images, an about block, service cards, a contact block and a footer" \
  fx page "$PGP" 'all(("id=\"site-" + s + "\"") in html for s in ("nav", "hero", "grid", "about", "cards", "contact", "footer"))'
check "it is painted only from tokens: no colour is written in the sample" \
  fx browse "$PGP" '!/#[0-9a-fA-F]{6}/.test(document.getElementById("site").outerHTML.replace(/<svg[\s\S]*?<\/svg>/g, ""))'
check "the faces are embedded and no address is loaded" fx page "$PGP" 'html.count("data:font/woff2;base64") >= 4 and "src=\"http" not in html and "url(http" not in html'
check "it opens on the founder's saved choices: the palette is the saved one" \
  fx browse "$PGP" 'window.__choiceResult().tokens.light.accent === "#0B5FCC" && window.__choiceResult().tokens.dark.bg === "#121212"'
check "and the saved typefaces: the body is the one the founder chose" \
  fx browse "$PGP" 'window.__choiceResult().tokens.type.fonts.body.family === "Slant Face" && window.__choiceResult().tokens.type.fonts.wordmark.family === "Pen Face"'
check "mono and the saved optional roles are exported, and a role of the brand's own passes through verbatim" \
  fx browse "$PGP" '(() => { const t = window.__choiceResult().tokens; return t.type.fonts.mono.family === "Slant Face" && t.type.fonts.dropcap.family === "Slant Face" && t.type.fonts.ornament.family === "Pen Face" && t.type.fonts.signature.family === "Pen Face" && t.type.fonts.signature.fallback === "cursive" && !("files" in t.type.fonts.signature) && t.type.scale["display-xl"].size === "3.5rem" && t.type.scale["display-xl"].role === "display" && t.focus["on-accent-role"] === "on-accent" && t.type.scale.sizes["display-xl"] > t.type.scale.sizes.display && t.type.scale.lineHeight.heading === 1.2 && t.type.scale.lineHeight.display === 1.05; })()'
check "the export carries each role's regular and strong weights, both among those it ships" \
  fx browse "$PGP" 'Object.entries(window.__choiceResult().tokens.type.fonts).filter(([k]) => k !== "signature").map(([, f]) => f).every(f => Number.isInteger(f.weight) && Number.isInteger(f.strong) && f.weights.includes(f.weight) && f.weights.includes(f.strong))'
check "the weights saved on the roles page are the playground's: a body strong of 600, not the default 700" \
  fx browse "$PGP" 'window.__choiceResult().tokens.type.fonts.body.strong === 600 && window.__choiceResult().tokens.type.fonts.body.weight === 400'
check "the sample site's button takes the ui role's strong weight" \
  fx browse "$PGP" 'getComputedStyle(document.querySelector("#site .ds-btn")).fontWeight === "600"'
check "the sample site's button answers hover and press" pressable "$PGP" '#site #site-hero .ds-btn'
check "and its navigation links" pressable "$PGP" '#site .ds-nav a'
check "and its link" pressable "$PGP" '#site footer .ds-link'
check "and the foundations of the tokens" fx browse "$PGP" 'window.__choiceResult().tokens.target === 24 && window.__choiceResult().tokens["target-touch"] === 44 && window.__choiceResult().tokens.space.length === 7'
check "the page's rules give brand.py's ratio and result for every contrast pair of the palette" \
  fx browse "$PGP" 'window.__rules && window.__data().expected.every(r => { const x = window.__rules.rows(window.__data().palette.light, window.__data().palette.dark).find(y => y.mode === r.mode && y.fg === r.fg && y.bg === r.bg); return x && x.result === r.result && Math.abs(x.ratio - r.ratio) < 0.001; })'
check "the checks tab lists every check with its id" fx browse "$PGP" 'window.__checks().some(c => c.id === "contrast:light:text/bg") && window.__checks().some(c => c.id === "type:body:italic") && window.__checks().some(c => c.id === "focus:light:bg")'
check "and the focus check names the accent fill too (B-464)" fx browse "$PGP" 'window.__checks().some(c => c.id === "focus:light:accent") && window.__checks().some(c => c.id === "focus:dark:on-accent")'
check "and the focus check names the message fills too, as brand.py tests them" \
  fx browse "$PGP" 'window.__checks().some(c => c.id === "focus:light:ok") && window.__checks().some(c => c.id === "focus:dark:warn") && window.__checks().some(c => c.id === "focus:light:crit")'
check "and a message-fill focus failure can be kept there, as at apply" \
  fx browse "$PGP" '(() => { window.__keep("focus:light:ok", ""); return window.__choiceResult().kept.some(k => k.check === "focus:light:ok"); })()'
check "a change that breaks a rule shows it open: a muted colour too faint" \
  fx browse "$PGP" '(() => { const f = document.querySelector("input[data-choice-field=custom-muted]"); f.value = "#BBBBBB | #666666"; f.dispatchEvent(new Event("input", {bubbles: true})); return window.__checks().some(c => c.id === "contrast:light:muted/bg" && !c.pass && !c.kept); })()'
check "and the founder may keep it, with a reason, which becomes an accepted exception" \
  fx browse "$PGP" '(() => { const f = document.querySelector("input[data-choice-field=custom-muted]"); f.value = "#BBBBBB | #666666"; f.dispatchEvent(new Event("input", {bubbles: true})); window.__keep("contrast:light:muted/bg", "Captions only."); const r = window.__choiceResult(); return r.kept.some(k => k.check === "contrast:light:muted/bg" && k.reason === "Captions only." && k.value === "#BBBBBB/#FFFFFF"); })()'
check "and the founder may keep it without one: a button keeps it, and the reason is optional" \
  fx browse "$PGP" '(() => { const f = document.querySelector("input[data-choice-field=custom-muted]"); f.value = "#BBBBBB | #666666"; f.dispatchEvent(new Event("input", {bubbles: true})); const li = [...document.querySelectorAll("#checklist li")].find(x => x.textContent.includes("contrast:light:muted/bg")); const b = li.querySelector("button"); if (!b) { return false; } b.click(); const r = window.__choiceResult(); return r.kept.some(k => k.check === "contrast:light:muted/bg" && k.reason === "" && k.value === "#BBBBBB/#FFFFFF"); })()'
check "and clicking it again undoes the keep" \
  fx browse "$PGP" '(() => { const f = document.querySelector("input[data-choice-field=custom-muted]"); f.value = "#BBBBBB | #666666"; f.dispatchEvent(new Event("input", {bubbles: true})); const li = [...document.querySelectorAll("#checklist li")].find(x => x.textContent.includes("contrast:light:muted/bg")); const b = li.querySelector("button"); if (!b) { return false; } b.click(); const li2 = [...document.querySelectorAll("#checklist li")].find(x => x.textContent.includes("contrast:light:muted/bg")); li2.querySelector("button").click(); return !window.__choiceResult().kept.some(k => k.check === "contrast:light:muted/bg"); })()'
check "a face without the italic the body needs is an open check" \
  fx browse "$PGP" '(() => { document.querySelector("input[name=t-body][value=plain]").click(); return window.__checks().some(c => c.id === "type:body:italic" && !c.pass); })()'
check "a component variant that needs more of the palette is checked too" \
  fx browse "$PGP" '(() => { document.querySelector("input[name=c-link][value=colour]").click(); return window.__checks().some(c => c.id.startsWith("components:link:")); })()'
check "the export has the token file's keys" \
  fx browse "$PGP" '(() => { const t = window.__choiceResult().tokens; return t.light.bg && t.type.scale.sizes.body >= 16 && Array.isArray(t.breakpoints) && t.radius.button !== undefined && t.components.button && Array.isArray(t.accepted); })()'
check "the pages build strictly and the names check passes" builds "$C"
check "and the names check" names_pass "$C"
printf '{"step": "playground", "choice": {"c-button": "soft"}, "reason": "Soft", "result": {}}' >"$CH/playground.json"; play "$C"
check "a saved choice is restored" check_page "$PGP"
check "and says so" says "$C.cp.out" "reopens on the saved choice"
# The icons (icon set tasks IS-T04): the company's set on every component that has one, in its style; the icons option
# offers only the styles the set has, and changing it changes the page.
PILIB="$T/iconlib-pg"; fx iconsets "$PILIB"; "$PY" -I "$HERE/../brand/pin_icon_sets.py" "$PILIB/source.json" "$T/icon-sets-pg.json" >/dev/null 2>&1
export ASGARD_ICON_SETS="$T/icon-sets-pg.json" ASGARD_ICONS_DIR="$T/icondl-pg"
check "without an icon set, the icons option keeps the two styles" \
  fx browse "$PGP" 'Array.from(document.querySelectorAll("input[name=c-icons]")).map(i => i.value).sort().join() === "filled,outline"'
rm -f "$CH/playground.json"
"$BRAND" icons-fetch "$C" roundone >/dev/null 2>&1; play "$C"
check "with the company's set, the playground is built" plcode 0
# shellcheck disable=SC2329
icons_as_files() { python3 - "$PGP" "$C/$ID_REL/icons" <<'PY'
import json, os, re, sys
page, folder = sys.argv[1:]
d = json.loads(re.search(r'<script type="application/json" id="data">(.*?)</script>', open(page, encoding="utf-8").read(), re.S).group(1))
mine = d["icons"]["styles"][d["icons"]["style"]]
files = {n[:-4]: open(os.path.join(folder, n), encoding="utf-8").read().strip() for n in os.listdir(folder) if n.endswith(".svg")}
sys.exit(0 if len(files) >= 27 and all(mine.get(n) == v for n, v in files.items()) else 1)
PY
}
check "the page carries the company's icons, as its files have them" icons_as_files
check "and the sample site draws them" \
  fx browse "$PGP" '(() => { const t = document.createElement("span"); t.innerHTML = window.__data().icons.styles.outline.check; return document.querySelector("#site [data-icon=check]").innerHTML === t.innerHTML; })()'
check "on the components that have one: the navigation, the buttons, the field, the messages and the cards" \
  fx browse "$PGP" '["#site .ds-nav [data-icon]", "#site .ds-btn [data-icon]", "#site .ds-field [data-icon]", "#site .ds-message [data-icon]", "#site .ds-card [data-icon]"].every(q => document.querySelector(q))'
check "and no drawn star of its own" fx browse "$PGP" '!document.querySelector("#site svg.ds-icon")'
check "the icons option offers the styles the set has" \
  fx browse "$PGP" 'Array.from(document.querySelectorAll("input[name=c-icons]")).map(i => i.value).sort().join() === "filled,outline"'
check "and opens on the style the company has" fx browse "$PGP" 'document.querySelector("input[name=c-icons]:checked").value === "outline"'
check "the page changes with the icon style: the icons are the set's filled ones" \
  fx browse "$PGP" '(() => { const a = document.querySelector("#site [data-icon=check]").innerHTML; document.querySelector("input[name=c-icons][value=filled]").click(); const b = document.querySelector("#site [data-icon=check]").innerHTML; const t = document.createElement("span"); t.innerHTML = window.__data().icons.styles.filled.check; return a !== b && b === t.innerHTML; })()'
check "and the export carries the style" \
  fx browse "$PGP" '(() => { document.querySelector("input[name=c-icons][value=filled]").click(); return window.__choiceResult().tokens.components.icons === "filled"; })()'
check "the page passes the page check with the icons, every one drawn" check_page "$PGP"
check "and the check counts them" says "$C.cp.out" "icons: "
"$BRAND" icons-fetch "$C" linetwo >/dev/null 2>&1; play "$C"
check "a set with one style offers only that style" \
  fx browse "$PGP" 'Array.from(document.querySelectorAll("input[name=c-icons]")).map(i => i.value).join() === "outline"'
check "and the page still passes the page check" check_page "$PGP"
unset ASGARD_ICON_SETS ASGARD_ICONS_DIR
# Applying: brand.py validates the export before anything is written.
ALIB="$T/applib"; ALLT="$(python3 -c 'print(",".join("%x" % c for c in list(range(0x20, 0x7f)) + [0x2019, 0x201c, 0x201d, 0x2013, 0x2014, 0x2026, 0x20ac]))')"
fx face "$ALIB/plainface" "Plain Face" "PlainFace-Regular.ttf" "$ALLT" 400 0 - ofl
fx face "$ALIB/slantface" "Slant Face" "SlantFace[wght].ttf" "$ALLT" 400 0 wght ofl
fx face "$ALIB/slantface" "Slant Face" "SlantFace-Italic[wght].ttf" "$ALLT" 400 1 wght ofl
applyp() { ASGARD_FONTS_DIR="$ALIB" "$BRAND" playground-apply "$@" >"$C.ap.out" 2>&1; echo $? >"$C.ap.code"; }
# shellcheck disable=SC2329
apcode() { [ "$(cat "$C.ap.code")" = "$1" ]; }
use apply0; applyp "$C" --by "Alex"
check "playground-apply with nothing saved is refused" apcode 2
use apply1; CH="$C/$ID_REL/choices"; TK="$C/$ID_REL/tokens.json"; mkdir -p "$CH"; fx draw mark "$SRC/logo.png"
python3 - "$CH" "$TK" <<'PY'
import json, sys
ch, tk = sys.argv[1:]
t = json.load(open(tk))
good = {"light": {"bg": "#FFFFFF", "surface": "#F5F5F5", "border": "#DDDDDD", "text": "#1A1A1A", "muted": "#555555", "accent": "#0B5FCC", "accent-text": "#0B5FCC", "on-accent": "#FFFFFF", "ok": "#1B6E20", "warn": "#8A5A00", "crit": "#B00020"},
        "dark": {"bg": "#121212", "surface": "#1E1E1E", "border": "#333333", "text": "#EDEDED", "muted": "#B0B0B0", "accent": "#6EA8FE", "accent-text": "#6EA8FE", "on-accent": "#121212", "ok": "#81C784", "warn": "#FFB74D", "crit": "#EF9A9A"}}
fonts = {r: {"id": i, "family": f, "licence": "OFL-1.1", "source": "https://example.org/" + i, "files": files, "weights": [{"min": 400, "max": 400}], "dir": i + "face"}
         for r, i, f, files in (("wordmark", "plain", "Plain Face", ["PlainFace-Regular.ttf"]), ("display", "plain", "Plain Face", ["PlainFace-Regular.ttf"]),
                                ("heading", "plain", "Plain Face", ["PlainFace-Regular.ttf"]), ("body", "slant", "Slant Face", ["SlantFace[wght].ttf", "SlantFace-Italic[wght].ttf"]),
                                ("ui", "plain", "Plain Face", ["PlainFace-Regular.ttf"]), ("mono", "slant", "Slant Face", ["SlantFace[wght].ttf", "SlantFace-Italic[wght].ttf"]))}
t.update({"light": good["light"], "dark": good["dark"]})
t["languages"] = ["en"]
focus_pairs = [("focus:light:accent", "#0B5FCC/#0B5FCC"), ("focus:light:ok", "#0B5FCC/#1B6E20"),
               ("focus:light:warn", "#0B5FCC/#8A5A00"), ("focus:light:crit", "#0B5FCC/#B00020"),
               ("focus:dark:accent", "#6EA8FE/#6EA8FE"), ("focus:dark:ok", "#6EA8FE/#81C784"),
               ("focus:dark:warn", "#6EA8FE/#FFB74D"), ("focus:dark:crit", "#6EA8FE/#EF9A9A")]
tokens = {**t, "type": {"fonts": {r: {"family": v["family"], "fallback": "sans-serif", "weights": [400], "files": "fonts/" + v["dir"], "licence": v["licence"], "source": v["source"]} for r, v in fonts.items()}, "scale": t["type"]["scale"]}, "accepted": []}
copy = [{"dir": "plainface", "files": ["PlainFace-Regular.ttf"]}, {"dir": "slantface", "files": ["SlantFace[wght].ttf", "SlantFace-Italic[wght].ttf"]}]
kept = [{"check": c, "value": v, "reason": "The ring sits outside the filled control, on the card."} for c, v in focus_pairs]
json.dump({"step": "playground", "choice": {}, "reason": "Done", "result": {"tokens": tokens, "kept": kept, "copy": copy}}, open(ch + "/playground.json", "w"))
PY
sumtk="$(sha256sum "$TK")"; applyp "$C" --by "Alex"
check "playground-apply writes the export into tokens.json when brand.py accepts it" apcode 0
check "tokens.json holds the new palette" fx json "$TK" 'd["light"]["accent"] == "#0B5FCC" and d["dark"]["bg"] == "#121212"'
check "and the typefaces, with their folders and licences" fx json "$TK" 'd["type"]["fonts"]["body"]["family"] == "Slant Face" and d["type"]["fonts"]["body"]["files"] == "fonts/slantface"'
check "the shipped font files are copied beside the identity, with their licence file" test -f "$C/$ID_REL/fonts/slantface/SlantFace[wght].ttf" -a -f "$C/$ID_REL/fonts/slantface/OFL.txt"
check "the generated CSS and web fonts are made again" says_all "$C.ap.out" "tokens.css" "web"
check "and the company's checks pass on the result" brand_check_passes "$C"
check "the apply says what it did" [ "$(sha256sum "$TK")" != "$sumtk" ]
python3 - "$CH" "$TK" <<'PY'
import json, sys
ch, tk = sys.argv[1:]
d = json.load(open(ch + "/playground.json")); d["result"]["tokens"]["light"]["muted"] = "#BBBBBB"; json.dump(d, open(ch + "/playground.json", "w"))
PY
sumbefore="$(sha256sum "$TK")"; applyp "$C" --by "Alex"
check "an export that fails a rule the founder did not keep is refused, with code 1" apcode 1
check "and names the failing pair" says "$C.ap.out" "muted on bg"
check "and tokens.json is left as it was" [ "$(sha256sum "$TK")" = "$sumbefore" ]
python3 - "$CH" <<'PY'
import json, sys
ch = sys.argv[1]
d = json.load(open(ch + "/playground.json"))
focus_pairs = [("focus:light:accent", "#0B5FCC/#0B5FCC"), ("focus:light:ok", "#0B5FCC/#1B6E20"),
               ("focus:light:warn", "#0B5FCC/#8A5A00"), ("focus:light:crit", "#0B5FCC/#B00020"),
               ("focus:dark:accent", "#6EA8FE/#6EA8FE"), ("focus:dark:ok", "#6EA8FE/#81C784"),
               ("focus:dark:warn", "#6EA8FE/#FFB74D"), ("focus:dark:crit", "#6EA8FE/#EF9A9A")]
d["result"]["kept"] = [{"check": "contrast:light:muted/bg", "value": "#BBBBBB/#FFFFFF", "reason": "Captions only."}, {"check": "contrast:light:muted/surface", "value": "#BBBBBB/#F5F5F5", "reason": "Captions only."}] + [{"check": c, "value": v, "reason": "The ring sits outside the filled control, on the card."} for c, v in focus_pairs]
json.dump(d, open(ch + "/playground.json", "w"))
PY
applyp "$C" --by "Alex"
check "the same export with the failures kept, with the founder's reason, is applied" apcode 0
check "they become accepted exceptions with who and when" \
  fx json "$TK" 'any(a["check"] == "contrast:light:muted/bg" and a["reason"] == "Captions only." and a["by"] == "Alex" and len(a["date"]) == 10 for a in d["accepted"])'
check "and the company's checks pass, the exceptions reported as accepted" brand_check_passes "$C"
applyp "$C"
check "playground-apply needs to know who accepts the exceptions" apcode 2
# Brand readiness (icon set tasks IS-T06): brand.py readiness answers the automatic part of RB-21 to RB-26 from the
# checks; an item not yet started is missing, never met, unlike brand.py check.
ready() { (cd "$C" && python3 .ouroboric/checks/brand.py readiness >"$C.rd.out" 2>&1); echo $? >"$C.rd.code"; }
# rd_json EXPRESSION: true of d, the readiness --json list
# shellcheck disable=SC2329
rd_json() { (cd "$C" && python3 .ouroboric/checks/brand.py readiness --json || true) | python3 -c 'import json, sys; d = json.load(sys.stdin); sys.exit(0 if eval(sys.argv[1]) else 1)' "$1"; }
# shellcheck disable=SC2329
rdcode() { [ "$(cat "$C.rd.code")" = "$1" ]; }
# shellcheck disable=SC2329
rd_status() { (cd "$C" && python3 .ouroboric/checks/brand.py readiness --json || true) | python3 -c 'import json, sys; want = dict(p.split("=") for p in sys.argv[1:]); got = {r["id"]: r["status"] for r in json.load(sys.stdin)}; ok = all(got.get(k) == v for k, v in want.items()); ok or print("readiness:", got); sys.exit(0 if ok else 1)' "$@"; }
check "a company with no icon set passes brand.py check" brand_check_passes "$C"
ready
check "and readiness reports RB-26 missing" says "$C.rd.out" "^RB-26: missing"
check "so readiness exits 1" rdcode 1
KEEPC="$C"; use rdnew; ready
check "a new company's readiness exits 1" rdcode 1
check "and reports RB-21 to RB-24 and RB-26 missing, and RB-25 n/a" rd_status RB-21=missing RB-22=missing RB-23=missing RB-24=missing RB-25=n/a RB-26=missing
check "each item a line, with the checks behind it and what a person judges" \
  says_all "$C.rd.out" "^RB-21: missing" "^RB-25: n/a" "checks: " "a person judges: "
check "while brand.py check passes the new company" brand_check_passes "$C"
check "--json gives id, status, checks, open and human for every item" \
  rd_json '[r["id"] for r in d] == ["RB-21", "RB-22", "RB-23", "RB-24", "RB-25", "RB-26"] and all(sorted(r) == ["checks", "human", "id", "open", "status"] and isinstance(r["checks"], list) and isinstance(r["open"], list) for r in d)'
check "and says what is open: the icon set is not chosen" \
  rd_json 'any("not chosen" in o for r in d if r["id"] == "RB-26" for o in r["open"])'
check "readiness is not part of run.sh" lacks_text "$C/.ouroboric/checks/run.sh" "readiness"
check "run.sh's brand step names the icons" says "$C/.ouroboric/checks/run.sh" "brand: contrast, fonts, foundations, components, icons, generated files"
C="$KEEPC"
# The icons (icon set tasks IS-T04): a new style for an open set is fetched again from the same pinned release.
AILIB="$T/iconlib-ap"; fx iconsets "$AILIB"; "$PY" -I "$HERE/../brand/pin_icon_sets.py" "$AILIB/source.json" "$T/icon-sets-ap.json" >/dev/null 2>&1
export ASGARD_ICON_SETS="$T/icon-sets-ap.json" ASGARD_ICONS_DIR="$T/icondl-ap"
"$BRAND" icons-fetch "$C" roundone >/dev/null 2>&1; outline_check="$(sha256sum <"$C/$ID_REL/icons/check.svg")"
python3 - "$CH" "$TK" <<'PY'
import json, sys
ch, tk = sys.argv[1:]
d = json.load(open(ch + "/playground.json")); t = json.load(open(tk))
d["result"]["tokens"]["components"]["icons"] = "filled"; d["result"]["tokens"]["icons"] = None
json.dump(d, open(ch + "/playground.json", "w"))
PY
applyp "$C" --by "Alex"
check "an export with another icon style is applied" apcode 0
check "the set's icons are fetched again in that style" [ "$(sha256sum <"$C/$ID_REL/icons/check.svg")" != "$outline_check" ]
check "tokens.json names the new style in the set and the components, and keeps the set" \
  fx json "$TK" 'd["icons"]["style"] == "filled" and d["components"]["icons"] == "filled" and d["icons"]["set"] == "roundone"'
check "and the company's checks pass, the icons with them" brand_check_passes "$C"
unset ASGARD_ICON_SETS ASGARD_ICONS_DIR
# Readiness, complete: the logo traced, the board made, every role, the foundations, the components and the icons.
logo; board; ready
check "a complete company's readiness exits 0" rdcode 0
check "and reports every company item met, RB-25 n/a" rd_status RB-21=met RB-22=met RB-23=met RB-24=met RB-25=n/a RB-26=met
check "and still names what a person judges" says "$C.rd.out" "^RB-26: met.*a person judges: "
cp "$C/$ID_REL/icons/LICENSE" "$T/icons-licence.keep"
printf 'Example Icons Pro licence. The customer may use the icons in its products. Seats: one.\n' >"$C/$ID_REL/icons/LICENSE"
board; ready
check "a flagged icon licence without its review leaves RB-26 missing" rd_status RB-26=missing RB-21=met
check "and readiness exits 1" rdcode 1
check "and says the licence needs a person" says "$C.rd.out" "needs a person"
python3 - "$TK" <<'PY'
import json, sys
t = json.load(open(sys.argv[1])); t["icons"]["licence"] = "LicenseRef-paid"; t["icons"]["licence_review"] = {"by": "Alex", "date": "2026-12-11"}
json.dump(t, open(sys.argv[1], "w"), indent=2)
PY
board; ready
check "with the review recorded, RB-26 is met" rd_status RB-26=met
cp "$T/icons-licence.keep" "$C/$ID_REL/icons/LICENSE"

# A brand Asgard did not create (B-462): the playground reads the role-shaped scale too — the leading it starts
# on is the one the tokens hold; the base and the ratio are not invented where the tokens carry none.
use roleplay; CH="$C/$ID_REL/choices"; TK="$C/$ID_REL/tokens.json"; PGP="$CH/playground.html"; mkdir -p "$CH"
cp -R "$T/play/$ID_REL/choices/." "$CH/"
fx draw mark "$SRC/logo.png"; fx role "$TK"
play "$C"
check "the playground is built on the role-shaped tokens" plcode 0
check "and the body's leading it starts on is the one the tokens hold" says "$PGP" 'name="f-leading" value="1.6" checked'
check "the base is not invented: it opens on the first candidate" says "$PGP" 'name="f-base" value="16" checked'
check "no 'As you have it' for the leading, which the tokens hold" lacks_text "$PGP" 'name="f-leading" value="yours"'

# A brand Asgard did not create (B-462): the playground reads a tokens.json whose type is a font family, not a
# scale, as the company's own: it opens on the defaults instead of crashing.
use playstring; CH="$C/$ID_REL/choices"; TK="$C/$ID_REL/tokens.json"; PGP="$CH/playground.html"; mkdir -p "$CH"
cp -R "$T/play/$ID_REL/choices/." "$CH/"
fx palette "$TK"; fx draw mark "$SRC/logo.png"
python3 - "$TK" <<'PY'
import json, sys
t = json.load(open(sys.argv[1])); t["type"] = "Inter"
json.dump(t, open(sys.argv[1], "w"))
PY
play "$C"
check "the playground opens on a folder whose tokens carry a font family as the type, not a scale" plcode 0

# An adopted brand: the palette round is the brand's own palette copied as-is and the founder keeps it, so a
# round preset and the saved palette are the same colours. The playground offers that palette once, as the
# company's own — twice under two names is one option that changes nothing, and the page check refuses it.
use playdup; CH="$C/$ID_REL/choices"; TK="$C/$ID_REL/tokens.json"; PGP="$CH/playground.html"; mkdir -p "$CH"
cp -R "$T/play/$ID_REL/choices/." "$CH/"
fx draw mark "$SRC/logo.png"
python3 - "$CH" <<'PY'
import json, sys
ch = sys.argv[1]
pal = json.load(open(ch + "/palette.json"))["result"]
rnd = {"round": 1, "presets": [{"id": "ouroboric", "name": "Ouroboric brand", "light": pal["light"], "dark": pal["dark"]}]}
json.dump(rnd, open(ch + "/palette-round-1.json", "w"))
PY
play "$C"
check "the playground is built when the round's only preset is the saved palette itself" plcode 0
check "and that palette is offered once, not twice" \
  fx page "$PGP" '[p["id"] for p in d["presets"]] == ["yours"]'
check "and the page passes the page check" check_page "$PGP"
python3 - "$CH" <<'PY'
import json, sys
ch = sys.argv[1]
pal = json.load(open(ch + "/palette.json"))["result"]
other = {"light": {**pal["light"], "accent": "#FF4F00"}, "dark": {**pal["dark"], "accent": "#FF4F00"}}
rnd = {"round": 1, "presets": [{"id": "ouroboric", "name": "Ouroboric brand", "light": pal["light"], "dark": pal["dark"]},
                                {"id": "ember", "name": "Ember", **other}]}
json.dump(rnd, open(ch + "/palette-round-1.json", "w"))
PY
play "$C"
check "a round preset of different colours is still offered, after the company's own" \
  fx page "$PGP" '[p["id"] for p in d["presets"]] == ["yours", "ember"]'
check "and the page still passes the page check" check_page "$PGP"

# The founder chose the foundations on their own page; the playground is where they change anything once more,
# so it starts from those choices, not from the tokens they have not been applied to yet.
use playseed; CH="$C/$ID_REL/choices"; TK="$C/$ID_REL/tokens.json"; PGP="$CH/playground.html"; mkdir -p "$CH"
cp -R "$T/play/$ID_REL/choices/." "$CH/"
fx draw mark "$SRC/logo.png"
python3 - "$CH" "$TK" <<'PY'
import json, sys
ch, tk = sys.argv[1], sys.argv[2]
t = json.load(open(tk))
t["type"]["scale"].update({"base": 16, "ratio": 1.2})
t["type"]["scale"].setdefault("lineHeight", {})["body"] = 1.6
t["target"] = 24
json.dump(t, open(tk, "w"), indent=2)
saved = {"type": {"scale": {"base": 18, "ratio": 1.333, "minimum": 16,
                            "sizes": {"small": 14, "body": 18, "h3": 24, "h2": 32, "h1": 42.6, "display": 56.8, "display-xl": 75.8},
                            "lineHeight": {"body": 1.5, "heading": 1.2, "display": 1.1}}},
         "space": [8, 12, 16, 24, 32, 48, 64], "radius": {"sm": 2, "md": 4, "lg": 6, "button": 4},
         "elevation": {"card": "0 2px 4px rgba(0, 0, 0, .08), 0 10px 28px rgba(0, 0, 0, .12)", "overlay": "0 16px 48px rgba(0, 0, 0, .24)"},
         "motion": {"duration": 150, "easing": "cubic-bezier(.2, 0, 0, 1)", "distance": 4, "reduced": "none"},
         "focus": {"role": "accent", "width": 3, "offset": 2, "on-accent-role": "on-accent"},
         "target": 44, "target-touch": 44, "breakpoints": [640, 960, 1280], "kept": []}
json.dump({"step": "foundations", "choice": {}, "reason": "", "result": saved}, open(ch + "/foundations.json", "w"))
PY
play "$C"
check "the playground is built with a saved foundations choice in the folder" plcode 0
check "and it opens on the founder's saved foundations, not the tokens': body size 18 where the tokens hold 16" \
  says "$PGP" 'name="f-base" value="18" checked'
check "and the saved scale and leading" \
  fx page "$PGP" '"name=\"f-ratio\" value=\"1.333\" checked" in html and "name=\"f-leading\" value=\"1.5\" checked" in html'
check "and the saved pointer size" says "$PGP" 'name="f-target" value="44" checked'
check "and the result it hands back carries the saved scale" \
  fx browse "$PGP" 'window.__choiceResult().tokens.type.scale.base === 18 && window.__choiceResult().tokens.type.scale.ratio === 1.333 && window.__choiceResult().tokens.target === 44'
check "and the page passes the page check" check_page "$PGP"

# The message colours are graded like every other colour — as text on the background, on a surface and on their
# own tints — so the playground offers a value of their own for them too, not only inside the preset.
use playmsg; CH="$C/$ID_REL/choices"; TK="$C/$ID_REL/tokens.json"; PGP="$CH/playground.html"; mkdir -p "$CH"
cp -R "$T/play/$ID_REL/choices/." "$CH/"
fx draw mark "$SRC/logo.png"
play "$C"
check "the playground is built with the message colours in the saved palette" plcode 0
check "and it offers a value of their own for the message colours" \
  fx browse "$PGP" '["ok", "warn", "crit"].every(k => document.querySelector("input[data-choice-field=custom-" + k + "]"))'
check "and a warn set too light there opens its contrast check, and a readable one closes it" \
  fx browse "$PGP" '(() => { const f = document.querySelector("input[data-choice-field=custom-warn]"); f.value = "#BBBBBB | #666666"; f.dispatchEvent(new Event("input", {bubbles: true})); const open = window.__checks().some(c => c.id === "contrast:light:warn/surface" && !c.pass); f.value = "#8A5A00 | #666666"; f.dispatchEvent(new Event("input", {bubbles: true})); const shut = window.__checks().some(c => c.id === "contrast:light:warn/surface" && c.pass); return open && shut; })()'
check "and the page passes the page check" check_page "$PGP"

# The tools are generic: the words of one trade, and the habits of one company's rehearsal, do not belong in them.
# shellcheck disable=SC2329
tools_use_no_trade_words() { ! grep -rniE "book a date|photograph|price card|social post|portrait|wedding|gallery cover" "$HERE/../brand" --include=*.py --include=*.json --include=*.sh | grep -v "faces-source.json\|faces.json" | grep -q .; }
check "the tools' wording names no trade: no booking, no photographs, no price cards" tools_use_no_trade_words
fi

echo "end of suite: every check ran"
if [ "$checks" -eq 0 ]; then echo "FAIL no checks ran" >&2; exit 1; fi
exit "$fail"
