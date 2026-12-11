---
name: transcript-mining
description: Weekly review of recent Claude Code transcripts to find repeated mistakes, failing commands, churned files and user corrections, then propose rule additions. Use when the user asks to mine transcripts, review the last week of sessions, find what the agent keeps getting wrong, or improve CLAUDE.md or AGENTS.md from real usage. Proposes only, writes no rule file until the user approves.
---

# Transcript mining

Turn the last 7 days of real sessions into a short list of rule candidates. Proposal only: change no CLAUDE.md, AGENTS.md, skill or settings file until the user approves a specific line.

## Before you start

Claude Code deletes old transcripts, by default after 30 days (check your version's documentation). Run `grep cleanupPeriodDays ~/.claude/settings.json`. If the value is shorter than the review window, or missing, tell the user and propose a higher value. Change nothing until they approve.

## Steps

1. Run the helper. It is read-only and prints a condensed digest, so do not read raw `.jsonl` files:
   `python <base>/mine.py --days 7`, where `<base>` is the "Base directory for this skill" that Claude Code prints when the skill loads (for a plain copy, `~/.claude/skills/transcript-mining`)
   Add `--project <substring>` to limit to one workspace (a substring of the folder name under `~/.claude/projects`). Default `--days` is 7.
2. For each hit worth acting on, open the surrounding transcript lines only as far as needed to learn the cause. Do not guess a cause from the count alone.
3. Sort what you found into three groups:
   - **Repeats**: the same mistake or failing command in 3 or more sessions. These become rule candidates.
   - **Re-explained background**: facts the user typed again and again. These become a CLAUDE.md or memory line.
   - **Corrections**: things the user told the agent to stop doing. These become a rule, a hook, or a skill edit.
4. For each candidate, write one proposed line, say where it belongs (user CLAUDE.md, project CLAUDE.md or AGENTS.md, a skill, a hook, or `docs/review-standing-questions.md` in projects that keep one), and give the evidence count and one example.
5. Drop any candidate that an existing rule already covers. Read the target file first.
6. Present at most 8 candidates, ranked by how often they happened. Ask the user which to apply.

## Rules

- A rule file that only grows gets ignored. Prefer fixing the cause (a hook, a tool default, a script) over adding another sentence.
- Do not quote secrets, tokens or account numbers that appear in transcripts. Redact them in the digest you show.
- Counts from the helper are heuristics (the correction detector matches phrases like "no", "don't", "wrong"). Treat them as leads, not proof.
- Never run this against a live production host or edit anything outside the user's own config on the strength of it.
