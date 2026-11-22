# Compaction handoff hooks

When Claude Code compacts a long conversation, the summary drops detail: exact ids, commands, promises made to other sessions. These two hooks keep that detail.

| File | Hook event | What it does |
|---|---|---|
| `precompact_snapshot.py` | `PreCompact` | Saves the last 60 messages to `~/.cache/claude-precompact/<time>-<session>.md` (folder 700, file 600, newest 40 kept). Never blocks compaction. |
| `postcompact_handoff.py` | `SessionStart`, matcher `compact` | Tells the session where that snapshot is and asks it to write a handoff before it continues. |

The snapshot can hold personal data from the conversation. Keep the folder out of any synced or shared location.

## Install

Copy both files to `~/.claude/hooks/` and add to `~/.claude/settings.json` (use `python` instead of `python3` on Windows):

```json
"hooks": {
  "PreCompact": [
    { "hooks": [ { "type": "command", "command": "python3 \"~/.claude/hooks/precompact_snapshot.py\"", "timeout": 30 } ] }
  ],
  "SessionStart": [
    { "matcher": "compact", "hooks": [ { "type": "command", "command": "python3 \"~/.claude/hooks/postcompact_handoff.py\"" } ] }
  ]
}
```

Write the full path to your home folder in place of `~`. Merge the `SessionStart` entry into an existing `compact` matcher if you already have one.

The handoff it asks for uses a handoff skill if one is installed (for example `auto-handoff:handoff`), or the workspace's own handoff format.
