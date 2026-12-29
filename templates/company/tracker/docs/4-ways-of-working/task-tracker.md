---
title: Use the company's task tracker
status: draft
date: {{DATE}}
related: [rules.md]
style: procedure
---


# Use the company's task tracker

The company's tasks live in one tracker, for every repository of the company. This add-on ships only the
lifecycle and this page: the company brings its own tracker and its own script, or copies one in. Fill the
placeholders in at step 7 (Business basics), when the company chooses its tracker:

- `{{TRACKER_REPO}}` — the repository the tracker syncs with.
- `{{PREFIX}}` — the prefix of the company's item ids, for example `acme`.
- `{{TRACKER_SCRIPT}}` — the script that talks to the tracker, for example `scripts/tracker.sh`.

Until those are filled in, the commands below name the script as `{{TRACKER_SCRIPT}}` and the ids as `ID`.

## What goes in the tracker

- File each new task, defect and follow-up in the tracker. Do not add an item to a backlog file.
- Do not put a person's name, a host name, a home path or an unfixed security finding in an item: the
  repository is public.
- Close an item with the pull request that did the work, in the reason.

## Use it each day

1. Find work: `{{TRACKER_SCRIPT}} ready`.
2. Read a task: `{{TRACKER_SCRIPT}} show ID`.
3. Start a task: `{{TRACKER_SCRIPT}} update ID --claim`.
4. Add a task: `{{TRACKER_SCRIPT}} create "The title"`.
5. Close a task: `{{TRACKER_SCRIPT}} close ID --reason "..."`.
6. Get the changes of other machines: `{{TRACKER_SCRIPT}} sync`.

## Work starts with a task

Search the tracker first, then find or file the item before changing anything. The stages are in
[rules.md](rules.md): triage, ready (a person only, never for a blocked item or an epic), active, review
(when the pull request opens), and done (closed after the last merge, with the pull request link in the
reason).

A pull request title carries the item id, in the form `{{PREFIX}}-<id>`, for example `{{PREFIX}}-abc.1`.
The `task` check in `.github/workflows/task.yml` enforces the form only; it does not look the id up in the
tracker. Add the `task` job to the required checks of each repository once the workflow is in place, so a
pull request without an id cannot merge.
