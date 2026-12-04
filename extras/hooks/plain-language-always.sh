#!/usr/bin/env sh
# SessionStart hook: injects the full plain-language ruleset into every session.
#
# On by default. Create $CLAUDE_CONFIG_DIR/.plain-language-off (default ~/.claude)
# to turn it off permanently; delete that file to turn it back on.
#
# Never blocks session start: any failure exits 0.
# Pure POSIX sh so it runs under Git Bash on Windows without needing Node on PATH.

claude_dir="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
off_flag="$claude_dir/.plain-language-off"

# Opt-out.
[ -f "$off_flag" ] && exit 0

skill_path="$claude_dir/skills/plain-language/SKILL.md"
[ -f "$skill_path" ] || exit 0

# Strip a leading YAML frontmatter block (--- ... --- at the very top of the file).
body=$(awk '
  NR == 1 && $0 ~ /^---[[:space:]]*$/ { in_fm = 1; next }
  in_fm && $0 ~ /^---[[:space:]]*$/   { in_fm = 0; next }
  !in_fm                              { print }
' "$skill_path") || exit 0

printf 'PLAIN LANGUAGE MODE ACTIVE (always-on). The ruleset below applies to every message, response, and output for the whole session. "stop plain language" turns it off for this session; create %s to turn always-on off for good.\n\n%s\n' \
  "$off_flag" "$body"
