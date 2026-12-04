#!/bin/bash
# Two-way Drive <-> local sync loop for one sync job. Usage: ws-sync.sh <JobName>
# Config line in ~/.config/ws-sync/ws.conf:
#   JobName|rclone-remote-path|interval-seconds|local-dir-under-~/ws|filter-file|watch(yes/no)
# watch=yes: wake early on a local file change (inotify). Then run rclone bisync.
# .git, secrets, caches and venvs are never synced (see the filter files in ~/.config/ws-sync/).
name="$1"
line=$(grep "^${name}|" "$HOME/.config/ws-sync/ws.conf") || { echo "no config for $name"; exit 2; }
IFS='|' read -r _ remote interval ldir filt watch <<< "$line"
# 2026-11-03: a job that ws-rt sweeps (rt.json sweep_seconds > 0) must not also get this full bisync. Its separate state
# sees every file ws-rt synced as "changed in both paths" and split files into NAME.conflict1 + NAME.conflict2.
if python3 - "$HOME/.config/ws-sync/rt.json" "$name" <<'PY'
import json, sys
c = json.load(open(sys.argv[1]))
j = [x for x in c.get("jobs", []) if x.get("name") == sys.argv[2]]
sys.exit(0 if j and float(j[0].get("sweep_seconds", c.get("sweep_seconds", 0))) > 0 else 1)
PY
then
  echo "$name is swept by ws-rt (rt.json sweep_seconds > 0); not running a second full bisync. Disable ws-sync@$name."
  exec sleep infinity
fi
dir="$HOME/ws/$ldir"; F="$HOME/.config/ws-sync/$filt"; lock="/tmp/ws-sync-$name.lock"
# 2026-11-03: every run's full rclone output goes to this file (the journal keeps only 3 lines), so a
# .conflict1/.conflict2 split can be traced. Rotated at 5 MB.
log="$HOME/logs/ws-sync-$name.log"; mkdir -p "$HOME/logs"
COMMON=(--filter-from "$F" --drive-skip-gdocs --transfers 8 --checkers 16 --modify-window 2s
        --conflict-resolve newer --conflict-loser num --resilient --recover --create-empty-src-dirs
        --max-lock 10m --log-level INFO)
mkdir -p "$dir"
last=0
while true; do
  now=$(date +%s)
  if [ $((now - last)) -lt 15 ]; then sleep $((15 - (now - last))); fi
  last=$(date +%s)
  out=$(flock -n "$lock" rclone bisync "$remote" "$dir" "${COMMON[@]}" 2>&1 | grep -v "client_id, which is being retired")
  if [ -f "$log" ] && [ "$(stat -c %s "$log")" -gt 5242880 ]; then mv -f "$log" "$log.1"; fi
  { echo "=== $(date -u +%FT%T) $name"; echo "$out"; } >> "$log"
  echo "$(date -u +%T) $name: $(echo "$out" | tail -3 | tr '\n' ' ' | cut -c1-300)"
  if echo "$out" | grep -qiE "must run --resync|critical error|bisync aborted"; then  # not a bare "critical": file names like CRITICAL.md appear at INFO level
    echo "bisync needs attention for $name; pausing 300 s (not auto-resyncing, to avoid overwriting)"; sleep 300
  fi
  if [ "$watch" = yes ]; then
    inotifywait -r -q -t "$interval" -e close_write,create,delete,move \
      --exclude '(^|/)(\.git|node_modules|\.venv[^/]*|venv[^/]*|__pycache__|\.pytest_cache|\.mypy_cache|\.ruff_cache|data)(/|$)' \
      "$dir" >/dev/null 2>&1
    sleep 3
  else
    sleep "$interval"
  fi
done
