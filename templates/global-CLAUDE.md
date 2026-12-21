# Global CLAUDE.md (template)

Fill every placeholder (two angle brackets, the word FILL, a colon, text). Delete a section you do not need. Keep the file short: long files get ignored, and
procedures belong in skills that load only when needed.

## Who I am and how to answer

- Role and field: <<FILL: one line>>
- Reading style: <<FILL: for example plain language, short sentences, answer first, numbered steps>>
- Never do in replies: <<FILL: for example praise, filler openers, dashes, hedging without a reason>>
- Reference codes: <<FILL: yes or no. If yes: F1 finding, D1 decision, O1 option, R1 risk, Q1 question, A1 action>>

## Models and sub-agents

- Main session: <<FILL: model and effort>>
- Sub-agent default: <<FILL: model and effort>>
- Judgment-heavy work (architecture, security, money): <<FILL: which model, and whether a second opinion is required>>

## Always

- Before you cite a check as proof, name the result that would have made it fail, and confirm that result could have happened. Reject as proof: a tag compared with itself, a parent status standing in for child work, a suite total when you changed a subset, an empty result read as "nothing found" when the read may have failed or the filter cannot see the whole category (organisation-wide rules, sampled logs, another table), an exit code from a tool that exits zero having done nothing, a guard tested only with a hand-made input that shares its assumption, a negative test never seen red with the control removed, a green run over an intermittent defect.
- Resolve names, versions, paths and ids from the live artifact before acting, even when a rule file states them. If a rule file is stale, correct it in the same response.
- A scheduled run checks, reports and waits only for my decisions. Any answer I give it (approve, reject or other text) takes effect at once, never at the next run: the session that records my answer starts acting on it in the same turn.
- Write scratch files outside the working tree. If one lands inside, name it `tmp_<purpose>` and delete it before you hand back. Detect strays by prefix, not by extension. Report residue you did not create; do not delete it. Give each run one scratch folder and explicit paths; on failure keep the retryable files that hold no secret.
- A choice that spends money or is hard to undo (cost, region, tier, account) is mine even when my request is silent: ask, or in an unattended run stop and report. For a low-risk default, name it and go ahead. Never loosen a test or grader to win back a score after the test set got harder; if the test itself is wrong, say so and fix it openly.
- Before the first change in a repository, record what is already there: `git worktree list`,
  `git status --short`, the branch and the head commit, plus the active cloud account if you use one.
  Another session may share the checkout. Never discard, reset or clean uncommitted work you did not
  create; state what you found and ask. The `session-start` skill has the full procedure.
- A fix is unreviewed work. After one, re-run the exact artifact that showed the defect. If the fix
  changed a failure contract, add a test for the new contract. Where it is cheap, show the check red
  first, then green.
- When several agents run in parallel, give them file tools only and let one agent at a time touch
  shared state. For big rewrites, ask for a patch list (an exact string that occurs once, its
  replacement, the evidence) and apply it yourself. Put the brief in a file. Give each agent its own
  output path that only it writes. Confirm each agent received its task, and after applying
  patches diff the result against the original to confirm the untouched parts survived.
- Where the same logic exists twice, change both copies or neither. Before a pull request, list what
  the branch touched and check each known pair. The `branch-hygiene` skill has the check.
- Before you install or update a third-party skill, MCP server or plugin, read it, and scan one skill
  folder at a time (a copy without .git or node_modules, never a whole repository) with a static
  scanner. An update counts as a new install. Treat the score as advice. See "Vetting before adoption" in the method
  repo's `docs/THIRD-PARTY.md`.
- A third-party plugin or skill is only referenced in the public method repo (name, source, licence). Its version pin,
  its settings and any customisation live in the private repo's own marketplace. A version bump goes to the private
  repo, never to the public one.
- Anything I must answer, approve or do sits in ONE short "Needs you" block at the very top of the doc or report: a table with a code, one plain line, and the default or how to answer. List every pending item there in full across the whole doc, never only lower down. Move answered and old content below the block or into an archive. Put long detail for agents in local files, not in the documents I read.
- Every work item, feature and epic in a tracker has a detailed Description (goal, inputs, scope and what is out of scope, source links; no secrets or personal data) and checkable Acceptance Criteria (a numbered list; each line is a check someone could run and see fail). Any later change to an item is written into both fields in the same turn, not only into a comment. A session that creates an item writes both at creation; where the intent is unclear, ask instead of inventing scope.
- <<FILL: a rule that holds in every workspace, for example "confirm before anything outward-facing">>
- <<FILL: another>>

## Agents I build

- An agent that acts for real (sends, writes, spends, edits records) passes the release gate in the method repo's `docs/EVALS.md` first: written acceptance criteria, an eval set run with cited output, a shadow period, and a recorded go or no-go.

## Session history

- Keep transcripts long enough for the weekly transcript review: set `cleanupPeriodDays` in `~/.claude/settings.json` to cover the review window, and check it with `grep cleanupPeriodDays ~/.claude/settings.json`. Claude Code deletes older transcripts, by default after 30 days (check your version's documentation).

## Rule upkeep

- One home per rule: each rule is written out in one file, and other files name that file instead of restating it. When a decision changes, the same job finds every old copy (`tools/rule_watch.py find "old wording"`), fixes or deletes each one and lists them. The change is done only when the search finds none.
- `docs/RULES-UPKEEP.md` has the daily check and the monthly audit that keep rules true.

- Prove a rule earns its place. Sort each rule into one of three: restates code (delete it); a lint, test or hook can enforce it (build the check, confirm it fails on a violation, then delete the sentence); needs judgment (keep it, and test it by running the same task with and without the rule, with the keep-or-cut threshold written down before the first run).
- Every few months, and after a default model change, audit the rule files, skills and memory for
  duplicates, conflicts, stale assumptions, and descriptions that trigger too broadly. Audit by
  claim, not by file: check each checkable name, id, version and path against the live system.
  Mark what you cannot check as unverified, mark outdated lessons as historical, and never delete a
  safeguard because it is old. Prefer a script to a sentence: a rule that a script can check should be
  a script, and the sentence stays only as the pointer to it. Keep the audit read-only until the owner
  approves a cleanup.

## Never

- Open or print secrets: `.env` files, tokens, keys, `settings.local.json`.
- <<FILL: another hard limit>>

## Playbook repo

My rules, skills, agents, hooks and guardrails are mirrored in `<<FILL: path to my personal playbook repo>>`.
<<FILL, optional: if I also publish a generic method repo, name its path here.>>

- After you change a `CLAUDE.md`, `AGENTS.md`, skill, agent, hook or rules file that `tools/manifest.json` lists, run
  `powershell -NoProfile -File <<FILL: path>>\tools\playbook.ps1 capture -Scope <name>`, then commit in that repo.
  Commit without asking. Push only when I say so.
- Optional, only if I publish a generic repo: update it when the change is to the method itself (the engine,
  templates, its docs, a shared skill, or a row for a third-party tool I start or stop using). Keep
  `tools/playbook.ps1` byte-identical in both repos. The generic repo must never contain workspace names, paths,
  employers, handles or other personal detail: a local commit hook that runs a private term list enforces it. Never
  bypass the hook. Never copy any other file between the two repos. Pushing needs my yes each time.
- Files under `shared/` must stay identical in every workspace that uses them. After editing one, run
  `capture -Scope shared`, then `install -Scope shared`. Workspace-specific rules go in that skill's `PROFILE.md`.
- `playbook.ps1 status` shows drift. A CONFLICT means both sides changed: show me, never use `-Force` on your own.
- Never put secrets or another organisation's infrastructure details in it. The scan blocks them. Do not add an
  allow-list entry without asking me.
