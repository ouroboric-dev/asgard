#!/usr/bin/env bash
# Tests for new-company.sh: it scaffolds a company umbrella from templates/company.   scripts/tests/new-company.test.sh
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
NEW="$HERE/../new-company.sh"
T="$(mktemp -d)"
trap 'rm -rf -- "$T"' EXIT
fail=0
check() { local d="$1"; shift; if "$@"; then echo "ok   $d"; else echo "FAIL $d"; fail=1; fi; }
# shellcheck disable=SC2329 # has and none run through check
has() { [ -f "$1/$2" ]; }
# shellcheck disable=SC2329
none() { ! grep -rq -- "$2" "$1"; }

# The default: core and the Yggdrasil add-on, one founder.
"$NEW" --name "Example Studio" --date 2026-10-26 "$T/a" >"$T/a.out" 2>&1
check "the default scaffold succeeds" [ $? -eq 0 ]
check "it writes the core: charter" has "$T/a" docs/1-company/charter.md
check "it writes the core: customers and offer" has "$T/a" docs/1-company/customers-and-offer.md
check "it writes the core: accounts inventory" has "$T/a" docs/1-company/accounts.md
check "it writes the core: voice guide" has "$T/a" docs/7-branding/voice/README.md
check "it writes the core: design tokens" has "$T/a" docs/7-branding/identity/tokens.json
check "it writes the core: AGENTS.md" has "$T/a" AGENTS.md
check "the Yggdrasil add-on is on by default" has "$T/a" .ouroboric/standards.yaml
check "the standards link the docs standard where it lives" grep -q "^  docs-standard: standards/docs.md$" "$T/a/.ouroboric/standards.yaml"
check "the standards link the writing styles where they live" grep -q "^  writing-styles: standards/writing.md$" "$T/a/.ouroboric/standards.yaml"
check "the standards link no document that moved" none "$T/a/.ouroboric" "4-ways-of-working/\(docs-standard\|writing-styles\)"
check "the tracker add-on is off by default: no task-tracker page" [ ! -e "$T/a/docs/4-ways-of-working/task-tracker.md" ]
check "the tracker add-on is off by default: no task workflow" [ ! -e "$T/a/.github/workflows/task.yml" ]
check "the open-source add-on is off by default" [ ! -e "$T/a/docs/1-company/legal/licences.md" ]
check "one founder gets no founders' agreement" [ ! -e "$T/a/docs/1-company/founders-agreement.md" ]
check "every placeholder is filled" none "$T/a" "{{"
check "the name is filled in" grep -q "Example Studio" "$T/a/docs/1-company/charter.md"
check "the date is filled in" grep -q "^date: 2026-10-26$" "$T/a/docs/1-company/charter.md"
check "the template's version is recorded" grep -q "^template: " "$T/a/.ouroboric/company.yaml"
check "the add-ons are recorded" grep -q "^addons: \[yggdrasil\]$" "$T/a/.ouroboric/company.yaml"
check "no configuration file at the root" [ ! -e "$T/a/asgard.yaml" ]
# The founder's files never name the factory or its parts; what the factory needs stays in .ouroboric/.
leaks() { grep -rIliE --exclude-dir=.ouroboric "(^|[^.])\b(asgard|yggdrasil|ouroboric|ygg|odin|gungnir|gleipnir|jormungandr|havamal|voluspa|niflheim|helheim|midgard|realm)\b" "$1"; }
check "no file outside .ouroboric/ names the factory (default)" [ -z "$(leaks "$T/a")" ]
# Inside .ouroboric/ the wording is generic: a part of the factory is named only in a setting for that part (the
# add-ons a company has, the names the names check looks for).
internal='(^|[^.])\b(asgard|yggdrasil|ygg|odin|gungnir|gleipnir|jormungandr|havamal|voluspa|niflheim|helheim|midgard|realm|ginnungagap)\b|scripts/'
# shellcheck disable=SC2329 # inner runs through check
inner() { local f; while IFS= read -r -d '' f; do
  case "$f" in */names-check.sh) continue ;; esac
  grep -vE '^addons: ' "$f" | grep -qiE "$internal" && echo "$f"; done < <(find "$1/.ouroboric" -type f -print0); }
check "inside .ouroboric/, no file names a part of the factory outside its settings" [ -z "$(inner "$T/a")" ]
check "the tokens are valid JSON" python3 -c "import json,sys; json.load(open(sys.argv[1]))" "$T/a/docs/7-branding/identity/tokens.json"
# The icon set (icon set tasks IS-T04): no set until step 6f, a folder that says what goes in it, and readiness RB-26 open.
check "the tokens name no icon set until step 6f" \
  python3 -c "import json,sys; d = json.load(open(sys.argv[1])); sys.exit(0 if 'icons' in d and d['icons'] is None else 1)" "$T/a/docs/7-branding/identity/tokens.json"
check "the icons folder says what goes in it" has "$T/a" docs/7-branding/identity/icons/README.md
check "and names the minimum list and the text colour" grep -q "currentColor" "$T/a/docs/7-branding/identity/icons/README.md"
check "the identity page points to the icons" grep -q "icons/README.md" "$T/a/docs/7-branding/identity/README.md"
cp -R "$T/a" "$T/a6f"; git -C "$T/a6f" init -q
(cd "$T/a6f" && python3 -I -B .ouroboric/checks/brand.py icons >"$T/a6f.out" 2>&1); echo $? >"$T/a6f.code"
check "a new company's icon check passes" [ "$(cat "$T/a6f.code")" = 0 ]
check "and says readiness RB-26 is open until step 6f" grep -q "RB-26 is open" "$T/a6f.out"

# Add-ons on and off.
"$NEW" --name "Two Hands" --date 2026-10-26 --no-yggdrasil --open-source --founders 2 "$T/b" >/dev/null 2>&1
check "no Yggdrasil add-on when turned off" [ ! -e "$T/b/.ouroboric/standards.yaml" ]
check "core keeps a ways-of-working page without it" has "$T/b" docs/4-ways-of-working/README.md
check "the open-source add-on when turned on" has "$T/b" docs/1-company/legal/licences.md
check "two founders get a founders' agreement" has "$T/b" docs/1-company/founders-agreement.md
check "the add-ons are recorded in order" grep -q "^addons: \[open-source, founders\]$" "$T/b/.ouroboric/company.yaml"
check "no file outside .ouroboric/ names the factory (every add-on)" [ -z "$(leaks "$T/b")" ]

# The tracker add-on, opt-in.
"$NEW" --name "Tracker Co" --date 2026-10-26 --no-yggdrasil --tracker "$T/h" >"$T/h.out" 2>&1
check "the --tracker scaffold succeeds" [ $? -eq 0 ]
check "it writes the task-tracker page" has "$T/h" docs/4-ways-of-working/task-tracker.md
check "it writes the task workflow" has "$T/h" .github/workflows/task.yml
check "it replaces the rules placeholder with the lifecycle" has "$T/h" docs/4-ways-of-working/rules.md
check "the tracker add-on is recorded" grep -q "^addons: \[tracker\]$" "$T/h/.ouroboric/company.yaml"
check "the task workflow uses a prefix-agnostic id" grep -qF '([a-z]+)-[a-z0-9]{3,8}(\.[0-9]+)*' "$T/h/.github/workflows/task.yml"
check "the tracker page leaves its specifics as placeholders" grep -q "{{TRACKER_REPO}}" "$T/h/docs/4-ways-of-working/task-tracker.md"
check "the rules page carries the lifecycle stages" grep -q "review" "$T/h/docs/4-ways-of-working/rules.md"
check "the tracker add-on ships no tracker script" [ ! -e "$T/h/scripts/beads.sh" ]
check "no file outside .ouroboric/ names the factory (--tracker)" [ -z "$(leaks "$T/h")" ]

# Refusals.
mkdir -p "$T/c" && echo x >"$T/c/keep"
"$NEW" --name "x" --date 2026-10-26 "$T/c" >/dev/null 2>&1
check "it refuses a folder that is not empty" [ $? -ne 0 ]
check "and leaves it as it was" [ "$(ls "$T/c")" = keep ]
"$NEW" --date 2026-10-26 "$T/d" >/dev/null 2>&1
check "it refuses a missing name" [ $? -ne 0 ]
"$NEW" --name "x" --date 26-10-2026 "$T/e" >/dev/null 2>&1
check "it refuses a date that is not YYYY-MM-DD" [ $? -ne 0 ]
"$NEW" --name 'a|b' --date 2026-10-26 "$T/f" >/dev/null 2>&1
check "it refuses a name with characters it can't place safely" [ $? -ne 0 ]
"$NEW" --name "x" --date 2026-10-26 --founders 0 "$T/g" >/dev/null 2>&1
check "it refuses zero founders" [ $? -ne 0 ]

exit "$fail"
