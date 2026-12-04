#!/bin/bash
# Read-only health check of a Claude workstation VM. Run on the VM:   bash verify.sh
# One line per check: OK, CHECK (look at it, may be fine), or INFO (no verdict). Nothing is changed.
export PATH="$HOME/.local/bin:$PATH"
n_ok=0; n_check=0
row(){ printf '%-6s %-38s %s\n' "$1" "$2" "$3"; }
ok(){ row OK "$1" "$2"; n_ok=$((n_ok+1)); }
check(){ row CHECK "$1" "$2"; n_check=$((n_check+1)); }
info(){ row INFO "$1" "$2"; }
# yesno LABEL CONDITION-RESULT(0=good) DETAIL
yn(){ if [ "$2" = 0 ]; then ok "$1" "$3"; else check "$1" "$3"; fi; }

info "host / kernel / arch" "$(hostname) / $(uname -r) / $(uname -m)"
info "uptime" "$(uptime -p)"
[ -f /var/run/reboot-required ] && check "reboot required" "YES" || ok "reboot required" "no"
up=$(apt list --upgradable 2>/dev/null | grep -vc '^Listing'); yn "pending apt upgrades" "$([ "$up" -le 5 ] && echo 0 || echo 1)" "$up"
info "memory" "$(free -m | awk '/Mem:/{print $2" MB total, "$7" MB available"}')"
sw=$(swapon --show --noheadings | wc -l); yn "swap present" "$([ "$sw" -ge 1 ] && echo 0 || echo 1)" "$(swapon --show --noheadings | awk '{printf "%s %s | ", $1, $3}')"
du=$(df / | awk 'NR==2{gsub("%","",$5);print $5}'); yn "disk / under 85% used" "$([ "$du" -lt 85 ] && echo 0 || echo 1)" "${du}%"

# ---- access ----
tsip=$(tailscale ip -4 2>/dev/null | head -1)
yn "tailscale up" "$([ -n "$tsip" ] && systemctl is-active --quiet tailscaled && echo 0 || echo 1)" "${tsip:-no address} $(systemctl is-active tailscaled)"
p22=$(ss -ltn 2>/dev/null | awk '$4 ~ /:22$/' | wc -l)
info "sshd listening on :22" "$p22 listener(s). Public reachability is decided by the CLOUD firewall (security list / network security group) and iptables: check them in the cloud console"
if command -v iptables >/dev/null; then info "iptables port-22 ACCEPT rules" "$(sudo -n iptables -S INPUT 2>/dev/null | grep -c 'dport 22 -j ACCEPT') (0 = closed at the VM firewall; Oracle images only)"; fi

# ---- tools ----
for t in claude git gh node rclone jq tmux; do
  v=--version; [ $t = tmux ] && v=-V
  if command -v $t >/dev/null; then ok "tool $t" "$($t $v 2>&1 | head -1 | cut -c1-60)"; else check "tool $t" "MISSING"; fi
done
ci=$(timeout 30 claude doctor </dev/null 2>&1 | grep -E 'Running:|Auto-updates:' | tr -s ' \n' ' ')
case "$ci" in *native*enabled*) ok "claude install (native, auto-update)" "$ci";; *) check "claude install (want native, enabled)" "$ci";; esac
yn "/usr/local/bin/claude links to ~/.local/bin" "$([ "$(readlink /usr/local/bin/claude 2>/dev/null)" = "$HOME/.local/bin/claude" ] && echo 0 || echo 1)" "$(readlink /usr/local/bin/claude 2>/dev/null || echo MISSING)"
li=$(claude auth status 2>/dev/null | jq -r '.loggedIn' 2>/dev/null); yn "claude logged in" "$([ "$li" = true ] && echo 0 || echo 1)" "${li:-unknown}"
dm=$(jq -r '.permissions.defaultMode // "MISSING"' "$HOME/.claude/settings.json" 2>/dev/null)
yn "claude defaultMode is auto" "$([ "$dm" = auto ] && echo 0 || echo 1)" "$dm (sessions in different modes cannot message each other)"
ms=$(claude mcp list 2>/dev/null | grep -cE 'Connected'); info "MCP servers connected" "$ms"
MIN="/usr/local/bin:/usr/bin:/bin"   # what a service sees: tools must resolve WITHOUT the profile PATH
for t in claude node python3 git jq rclone; do
  p=$(env -i PATH=$MIN sh -c "command -v $t" 2>/dev/null); yn "service PATH finds $t" "$([ -n "$p" ] && echo 0 || echo 1)" "${p:-MISSING}"
done

# ---- sync and servers ----
rr=$(rclone listremotes 2>/dev/null | tr '\n' ' '); yn "rclone remote configured" "$([ -n "$rr" ] && echo 0 || echo 1)" "${rr:-none yet (step 7)}"
for f in /etc/systemd/system/claude-rc@.service /etc/systemd/system/ws-rt.service; do
  [ -f "$f" ] || { check "unit $(basename "$f")" "not installed"; continue; }
  b=$(sed -n 's/^ExecStart=[-@+!]*//p' "$f" | head -1 | awk '{print $1}')
  yn "unit $(basename "$f") program exists" "$([ -x "$b" ] && echo 0 || echo 1)" "$b"
done
for u in ws-rt $(systemctl list-units 'claude-rc@*' --no-legend --plain 2>/dev/null | awk '{print $1}' | sed 's/\.service//'); do
  st=$(systemctl is-active $u 2>/dev/null); yn "service $u active" "$([ "$st" = active ] && echo 0 || echo 1)" "$st"
done
e=$(journalctl -u ws-rt --no-pager -o cat 2>/dev/null | grep -cE 'ERR|EXC'); yn "ws-rt errors in journal" "$([ "$e" -eq 0 ] && echo 0 || echo 1)" "$e"
cf=$(find "$HOME/ws" -name '*.conflict*' -not -path '*/.git/*' 2>/dev/null | wc -l); yn "sync conflict files in ~/ws" "$([ "$cf" -eq 0 ] && echo 0 || echo 1)" "$cf"
ls=$(ls "$HOME/.local/bin/claude-start-session" 2>/dev/null | wc -l); yn "session starter installed" "$([ "$ls" -eq 1 ] && echo 0 || echo 1)" "$ls of 1"
for w in "$HOME"/ws/*/; do [ -d "$w/.git" ] && info "git $(basename $w): autocrlf / changed files" "$(git -C $w config core.autocrlf) / $(git -C $w status --short 2>/dev/null | wc -l)"; done
lk=$(find "$HOME"/ws/*/secrets "$HOME"/ws/*/.env* -type f 2>/dev/null | wc -l)
info "secret-looking files in ~/ws" "$lk (they must never reach Drive: test your filter with rclone lsf, see README)"
yn "earlyoom active" "$([ "$(systemctl is-active earlyoom 2>/dev/null)" = active ] && echo 0 || echo 1)" "$(systemctl is-active earlyoom 2>/dev/null)"
for x in oci-keepalive mem-guard rc-health; do
  if systemctl cat $x >/dev/null 2>&1; then info "optional $x" "$(systemctl is-active $x 2>/dev/null) / $(systemctl is-enabled $x 2>/dev/null)"; else info "optional $x" "not installed"; fi
done
echo; echo "Summary: $n_ok OK, $n_check CHECK. A CHECK is not always a fault: read each one against the step you have reached."
