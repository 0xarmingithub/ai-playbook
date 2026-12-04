#!/bin/bash
# Read-only health check of a Claude workstation VM. Run on the VM:   bash verify.sh
# Prints one line per check. Nothing is changed.
export PATH="$HOME/.local/bin:$HOME/.grok/bin:$PATH"
ok(){ printf '%-34s %s\n' "$1" "$2"; }
ok "host / kernel" "$(hostname) / $(uname -r)"
ok "uptime" "$(uptime -p)"
ok "reboot required" "$([ -f /var/run/reboot-required ] && echo YES || echo no)"
ok "pending apt upgrades" "$(apt list --upgradable 2>/dev/null | grep -vc '^Listing')"
ok "memory" "$(free -m | awk '/Mem:/{print $2" MB total, "$7" MB available"}')"
ok "swap" "$(swapon --show --noheadings | awk '{printf "%s %s | ", $1, $3}')"
ok "disk /" "$(df -h / | awk 'NR==2{print $3" used of "$2" ("$5")"}')"
ok "tailscale" "$(tailscale ip -4 2>/dev/null | head -1) $(systemctl is-active tailscaled)"
ok "public ssh (iptables 22 rule)" "$(sudo -n iptables -S INPUT 2>/dev/null | grep -c 'dport 22 -j ACCEPT') (0 = closed)"
for t in claude codex gh node php ffmpeg rclone rtk codebase-memory-mcp; do ok "tool $t" "$(command -v $t >/dev/null && ($t --version 2>&1 | head -1 | cut -c1-60) || echo MISSING)"; done
ok "grok" "$("$HOME/.grok/bin/grok" --version 2>&1 | head -1)"
ok "claude login" "$(claude auth status 2>/dev/null | jq -r '.loggedIn' 2>/dev/null)"
ok "claude install (want native / enabled)" "$(timeout 30 claude doctor </dev/null 2>&1 | grep -E 'Running:|Auto-updates:' | tr -s ' \n' ' ')"
ok "/usr/local/bin/claude (want ~/.local/bin/claude)" "$(readlink /usr/local/bin/claude 2>/dev/null || echo MISSING)"
# Every program a systemd unit starts must exist (a typo in ExecStart once broke every claude-rc server on a new VM).
for f in /etc/systemd/system/claude-rc@.service /etc/systemd/system/ws-rt.service /etc/systemd/system/vnc-desktop.service /etc/systemd/system/oci-keepalive.service; do
  [ -f "$f" ] || continue
  b=$(sed -n 's/^ExecStart=[-@+!]*//p' "$f" | head -1 | awk '{print $1}')
  ok "unit $(basename "$f") program" "$b $([ -x "$b" ] && echo OK || echo MISSING)"
done
ok "codex login" "$(codex login status 2>&1 | head -1)"
ok "playwright browsers" "$(ls "$HOME/.cache/ms-playwright" 2>/dev/null | grep -E '^(chromium|firefox|webkit)-' | tr '\n' ' ')"
ok "rclone remotes" "$(rclone listremotes 2>/dev/null | tr '\n' ' ')"
for u in ws-rt $(systemctl list-units 'ws-sync@*' 'claude-rc@*' --no-legend --plain 2>/dev/null | awk '{print $1}' | sed 's/\.service//'); do ok "service $u" "$(systemctl is-active $u)"; done
ok "ws-rt errors (journal)" "$(journalctl -u ws-rt --no-pager -o cat 2>/dev/null | grep -cE 'ERR|EXC')"
ok "conflict files in ~/ws" "$(find "$HOME/ws" -name '*.conflict*' -not -path '*/.git/*' 2>/dev/null | wc -l)"
ok "MCP servers" "$(claude mcp list 2>/dev/null | grep -cE 'Connected') connected"

# ---- parity extras (added after the first real build) ----
MIN="/usr/local/bin:/usr/bin:/bin"   # what a service sees: tools must resolve WITHOUT the profile PATH
for t in claude codex gemini grok bun pytest pwsh php node python3 git gh rg jq rclone; do ok "min-PATH $t" "$(env -i PATH=$MIN sh -c "command -v $t" 2>/dev/null || echo MISSING)"; done
ok "google-genai (system python)" "$(python3 -c 'import importlib.metadata as m;print(m.version("google-genai"))' 2>&1 | tail -1)"
ok "warp (only if a workspace needs a private network)" "$(command -v warp-cli >/dev/null && warp-cli --accept-tos status 2>&1 | head -1 || echo not installed)"
for e in "$HOME"/.config/claude-rc/*.env; do [ -f "$e" ] && ok "env $(basename $e .env) TEMP/TMP" "$(grep -cE '^(TEMP|TMP)=' $e) of 2 set"; done
ok "claude defaultMode (want auto: same mode as the PC, or cross-session messages are held)" "$(jq -r '.permissions.defaultMode // "MISSING"' "$HOME/.claude/settings.json" 2>/dev/null)"
ok "session starters in ~/.local/bin (want 1 of 1)" "$(ls "$HOME/.local/bin/claude-start-session" 2>/dev/null | wc -l) of 1"
ok "claude settings env TEMP""$(jq -r '.env.TEMP // "MISSING"' "$HOME/.claude/settings.json" 2>/dev/null)"
ok "claude settings env CLAUDE_CODE_FORK_SUBAGENT (want 0: no agent_summary calls)" "$(jq -r '.env.CLAUDE_CODE_FORK_SUBAGENT // "MISSING"' "$HOME/.claude/settings.json" 2>/dev/null)"
for w in "$HOME"/ws/*/; do [ -d "$w/.git" ] && ok "git $(basename $w) autocrlf / dirty files" "$(git -C $w config core.autocrlf) / $(git -C $w status --short 2>/dev/null | wc -l)"; done
ok "secrets leak (top-level secrets/ private keys)" "$(find "$HOME"/ws/*/secrets -type f \( -name 'id_*' -o -name '*.pem' -o -name '*.key' -o -name '*.ppk' -o -name '*_vm' \) ! -name '*.pub' 2>/dev/null | wc -l) (0 = none)"
for w in "$HOME"/ws/*/; do [ -d "$w/secrets" ] && ok "filter passes secrets/ in $(basename $w) (want 0)" "$(rclone lsf "$w" -R --files-only --max-depth 3 --filter-from "$HOME/.config/ws-sync/filter.txt" 2>/dev/null | grep -c '^secrets/')"; done

# ---- browser desktop and the shared Chrome (step 11; skipped where it is not installed) ----
if command -v google-chrome-stable >/dev/null; then
  ok "google chrome" "$(google-chrome-stable --version 2>/dev/null)"
  ok "chrome-devtools MCP command" "$(jq -r '.mcpServers["chrome-devtools"].command // "MISSING"' "$HOME/.claude.json" 2>/dev/null) (want .../bin/browser-mcp)"
  ok "browser-mcp attaches (want --browserUrl)" "$(grep -c -- '--browserUrl=http://127.0.0.1:9222' "$HOME/bin/browser-mcp" 2>/dev/null || echo MISSING) line(s)"
  ok "~/.config/google-chrome (want -> ~/browser-profile/chrome)" "$(readlink "$HOME/.config/google-chrome" 2>/dev/null || echo 'NOT A LINK')"
  ok "chrome debug port (want 127.0.0.1:9222 only, or none while Chrome is down)" "$(ss -ltn 2>/dev/null | awk '$4 ~ /:9222$/{print $4}' | tr '\n' ' ')"
  ok "vnc-desktop active / enabled" "$(systemctl is-active vnc-desktop) / $(systemctl is-enabled vnc-desktop 2>/dev/null)"
  ok "vnc listens on (want tailscale ip only)" "$(ss -ltn 2>/dev/null | awk '$4 ~ /:5901$/{print $4}' | tr '\n' ' ')"
  ok "vnc password file bytes (want 8)" "$(wc -c < "$HOME/.vnc/passwd" 2>/dev/null || echo MISSING)"
  ok "profile dir modes (want 700)" "$(stat -c '%a' "$HOME/browser-profile" "$HOME/browser-profile/chrome" 2>/dev/null | sort -u | tr '\n' ' ')"
  ok "profiles inside synced ws (want 0)" "$(find "$HOME/ws" -maxdepth 3 -type d -name 'browser-profile' 2>/dev/null | wc -l)"
fi

# ---- optional machine extras (12-machine-extras.sh); "not installed" is fine where you skipped the item ----
ok "extra pwsh" "$(command -v pwsh >/dev/null && pwsh -NoProfile -Command '$PSVersionTable.PSVersion.ToString()' 2>/dev/null || echo 'not installed')"
ok "extra powershell shim / .exe link" "$([ -x /usr/local/bin/powershell ] && echo yes || echo no) / $(readlink /usr/local/bin/powershell.exe 2>/dev/null || echo no)"
ok "extra az" "$(command -v az >/dev/null && az version -o tsv --query '"azure-cli"' 2>/dev/null || echo 'not installed')"
ok "extra oci-keepalive active / enabled" "$(systemctl is-active oci-keepalive 2>/dev/null) / $(systemctl is-enabled oci-keepalive 2>/dev/null || echo 'not installed')"
ok "extra TeX Live (pdflatex)" "$(p=$(ls -d "$HOME"/texlive/20*/bin/*/pdflatex 2>/dev/null | head -1); echo "${p:-not installed}")"
ok "extra wp-stack (wp / mysqli / mariadb unit)" "$("$HOME/.local/bin/wp" --version 2>/dev/null || echo 'wp not installed') / $(php -m 2>/dev/null | grep -ci '^mysqli$') / $(systemctl is-enabled mariadb 2>&1 | head -1) (want disabled)"
ok "extra agy / baw / grok-bot" "$("$HOME/.local/bin/agy" --version 2>/dev/null | head -1 || true) / $(test -x "$HOME/.local/bin/baw" && echo baw-present || echo 'baw not installed') / $(dpkg-query -W -f='${Version}' grok-bot 2>/dev/null || echo 'grok-bot not installed')"
ok "earlyoom active / enabled (step 5)" "$(systemctl is-active earlyoom 2>/dev/null) / $(systemctl is-enabled earlyoom 2>/dev/null || echo 'not installed')"
