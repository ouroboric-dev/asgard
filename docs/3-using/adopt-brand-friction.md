---
title: Adopt-brand friction
status: draft
date: 2026-12-18
style: reference
related:
  - [The kickstart guide](kickstart-guide.md)
  - [Product charter](../1-product/charter.md)
---

# Adopt-brand friction

The points where the skill text, the tools and the data disagreed with each other, or with the flow, during the
first end-to-end `adopt-brand` run (Ouroboric, December 2026). The run itself ended green: the company's full brand
check suite exits 0 and readiness RB-21, RB-22, RB-23, RB-24 and RB-26 are met. What follows are the seams a second
run should not have to notice on its own — not failures of the system. Each item: what happened, the evidence, and a
fix direction.

## 1. The logo has no page when the company already has a logo

The flow says the founder runs "logo, palette, type, foundations, icons, playground, brand stop — one page at a
time", and the tools list names `logo-prep` and `logo-proposals`. Both serve a company that has no logo yet. A
company that already has one — Ouroboric did — has no page: there is no logo page builder (`scripts/brand/` holds
`typepage.py`, `palettepage.py`, `foundationspage.py`, `iconspage.py`, but no `logopage.py`, and `brand.sh` has no
logo-page entry), and the run's logo decision — use the located logo as it is — left no record in `choices/` (there
is no `logo.json`). The agent copied the existing files to the canonical names (`logo.svg`, `logo-dark.svg`) by
hand, and nothing in the layout shows the decision was made.

Fix direction: a logo page for the "use the located logo as it is" decision — it shows the located files and saves
the decision like every other page — or skill text that says the existing-logo path has no page and names where the
decision is recorded.

## 2. The palette's kept records diverge from the final tokens

`choices/palette.json` records `kept: ["contrast:light:warn/surface"]` beside the page-time palette (light warn
`#9A6700` — 4.46:1 on surface, under the 4.5 minimum). The founder then resolved the warning by colour, not by
exception: the final light warn is `#916100` and ok `#197B35`, and the final palette passes. But
`tokens.json`'s `accepted` only knows keeps re-recorded at the playground apply — it carries the one structural
exception (`focus:light:on-accent`) and nothing about the palette page. Two records that cannot be reconciled from
`tokens.json` alone: `palette.json` claims a kept shortfall the final palette does not have, and a reader of
`tokens.json` cannot see the palette page ever reported one.

Fix direction: at apply time, drop or update kept entries the final palette resolves, and record how each was
resolved — colour change, exception, or still kept.

## 3. `unused_exceptions()` always reports "no longer needed"

`unused_exceptions()` in `.ouroboric/checks/brand.py` reloads tokens with `load_tokens()` — which has no cache
(brand.py:114) — and compares `id(e)` against `USED`, a set built from a different load during the check run. Fresh
objects have fresh ids, so every accepted exception is reported as "no longer needed", including one the same run
just used: this run's focus exception was accepted at the playground, used by the contrast check, and still reported
("the accepted exception for focus:light:on-accent (#0B0D12/#0B0D12) is no longer needed"). The line is
informational — it prints after the exit code is set — but it is wrong in exactly the case that matters, and it
trains readers to ignore it.

Fix direction: compare entries by content (`check`, `value`, `reason`) instead of by `id`, or pass the loaded
entries through to `unused_exceptions()`.

## 4. The icon minimum list is canonical; an early fetch fails with a message that names no remedy

`ICON_MINIMUM` requires canonical role names — `fit`, `file`. A company whose icon folder predates the canonical
list (Ouroboric's held `maximize.svg` and `file-text.svg`, Lucide's own names for those roles) fails the suite with
"icons: the minimum list lacks fit, file" — a message that does not name the remedy. `brand.sh icons-fetch DIR
lucide` fixed it: it wrote the canonical minimum set, kept the resolvable extras, and re-declared the same set in
`tokens.json`. Two follow-ons: the failure message should point at `icons-fetch`; and `icons-fetch` rewrites
`tokens.json`, which makes `board.md` stale — the board-fresh check then fails ("board.md: out of date with its
inputs") until the board is rebuilt. The documented order (apply → CSS → board) does not mention that a later
`icons-fetch` re-stales the board.

Fix direction: name the remedy in the icon check's failure message; document "fetch, then rebuild the board".

## 5. The playground wins, but the saved choices do not follow

`playground-apply` is the last authority — the founder's rule for the run, and the sane one. But nothing updates
the choice files the playground supersedes: `tokens.json` carries `display: Cinzel` while `choices/type.json` still
records `type-display: fjallaone`, and the playground's dark custom accent-text `#F24B00` appears in no choice file
(`palette.json`'s saved dark accent-text is `#FF4F00`). The "apply only from saved choices" invariant therefore
needs an unwritten exception, and a reader of `choices/` gets a different brand than the tokens.

Fix direction: `playground-apply` updates the choice files it supersedes, or writes an override record beside them,
so `choices/` stays the single source of truth.

## 6. DESIGN.md drifts silently after adoption

`DESIGN.md` is "written once, then edited by hand" — `design-md` refuses to rewrite an existing file. But the
adoption changes the tokens underneath it, and nothing says the hand-edited content is now stale. This run's suite
passed with a `DESIGN.md` whose front matter contradicts the applied tokens: display "Fjalla One" (tokens: Cinzel),
wordmark weight 800 (tokens: 600), dark accent-text `#FF4F00` (tokens: `#F24B00`) — and whose prose still names
Fjalla One for page titles. The front matter is the generated part; comparing it against the tokens is mechanical,
and no check does.

Fix direction: a freshness check that compares `DESIGN.md`'s front matter against `tokens.json` and ignores the
hand-edited prose, or a `design-md` refresh mode that updates the generated part in place.

## 7. The playground keep box says "Why? (optional)"; apply requires a reason

The keep box on the playground labels the reason optional, but `playground-apply` refuses a keep without one.
Filed as B-482 in the yggdrasil backlog (ouroboric-dev/yggdrasil#328, open); the fix direction there is that the
page should require the reason.

## 8. Ergonomics for the agent and for CI

Three small ones from the run:

- `brand.sh check-page DIR PAGE` needs an absolute path for PAGE; a relative path fails without saying so.
- The check suite needs the brand venv (fontTools, Brotli). Plain `python3` exits 2 with an import error that does
  not name the venv; CI and humans need a documented way to build it.
- Driving the playground headlessly needs knowledge of its internal selectors — the focus radio's `name`, the
  `data-choice-field` custom-colour inputs and their `LIGHT|DARK` value format, `window.__checks()` and
  `window.__keep()`. A documented, stable surface would serve agents and tests.

## What worked

Worth saying, so the fixes above do not break it: the checks caught real staleness at every step. Board-fresh caught
the state after `icons-fetch`; the icon check caught the canonical names; the contrast checks drove the colour
decisions; readiness answered from the artefacts, not from promises. The seams above are the places where a human
or an agent had to notice without help.
