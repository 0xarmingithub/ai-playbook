# Extras: optional skills, hooks, an agent and an output style

Taken from a working setup and cleaned of personal detail. Nothing here is installed for you and nothing is required by
the playbook engine. Read a file before you adopt it, then copy it into your own Claude folder (`~/.claude`) and,
for a hook, wire it in `settings.json`. Add the ones you want to your own playbook repo's manifest like any other file.

| Path | What it is | Install |
|---|---|---|
| `skills/unslop` | Cuts AI tells from prose. Rules 1 to 31 from the `unslop` skill (MIT), rules 32 to 41 from `blader/humanizer` (MIT); see the skill's last section | copy to `~/.claude/skills/unslop` |
| `skills/plain-language` | Plain-language rules for every reply: answer first, short sentences, exact numbers kept | copy to `~/.claude/skills/plain-language` |
| `skills/bro` | One-line command: restate the last message in plain words, no jargon | copy to `~/.claude/skills/bro` |
| `skills/x-read` | Reads X/Twitter posts in full instead of a summary (`scripts/x_read.py`) | copy to `~/.claude/skills/x-read` |
| `skills/transcript-mining` | Weekly review of recent sessions: repeated mistakes, failing commands, user corrections. Proposes rule changes, writes none | copy to `~/.claude/skills/transcript-mining` |
| `skills/harness-audit` | Read-only audit of how a project is set up for coding agents, with a short article on the method | copy to `~/.claude/skills/harness-audit` |
| `skills/orchestrate-background-sessions` | Run a plan as a coordinator that starts one background session per unit of work | copy to `~/.claude/skills/orchestrate-background-sessions` |
| `agents/Explore.md` | Read-only search agent on a cheap model | copy to `~/.claude/agents/Explore.md` |
| `output-styles/example-contract.md` | A communication contract: answer first, plain language, reference codes (F1, D1, O1...). Edit it to your own taste | copy to `~/.claude/output-styles/` and set `"outputStyle"` in `settings.json` |
| `hooks/` | Six hooks, listed below | copy to `~/.claude/hooks/` and add to `settings.json` |

## Hooks

| File | Event and matcher | What it does |
|---|---|---|
| `check-read-size.py` | `PreToolUse`, `Read\|Bash` | Blocks one huge file read from entering the context (over 24,000 bytes by default). Escape hatch: add `# fullread` to the command or pass `limit` to Read. Fails open. Its test file `test_check_read_size.py` runs with `python3 -I`; on Windows Git Bash 7 of its 32 cases fail in the source repository too, so run it on Linux |
| `plain-language-always.sh` | `SessionStart` | Injects the plain-language rules into every session. Turn off with an empty file `~/.claude/.plain-language-off` |
| `plain_language_gate.py` | `Stop` | Flags banned filler words in the last reply |
| `precompact_snapshot.py` | `PreCompact` | Saves the last messages to `~/.cache/claude-precompact/` before compaction. The file can hold personal data; it never leaves the machine |
| `postcompact_handoff.py` | `SessionStart`, matcher `compact` | After compaction, tells the session where the snapshot is and asks for a handoff note |

Example `settings.json` wiring (use `python` on Windows, `python3` elsewhere, and your own home path):

```json
{
  "hooks": {
    "PreToolUse": [{ "matcher": "Read|Bash", "hooks": [{ "type": "command", "command": "python3 ~/.claude/hooks/check-read-size.py", "timeout": 10 }] }],
    "SessionStart": [
      { "hooks": [{ "type": "command", "command": "sh ~/.claude/hooks/plain-language-always.sh" }] },
      { "matcher": "compact", "hooks": [{ "type": "command", "command": "python3 ~/.claude/hooks/postcompact_handoff.py" }] }
    ],
    "PreCompact": [{ "hooks": [{ "type": "command", "command": "python3 ~/.claude/hooks/precompact_snapshot.py", "timeout": 30 }] }],
    "Stop": [{ "hooks": [{ "type": "command", "command": "python3 ~/.claude/hooks/plain_language_gate.py", "timeout": 10 }] }]
  }
}
```

A failing hook blocks work, so add them one at a time and keep the ones that earn their place.

Not included on purpose: hooks that approve permission prompts automatically (they weaken your own safety settings, so write
them only with care), and hooks tied to one specific tool or machine.
