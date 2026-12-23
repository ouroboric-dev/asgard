---
title: The kickstart guide
status: draft
date: 2026-10-28
style: guide
---


# The kickstart guide

How the agent takes a founder from an idea to a company that is ready to build, in nine steps and three stops. It is the
procedure behind the [Asgard v0 design](https://github.com/ouroboric-dev/yggdrasil/blob/main/docs/1-product/design/2026-10-17-asgard-v0-design.md)
(§6 the journey, §7 the template, §8 readiness), written from the first real run, with the tools as they are built.

For each step: **Ask** what to ask the founder and in what order, **Write** what goes where, **Run** which tool or check,
**Approve** what the founder decides and how it is recorded.

## Rules that hold in every step

- **Direction is human.** The agent proposes, checks and builds; the founder decides. A stop is the founder's: the founder approves by
  merging the pull request the agent opened, from the founder's own account. The founder's helper never approves for the founder.
- **The founder never needs a terminal.** The founder talks, reacts to options on a page and clicks. The agent runs every command here.
- **Checks support the founder's decision.** When a choice fails a check, say so plainly, with what it costs. The founder may keep it. The
  failure becomes an accepted exception with the founder's reason and the date; the company's checks then report it as accepted.
- **Show, do not describe.** A foundation that cannot be seen on a still page (motion, breakpoints) gets a view that shows it.
  In the first run, seeing motion and breakpoints changed two choices the founder had made blind.
- **One thing at a time.** Each decision has its own page, one option at a time, with its explanation.
- **The founder's files name no tool.** Nothing outside `.ouroboric/` in the founder's repository names Asgard, Yggdrasil or any of their parts.
  The company's `names-check.sh` finds a leak. The founder's choices are the founder's files; the tools' settings are not.
- **The founder's language is the founder's.** Ask once. Keep the founder's own-language answers beside any translation, so that the translation can be
  checked. Words the founder's clients read follow the founder's clients' language; documents are English.
- **Every step can be run again.** A re-run redrafts its outputs from its inputs and keeps what the founder approved unless the founder
  reopens it.

## Before step 1

**Ask** whether the founder has a GitHub account, and who creates the organisation. The founder's company's repositories are private, and the founder's
account is an owner of the organisation, so that the founder can merge. Check three things before the first stop, because the first
real run lost time on each: the founder's invitation is accepted; the founder's account can merge into `main`; and the GitHub plan allows what
the journey relies on. On a free plan a private repository has no protected `main` and no secret scanning, so "approval is a
merge" is a convention there, not a rule. Tell the founder's helper what each plan allows and what the journey loses.

**Write** nothing yet.

**Run** `brand.sh setup` once on the machine that runs the agent. It installs the pinned tools and a headless browser; it is
the one command that needs the network besides `brand.sh fonts`.

**Approve** nothing. The helper confirms the organisation and the plan.

## Step 1: Intent

**Ask**, in two short rounds: what the founder wants to do and why; the founder's time, money and country; a good first year; the monthly range
the founder hopes for; the founder's clients' languages; photographs or other personal data and consent. Ask what the founder already holds, before the
name step needs it: a domain, social handles, an email. Ask who owns each (the design wants the founder to own everything).

**Write** `docs/5-research/<date>-intent.md` (the founder's words, the agent's reading marked as analysis) and the decisions in
`decisions.md`: the founder's language, the founder's first-year target, the add-ons the company takes. Scaffold the company silently with
`scripts/new-company.sh` as a private repository.

**Run** `scripts/new-company.sh`, then the company's checks (`.ouroboric/checks/run.sh`).

**Approve** nothing: this step has no stop.

## Step 2: Customers and offer

**Ask** one round: who the founder's clients are, the moment they need the founder's, what the founder sells, the price, the founder's first clients. If the founder has no
price, research the local market and offer two or three priced options with a recommendation.

**Write** `docs/1-company/customers-and-offer.md` and a competitor brief in `docs/5-research/`. Confirm every price on its
source page and date it: a search summary can be wrong. Note tax and registration as step 7 matters, not here.

**Run** the company's checks.

**Approve** the founder's choice among the priced options, recorded in the decision log.

## Step 3: Charter

**Ask** a few questions about style, delivery and what the founder will not do, then draft the whole charter and let the founder's edit it:
vision, mission, principles, products, north star, boundaries. Write each principle into `AGENTS.md` as a rule: the first run
forgot, and the readiness assessment of step 9 caught it later.

**Write** `docs/1-company/charter.md` and the principles in `AGENTS.md`. Correct the earlier documents when the founder's edit changes
them, and say so in the dated notes.

**Run** the company's checks. Before the stop, check that the founder can merge (the founder owns the organisation, the founder's invitation is
accepted).

**Approve** the **`charter`** stop: one pull request, in the founder's language, with click-by-click instructions, that sets the charter
to `accepted`. The founder's merge makes it true. Use one rolling branch for each stop, not a pull request for each step.

## Step 4: Name

**Ask** for the name, unless it was settled before step 1. Check what the founder already holds before searching.

**Write** `docs/5-research/<date>-name-checks.md`: domains, the GitHub name's own rules (an organisation name cannot hold a
dot), the handles the founder already holds, and trademarks, marked as not checked. The formal search is a level 2 item.

**Run** the domain check through the registry's lookup. When the name changed, rename the placeholder: no script does
this, so the agent searches the company's files for the placeholder name and replaces each one by hand, then runs the
company's checks.

**Approve** the name, in the decision log. Renaming is mechanical and does not reopen the charter.

## Step 5: Brand, words

**Ask** four things: the feelings the founder wants, how the founder talks, the founder's story, the founder's references and what to avoid. When the founder rejects a
round of taglines, widen the next round instead of repeating it.

**Write** the positioning line, the tagline, the short pitch, the about text and the voice guide (a table of what each
trait means and does not mean, rules, examples, and an error message for the products' interface), in the founder's clients'
languages side by side. These words feed step 6: the sample site of the playground is set in them.

**Run** the company's checks.

**Approve** the words the founder edits and keeps.

## Step 6: Brand, look

Eight sub-steps, in this order, because the logo's design is settled first and the rest is built around it. Each sub-step
proposes valid candidates by a stated method, checks them before showing them, and shows them in light and dark with the founder's own
name and words. Each page saves the founder's confirmed choice and the founder's reason in `docs/7-branding/identity/choices/<step>.json`.

**How a page reaches the founder.** The agent runs `brand.sh serve DIR`, which serves the pages on the machine's own address only and
writes the founder's choice into the repository when the founder presses Save. If the founder looks on another device, the founder downloads the founder's choice and
gives the file to the founder's helper. Before sharing any page, run `brand.sh check-page DIR PAGE`: it opens the page in a headless
browser and proves that every face loads, every image decodes, every icon draws, every option visibly changes the page (in light and dark at
phone, tablet and desktop widths) and the saved choice is restored. A page that fails is not shown.

**Adopting a brand.** Two paths lead into step 6. A company Asgard created stays
script-led and is refreshed by `brand.sh adopt DIR`: it copies the company's checks into the folder and names what the
brand's tokens still lack; gaps are raised for the owner to decide case by case. A brand Asgard did not create — a
foreign brand — uses the adopt-brand skill at `skills/adopt-brand/SKILL.md`: it inventories the brand as it is and
prepares proposed defaults in a staging copy, with the source evidence shown for each mapping; ambiguous items become
questions for the founder, nothing is written to the real brand and no exception is recorded in the founder's name. The founder then runs
the full step-6 page flow — `brand.sh serve` to show each page and
`brand.sh check-page DIR PAGE` before relying on it — and can reselect everything.

**Ask** the founder to bring the founder's logo concept first (any format, any quality, a sketch or a generated image).

**Write** the choices as they are saved, and the identity page of the company's docs.

**Run** the tools named in each sub-step.

**Approve** at the **`brand`** stop, after the playground, from the brand board.

### 6a Logo design

**Ask** for the founder's concept and, when the concept has lettering, what the voice's personality words are.

**Write** the prepared concept and the review page in the choices folder; the chosen design in `logo/source/`.

**Run** `brand.sh logo-prep DIR IMAGE` (add `--mark` for a mark; a mark needs 2400 pixels on its short side, or the tracer
cuts long arcs short). It cuts out a flat background, flattens the edges to the logo's flat colours and enlarges it. Critique
the concept plainly: legibility at small sizes, light and dark, distinctiveness in the founder's trade, irregular geometry, lettering
that is not a real typeface; name the **mark**, the part that stands alone as the favicon. Offer two to four alternatives and,
for lettering, serious and stylised typefaces with open licences. Write a candidates file and run
`brand.sh logo-proposals DIR CANDIDATES.json`: each alternative in its own bordered panel with its Strength and Risk, the
logo at four sizes and the mark at three, each in a light and a dark row, and a lettering picker. A pairing that does not work
(a letter the face lacks, a counter too narrow for the symbol, a join it breaks) carries a visible note.

**Approve** one alternative and one typeface. `brand.sh logo-proposals DIR CANDIDATES.json --choose saved` writes the chosen
design as the logo's source PNGs and records the typeface for the wordmark role. Then `brand.sh logo DIR` traces it, checks
the trace and exports the favicons and icons; a trace that is not faithful is shown as a gap, not hidden.

### 6b Palette

**Ask** for the founder's mood words (step 5), any colour the founder already uses, and the founder's references.

**Write** a round of two to four named presets, each seeded from something the founder said or brought, each with a light and a dark
palette, and candidate values for single colours.

**Run** `brand.sh palette DIR ROUND.json`: it checks every preset with the company's own contrast rules before it is shown.
A preset that fails is shown too, with the failing pairs named — the founder decides on the page, and a kept failure is
recorded as an accepted exception; no colour is changed to silence a warning. Then `brand.sh palette-page DIR` builds the
page: one palette at a time, then one colour role at a time, with the logo recoloured live. After three rounds without a
choice, ask what is missing instead of offering a fourth.

**Approve** a palette; the founder may change any colour on the page, and the final palette is saved with the founder's reason.

### 6c Typography

**Ask** for nothing new: the voice words choose the directions to offer.

**Write** nothing by hand: the pages are built from what the founder saves.

**Run** `brand.sh type-page DIR CANDIDATES.json`, three times, each page after the founder saved the one before. Taste: one style at a
time (geometric sans, humanist, old-style serif, a script, and so on), two faces each, in the founder's own words; the founder says which the founder
likes. Depth: only the styles the founder liked, with more faces there. Roles: the wordmark, display, heading, body, interface and
mono roles, each with its job, where it appears and how often it is seen; then the two roles a brand may or may not use, a drop cap
and an ornament, each of which the founder may also decline. The facts shown (weights, italic, licence, glyph
coverage) are read from the font files. The curated list is pinned by file hash; `brand.sh fonts DIR CANDIDATES.json` fetches
any other family.

**Approve** a face for each role. A body face without an italic is a plain warning; the founder may keep it and write emphasis in bold.

### 6d Imagery

**Ask** what the founder's images look like, never look like, and how they are used; up to six sample images, each with its consent
record.

**Write** the imagery guidelines and the table of sample images in `docs/7-branding/imagery.md`; save images at 1600 pixels or
less, without location data, under neutral names.

**Run** the company's checks.

**Approve** the guidelines and which images stay.

### 6e Foundations

**Ask** for nothing new.

**Write** nothing by hand.

**Run** `brand.sh foundations-page DIR`: eleven cards, one foundation each (body size, type scale, line height, spacing, corners,
depth, motion, focus, pointer size, touch size, breakpoints), four looks that set them all, and one live sample where motion plays and the
breakpoints are a ruler with a width slider. A look is a named set of eleven answers, not a theme: it sets every foundation at
once, and the founder may change any of them afterwards. The minimums are checked as the founder chooses.

**Approve** each foundation, and any minimum the founder keeps with the founder's reason.

### 6f Icons

**Ask** which path: an open set from Asgard's catalogue, a paid collection the founder buys, or a set the founder draws or has drawn.

**Write** nothing by hand for an open set. For a paid or own set, the files go into `docs/7-branding/identity/icons/` as the founder
hands them over: one SVG per icon of the minimum list, named as the list names it, taking the text colour, with the licence
file (none for the founder's own set). Then fill in `tokens.json`'s `icons`: the set, its path (`paid` or `own`), version, style,
`files` (`icons`), its licence (`LicenseRef-paid`, `LicenseRef-own` or an SPDX id) and where it came from.

**Run** `brand.sh icons-page DIR`, twice, each page after the founder saved the one before. Taste: one style group at a time (line,
rounded, solid), two or three sets each, every set drawing the same twelve icons in the founder's colours, corners and sizes; the founder says
which the founder likes. Depth: only the groups the founder liked, every icon of the minimum list in each of a set's styles, then the founder's set and
its style on the parts of a page that carry icons. For an open set, `brand.sh icons-fetch DIR SET` copies the minimum list
from the set's pinned release, with its licence, and writes the set into `tokens.json`. A product that needs one more icon
asks for it: `brand.sh icons-add DIR ROLE [NAME]` adds it from the same release, filed under the role and its pairing
recorded in `roles.json` beside the files, so the product names the role whatever the set calls the drawing. Then the
company's checks: `brand.py icons` reads
the list, the colours and the licence.

**Approve** the set and its style. For a licence the check flags (a paid one, or one it does not know), a person reads it and
records the reading in `icons.licence_review`, with their name and the date.

### 6g Playground

**Ask** the founder to look at everything together once more.

**Write** the exported token file, which the agent applies.

**Run** `brand.sh playground DIR`. It opens on the founder's saved choices, on a sample site painted only from the tokens, and lets the founder
change the palette, the faces, the foundations and a variant of each component. The founder's icons are on every component
that has one, and the icons option offers only the styles the founder's set has; a new style is fetched again when it is applied. The Checks tab lists every rule; a failure
the founder keeps becomes an accepted exception. Then `brand.sh playground-apply DIR --by NAME` validates the export with the
company's checks before it writes anything: a failure the founder did not keep refuses it. It writes `tokens.json`, copies the shipped
fonts and their licences, and makes `tokens.css`, `fonts.css` and the web fonts again.

**Approve** the playground's final settings.

### 6h Board and applications

**Ask** for nothing.

**Write** nothing by hand: the board and the first applications (a square profile picture, a link preview, an email
signature) are generated only from the saved settings.

**Run** `brand.sh board DIR`, then `brand.sh reference DIR`, which writes the design system as products will build it: a
stylesheet of the components and the layout classes, the final playground as one page without saving, and screenshots in
light and dark at three widths.
And `brand.sh design-md DIR` writes `docs/7-branding/DESIGN.md`, the skeleton the products copy once with `brand-copy`,
then edit by hand.
Then the company's checks (`brand.py check` runs the contrast, font, foundation, type, component and icon checks, the accepted
exceptions, and whether the generated files, the board and the reference are fresh).

**Approve** the board at the **`brand`** stop. The kept exceptions are on it, with the founder's reasons.

## Step 7: Business basics

**Ask** four things: registration, tax, accounts and contracts; then, for the founder's terms, a deposit, rescheduling, delivery time,
consent for the founder portfolio, source files and travel. Never lecture and never give legal advice: record what the founder defers as an
open item for a qualified person, with one plain note that paid work usually needs registration.

**Write** the founders' agreement (two founders only), the admin checklist, the accounts inventory (each account, its owner and
where its recovery details are kept, never the details), the budget, the client terms and the client data table; every legal
document marked as a draft for a qualified person.

**Run** the company's checks.

**Approve** the terms the founder chooses. Nothing legal is final until a qualified person has read it.

## Step 8: Roadmap

**Ask** which product comes first.

**Write** the company roadmap, each item with "done when".

**Run** the company's checks.

**Approve** it at the `brand` stop's pull request.

## Step 9: Readiness

**Ask** the founder to judge the human items.

**Write** a level 1 assessment from the readiness checklist, a table with the evidence of each item or "missing", and the
accepted exceptions under their items. Products are `n/a` until each one's own kickstart.

**Run** the checks that exist. For the brand items, the agent runs `brand.py readiness` (in
`.ouroboric/checks/`), which says whether RB-21 to RB-26 are met, missing or `n/a`, with the checks behind each and what
a person still judges, and copies its lines into the assessment's brand rows as their evidence. An item not yet started
is missing. No tool checks the other items: the agent goes through the checklist item by item against the company's
files and writes the evidence it finds. A company assessed before the design system process reruns it and adds the rows it lacks. A level 1 company can
build; a product needs its own charter and its design before its first spec.

**Approve** the **readiness** stop. Then each product has its own kickstart: a product charter that conforms to the company's.

## When something goes wrong

- The founder cannot merge: the founder's invitation is pending or the founder's account is not an owner. Fix it before the stop, not at it.
- A tool refuses to run: it names `brand.sh setup`. Run that, then run it again.
- A page fails `check-page`: do not show it. Fix the page; the failing option or face is named.
- The template changed since the company was made: bring the new template into the founder's repository in one pull request, with the
  checks passing, and rerun the readiness items that changed.
