---
name: adopt-brand
description: >
  Adopt a foreign brand into Asgard shape: inventory a brand Asgard did not
  create, map every field to its proposed Asgard value with its source
  verbatim, and prepare proposed defaults in staging only. Use when the user
  says "adopt this brand" of a brand Asgard did not create, or asks to bring
  an existing outside brand into the Asgard brand flow.
---

# Adopt a foreign brand

This skill prepares proposed defaults for a foreign brand. It does not apply
them. The founder then runs the full flow and can reselect everything.

## The two paths

- **Asgard-native companies stay script-led.** A company Asgard created keeps
  using `brand.sh adopt`; there is no inventory here. Gaps in that path are
  raised for the owner case by case, not worked around by this skill.
- **Foreign brands use this skill.** A brand Asgard did not create is
  inventoried and mapped below, in a staging copy only, and then handed to
  the founder's full flow.

## Inventory (read-only)

Locate the brand files first. They may live in completely different
formats and places from an Asgard company's — token JSON or CSS wherever
they already are, a DESIGN.md frontmatter, CSS custom properties, config
token files, logo and icon assets, docs naming them. Search the folder
for those sources wherever they live and record each exact path found;
never assume the brand already sits in Asgard's
`docs/7-branding/identity/` layout, and never invent a source path. If
no token source can be found, or two sources disagree, stop and ask —
that is a question row, not a discovery to guess through. The shorthand
source names in the table below name the kind of source; the mapping's
Source path column always carries the exact path found in this brand.

Read the brand as it is. Do not write to it while inventorying.

| Asgard field / decision | Source |
| --- | --- |
| Palette | `tokens.json` `light.*` / `dark.*`, verbatim |
| Font families and weights | `type.fonts.<role>` |
| Font licence | `type.licence` |
| Type sizes and leading | `type.scale.<step>.size\|leading\|role\|weight` |
| Space, radius, elevation, motion, focus, target, target-touch, breakpoints | The same-named keys in `tokens.json`, verbatim (`target` is the pointer size, `target-touch` the touch size) |
| Icons held | The located icon folder's `*.svg` stems vs `scripts/brand/icon-sets.json` `minimum`, reading the source set's own `names` map in that file first (a held stem that is the set's name for a minimum role satisfies the role by a rename copy); also the tokens `icons` entry and `icon-sizes`, wherever the tokens file was found |
| Logo | The located logo files, plus the Files table in the logo README/docs that name them |
| Readiness | Read-only `brand.py readiness\|foundations\|icons\|contrast` run against the brand — never `tokens --write` |

### Expected sets

Name these sets explicitly whenever a row is missing or extra:

- Palette `COLOURS` (template `brand.py` line 38): `bg`, `surface`, `border`,
  `text`, `muted`, `accent`, `accent-text`, `on-accent`, `ok`, `warn`, `crit`.
  A `COLOURS` role missing from `light.*` or `dark.*` becomes a question row;
  never invent a colour for it.
- Flat type sizes `SIZES` (template `brand.py` lines 396-397): `small`, `body`,
  `h3`, `h2`, `h1`, `display`, `display-xl`.
- Flat leadings `LEADINGS` (template `brand.py` lines 396-397): `body`,
  `heading`, `display`.

Source steps not in `SIZES` are preserved rows: the source record verbatim,
kept beside the flat scale in the staging tokens (the checks read only the
flat keys). Flat keys with no source step become question rows. Extra font
roles and missing palette roles become questions too, never silently dropped. The expected core font roles are `wordmark`, `display`,
`heading`, `body`, `ui`, `mono` (from `type.fonts.<role>`), every one of them
required. `dropcap` and `ornament` are expected optional roles: present only
where the brand uses one, absent where it does not. A source role named
`initial` is the drop cap under its source name — the stylised opening letter
of newspaper and journal writing — and maps to `dropcap`, recorded as a
rename row with the source value verbatim, never merged into `wordmark`. Any
other role in the source is a question row, preserved verbatim if the founder
keeps it.

## Mapping output

One row per decision:

| Proposed Asgard-shape value | Source path | Source value verbatim | Derivation rule | Status |
| --- | --- | --- | --- | --- |
| e.g. `light.bg` | `tokens.json` `light.bg` | the exact value in the file | verbatim | `verbatim` |

Status is one of `verbatim`, `derived`, `structural`, or `question`. Every
decision gets a row, including the ones that become questions — a question row
still shows its source path and source value verbatim, with the proposed
value `null` where no value can be derived, or the candidate proposal where
one exists (see Derivation rules). `structural` is a template-required key
with no source value, filled with its neutral template default: the proposed
value is that default, the derivation rule names the template and any
evidence (for `languages`, the language of the brand's own docs), and it is
never presented to the founder as a design question. `accepted` is always
structural `[]` — an absent list means no exceptions, and none are ever
written in the founder's name by this skill.

### Derivation rules

- `px`: a `rem` size converts as `rem` × 16; a `px` size is taken as-is; a
  plain number is taken as-is. Anything else (e.g. `em`, a colour, a keyword)
  becomes `null` plus a question row.
- Flat-scale proposal, following `scripts/brand/typepage.py` `scale_values`
  exactly: for a role-shaped scale, base = null and ratio = null. Those stay
  None, and nothing is invented. In particular:
  - `base` = null for role-shaped scales — this is a question for the founder
    on the page.
  - `ratio` = null for role-shaped scales.
  - `sizes[step]` = px(size), only for steps in `SIZES` (source:
    `type.scale.<step>.size`); a source step outside `SIZES` is preserved
    verbatim beside the flat scale, in the staging tokens and through apply.
    Propose, do not null, where a name-matched source exists: `sizes.small`
    has no source step named `small`, so propose px(`ui`) where a `ui` step
    exists, status `question` — the founder confirms or changes it on the
    foundations page; it is never adopted silently. A flat key with no
    analogue at all (no source `h1` step, whatever the prose calls its
    titles) stays `null`, status `question`.
  - `lineHeight.body` = `scale.body.leading` (source:
    `type.scale.body.leading`).
  - `lineHeight.display` = `scale.display.leading` (source:
    `type.scale.display.leading`), status `derived`: the name-matched step
    feeds it; a larger sibling step (`display-xl`) does not compete.
  - `lineHeight.heading` has no flat source key: propose
    `scale.h2.leading` where an `h2` step exists, status `question` — the
    flat heading leading is the h2 leading in Asgard's recipes, and the
    founder confirms it on the foundations page.
- Same-named foundation keys (`space`, `radius`, `elevation`, `motion`,
  `focus` — including the optional `focus.on-accent-role` where the source
  sets one — `target`, `target-touch`, `breakpoints`) and palette values are
  `verbatim`.
- Template-required keys with no source value (`accepted`, `languages`,
  `type.scale.minimum`, and any `components` choice the source does not
  name) are `structural`: propose the template tokens' own neutral default,
  naming it in the derivation rule. They appear in staging so the checks can
  run; the founder reselects what has a page (components, scale) there.
- Ambiguity is always a question, not a default: icon-name mismatches the
  source set's `names` map does not settle, `em` sizes, and extra keys with
  no Asgard field all become question rows.

### Verify the mapping against the pages

A mapping row is not finished when its value is proposed; it is finished when
you have checked that the flow can actually carry it:

- **Candidates:** check each proposed foundation value against
  `scripts/brand/foundations.json` and note the exact candidate it matches
  (`space` comfortable, `radius` sharp…). A value no candidate matches (a
  focus of role `text` at width 3, where the candidates are text/2,
  accent/2 and accent/3) keeps its `verbatim`/`derived` status but gains an
  explicit note: no exact candidate — the page offers the nearest only, and
  the founder decides between the nearest and keeping the failure with a
  reason on the page. Never relabel such a value to the nearest candidate
  yourself.
- **Icons:** check held stems against the template check's role-named files
  as well as the `minimum` list, using the source set's `names` map from
  `icon-sets.json` to settle renames before calling a stem missing.
- **CSS contract:** locate the brand's own generated CSS (`tokens.css` or
  its source) and list every variable whose name the Asgard-generated CSS
  would change or drop (a brand's `--accent` becomes `--color-accent`;
  global `--weight-strong` and per-role `-minor` weights have no generated
  equivalent; em sizes become px). These lines are the keep/revert cost of
  the adopted format: report them with the mapping, grouped, before staging
  any defaults.

## Guardrails

- Prepared defaults live only in a staging copy or worktree. Never write the
  real brand from this skill.
- Never rename or delete brand files, regenerate canonical CSS, or create an
  adapter or manifest for the foreign brand.
- Never write `accepted[]` exceptions, and never act `--by` the founder.
  Only the founder approves an exception, on a page, recording the check id,
  the value, the founder's reason, the founder's name, and the date.
- Readiness checks are read-only: `brand.py readiness|foundations|icons|contrast`
  against the brand, never `brand.py tokens --write`.

## After the inventory: the founder reselects

If the located sources do not already sit in Asgard's company layout,
assemble that layout in the staging copy (copies only, never moves) from
the located files, so `brand.sh adopt` and the pages can open there. The
real folder keeps its own format, untouched.

Hand the staging copy to the founder. The founder runs the full flow in order —
logo, palette, type, foundations, icons, playground, brand stop — one page
at a time, saving each page's choice before moving to the next. Do not
subset the flow, reorder it, or substitute direct token edits for a page:
a decision the flow has a page for is made on that page. The prepared
defaults are proposals the founder may overturn on any page:

- `brand.sh serve` — serve the choice pages so the founder's choices are saved.
- `brand.sh check-page DIR PAGE` — check a choice page before relying on it.
- `brand.sh logo-prep` and `brand.sh logo-proposals` — the logo.
- `brand.sh palette-page` — the palette, copied as-is from the founder's tokens as the
  starting point. Asgard presents warnings (contrast, pairs) and leaves the
  decision to the founder; it never changes a colour to silence a warning.
- `brand.sh type-page` — the type.
- `brand.sh foundations-page` — body size, type scale, line height, space,
  radius, elevation, motion, focus, target, and breakpoints, including the
  `base` = null question.
- `brand.sh icons-page` — the icon set.
- `brand.sh playground` and `brand.sh playground-apply` — the assembled
  system, applied only as the founder directs.
- The brand stop, where the founder approves the brand.

Stop after preparing the proposed defaults in staging and the mapping rows.
Applying the brand, converting its files, and creating any adapter or
manifest are out of scope for this skill.
