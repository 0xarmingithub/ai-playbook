# Third-party skills, plugins and servers

Everything here was written by someone else. It is listed so you can decide, one item at a time, what to adopt.
Nothing in this file is installed for you, and no copy of these projects is included in this repository. Version pins and settings for any of them belong in your own private marketplace, not in this repository.

**How to read the columns.** *Licence* shows only what the project's own files record. "not recorded" means it could
not be verified: read the source before reusing. This list was checked against local files on 2026-10-10. Re-check
the source for current versions and licences.

## 1. Plugins (install from their marketplaces)

Add a marketplace once, then install: `/plugin marketplace add <owner/repo>` then `/plugin install <plugin>@<marketplace>`.

| Plugin | Marketplace source | What it does | Licence |
|---|---|---|---|
| `codex` | `openai/codex-plugin-cc` | Hands tasks to OpenAI Codex as a second reviewer or implementer | not recorded |
| `i-have-adhd` | `ayghri/i-have-adhd` | Shapes every answer for an ADHD reader: next action first, numbered steps, short lists | not recorded |
| `mattpocock-skills` | `mattpocock/skills` | Engineering skills: TDD, diagnosing bugs, code review, grilling, specs, tickets, handoff | MIT (checked 2026-12-04) |
| `show-me` | `humanlayer/skills` | Visual explanations | not recorded |
| `context-mode` | `mksglu/context-mode`, install from its own source | Keeps large tool output out of the conversation by indexing it locally; the model searches the index | Elastic License 2.0 (per its LICENSE file, checked 2026-12-05). Pair it with the guard `playbook-context-mode`, see `context-mode-default/README.md` |

Anthropic's own marketplaces: `anthropics/claude-plugins-official`, `anthropics/knowledge-work-plugins`,
`anthropics/claude-plugins-community`.

## 2. Skills installed globally

These sit in `~/.claude/skills`. Find them at the source and install them yourself if you want them.

| Skill | What it does | Source and licence as recorded in the skill |
|---|---|---|
| `archify` | Architecture, workflow and sequence diagrams as standalone HTML | author `tt-a1i`, MIT, based on `Cocoon-AI/architecture-diagram-generator` (MIT) |
| `diagram-design` | 27 branded diagram types as HTML/SVG | MIT; author not recorded |
| `fde-engagement`, `fde-readout` | Forward-deployed-engineering delivery lifecycle; decision readouts | author `likamrat`, MIT |
| `hallmark` | Anti-"AI slop" design rules for pages and redesigns | installed 2.0.0 (updated 2026-12-04 after static scan: low risk; its image script sends prompts to a paid image API, never run it unasked); upstream Nutlope/hallmark, MIT |
| `tstack` (t3dotgg/tstack) | PR and CI flow skills (`babysit-pr` watcher, `file-pr`, `council`). Reviewed 2026-12, not installed: `full-send` grants auto-merge and overrides ask-first rules; `council` needs three model providers | MIT |
| `independent-review` (phuryn/product-engineering) | Fresh read-only reviewer that never saw the build; findings are claims; re-review after each fix. Idea only, wrapper not installed | MIT |
| `codebase-memory` | Companion skill for the `codebase-memory-mcp` server (section 3) | source not recorded |
| `kimi-webbridge` | Controls your real browser through the Kimi browser extension | needs that extension; licence not recorded |
| `skill-doctor` | Grades your skills from real conversation history | licence and source not recorded |

Skills delivered through your Claude account (for example by an organisation administrator) are not redistributable
here. They show up in your own inventory (`playbook.ps1 inventory`).

## 3. MCP servers (names only)

| Server | What it does |
|---|---|
| `codebase-memory-mcp` | Code knowledge graph for structural questions. Source not recorded; check its project page |
| `docs-mcp-server` | Indexes documentation for search |
| `chrome-devtools` | Browser debugging and performance traces |
| `claude-image-gen` | Image generation with Gemini and OpenAI; used as the base of a self-hosted, organisation-wide connector (not installed per machine). Source: github.com/guinacio/claude-image-gen. Licence: MIT |

Server definitions can hold tokens. Never store them in a playbook repo: record names only.

Before you adopt an MCP server:

1. Add one server at a time, and test it before you add the next.
2. Give it the least access that does the job: a read-only token, one project, one scope.
3. Keep secrets out of the definition. Reference an environment variable as `${VAR}`; never write the
   value into `.mcp.json` or a settings file.
4. If it acts on a cloud account, print the active account first and confirm it is the one you mean.
5. Skip a server that duplicates a built-in tool. Each server adds its tool descriptions to every request.

### Command-line tools

| Tool | Source | What it does | Licence as recorded |
|---|---|---|---|
| `plonge` | `mattt/plonge` | Finds developer caches (`node_modules`, `.venv`, `target`, global package caches) and deletes only what passes its Git and in-use checks. Linux and macOS only. Use it in report-only mode on a timer and run `--apply` by hand. Pin a release and check its SHA-256 | MIT |

## 4. Skills others publish that are often adapted

These are public projects whose skills have been adapted for private use. Copies are not included here. Install from
the source, or write your own.

| Skill | Source | Licence as recorded |
|---|---|---|
| `humanizer` | `blader/humanizer` | MIT |
| writing for a reader who was not there, and catch-ups (ideas of `empathize` and `im-back`, our own wording) | `altryne/vstack` | no licence file (checked 2026-12-23); no text copied |
| `ux-writing` (ideas for interface text rules, our own wording; its checker is not used) | `batuhankarasakal/Skills` | MIT (checked 2026-12-23) |
| `systematic-debugging` | `obra/superpowers` | MIT |
| `test-driven-development`, `testing-anti-patterns`, `defense-in-depth-validation` | `obra/superpowers-skills` | not recorded |
| `improve-codebase-architecture`, `grill-me`, `caveman`, `write-a-skill` | `mattpocock/skills` | not recorded |
| `first-principles` (shared skill, our own wording) | idea from Elon Musk's public interview remarks, as retold in a 2026-12 infographic thread by `@Av1dlive` on X; no text copied | not applicable (ideas, not text) |
| `tech-debt-audit` | `ksimback/tech-debt-skill` | not recorded |
| `gemini-api` | `google/skills` | not recorded |
| `skillspector` | NVIDIA SkillSpector (`pip install git+https://github.com/nvidia/skillspector.git`) | Apache 2.0 |
| `technical-documentation` | `dsebastien/technical-documentation-skill` | Apache-2.0 |
| `deep-audit` | drew on a public gist and the `openclaw/openclaw` test-audit skill | not recorded |
| `llm-council` | origin not recorded | MIT |
| foundation of a `.claude/skills` system | `addyosmani/agent-skills` | not recorded |

### Skill sets published by vendors

| Skill set | Source | Licence as recorded |
|---|---|---|
| `azure-*`, `entra-*`, `microsoft-foundry` and related (about 28 skills) | `microsoft/azure-skills`, folder `.github/plugins/azure-skills/skills/` | MIT, declared in each skill's own frontmatter |

Install such a set from its source, not from a copy someone else froze. Pick only the skills you
use: each one adds its description to every request, and overlapping descriptions make the
right choice harder. Check the source for current names; they change.

To refresh an installed set, replace each skill folder: delete the old folder, then copy the new one
in. Never merge new files over the old. A merge keeps files that upstream removed and can leave a
folder that is half old and half new.

## 5. Vetting before adoption

Run this before you install or update a skill, MCP server or plugin that did not come from a
first-party vendor or from your own folders. An update counts as a new install: the new version can
add a script the old one lacked, so vet it before it replaces the old one.

1. **Read it.** A skill is instructions plus scripts that run with your permissions. Look for
   downloads piped to a shell, `eval`, encoded blobs, reads of environment variables or key files,
   and network calls to hosts you do not know.
2. **Check source and licence.** If either is not recorded, do not copy it into a repo.
3. **Scan one skill folder at a time** with a static scanner (SkillSpector, listed above, runs
   offline with `--no-llm`). Pointing it at a whole tree gives a meaningless total, because it
   treats the tree as one skill and flags ordinary provisioning commands. Scan a prepared copy of
   that one folder: make the copy outside your repo and delete `.git` and `node_modules` from it.
   Pass the scanner a folder path, never a Git URL, because a URL makes it read the whole
   repository. Install the scanner in a virtual environment (`python -m venv <dir>`), not into your
   system Python.
4. **Read the findings.** Install when the score is low, or when you have reviewed every high
   finding. Treat the score as advice: the tool is young and has one maintainer.
5. **Record it** in your own list (next section), with the version, the date and the result.

Heavy runtime governance proxies are the wrong tool for a local setup: they intercept all traffic
and conflict with corporate proxies and local tooling. Revisit only if you ingest outside registries
at scale.

Examples that failed these checks (reviewed 2026-12): a skill pack whose setup is `curl | bash`,
writes a section into the global rule file and can place live exchange orders and withdrawals (Minara skills, no
LICENSE file despite an MIT badge); a linter shipped through a `curl | sh` installer (deslop-please); a research
skill whose autoresearch mode keeps changing things until one fixed evaluator improves, which is selection bias
(weaponized-curiosity).

## 6. Keeping your own list

When you install or adapt something, add a row: name, source, licence as the source states it, and whether a copy sits
in your repo. A copy with an unknown licence should stay out of any repo you make public (see `docs/SHARING.md`).
