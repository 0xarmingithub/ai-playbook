---
name: workspace-harness-audit
description: Audit the current workspace's agent harness (CLAUDE.md/AGENTS.md, fixed commands, self-check, tool-enforced rules, progress/handoff, doc freshness) against a tiered checklist, then propose a plan and wait for approval.
disable-model-invocation: true
---

Reference: `article.md` in this skill's folder explains the reasoning behind every item (claims F1 to F9, gaps R1 to R4, tiers O1 to O3, sources). Do not read it by default. Read it only when a finding is borderline, when you need to justify a recommendation, or when the user asks why a rule exists.

Audit this workspace's agent harness (the files, commands and checks that help coding agents work here) and propose improvements. Work in 3 phases. Phases 1 and 2 are strictly read-only: run no install, no build, and no command that writes a file or fetches a package. Do not create, edit or delete any file until I approve the plan in phase 3.

## Safety rules for this audit

- Phase 1 and 2 are read-only.
- You may run a test or lint command only if it clearly has no side effects. Never run anything that could touch real money, financial accounts, production data, deployments, emails, or external APIs. If unsure, ask me first.
- Don't invent numbers. If you estimate something, label it as an estimate.

## Phase 1: Pick the tier

Look at the repo size, git history (commit count, date range), existing agent files, and how many modules it has. Pick one tier and say why in 2 to 3 sentences:

- O1: throwaway, one session. Needs almost nothing.
- O2: small tool, a few sessions. Needs a short `CLAUDE.md` / `AGENTS.md` with setup, test and run commands, plus one verify script.
- O3: long-lived, many sessions or agents. Needs O2 plus the items marked O3 below.

Only recommend items that match the tier. Adding files a project doesn't need is a mistake, because every file must be kept up to date.

## Phase 2: Check each item

Report one table row per item: code, item, status (Present / Partial / Missing / Not needed for this tier), evidence (file path and line, or what you ran), and the fix.

- H1 (O2+) Root instruction file. `CLAUDE.md` and/or `AGENTS.md` exists, is under about 200 lines, and acts as a map: what the project is, setup, test, run, and where to find deeper docs. If both tools are used, `CLAUDE.md` should import `AGENTS.md` with a line `@AGENTS.md` instead of duplicating it. Flag instructions that are stale, contradict the code, or point to missing files.
- H2 (O2+) Fixed commands. Setup, test, lint and run each have one documented command backed by a script (`scripts/`, `package.json`, `Makefile`, `justfile`, etc.). Check the scripts work on this machine's OS (for example, `make` is often missing on Windows).
- H3 (O2+) Self-check. There is one command an agent can run to confirm its work is correct (tests, build, end-to-end check). Say how long it takes if you can run it safely. The root instruction file must say that a task isn't done until this command passes.
- H4 (O2+) Safe vs unsafe commands. The instruction file says clearly which commands or scripts touch real systems (money, production, external accounts, deployments) and must never be run by an agent without asking. Check `.claude/settings.json` permissions back this up where possible.
- H5 (O3) Rules enforced by tools. List every MUST / MUST NOT rule you find in docs. For each, say whether a linter, test, type check, pre-commit hook, Claude Code hook or CI job enforces it. Rules that only exist in prose and could be checked by a tool are findings.
- H6 (O3) Architecture and decisions. A short architecture doc (system layout, main data flow, key design decisions and why) exists and matches the current code.
- H7 (O3) Knowledge near the code. Major modules with their own rules have a nested `CLAUDE.md` / `AGENTS.md` (these load automatically; a nested `README.md` does not, unless the instruction file points to it).
- H8 (O3) Progress and handoff. A progress file or issue list shows done / in progress / blocked / next. Check whether it is current by comparing it with recent git commits. The instruction file tells each session to end with: verify command passing, progress updated, work committed.
- H9 (O3) Doc freshness. Find docs that are stale: mention removed files, old commands, or behavior the code no longer has. Suggest a way to keep them current (a checklist step, a hook, or a scheduled review).
- H10 (all) Anything else that caused or would cause an agent to go wrong here: secrets in tracked files, huge generated files an agent would read, confusing duplicate configs, missing `.gitignore` entries.

## Phase 3: Plan

1. List the fixes in order, highest value first. Cap the "do now" list at 5 items; put the rest under "later".
2. For each fix give: the code from phase 2, the exact file(s) to create or change, what goes in them (short outline, not full text), and a time estimate in minutes.
3. Prefer turning rules into tool checks (H5) over writing more docs.
4. Prefer editing existing files over creating new ones. Do not propose `CONSTRAINTS.md` or `VERIFICATION.md` as separate files; rules go in the root instruction file or into tool checks, and the verify command goes in the root file and a script.
5. Stop and ask me which items to apply. Answer format I'll use: "apply H1, H3; skip H6".

## Background

This checklist comes from a review of an "agent-first repository" infographic. Main points: keep the root instruction file short and treat it as a map, not the whole record; a self-check command is the most valuable single item; written rules are advice, tool checks are enforcement; progress files help long work but go stale; the infographic's success-rate numbers had no source and should not be cited.
