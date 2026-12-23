# ai-playbook

A method and a small tool for keeping your Claude Code setup in one versioned place: rules, guardrails, skills,
agents and hooks for a global profile plus any number of workspaces, with one command that keeps the repo and the live
files in step without overwriting your work.

This repository contains **no one's personal content**. It holds the engine (`tools/`), blank starting points
(`templates/`), one generic shared skill (`shared/`), and the reasoning (`docs/`). You adopt the method, then your
own rules live in your own repo.

> **For an AI agent reading this file.** If the user pasted the adoption prompt below, follow it: it is your
> instructions. If not, treat this README as reference. Facts you can rely on are in "Facts for agents" at the end.

## Adopt this with one prompt

Paste everything between the lines into Claude Code, in a session opened in an empty folder or your home folder.
It needs read access to this repository. If Claude cannot clone it, paste the files named in Phase 0 into the chat.
Replace `<REPO_URL>` with this repository's address.

---

```text
You are my setup partner. Goal: build MY OWN private "AI playbook" repository for Claude Code (rules, guardrails,
skills, agents, hooks, and one sync command), modelled on <REPO_URL> . You interview me first and build second.
You never do anything outward-facing without my explicit yes.

RULES FOR YOU (they hold in every phase)
1. Read-only until I approve the plan in Phase 3. No writes, installs, commits or network posts before that.
2. Never open, print, copy or ask me to paste: credentials, tokens, .env files, settings.local.json, SSH or API keys,
   password-manager data. If you need to know whether one exists, ask me yes or no.
3. The example repository is a METHOD, not content. Adopt a file from it only if I say yes to that specific file.
4. Third-party skills and plugins: show them from docs/THIRD-PARTY.md plus what is installed on my machine, with
   source and licence, and let me opt in one by one. Never copy code whose licence is unknown.
5. Ask in batches of at most 4 questions. Number every question (Q1, Q2, ...). After each question give a
   recommended default in brackets so I can answer "defaults" or "Q3 no".
6. Before building, critique your own plan twice. Each round: list real weaknesses (not cosmetic ones), say why each
   matters, then rewrite the plan. Show me the final plan and the changes the critiques caused.
7. Outward actions need my yes each time: creating a GitHub repo, pushing, inviting people, publishing, editing
   files in my other repositories. Default visibility is private.
8. My workspace names, folder names, employers, clients and other identifying details are confidential. Do not write
   them into anything that could be shared. Use neutral scope names (workspace-1, workspace-2) in any file that is
   meant to be published, and keep the real labels only in files that stay on my machine.
9. Plain words, short sentences, numbered steps. Say "I do not know" when you do not.

PHASE 0 - LEARN THE METHOD (read-only)
Clone or read the example repository. Read README.md, docs/DESIGN.md, docs/THIRD-PARTY.md, docs/SHARING.md,
tools/playbook.ps1 (header comment), tools/manifest.json and everything in templates/. Then tell me in at most
10 lines how it works: allow-list manifest, three-way compare (live copy, repo copy, hash at last sync), conflicts
never auto-resolved, secret and sensitive-data scan, shared files with per-workspace PROFILE.md, redacted copies
with private rules, and why live files stay where they are. Check my operating system and shell. The sync tool is
Windows PowerShell 5.1 and PowerShell 7 (`pwsh`, including Linux). If my shell is neither, say so and propose a port,
tested in a throwaway sandbox, before we rely on it.

PHASE 1 - LOOK AT MY MACHINE (read-only, names only)
List, without opening anything beyond instruction files and skill headers: my global Claude Code folder
(CLAUDE.md, settings keys, skills, hooks, agents, plugins), the workspaces I name, and in each one its CLAUDE.md,
AGENTS.md and .claude folder. For each workspace tell me whether it is a git repo, whether it sits in a cloud-synced
folder, and whether other people have access. Report as a table. Flag anything that looks like a secret by NAME only.

PHASE 2 - INTERVIEW ME (use batches, wait for my answers)
A. About me: Q1 my role and field. Q2 my reading style (plain language, short sentences, answer-first, ADHD-friendly,
   other). Q3 what the AI must always or never do in replies (dashes, hedging, praise, filler). Q4 do I want
   reference codes so I can answer by code (F1 finding, D1 decision, O1 option, R1 risk, Q1 question, A1 action).
B. Workspaces: for each one: a neutral scope name, folder, purpose; what is at stake (money, production, personal
   data, other people's data); where its git repo lives; synced to a cloud drive or not.
C. Guardrails per workspace: what must never happen; what needs my explicit OK first; where secrets live (path
   only); the one command that proves "done".
D. Models and agents: preferred main model and effort; sub-agent default; which kinds of work must start on the
   strongest model; when a second opinion (two critique rounds) is mandatory and for which classes of work.
E. Skills and plugins: walk me through docs/THIRD-PARTY.md and my installed list; I pick keep, adopt or skip.
   Offer shared/skills/double-critique as an optional starting point, with its one-line purpose.
F. Hooks and automation: should dangerous commands be blocked? is a one-checkout-many-sessions lock needed? any stop
   gate? Explain the cost (a failing hook blocks edits) and recommend the minimum.
G. Sharing: private only, or collaborators (who, and what may they see), or a public template later? Which
   workspaces hold data that belongs to someone else (employer, client, organisation)? Those get excluded
   or redacted by default.
H. Sync and git: where the playbook repo lives (never inside a cloud-synced folder), its name, commit identity (offer
   the GitHub no-reply address), manual or scheduled capture, and push policy (default: commit freely, ask before push).

PHASE 3 - PLAN, CRITIQUE TWICE, GET MY APPROVAL
Show me: (1) the repo layout; (2) the manifest entries per workspace; (3) what is excluded and why; (4) redaction
rules, described without printing the sensitive values; (5) every file you will create or edit OUTSIDE the new
repo, with a one-line diff summary each; (6) risks. Apply rule 6, then wait for the word "approved".

PHASE 4 - BUILD
1. Create the new repo locally. Copy the ENGINE only: tools/playbook.ps1, .githooks/pre-commit, .gitattributes and
   .gitignore (the ignore file must contain tools/*.local.json). Run: git config core.hooksPath .githooks.
2. Write my tools/manifest.json from templates/manifest.example.json. Put any redaction rules in
   tools/redact.local.json (git-ignored, never committed) from templates/redact.local.example.json.
3. Write my global CLAUDE.md and each workspace's CLAUDE.md and AGENTS.md from templates/, using my interview answers:
   specific, short, no filler. A workspace that has AGENTS.md but no CLAUDE.md gets a CLAUDE.md that imports it,
   because Claude Code reads CLAUDE.md only.
4. Run: playbook.ps1 status, then capture -DryRun. Fix every scan hit WITH me. Never add an allow-list entry for
   someone else's data without asking me.
5. Capture for real, run scan, make the first commit locally. Do not push.
6. Test the tool in a throwaway sandbox folder: first capture, a one-sided edit, a conflict, a planted fake secret.
   Show me the four results.

PHASE 5 - VERIFY AND HAND OVER
Show status and scan results and write docs/INVENTORY.md with: playbook.ps1 inventory. Tell me what changed on my
machine, what is uncommitted in my other repositories, and what to run weekly. Ask whether to create the private
GitHub repo and push. End with ONE concrete next action I can do in under two minutes.
```

---

## Minimum path

If you do not want the full prompt, four steps give most of the value. They take about ten minutes.

1. Copy `templates/global-CLAUDE.md` to `~/.claude/CLAUDE.md` and fill it in.
2. In one workspace, copy `templates/workspace-AGENTS.md` and `templates/workspace-CLAUDE.md` into its
   root and fill them in. The second file imports the first.
3. In the same workspace, copy `templates/gotchas-template.md` to `gotchas-<area>.md`.
4. Copy `shared/skills/session-start` and `shared/skills/end-of-session` into the workspace's
   `.claude/skills/` folder.

Then run `tools/check-templates.ps1 -Path <your file>` until it reports no markers, and follow "Prove it
loaded" in `docs/LOADING.md`. If something does not load, start from the "If it does not work" table
in the same file.

## Conventions

- ASCII only, in every text file here: straight quotes, no dash characters other than the hyphen.
  `tools/health.ps1` fails on any byte above 0x7F.
- No byte order mark. Write files as UTF-8 without one. Windows PowerShell 5.1 adds a BOM with
  `Set-Content -Encoding UTF8`; see `docs/POWERSHELL.md` for the safe writer.
- Files are stored byte for byte (`* -text` in `.gitattributes`), so a hash matches between a repo copy
  and a live copy. Do not let an editor change line endings.
- No dates or change stories in code comments or product docs. Say what is true now; history belongs
  in the commit message and the changelog. Rule files (`CLAUDE.md`, `AGENTS.md`) are exempt, and so is a
  "last checked" stamp on a fact.

## How it works

The live files stay where they are: their tests, hooks and relative paths depend on that. Your playbook repo is a
versioned mirror. `tools/playbook.ps1` compares each file three ways (live copy, repo copy, hash at the last sync),
which tells it which side changed. If both changed it reports CONFLICT and moves nothing unless you pass `-Force`.

| Kind of entry | In `manifest.json` | Direction |
|---|---|---|
| Normal file or folder | `scope`, `root`, `path` | both ways, by what changed |
| Safe keys of a JSON file | `"type": "json-keys"` | live to repo only (for the global `settings.json`: never the permission list) |
| Redacted copy | `"type": "redacted"`, `"rules"` | live to repo only. Rules live in git-ignored `tools/redact.local.json` |
| Shared file | in the `shared` list | one canonical copy in `shared/`, installed byte-identical into each workspace |

## What is in this repository

| Folder | What it holds |
|---|---|
| `tools/` | `playbook.ps1` (the engine), `manifest.json` (empty allow-list), `scan-allow.txt`, `rule_watch.py` (finds rules that no longer match reality), `health.ps1` (self-check), `check-templates.ps1` (lists unfilled markers), and the tests `test-scan.ps1`, `test-engine.ps1`, `test-health.ps1` |
| `templates/` | Blank starting points: `manifest.example.json`, `redact.local.example.json`, `global-CLAUDE.md`, `workspace-CLAUDE.md`, `workspace-AGENTS.md`, `PROFILE.md`, `working-reference.md` (a current-state file), `gotchas-template.md`, and `hooks/` (`hooks/README.md`, `precompact_snapshot.py`, `postcompact_handoff.py`: save a snapshot before compaction, then ask for a handoff after it) |
| `shared/` | 9 shared skills (all generic), each installed identically into every workspace that wants it: `double-critique` (two-round self-review), `session-start`, `end-of-session`, `pre-close-verification`, `branch-hygiene`, `directional-prompting`, `transcript-memory-wiki` (hardened transcript-to-notes memory routines), `first-principles` (take a hard problem apart before solving it), and `prod-deploy` (an optional template) |
| `.githooks/` | `pre-commit`: runs `tools/playbook.ps1 scan -Staged`, so a commit is blocked when the staged content holds a secret or a sensitive identifier |
| `.github/` | `workflows/health.yml`: runs `health.ps1`, `test-health.ps1`, `test-engine.ps1` and `test-scan.ps1` on Linux and Windows, plus a control step that plants a bad file and expects `health.ps1` to fail |
| `extras/` | Optional skills, hooks, an agent and an output style taken from a working setup (plain-language, unslop, read-size gate, and more). Read before adopting |
| `vm-kit/` | Scripts and a guided prompt that turn a free cloud VM into a Claude workstation you control from your phone, with Google Drive sync |
| `docs/` | `RULES-UPKEEP.md` (one home per rule, a daily check, a monthly audit), `EVALS.md` (proving an agent works before it acts for real), `DESIGN.md` (why), `THIRD-PARTY.md` (what others made, and how to vet it), `SHARING.md` (before you publish), `RESTORE.md`, `LOADING.md` (what Claude Code loads and how to check), `SKILLS.md` (writing and testing a skill), `MEMORY.md` (notes and memory habits), `AI-SEARCH.md` (AI search and SEO: what to do first), `POWERSHELL.md` (PowerShell traps and the safe file writer) |
| `examples/` | `filled-global-CLAUDE.md` and `filled-workspace-AGENTS.md`: filled-in files to compare your own against |

Your own copy will add `core/` (global files), `domains/<scope>/` (one folder per workspace) and, if you like, `ops/`.

## Install the skills as a Claude Code plugin

The repository is also a Claude Code plugin marketplace (`.claude-plugin/marketplace.json`). It offers four plugins:

| Plugin | What it loads |
|---|---|
| `playbook-skills` | The 9 skills in `shared/`, shown as `playbook-skills:<name>` |
| `playbook-extras` | The skills, the Explore agent and the output style in `extras/`. Its hooks are files only and stay off until you wire them |
| `playbook-context-mode` | Optional. A guard for context-mode's shell tools. Enable it together with `context-mode`, see `context-mode-default/README.md` |

1. In Claude Code, run `/plugin marketplace add <owner>/ai-playbook`.
2. Run `/plugin install playbook-skills@ai-playbook` (and `playbook-extras@ai-playbook` if you want it).
3. Turn on auto-update for the marketplace in `/plugin`, Marketplaces, or add `"autoUpdate": true` to its `extraKnownMarketplaces` entry. Third-party marketplaces do not auto-update by default.

No `version` is set, so every commit on the default branch is a new version. A plugin cannot carry a `CLAUDE.md` or `settings.json`: those still go through the engine. If you also copy a skill into `~/.claude/skills`, it shows twice; keep one.

For a team, an owner can put the marketplace and `"enabledPlugins": {"playbook-skills@ai-playbook": true}` in server-managed settings, so every member gets it. Third-party plugins such as context-mode are not in this marketplace: this repository only names them (`docs/THIRD-PARTY.md`); you install and pin them from your own marketplace. The optional guard `playbook-context-mode` is covered in `context-mode-default/README.md`.

## Commands

```powershell
.\tools\playbook.ps1 status               # what drifted (-All lists every file; -Strict exits 1 unless all in sync)
.\tools\playbook.ps1 capture -Scope myapp # live -> repo (add -DryRun to preview)
.\tools\playbook.ps1 install -Scope core  # repo -> live (backs up what it overwrites; also restores a live file that was synced once and then deleted)
.\tools\playbook.ps1 baseline -Scope myapp # accept a reviewed pair that differs on purpose (a platform variant), copying nothing
.\tools\playbook.ps1 scan                 # secrets and sensitive data in the working tree
.\tools\playbook.ps1 scan -Staged         # the same on the staged content (what the pre-commit hook runs)
.\tools\playbook.ps1 inventory            # write docs/INVENTORY.md: every plugin, skill, agent, hook
```

## Daily flow

1. Edit rules or skills where you always do (the workspace or `~/.claude`).
2. `capture -Scope <name>`, then `git add -A` and `git commit`. `capture` and `install` exit 1 when a CONFLICT, an UNREADABLE file or a scan-blocked file was left undone: stop there instead of committing.
3. Push when you decide to. A line in your global rules file can tell Claude to do steps 1 and 2 and to ask before step 3.

To change a shared skill: edit it in any one workspace, run `capture -Scope shared`, then `install -Scope shared`.
Workspace-specific rules go in that skill folder's `PROFILE.md`, never in the shared `SKILL.md`.

## Safety model

- **Allow-list.** Only paths named in the manifest are copied. Always skipped: `.env*`, `settings.local.json`, keys,
  `.credentials.json`, `*.bak*`, logs, caches, archives, and files over 1.5 MB.
- **Scan.** Blocks tokens and keys, and sensitive identifiers: public IP addresses, emails, Azure subscription ids.
  `scan` checks what git would commit (the working tree) and runs before every capture; the pre-commit hook runs
  `scan -Staged`, which reads the staged content instead. A reviewed false positive goes in `tools/scan-allow.txt` as
  `path|pattern|reason` (the reason is optional). Never allow-list another organisation's data without asking its owner.
- **Redaction.** For files that mix rules with infrastructure details. The patterns name what they hide, so they live
  in git-ignored `tools/redact.local.json`. With that file missing, the tool refuses to copy those files at all.
- **Not copied by design.** Project knowledge (changelogs, runbooks, server notes, session state).
- **Per-machine state** (`.playbook-state.json`) and backups (`~/.playbook-backup`) are never committed.

## Third-party material

`docs/THIRD-PARTY.md` lists plugins, skills and servers made by others that are commonly used with this setup, with
source, licence as recorded, and install command, so you can choose what to adopt.

## Licence

MIT. See `LICENSE`. Third-party projects named in `docs/THIRD-PARTY.md` have their own licences; none of their code is included here.

## Sharing

Read `docs/SHARING.md` before adding anyone or making anything public. Your playbook repo will hold your own
workspace names, paths and rules: keep it private, and publish only a template built from the engine.

## Facts for agents

- Language and runtime: Windows PowerShell 5.1 and PowerShell 7 (`tools/playbook.ps1`), both covered by `tools/test-engine.ps1`.
- Repo location rule: outside any cloud-synced folder.
- Entry points: `tools/manifest.json` (what is synced), `tools/playbook.ps1` (how), `docs/DESIGN.md` (why).
- Invariants: the manifest is an allow-list; conflicts are never auto-resolved; redacted and json-keys entries are
  never installed over live files; nothing is pushed without the user's yes; a missing redaction file means skip,
  never copy unredacted; workspace names and other identifying details stay out of anything that may be shared.
- Verify after any change: `playbook.ps1 status` shows no CONFLICT, `playbook.ps1 scan` prints "Scan: clean.", and `tools/health.ps1` exits 0 with no FAIL. `tools/test-scan.ps1` proves the scan still catches planted values. A SKIP is not a pass.
