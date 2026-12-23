#!/usr/bin/env bash
# Tests for the kickstart guide: docs/3-using/kickstart-guide.md (design system tasks DS-T01). The guide describes the tools as built,
# so every command it names must exist, every command must be named, and it names no company; and the Map's brand tools bullet in AGENTS.md
# names every brand.sh command and every scripts/brand Python module.   scripts/tests/guide.test.sh
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$HERE/../.."
GUIDE="$ROOT/docs/3-using/kickstart-guide.md"
AGENTS="$ROOT/AGENTS.md"
fail=0
check() { local d="$1"; shift; if "$@"; then echo "ok   $d"; else echo "FAIL $d"; fail=1; fi; }
# shellcheck disable=SC2329 # these run through check
says() { grep -q -- "$1" "$GUIDE"; }
# shellcheck disable=SC2329
quiet() { ! grep -qiE -- "$1" "$GUIDE"; }
# the commands of brand.sh, from its case list; the checks of brand.py, from its usage text
# shellcheck disable=SC2329 # these run through check
sh_commands() { grep -oE '^  [a-z-]+\)' "$ROOT/scripts/brand.sh" | tr -d ' )' | grep -vE '^(\*)$'; }
# shellcheck disable=SC2329
py_commands() { grep -oE 'brand\.py ([a-z-]+)' "$ROOT/templates/company/core/.ouroboric/checks/brand.py" | awk '{print $2}' | sort -u; }
# The Map's brand tools bullet in AGENTS.md (from its heading to the next bullet), and its backticked
# brand.sh usage list: commands are space-delimited there and modules are backticked in the bullet, so
# " palette " matches neither palette-page nor palette.py, and a parenthetical mention is not the list.
# shellcheck disable=SC2329 # these run through check
map_bullet() { awk '/^- The brand tools of step 6:/{p=1} p&&/^- /&&!/^- The brand tools of step 6:/{exit} p' "$AGENTS"; }
# shellcheck disable=SC2329
map_usage() { map_bullet | awk '{ if (!p) { s=index($0, "`scripts/brand.sh "); if (!s) next; p=1; $0=substr($0, s+1) } if ((e=index($0, "`"))) { print substr($0, 1, e-1); exit } print }'; }
# shellcheck disable=SC2329
brand_py_modules() { local f; for f in "$ROOT"/scripts/brand/*.py; do printf '%s\n' "${f##*/}"; done; }
# shellcheck disable=SC2329
every_sh_command_is_named() {
  local missing=0 c
  while read -r c; do
    grep -q "brand\.sh $c" "$GUIDE" || { echo "not named: brand.sh $c"; missing=1; }
  done < <(sh_commands)
  return "$missing"
}
# shellcheck disable=SC2329
every_named_sh_command_exists() {
  local bad=0 c
  while read -r c; do
    sh_commands | grep -qx "$c" || { echo "no such command: brand.sh $c"; bad=1; }
  done < <(grep -oE 'brand\.sh [a-z-]+' "$GUIDE" | awk '{print $2}' | sort -u)
  return "$bad"
}
# shellcheck disable=SC2329
every_named_py_command_exists() {
  local bad=0 c
  while read -r c; do
    py_commands | grep -qx "$c" || { echo "no such check: brand.py $c"; bad=1; }
  done < <(grep -oE 'brand\.py [a-z-]+' "$GUIDE" | awk '{print $2}' | sort -u)
  return "$bad"
}
# shellcheck disable=SC2329
every_sh_command_is_named_in_map() {
  local missing=0 c
  while read -r c; do
    map_usage | grep -qF -- " $c " || { echo "not named in the Map: brand.sh $c"; missing=1; }
  done < <(sh_commands)
  return "$missing"
}
# shellcheck disable=SC2329
every_brand_py_module_is_named_in_map() {
  local missing=0 m tick
  tick="$(printf '\140')"
  while read -r m; do
    map_bullet | grep -qF -- "${tick}$m${tick}" || { echo "not named in the Map: scripts/brand/$m"; missing=1; }
  done < <(brand_py_modules)
  return "$missing"
}

check "the guide exists" test -f "$GUIDE"
check "with the front matter of a guide" head -8 "$GUIDE" | grep -q "^style: guide"
for n in 1 2 3 4 5 6 7 8 9; do check "it has a section for step $n" says "^## Step $n\b"; done
for s in a b c d e f g h; do check "step 6 has its sub-step 6$s" says "^### 6$s\b"; done
check "6f is the icon set" says "^### 6f Icons"
# shellcheck disable=SC2329
names_the_stops() { local tick; tick="$(printf '\140')"; grep -q "${tick}charter${tick}" "$GUIDE" && grep -q "${tick}brand${tick}" "$GUIDE" && grep -qi 'readiness' "$GUIDE"; }
check "it names the three stops: charter, brand and readiness" names_the_stops
check "every brand.sh command of the tools is named in the guide" every_sh_command_is_named
check "every brand.sh command the guide names exists" every_named_sh_command_exists
check "every brand.py check the guide names exists" every_named_py_command_exists
check "every brand.sh command of the tools is named in the Map's brand tools bullet" every_sh_command_is_named_in_map
check "every scripts/brand Python module is named in the Map's brand tools bullet" every_brand_py_module_is_named_in_map
# shellcheck disable=SC2329
each_step_has_its_parts() {
  python3 - "$GUIDE" <<'PY'
import re, sys
text = open(sys.argv[1], encoding="utf-8").read()
parts = re.split(r"^## ", text, flags=re.M)[1:]
steps = {m.group(1): body for body in parts if (m := re.match(r"Step (\d)\b", body))}
need = ("**Ask**", "**Write**", "**Run**", "**Approve**")
bad = [(n, w) for n in "123456789" for w in need if n not in steps or w not in steps[n]]
for n, w in bad: print(f"step {n} lacks {w}")
sys.exit(1 if bad else 0)
PY
}
check "for each step it says what to ask, what to write, what to run and what the founder approves" each_step_has_its_parts
check "it says how a choice is saved: where, and by which command" says "brand.sh serve"
check "it says the founder never needs a terminal" grep -qi "terminal" "$GUIDE"
# The names of the companies Asgard has served are private: they are never in this repository. When the operator keeps a list of them
# (one per line) and points ASGARD_PRIVATE_NAMES at it, the guide is checked against it; without one, only the generic checks run.
# shellcheck disable=SC2329
names_no_company() { [ -z "${ASGARD_PRIVATE_NAMES:-}" ] || [ ! -f "$ASGARD_PRIVATE_NAMES" ] || ! grep -qiFf "$ASGARD_PRIVATE_NAMES" "$GUIDE"; }
check "it names no company or person from the operator's private list (when there is one)" names_no_company
check "it names no private path" quiet '/home/|~/|\.claude'
check "it says nothing is final until the founder approves" says "approve"
# B-586: the guide names only tools that exist. Asgard has no rename script and no check of the whole readiness list.
check "it names no rename script" quiet 'the rename script'
check "step 4 says the placeholder is renamed by hand" says "replaces each one by hand"
check "it names no readiness check that does not exist" quiet 'the readiness check\b'
# shellcheck disable=SC2329
step9_says() { awk '/^## Step 9/{p=1; next} /^## /{p=0} p' "$GUIDE" | grep -q -- "$1"; }
check "step 9 runs brand.py readiness" step9_says "brand.py readiness"
check "step 9 says no tool checks the items that are not of the brand" step9_says "No tool checks the other items"
check "and copies its lines into the assessment" step9_says "copies its lines"
check "a company assessed before the design system reruns it and adds the rows it lacks" step9_says "adds the rows it lacks"
# shellcheck disable=SC2329 # these run through check
step6_says() { awk '/^## Step 6:/{p=1; next} /^## /{p=0} p' "$GUIDE" | grep -q -- "$1"; }
# shellcheck disable=SC2329
step6_says_both_adopt_paths() { step6_says "script-led" && step6_says "brand.sh adopt" && step6_says "adopt-brand"; }
check "step 6 says both adopt paths" step6_says_both_adopt_paths
check "step 6 names the adopt-brand skill" step6_says "skills/adopt-brand/SKILL.md"
check "step 6 says a foreign brand is not written to" step6_says "nothing is written to the real brand"
SKILL="$ROOT/skills/adopt-brand/SKILL.md"
# shellcheck disable=SC2329 # these run through check
skill_bullet() { awk -v pat="$1" 'index($0, pat) {f=1; print; next} f && /^- `brand.sh/ {f=0} f' "$SKILL"; }
# shellcheck disable=SC2329
skill_foundations_has_base() { skill_bullet 'brand.sh foundations-page' | grep -q 'base.*null'; }
# shellcheck disable=SC2329
skill_type_page_has_no_base() { ! skill_bullet 'brand.sh type-page' | grep -q 'base.*null'; }
check "the adopt-brand skill puts the base question on foundations, not type" skill_foundations_has_base
check "and the type page bullet carries no base question" skill_type_page_has_no_base
check "the skill enumerates the COLOURS set" grep -q 'COLOURS' "$SKILL"
check "and the SIZES and LEADINGS sets" grep -q 'LEADINGS' "$SKILL"
check "the skill locates brand files wherever they live, not only in the Asgard layout" grep -q 'wherever they live' "$SKILL"
check "and assembles the Asgard layout only in the staging copy" grep -q 'assemble that layout in the staging copy' "$SKILL"
check "the skill runs the full flow in order, not a subset" grep -q 'full flow in order' "$SKILL"
check "and copies the palette as-is, warnings presented not acted on" grep -q 'copied as-is' "$SKILL"
exit "$fail"
