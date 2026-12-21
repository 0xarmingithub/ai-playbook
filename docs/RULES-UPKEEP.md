# Keeping rules true

Rules go stale in a predictable way: the same rule is written in several files, a decision changes, one copy is updated and the others stay old. Three habits prevent it.

| Habit | What it catches | What it does not catch |
|---|---|---|
| One home per rule (`templates/global-CLAUDE.md`, "Rule upkeep") | copies that disagree | a rule nobody searched for |
| A daily check, `tools/rule_watch.py` (no model, read-only) | missing files, tables and commands, blocked folders, hooks whose script is gone, lines that print a key, copies that drifted from the playbook | a rule that is well formed but out of date |
| A monthly audit by a model | outdated and conflicting rules | nothing by itself: every finding is a claim to check in the file |

## The daily check

Python 3 standard library only. Put a JSON file beside it and pass it with `--config`:

```json
{"rule_watch": {
  "root": "~/ws/MyApp",
  "texts": ["~/.claude/CLAUDE.md", "~/ws/MyApp/CLAUDE.md", "~/ws/MyApp/.claude/skills/*/SKILL.md"],
  "scripts": ["~/ws/MyApp/tools/*.sh"],
  "path_prefixes": ["docs/", "tools/", ".claude/"],
  "settings": ["~/.claude/settings.json", "~/ws/MyApp/.claude/settings.json"],
  "table_sources": ["~/ws/MyApp/src/**/*.php"], "table_prefix": "", "table_strip": "",
  "command_sources": ["~/ws/MyApp/.claude/skills/*/SKILL.md", "~/ws/MyApp/.claude/commands/*.md"],
  "known_commands": ["clear", "compact", "model"],
  "drift": {"cmd": ["pwsh", "-NoProfile", "-File", "~/git/my-playbook/tools/playbook.ps1", "status"],
            "states": ["CONFLICT", "live-ahead", "repo-ahead", "live-deleted", "repo-deleted", "UNREADABLE"]},
  "state_file": "~/.local/state/rule-watch/known.json",
  "needs_file": "~/.local/state/rule-watch/needs.md"
}}
```

- `check` lists every finding and exits 1 when one is new. `run` prints one line for a daily log.
- `baseline` records the findings you left on purpose. A missing hook script and a printed key are never recorded: they come back every day until fixed.
- `find "old wording"` lists every copy of a wording. Use it when a decision changes.
- `python3 tools/test_rule_watch.py` plants each fault in a throwaway folder and expects it to be reported.

## The monthly audit

Once a month, start one session with this job:

1. Snapshot every rule file. Check that the snapshot lists before editing.
2. Run Claude Code's `/doctor prompt-audit` with read-only tools, and `rule_watch.py check`.
3. Prove each finding in the file and in the thing it describes. Skip what turns out wrong. A later recorded decision by the owner wins over the audit.
4. Fix plain factual errors: a wrong path, name, number or command, or a copy that lags behind its one home.
5. Never change the meaning of a rule, an approval gate, a limit or a safety check. Send those to the owner with a recommendation.
6. Run the checks again, sync the playbook, and report what was fixed, skipped and sent on.
