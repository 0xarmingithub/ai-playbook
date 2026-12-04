# Agent-First Repos: What Holds Up and What Doesn't

*A check of the "agent-first repository architecture" infographic (made with Gemini/NotebookLM), 2026-09-24.*

## Short answer

The infographic points in the right direction. Three of its claims are wrong or have no support, and it leaves out the part that matters most: rules the machine enforces. Not every project needs all of it. Match the setup to how long the project lives and how many agent sessions will work on it.

## What the infographic proposes

| File or folder | Its stated job |
|---|---|
| `AGENTS.md` (or `CLAUDE.md`) | "Single source of truth": overview, setup commands, tests, hard rules. Max 200 lines. |
| `PROGRESS.md` | Done / In progress / Blocked / Next steps. Carries agent memory between sessions. |
| `Makefile` or `scripts/` | Fixed commands (like `make test`) so the agent doesn't guess. |
| `ARCHITECTURE.md` | High-level structure and key design decisions, to stop pattern drift. |
| `CONSTRAINTS.md` | MUST / MUST NOT rules, for example "all queries use SQLAlchemy 2.0". |
| Local `README.md` per module | Knowledge placed next to the code it describes. |
| `tests/E2E/` + `VERIFICATION.md` | A task counts as done only when the written verification commands pass. |
| "Clean handoff" | Each session ends by updating `PROGRESS.md` and recording test results. |

It also shows a table: 20% vs 80-100% success on complex tasks, and 15-30 minutes vs under 3 minutes to rebuild context.

## Claim by claim

### F1. `AGENTS.md` as "single source of truth", max 200 lines: half right

Keeping it short is right. Calling it the source of truth is backwards. OpenAI's harness engineering write-up describes `AGENTS.md` as a short map that points into a structured `docs/` folder. The folder holds the real record. One big instruction file was the approach they moved away from.

200 lines is a sensible rule of thumb, not a known limit.

Tool note: Claude Code reads `CLAUDE.md`, not `AGENTS.md`. Codex, Cursor and others read `AGENTS.md`. If you use both kinds of tool, keep the content in `AGENTS.md` and put one line in `CLAUDE.md`: `@AGENTS.md`.

### F2. `PROGRESS.md` as memory between sessions: correct, for long work

Anthropic's "effective harnesses for long-running agents" post uses the same idea: a progress file, a feature list, and git commits, so each new session can pick up quickly.

For short projects, git history and an issue list do the same job. The risk is staleness: one session that skips the update leaves the next session with a wrong picture.

### F3. `Makefile` / `scripts/` with fixed commands: correct

This is one of the most useful items. An agent that has to guess the test command often guesses wrong, or runs something slow or harmful.

Windows note: `make` is not installed by default. Use `scripts/*.ps1`, `npm run ...`, `just`, or `task`.

### F4. `ARCHITECTURE.md` prevents drift: overstated

The idea comes from matklad's 2021 `ARCHITECTURE.md` post, and it helps on medium and large codebases. A document alone doesn't prevent drift, though. Agents break written rules, especially deep into a long session.

### F5. `CONSTRAINTS.md` with MUST / MUST NOT: the weakest item

Written rules only advise. The OpenAI write-up enforces its rules mechanically: custom linters, structural tests, CI checks, with error messages that tell the agent how to fix the problem.

Better approach:

- If a rule can be checked by a tool, turn it into a lint rule, a test, or a hook. "All queries use SQLAlchemy 2.0" can be a test that fails on the old API.
- Keep the few rules a tool can't check as a short list inside `AGENTS.md`. A separate file isn't needed.

### F6. Local `README.md` next to each module: right idea, wrong file

Claude Code automatically loads a nested `CLAUDE.md` when it works in that folder. Codex does the same with nested `AGENTS.md`. Neither loads a `README.md` automatically. Use the file name the tool loads, or point to the README from it.

### F7. "Done" means the verification commands pass: correct, and the most important point

Anthropic's Claude Code guidance names "give the agent a way to check its own work" as the biggest lever. Tests, a build, a screenshot, a script that exercises the real flow: any check the agent can run by itself.

A separate `VERIFICATION.md` repeats what the script already says. Put the one verify command in `AGENTS.md` and in the scripts, and keep it in one place.

### F8. The performance table: no support

The image cites no source for 20% vs 80-100% or for 15-30 minutes vs under 3 minutes. I know of no study with these numbers, and "100% success on complex tasks" is not believable. Treat the table as illustration made up by the image generator, not as evidence.

### F9. Clean handoff at the end of each session: correct

This matches the Anthropic long-running harness pattern: leave the repo in a working state, commit, update progress, and make sure the next session can start without cleanup.

## What the infographic leaves out

- **R1. Machine-enforced rules.** Hooks, linters, pre-commit checks and CI block mistakes that docs only ask the agent to avoid. This is the part of a harness that holds up under pressure.
- **R2. Doc rot.** Six markdown files go stale fast. Stale instructions mislead an agent more than missing ones. Someone, or a scheduled agent, has to review them. OpenAI's write-up describes a recurring "doc-gardening" agent for this.
- **R3. Git as memory.** Small commits with clear messages carry much of the handoff at no extra cost.
- **R4. Safe commands.** The agent needs to know which commands are safe to run and which touch real systems: money, production data, external accounts. Say this plainly in `AGENTS.md` and back it with permission settings.

## Should every project follow it? No. Use tiers.

| Tier | Project type | What to have |
|---|---|---|
| O1 | Throwaway, one session | Nothing, or a 10-line `CLAUDE.md`. |
| O2 | Small tool, a few sessions | `CLAUDE.md` / `AGENTS.md` with setup, test and run commands. One verify script. |
| O3 | Long-lived, many sessions or agents | O2, plus a docs folder (architecture, decisions), a progress file, nested `CLAUDE.md` / `AGENTS.md` in major modules, rules turned into linters/tests/hooks, CI, and a clean-handoff habit. |

Rule of thumb: add a file only when an agent has already gone wrong without it, or clearly will. Every file you add is a file someone has to keep true.

## Sources

- OpenAI, "Harness engineering: leveraging Codex in an agent-first world" (2026). https://openai.com/index/harness-engineering/
- Anthropic, "Effective harnesses for long-running agents" (2025). https://www.anthropic.com/engineering/effective-harnesses-for-long-running-agents
- Anthropic engineering blog, "Claude Code: Best practices" (anthropic.com/engineering).
- The `AGENTS.md` convention. https://agents.md
- matklad, "ARCHITECTURE.md" (2021). https://matklad.github.io/2021/02/06/ARCHITECTURE.md.html

If a link has moved, search for the title.
