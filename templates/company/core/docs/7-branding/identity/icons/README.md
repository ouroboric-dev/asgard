---
title: Icons
status: draft
date: {{DATE}}
related: [../README.md, ../tokens.json]
style: guide
---


# Icons

<!-- To write at step 6 (Brand: look). Answers readiness RB-26. Delete this comment when the section is written. -->

The icons every product of {{COMPANY}} draws come from one set, chosen at step 6: an open set, a paid collection, or a
set drawn for the company. `icons` in [tokens.json](../tokens.json) names it: the set, its path (`open`, `paid` or
`own`), its version, its style, this folder, its licence and where it came from. Until the set is chosen, `icons` is
`null`.

This folder holds one SVG for each icon, named as the minimum list names it, and the set's licence file:

| File | Use |
| --- | --- |
| `<name>.svg` | one icon, on its own `viewBox`, with no colour of its own: it is drawn in `currentColor`, the text colour |
| `LICENSE` | the set's licence, as its release has it (none for a set drawn for the company) |
| `NOTICE` | the credit, when the licence asks for one |

The minimum list, which every set must have in full: check, lock, sun, moon, heart, trash, pencil, upload, download,
eye, eye-off, search, menu, close, plus, chevron-left, chevron-right, chevron-down, user, settings, image, link,
share, calendar, star, alert, info.

A product that needs one more icon asks for it, and it is added from the same release as the others. A product never
draws an icon of its own and never colours one: it names an icon of this folder and draws it in the text colour.
