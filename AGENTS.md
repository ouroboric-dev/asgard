# AGENTS.md: Asgard

Asgard is a product of its own, beside Yggdrasil. It helps a person turn an idea into a company or a product that is
ready to build. This repository holds its docs, tools, skills and the templates Asgard copies into new companies.
Start with `docs/1-product/charter.md`.

## Invariants

These rules apply to every repo in this tree. They include the company invariants:
<https://github.com/ouroboric-dev/ouroboric/blob/main/AGENTS.md#invariants>
A child `AGENTS.md` may add rules; it must not loosen these.

1. Humans steer. Stop and ask when work would leave an approved charter, spec or plan.
2. Write the failing test first. A test that never failed proves nothing.
3. Never merge a pull request, and never push to `main`. Humans merge.
4. Never read, print or store secrets, tokens or keys.
5. Never weaken a guardrail: approval points, sandbox settings, policies, rulesets or security tests.
6. Direction is human. Draft and check charters; never approve them.
7. Readiness is evidence. Link every readiness item to its evidence, or mark it missing.
8. Asgard is not a lawyer. Scaffold legal material and flag what needs a qualified person; never
   present it as legal advice.

## Standards

This repo obeys these standards, merged from the top down. A lower one may add or tighten, never loosen.

1. [Ouroboric](https://github.com/ouroboric-dev/ouroboric/blob/main/standards/README.md)

## Map

- Direction: `docs/1-product/charter.md`.
- Tasks: work starts with a tracker item. The lifecycle is in the umbrella's `docs/2-engineering/task-tracker.md`;
  file and claim items with the `write-task` skill, through `scripts/beads.sh`.
- Templates copied into new companies: `templates/` (MIT).
- The company template: `templates/company/` (`core/` and one folder per add-on); scaffold it with
  `scripts/new-company.sh`, tested by `scripts/tests/new-company.test.sh`. Its docs render as pages on
  this machine only with `scripts/company-site.sh build|serve DIR`, tested by `scripts/tests/company-site.test.sh`
  (needs mkdocs with the Material theme). Its checks (`.ouroboric/checks/run.sh`, run by its CI) are tested by
  `scripts/tests/company-checks.test.sh`, and its brand checks (`.ouroboric/checks/brand.py`) by
  `scripts/tests/brand-checks.test.sh` (sections: `contrast`, `fonts`, `generated`, `foundations`, `board`,
  `accepted`, `type`, `webfonts`, `components`, `icons`; run one alone with
  `SHARD=<section> bash scripts/tests/brand-checks.test.sh`, unset runs them all).
  CI (`.github/workflows/ci.yml`, the check `test`) runs every
  `scripts/tests/*.test.sh` on each pull request.
- The brand tools of step 6: `scripts/brand.sh setup | adopt DIR | fonts DIR CANDIDATES.json | palette DIR ROUND.json | logo-prep [--mark] DIR IMAGE | logo-proposals DIR CANDIDATES.json [--choose ALT[:FACE]|saved] | palette-page DIR | type-page DIR CANDIDATES.json | foundations-page DIR [CANDIDATES.json] | icons-page DIR [--stage S] | icons-fetch DIR SET | icons-add DIR ROLE [NAME] | playground DIR [CANDIDATES.json] | playground-apply DIR --by NAME | reference DIR | serve DIR [--port N] | check-page DIR PAGE | logo DIR | board [--check] DIR | design-md DIR` (`scripts/brand/`: the
  pinned Python packages and resvg binaries, `logo.py`, `logoprep.py`, `proposals.py`, `choicepage.py`, `palettepage.py`, `typepage.py`, `foundationspage.py`, `playground.py`, `reference.py`, `recipes.py` (the component recipes and layout classes), `adopt.py` (adopt), `components.json` (the component variants), `foundations.json` (the default foundation candidates), `faces-source.json` and `faces.json` (the curated faces, by direction, and their pins), `pin_faces.py`, `icon-sets-source.json` and `icon-sets.json` (the curated icon sets, by style group, each pinned by its release archive), `pin_icon_sets.py`, `icons.py` (the icon sets' archives and their icons), `iconspage.py` (the icons pages), `iconfetch.py` (icons-fetch and icons-add), `serve.py`, `pagecheck.py`, `board.py`, `design.py`, `designmd.py` (design-md), `fonts.py`, `palette.py`), tested by `scripts/tests/brand.test.sh` with
  fixtures drawn by `scripts/tests/brand_fixtures.py`. Spec: yggdrasil
  `docs/2-engineering/specs/2026-10-26-brand-tools.md`.
- The kickstart guide, the journey as a procedure for the agent: `docs/3-using/kickstart-guide.md`, tested by `scripts/tests/guide.test.sh`
  (every command it names exists, every tool command is named in it and in the Map, and it names no company).
- Standards: <https://github.com/ouroboric-dev/ouroboric/tree/main/standards>
