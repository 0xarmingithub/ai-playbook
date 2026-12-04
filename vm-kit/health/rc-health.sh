#!/bin/bash
# rc-health.sh - phone alerts for this Linux VM (added 2026-10-29). Same behaviour as rc-health.ps1 on the PC:
# every run (a 5-minute systemd timer) checks the services below and pushes to the phone through ntfy.
#   DOWN            service not active
#   NOT CONNECTED   Remote Control server alive but no open network connection
#   LOW DISK        root filesystem has less than $DISK_MIN_FREE_PCT percent free
#   HIGH LOAD       5-minute load above $LOAD_MAX, or more than $BLOCKED_MAX processes blocked on I/O (added 2026-11-19)
# A problem alerts only after it lasts $ALERT_AFTER_MIN minutes; then a reminder every $REMIND_EVERY_HOURS hours;
# a "recovered" message when it clears; one short "all OK" summary per day after $DAILY_HOUR_UTC:00 UTC, so a
# silent phone means "fine", not "the monitor died".
# Checked: every enabled claude-rc@* and ws-sync@* instance, ws-rt.service, disk space.
# The ntfy topic is read from $CONF/ntfy-topic (mode 600). It is never stored in this folder or any repo.
#   bash rc-health.sh          one check, prints the table
#   bash rc-health.sh --test   sends a test notification
set -u
CONF="${RC_HEALTH_CONF:-$HOME/.config/rc-health}"
STATE="${RC_HEALTH_STATE:-$HOME/.local/state/rc-health}"
ALERT_AFTER_MIN=20
REMIND_EVERY_HOURS=6
DAILY_HOUR_UTC=8
DISK_MIN_FREE_PCT=10
LOAD_MAX=12
BLOCKED_MAX=10
HOST="$(hostname)"
mkdir -p "$STATE"
LOG="$STATE/rc-health.log"
TOPIC="$(tr -d '[:space:]' < "$CONF/ntfy-topic" 2>/dev/null || true)"
[ -n "$TOPIC" ] || { echo "no topic in $CONF/ntfy-topic" >&2; exit 2; }
now=$(date +%s)

log() { echo "$(date -u '+%F %T')  $*" >> "$LOG"; [ "$(wc -l < "$LOG")" -gt 3000 ] && tail -n 3000 "$LOG" > "$LOG.tmp" && mv "$LOG.tmp" "$LOG"; }
ntfy() { # title body priority tags
  curl -fsS -m 20 -H "Title: $1" -H "Priority: $3" -H "Tags: $4" -d "$2" "https://ntfy.sh/$TOPIC" >/dev/null 2>&1 \
    || { log "ntfy send failed: $1"; return 1; }
}

if [ "${1:-}" = "--test" ]; then
  ntfy "$HOST monitor: test" "Test from $HOST at $(date -u +%H:%M) UTC. Alerts for this VM will arrive here." 3 white_check_mark && echo "test sent: true" || echo "test sent: false"
  exit 0
fi

# --- gather checks: lines of "key|status" -------------------------------------
rows=()
established_pids() { ss -tnpH state established 2>/dev/null | grep -oE 'pid=[0-9]+' | cut -d= -f2 | sort -u; }
EST="$(established_pids)"
unit_pids() { local cg; cg="$(systemctl show -p ControlGroup --value "$1" 2>/dev/null)"; [ -n "$cg" ] && cat "/sys/fs/cgroup$cg/cgroup.procs" 2>/dev/null; }

for f in /etc/systemd/system/multi-user.target.wants/claude-rc@*.service; do
  [ -e "$f" ] || continue
  u="$(basename "$f")"; n="${u#claude-rc@}"; n="${n%.service}"
  if [ "$(systemctl is-active "$u")" != active ]; then s="DOWN"
  else
    s="NOT CONNECTED"
    for p in $(unit_pids "$u"); do echo "$EST" | grep -qx "$p" && { s="OK"; break; }; done
  fi
  rows+=("rc:$n|$s")
done
for f in /etc/systemd/system/multi-user.target.wants/ws-sync@*.service; do
  [ -e "$f" ] || continue
  u="$(basename "$f")"; n="${u#ws-sync@}"; n="${n%.service}"
  [ "$(systemctl is-active "$u")" = active ] && s=OK || s=DOWN
  rows+=("sync:$n|$s")
done
if systemctl cat ws-rt.service >/dev/null 2>&1; then
  [ "$(systemctl is-active ws-rt.service)" = active ] && s=OK || s=DOWN
  rows+=("ws-rt|$s")
fi
free_pct=$(df --output=pcent / | tail -1 | tr -dc '0-9'); free_pct=$((100 - free_pct))
[ "$free_pct" -ge "$DISK_MIN_FREE_PCT" ] && s=OK || s="LOW DISK"
rows+=("disk|$s")
load5=$(awk '{print int($2)}' /proc/loadavg); blocked=$(awk '/^procs_blocked/ {print $2}' /proc/stat)
{ [ "$load5" -le "$LOAD_MAX" ] && [ "${blocked:-0}" -le "$BLOCKED_MAX" ]; } && s=OK || s="HIGH LOAD"
rows+=("load|$s")

# --- compare with saved state, alert -------------------------------------------
bad=0
for r in "${rows[@]}"; do
  key="${r%%|*}"; status="${r#*|}"; sf="$STATE/${key//[^A-Za-z0-9._-]/_}.state"
  prev_status=""; since=$now; alerted=0
  if [ -f "$sf" ]; then IFS=$'\t' read -r prev_status since alerted < "$sf"; fi
  if [ "$prev_status" != "$status" ]; then
    if [ -n "$prev_status" ] && [ "${alerted:-0}" != 0 ] && [ "$status" = OK ]; then
      mins=$(( (now - since) / 60 ))
      ntfy "$HOST: $key recovered" "$key is back up after $mins min ($prev_status)." 3 white_check_mark && log "$key recovered after $mins min"
    fi
    [ -n "$prev_status" ] && log "$key: $prev_status -> $status" || log "$key: first seen $status"
    prev_status="$status"; since=$now; alerted=0
  fi
  if [ "$status" != OK ]; then
    bad=$((bad+1))
    age=$(( (now - since) / 60 ))
    due=0
    if [ "$age" -ge "$ALERT_AFTER_MIN" ]; then
      if [ "$alerted" = 0 ]; then due=1; elif [ $(( (now - alerted) / 3600 )) -ge "$REMIND_EVERY_HOURS" ]; then due=1; fi
    fi
    if [ "$due" = 1 ]; then
      case "$status" in
        DOWN)          hint="Service not active. Try: sudo systemctl restart ${key}" ;;
        "NOT CONNECTED") hint="Process alive but offline. It usually restarts on its own." ;;
        "LOW DISK")    hint="Only ${free_pct}% free on /. Clean up before sync or builds fail." ;;
        "HIGH LOAD")   hint="Load ${load5} (5 min), ${blocked} blocked. Likely memory thrash. Check: cat /proc/pressure/memory; ps -eo pid,rss,comm --sort=-rss | head" ;;
        *)             hint="" ;;
      esac
      again=""; [ "$alerted" != 0 ] && again=" (still)"
      ntfy "$HOST: $key $status$again" "$status for $age min. $hint" 4 warning && { alerted=$now; log "ALERT sent: $key $status ($age min)"; }
    fi
  fi
  printf '%s\t%s\t%s\n' "$prev_status" "$since" "$alerted" > "$sf"
  printf '%-22s %-14s since %s\n' "$key" "$status" "$(date -d "@$since" '+%m-%d %H:%M')"
done

# --- daily summary -------------------------------------------------------------
today="$(date -u +%F)"; hour=$((10#$(date -u +%H)))
if [ "$hour" -ge "$DAILY_HOUR_UTC" ] && [ "$(cat "$STATE/last-daily" 2>/dev/null)" != "$today" ]; then
  body="$(printf '%s\n' "${rows[@]}" | sed 's/|/: /')"
  if [ "$bad" -gt 0 ]; then title="$HOST daily: $bad problem(s)"; else title="$HOST daily: all OK"; fi
  ntfy "$title" "$body" 2 clipboard && echo "$today" > "$STATE/last-daily"
fi
exit 0
