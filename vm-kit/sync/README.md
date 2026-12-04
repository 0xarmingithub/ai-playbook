# linux/sync: two-way Drive sync for the VM

Keep these files identical to what runs on the VM (`md5sum ~/bin/ws-rt.py ~/bin/ws-sync.sh`). Placeholders only:
`<Job>`, `<remote>`, `Ws1`. No real names, ids or paths in this folder.

## What runs

| File | Runs as | Does |
|---|---|---|
| `ws-rt.py` | `ws-rt.service`, one process for all jobs | inotify (local) and the Drive changes feed (every 3 s) mark a folder dirty; the folder alone is synced with `rclone bisync --max-depth 1`, state in `~/.cache/rclone/bisync-rt`. Per job, a **sweep** is the safety net (below). |
| `ws-sync.sh` | `ws-sync@<Job>.service` | legacy full-tree bisync. Only for a job whose sweep is off. It refuses to run a swept job. |
| `tests/repro-split.sh` | by hand | reproduces the old split (two bisync states) in `/tmp`. Must split. |
| `tests/test_ws_rt.py` | by hand | 32 checks of ws-rt.py on `/tmp` dirs. Must print `ALL PASS`. |
| `tests/test_ws_rt_alerts.py` | by hand | 20 checks of the phone alerts: no alert after 1 failed sweep, one after 2, none again within 6 hours, one recovery message. Needs only python3 (fake ntfy on localhost). Must print `ALL PASS`. |
| `tests/sweep_dryrun.py` | by hand | read-only sweep of live jobs (`python3 tests/sweep_dryrun.py <Job> ...`): what differs, what is new, what would be removed. Changes nothing. Run it before moving a job to the sweep: every folder should be equal, because the refresh pass only fixes equal folders. |

## Why one bisync state per folder (2026-11-03)

ws-rt and a full ws-sync job on the same tree keep separate state. Every file ws-rt syncs then looks "changed in
both paths" to the full job. If the PC saves the file again while the full job runs, rclone compares the copies
(they differ) but picks the winner from listing times taken up to 30 s earlier (equal): no winner, both renamed,
`NAME.conflict1` + `NAME.conflict2`, `NAME` gone on both sides. `tests/repro-split.sh` shows it in 10 seconds.
Waiting for ws-rt to be idle does not help: the split happens with ws-rt idle.

So a job is either swept by ws-rt (one state, the default for new jobs) or synced by ws-sync@ alone. Never both.

## The sweep (per job, every `sweep_seconds`)

1. Lists Drive and local with the job filter from the job root (`rclone lsjson -R`). A failed listing: nothing done.
2. A folder on both sides whose files differ (name, size, modtime over 2 s) gets the normal per-folder run.
3. A folder on one side only: new (never synced) is synced with everything under it. Synced before: it was removed
   on the other side. `sweep_remove = report` logs it; `act` removes it, only if at most `sweep_max_removals` such
   folders, a fresh re-check agrees, nothing in it changed in the last 15 min, and no sync of it is pending.
   Drive side: deletes exactly the synced files (Drive trash), never files the filter excludes. Local side: moves
   the folder to `~/.ws-trash/<Job>/<date>/sweep/`. Nothing is deleted for good.
4. A folder on neither side: its baseline is dropped, so a later re-creation counts as new.

Per-folder runs of a swept job also retry once with `--force` after rclone's "all files were changed" abort (a
one-file folder trips it on every edit). "too many deletes" is never forced; the log shows the command to run by hand.

## Install (new VM)

1. Copy `ws-rt.py`, `ws-sync.sh` to `~/bin/`, `chmod +x`; copy `../systemd/ws-rt.service` (and `ws-sync@.service`
   only if a job keeps the legacy pass) to `/etc/systemd/system/`.
2. Write `~/.config/ws-sync/rt.json` from `rt.json.example` and the filter files (`filter.txt`).
3. Baseline each job once (kit README, step 8).
4. `sudo systemctl enable --now ws-rt`. Do not enable `ws-sync@<Job>` for a swept job.

## Config: `~/.config/ws-sync/rt.json`

| Key (top level or per job; per job wins) | Default | Meaning |
|---|---|---|
| `poll_seconds`, `debounce_seconds`, `workers` | 3, 1.2, 3 | Drive feed poll, event debounce, parallel folder runs |
| `sweep_seconds` | 0 | sweep interval; 0 = off (then ws-sync@<Job> is the safety net) |
| `sweep_remove` | `report` | `report` or `act` for folders removed on one side |
| `sweep_max_removals` | 3 | more one-sided removals than this in one sweep: nothing removed, ATTENTION logged |
| `sweep_start_delay` | 120 | seconds after start before the first sweep |
| per job: `name`, `remote`, `local`, `filter`, `extra_exclude` | | as before |

## Move a job from ws-sync@ to the sweep

1. `python3 tests/sweep_dryrun.py <Job>` must show `"differ": 0` (if a folder differs, wait for the old full job's
   next run and check again: a folder that differs AND has stale ws-rt state gets a stray `.conflict1` on its first
   forced run). Then `sudo systemctl disable --now ws-sync@<Job>` once its lock `/tmp/ws-sync-<Job>.lock` is free,
   and run the dry run once more.
2. In `rt.json` set `"sweep_seconds": 900, "sweep_remove": "report"` on the job.
3. `touch ~/.config/ws-sync/refresh-<Job>` (one-time: every folder whose sides are equal gets one forced run, which
   brings ws-rt's state up to date; without it the first edit in a folder the full job synced last can leave a
   stray `.conflict1`, see test T4).
4. `sudo systemctl restart ws-rt` at a quiet time (all jobs pause about a minute).
5. Watch `~/logs/ws-rt-<Job>.log` for a day: `SWEEP REPORT` lines list what `act` would remove; any `Renaming`
   line must come from a real two-sided edit. Then set `sweep_remove` to `act` and restart.
Rollback: `sudo systemctl enable --now ws-sync@<Job>` and set `sweep_seconds` 0 (restart ws-rt).

## Logs

`journalctl -u ws-rt`, and per job `~/logs/ws-rt-<Job>.log` (5 MB rotation): `SWEEP {...}` summary, `SWEEP REPORT`,
`SWEEP ATTENTION` (failed listing, too many removals), `SWEEP removed`, `rclone:` conflict lines (renames, winner),
errors, and `ATTENTION many deletes` with the manual command.

## Phone alerts (since 2026-11-08)

ws-rt pushes through ntfy, using the topic file `~/.config/rc-health/ntfy-topic` (mode 600, the same one rc-health uses; no
new secret). Sweep listing failed 2 times in a row: one alert per job, then at most one every 6 hours, then one "recovered"
message. `ATTENTION many deletes`, `folders are gone on one side` and a resync `ERR` and a crashed sweep (`SWEEP EXC`) alert at once, same 6-hour limit.
The text names `invalid_grant` and the fix (publish the OAuth app if it is in Testing, then `rclone config reconnect <remote>:`).
State is in memory, so a ws-rt restart can repeat one alert. If the topic file is missing, the line `ALERT not sent` appears in the journal.

## Test (any machine with rclone, python3, strace)

```bash
bash tests/repro-split.sh                                   # before: Case A stray .conflict1, Case B split
python3 tests/test_ws_rt.py ./ws-rt.py ~/.config/ws-sync/filter.txt   # after: ALL PASS
```
Both use `/tmp` only and set `WS_RT_CONFIG_DIR`, `WS_RT_WORKDIR`, `WS_RT_TRASH`, `WS_RT_LOGDIR` (the service never
sets them). Read-only check against live jobs (lists both sides, changes nothing): `python3 tests/sweep_dryrun.py <Job> ...`.

## Limits

- A folder removed on both sides and re-created on one side before any sync or sweep sees it can be taken for
  "removed on the other side". The 15-min guard covers fresh files; old-mtime copies would go to `~/.ws-trash`.
- When VM removes a folder that still holds PC-only excluded files (such as `.env`) on Drive, the folder stays
  on Drive with those files, and an empty copy comes back on the VM. That matches the PC, which still has it.
- ws-rt still runs `--resync --resync-mode newer` on a folder when rclone says "Must run --resync" and the Drive
  folder exists (lost state). It never deletes; it can bring back a file removed since the last good sync.
