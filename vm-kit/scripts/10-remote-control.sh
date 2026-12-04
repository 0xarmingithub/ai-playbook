#!/bin/bash
# STEP 10 - start one Remote Control server per workspace as a systemd service.
# Reads a small table, one line per workspace:   WorkspaceFolderName|NameShownOnPhone|SpawnFlags     (spawn flags may be empty)
# Example rc.table:
#   MyRepo|MyRepo-vm|--spawn same-dir
#   GitRepoWithManySessions|GitRepoWithManySessions-vm|--spawn worktree
#   PlainFolder|PlainFolder-vm|
# Usage on the VM:  bash 10-remote-control.sh rc.table
# The very first `claude remote-control` asks "Enable Remote Control? (y/n)" once. This script answers it with one
# short throw-away server (y piped in), so the headless services never block on the prompt. The answer is stored.
# Use a suffix such as -vm in the phone name while the Windows PC runs a server with the same base name.
set -e
TABLE="${1:?usage: $0 rc.table}"
export PATH="$HOME/.local/bin:$HOME/.grok/bin:$PATH"
mkdir -p "$HOME/.config/claude-rc"
first=1
while IFS='|' read -r ws name spawn; do
  [ -z "$ws" ] && continue
  printf 'RC_NAME=%s\nRC_SPAWN=%s\n' "$name" "$spawn" > "$HOME/.config/claude-rc/$ws.env"
  if [ "$first" = 1 ]; then
    first=0
    ( cd "$HOME/ws/$ws" && printf 'y\n' | timeout 25 claude remote-control --name "prompt-answer" --permission-mode auto >/dev/null 2>&1 || true )
  fi
  sudo -n systemctl enable --now "claude-rc@$ws"
done < "$TABLE"
# Session starters (added 2026-11-08): claude-start-session starts a session here (the PC calls it over SSH);
kitbin="$(cd "$(dirname "$0")/../bin" && pwd)"
install -m 755 "$kitbin/claude-start-session" "$HOME/.local/bin/"
sleep 15
while IFS='|' read -r ws name spawn; do
  [ -z "$ws" ] && continue
  echo "$ws: $(systemctl is-active claude-rc@$ws) | $(journalctl -u claude-rc@$ws -n 40 --no-pager -o cat | tr -d '\033' | grep -oE 'Connected ..? [^ ]+ ..? [^ ]+' | tail -1)"
done < "$TABLE"
