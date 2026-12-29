---
title: Our own rules
status: draft
date: {{DATE}}
related: [task-tracker.md]
style: guide
---


# Our own rules

The company's own ways of working, beyond any standard it follows. This page is a starting point: change it
when the company's practice changes, and delete anything that does not fit.

## Work starts with a task

Search the tracker first, then find or file the item before changing anything. The tracker and how to use it
are in [task-tracker.md](task-tracker.md). The script that talks to it is `{{TRACKER_SCRIPT}}`: fill the name
in at step 7 (Business basics), when the company chooses its tracker.

| Stage | Statuses | Transition | By |
| --- | --- | --- | --- |
| Triage | `open`, `blocked`, `deferred`, `pinned` | File the item. Leave it here until a person marks it `ready`. | Person or agent |
| Ready | `ready` | Mark `ready` with `{{TRACKER_SCRIPT}} update ID --status ready`. Only a person does this, and never for a blocked item or an epic. | Person |
| Active | `in_progress`, `hooked` | Claim the item on start: `{{TRACKER_SCRIPT}} update ID --claim`. | Agent or person |
| Review | `review` | Mark `review` with `{{TRACKER_SCRIPT}} update ID --status review` when the pull request opens. | Agent or person |
| Done | `closed` | Close after the last merge: `{{TRACKER_SCRIPT}} close ID --reason "..."` with the pull request link in the reason. | Person |

Rules:

- A finding on the way becomes a new item. File it, and link it to the item you are working on. Do not widen
  that item to cover it, and do not leave the finding only in a note.
- If the tracker cannot be reached and no one gave you an id, ask first. Do not start the change, and do not
  invent an id.
- Work that only a person can do is split out, never marked `ready` for an agent run. When a person must decide
  first, file a blocking `needs-human` item and make the work item depend on it. When a person must try
  something by hand, file a `by-hand` collector item for it.
- To give up a claimed item, release it: `{{TRACKER_SCRIPT}} unclaim ID --reason "..."`. That clears the
  assignee and puts the item back to `open`, where another agent can claim it.
