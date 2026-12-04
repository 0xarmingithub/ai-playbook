#!/bin/bash
# mem-guard.sh - kills the biggest process when the VM starts thrashing (added 2026-11-19).
# Why: once a VM froze with 12 GB RAM, 97% commit, load 52 and no OOM kill. earlyoom 1.7 only watches
# free memory and free swap, and swap never ran out; the page cache collapsed instead. Linux reports that as memory
# pressure (PSI) long before anything is "out" of memory, so this guard reads /proc/pressure/memory.
# Rule: "full" avg10 at or above $FULL_PCT for $STRIKES checks in a row (one check every $POLL s) => SIGKILL the
# process with the largest RSS that is not on the protect list. At most one kill per $COOLDOWN s. Each kill is logged
# to the journal and pushed to ntfy (topic from the rc-health config, never stored here).
set -u
POLL=5; STRIKES=4; FULL_PCT=20; COOLDOWN=60
PROTECT='^(sshd|systemd|systemd-journal|tailscaled|ws-rt|ws-rt.py|dbus-daemon|earlyoom|rclone|tmux: server|tmux)$'
CONF="${RC_HEALTH_CONF:-$HOME/.config/rc-health}"
TOPIC="$(tr -d '[:space:]' < "$CONF/ntfy-topic" 2>/dev/null || true)"
strikes=0; last_kill=0
[ "${1:-}" = "--dry" ] && DRY=1 || DRY=0
pick() { ps -eo pid=,rss=,comm=,args= --sort=-rss | awk -v pat="$PROTECT" '$3 !~ pat && $0 !~ /ws-rt|mem-guard|rc-health/ && $1 != '"$$"' {print; exit}'; }
while :; do
  full=$(awk '/^full/ {split($2,a,"="); print int(a[2])}' /proc/pressure/memory 2>/dev/null || echo 0)
  if [ "${full:-0}" -ge "$FULL_PCT" ]; then strikes=$((strikes+1)); else strikes=0; fi
  now=$(date +%s)
  if [ "$strikes" -ge "$STRIKES" ] && [ $((now - last_kill)) -ge "$COOLDOWN" ]; then
    line="$(pick)"; pid="$(echo "$line" | awk '{print $1}')"; rss="$(echo "$line" | awk '{print int($2/1024)}')"
    name="$(echo "$line" | awk '{print $3}')"; cmd="$(echo "$line" | cut -d' ' -f4- | cut -c1-120)"
    msg="memory pressure full=${full}% for $((STRIKES*POLL))s; killing pid $pid ($name, ${rss} MB): $cmd"
    echo "mem-guard: $msg"
    if [ "$DRY" = 0 ] && [ -n "$pid" ]; then
      kill -9 "$pid" 2>/dev/null
      [ -n "$TOPIC" ] && curl -fsS -m 10 -H "Title: $(hostname): mem-guard killed $name" -H "Priority: 4" -H "Tags: warning" \
        -d "$msg" "https://ntfy.sh/$TOPIC" >/dev/null 2>&1
    fi
    last_kill=$now; strikes=0
  fi
  sleep "$POLL"
done
