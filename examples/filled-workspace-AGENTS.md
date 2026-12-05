# Workspace AGENTS.md (worked example)

A filled-in copy of `templates/workspace-AGENTS.md` for an invented workspace, so you can compare your own
against it. Nothing here is real. Run `tools/check-templates.ps1 -Path examples/filled-workspace-AGENTS.md`:
it reports no markers, which is how you know a copy is finished.

---

# AGENTS.md

Router for any coding agent. Detail lives in the files linked below.

## What this workspace is

An order service for a small web shop. It takes orders, charges cards through a payment provider and sends
confirmation mails. A wrong charge costs real money, and the order table holds customers' addresses.

## Commands

- Setup: `make setup`
- Verify (the one command that decides "done"): `make test`. A task is not done until it passes, with the count stated.
- Run: `make dev` starts the local server. Never run `make deploy` from this machine: the pipeline deploys.

## Guardrails (non-negotiable)

| Rule | Why | Enforced by |
|---|---|---|
| Never write a price into code | A copied price drifts from the catalogue and charges the wrong amount | `test_no_price_literals` |
| Ask before any command that touches the live database | An update cannot be undone | prose only |

## Traps

| # | The mistake | The rule that prevents it |
|---|---|---|
| T1 | A test passes on the sandbox clock and fails in production after midnight UTC | Tests set the time explicitly. Order logic never reads the system clock directly |

## Every task

- End every report with a PENDING line naming follow-ups not done.
- A bug fix includes a search for the same pattern elsewhere.

## Working principles

- Read the code you will change, and the code that calls it, before you edit.
- Touch only what the task asks for. Note other problems you find; do not fix them unasked.
- Say how sure you are (high, medium or low) with each finding, and what would change your mind.
- Security has three tiers. Never: commit a secret, switch off an auth check. Ask first: add a dependency,
  change an access rule. Free to do: read-only checks, local tests.
- Mask secrets in logs and output. Show a name and a length, never the value.

## When unsure

1. `WORKING-REFERENCE.md` wins over everything else.
2. Fresh evidence over any note: if they disagree, trust what you just measured, then fix the note.
3. Still unclear: ask me, marking each question BLOCKING or OPTIONAL with a proposed default.
