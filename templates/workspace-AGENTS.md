# AGENTS.md (template)

Router for any coding agent. Keep it short: link to detail instead of copying it.

## What this workspace is

<<FILL: two lines. What it does, and what is at stake: money, production, personal data, other people's data>>

## Commands

- Setup: <<FILL>>
- Verify (the one command that decides "done"): <<FILL>>. A task is not done until it passes, with the count stated.
- Run: <<FILL: and anything that must never be run from this machine>>

## Guardrails (non-negotiable)

| Rule | Why | Enforced by |
|---|---|---|
| <<FILL: never do X>> | <<FILL: what went wrong once>> | <<FILL: hook, test, or "prose only">> |
| <<FILL: always ask before Y>> | <<FILL>> | <<FILL>> |

## Intent, spec and plan files (optional)

Skip this section when a tracker already holds each item's Description and Acceptance Criteria. Otherwise keep one committed file per stage and let the next stage start by reading it:

- `intent.md`: what is wanted, why, who is affected, constraints, open questions. Written in the requester's words and corrected by them.
- `spec.md`: requirements and design, checked against the workspace rules before anyone plans.
- `plan.md`: ordered steps, each with the check that proves it. Written in plan mode and committed before code.

Each file names its author and carries a status (draft, accepted). A change after acceptance goes in the file in the same commit as the code.

## Traps

| # | The mistake | The rule that prevents it |
|---|---|---|
| T1 | <<FILL>> | <<FILL>> |

## Every task

- <<FILL: for example "end every report with a PENDING line naming follow-ups not done">>
- <<FILL: for example "a bug fix includes a search for the same pattern elsewhere">>

## Working principles

Defaults that suit most code workspaces. Keep, edit or delete each line.

- Read the code you will change, and the code that calls it, before you edit.
- Touch only what the task asks for. Note other problems you find; do not fix them unasked.
- Add an abstraction only when a second caller needs it.
- Say how sure you are (high, medium or low) with each finding, and what would change your mind.
- Security has three tiers. Never: <<FILL: for example commit a secret, switch off an auth check>>. Ask first: <<FILL: for example add a dependency, change an access rule>>. Free to do: <<FILL: for example read-only checks, local tests>>.
- Mask secrets in logs and output. Show a name and a length, never the value.
- Record repo defaults (default branch, test command, package manager) once in the working reference, and read them from there.

## When unsure

1. <<FILL: the document that wins over everything>>
2. Fresh evidence over any note: if they disagree, trust what you just measured, then fix the note.
3. Still unclear: ask me, marking each question BLOCKING or OPTIONAL with a proposed default.
