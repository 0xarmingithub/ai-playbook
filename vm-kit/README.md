# VM kit: a private Claude workstation on a free cloud VM

A small set of scripts that turns a fresh Ubuntu VM (built and tested on Oracle Cloud Always Free, ARM, Ubuntu 24.04) into a
Claude Code workstation you control from your phone, with your private project files kept in step with Google Drive.
It pairs with the playbook in the rest of this repository: the VM runs Claude Code, and the playbook gives every project
the same rules.

> Use the guided path if you are not technical: paste [`ONBOARDING-PROMPT.md`](ONBOARDING-PROMPT.md) into Claude Desktop
> and answer its questions. This README is the reference behind it.

```
  phone / browser --claude.ai-->  claude remote-control (one per project, systemd)  --+
                                                                                      v
  your computer(s) <-- Google Drive for desktop --> Google Drive <-- rclone, seconds --> ~/ws/<Project> on the VM
```

## What you end up with

- Claude Code on the VM, one `claude remote-control` server per project, started by systemd in `--permission-mode auto`.
  Your phone (Claude app) and claude.ai open those sessions. No laptop has to stay on.
- Each project folder on the VM stays in sync with a Google Drive folder, both ways, in seconds (VM to Drive about 5 to 8 s;
  Drive to the VM depends on Drive for desktop, about 15 to 20 s).
- Access to the VM over Tailscale only. Public SSH is closed at the VM firewall and at the cloud firewall.
- Optional phone alerts (ntfy) when a server, the sync or memory is unhealthy.

## What is in this folder

| Path | What it is |
|---|---|
| `scripts/01-upgrade.sh` ... `10-remote-control.sh` | the steps, in order. Each says where to run it |
| `scripts/14-health-notify.sh` | optional phone alerts |
| `scripts/verify.sh` | read-only health check of a finished VM |
| `bin/claude-start-session` | starts a Claude session on the VM in tmux, in auto mode |
| `sync/` | the sync daemon `ws-rt.py` (inotify + Drive changes feed + one `rclone bisync` per folder), its units, filters and examples. `sync/README.md` has the details and the gotchas |
| `health/`, `extras/` | `rc-health.sh` (alerts), `mem-guard.sh` (memory pressure guard), `oci-keepalive.sh` (stops an idle free VM from being reclaimed) |
| `systemd/` | units for the above |

Not included (on purpose): the Windows PC kit, workspace-specific installs, the remote desktop and browser setup, and the
scripts that port an existing Claude profile from a PC. If you have no PC to port from, the playbook installs your rules on the VM instead.
Where a script comment says "PC", read "another computer of yours (optional)".

## Decisions behind it (read before you change anything)

1. **Local disk plus sync, not a Drive mount.** Git, tests and large trees over a FUSE mount are slow and fragile.
2. **One folder at a time.** One recursive `rclone bisync` of a 10k-file tree takes minutes just to list Drive. The daemon syncs only the folder that changed, in 1 to 3 s.
3. **Git is never synced.** `.git` is excluded both ways. Each machine has its own clone; code moves by git push and pull, working files move by sync. Use a private GitHub remote.
4. **Secrets stay per machine.** `.env*`, keys and session files are excluded from sync. Put a secret on the VM yourself, never in Drive.
5. **Tailscale only.** After the VM answers over Tailscale, port 22 is closed at both firewalls. Recovery if you lock yourself out: the cloud console's instance console connection. Do not reopen public 22.
6. **Deletes are safe-ish.** Drive deletes go to the Drive trash; files removed locally because of a Drive delete go to `~/.ws-trash/<job>/<date>`; rclone aborts a run that would delete more than 50% of a folder.
7. **Every server and session runs in `auto` mode.** Sessions in different modes cannot message each other, and the phone and web pickers have no Bypass option.

## Before you start (only you can do these)

- A VM with first access. On a free account the largest free ARM shape (`VM.Standard.A1.Flex`, up to 4 OCPU / 24 GB per tenancy) is the comfortable one. A 1 GB AMD micro shape runs one server and nothing else. Check the current free limits.
- If you have no SSH from your computer: use the cloud console's browser shell for steps 1 to 3.
- A Tailscale account on your personal devices (phone first).
- A Google Cloud project with the Drive API enabled, an OAuth client of type Desktop, and the consent screen published to production (in "Testing" mode Google expires the login every 7 days). Keep the client id and secret out of shared files.
- A Claude subscription that includes Remote Control, and a GitHub account for private repos.

## Steps

`<vm>` is an SSH alias or `user@host`. Times are what it took on the first build.

| Step | Script | Time | You must |
|---|---|---|---|
| 1 upgrade, reboot | `01-upgrade.sh` | 15 min | run it detached, wait for `UPGRADE-DONE` |
| 2 hostname | `02-set-hostname.sh` | 1 min | |
| 3 Tailscale | `03-tailscale-install.sh`, then `tailscale up` | 10 min | approve the login URL; disable key expiry for the server; test a NEW connection over the tailnet |
| 4 close public SSH | Oracle images only: `04-close-public-ssh.sh` (it stops with ABORT if Tailscale's firewall chain is missing, which is its safety check), plus remove the port-22 rule in the cloud console | 10 min | only after step 3 works; run it through the tailnet address. On another cloud, close port 22 in that cloud's firewall instead |
| 5 swap and zram | `05-swap-zram.sh` | 2 min | skip zram on 1 GB shapes |
| 6 developer tools | `06-dev-tools.sh` (lean set); `WITH_EXTRAS=1` adds PHP, ffmpeg, OCR, a headless browser and other vendors' CLIs | 3 min lean, 10 min with extras | run it detached |
| 7 rclone and Drive | `07-rclone-install.sh` | 15 min | authorise Google Drive once (below) |
| 8 sync | `scp -r vm-kit <vm>:~/`, then `bash ~/vm-kit/scripts/08-install-sync.sh`, then edit `rt.json` | 1 h, mostly waiting | choose the first-sync direction yourself; dry run first |
| 9 Claude config | log in with `claude` then `/login`, then `bash 09-claude-config.sh`. It pre-accepts folder trust and sets auto mode; `WITH_HELPERS=1` also installs two optional tools | 10 min | the login |
| 10 servers | `10-remote-control.sh rc.table` (one line per project: `Folder\|NameOnPhone\|--spawn same-dir`). Needs the step 9 login: without it each server stops with "You must be logged in to use Remote Control" | 5 min | check the phone |
| check | `verify.sh`, reboot once, run it again | 5 min | every service must come back by itself |
| alerts | `14-health-notify.sh` | 5 min | optional; the ntfy topic name is a secret |

### Authorising Google Drive without a browser on the VM (step 7)

Run `rclone authorize drive "<client_id>" "<client_secret>" --auth-no-open-browser` on the VM, then complete the
approval in a browser. The link points at `127.0.0.1:53682`, so the browser's machine must reach the VM's port 53682:
- from a computer with SSH: `ssh -N -L 53682:127.0.0.1:53682 <vm>`, then open the link there; or
- run `rclone authorize drive` on any computer with a browser (rclone is a single portable file) and paste the printed token into the VM's `rclone.conf`.

Then write `~/.config/rclone/rclone.conf` from `sync/rclone.conf.example`, test `rclone lsf gd: --dirs-only`, `shred -u` the token file and `chmod 600` the conf.
The token has full Drive scope for the Google account that approved it; revoke it at the account's permissions page.

### The first sync (step 8)

1. Edit `~/.config/ws-sync/rt.json`: one job per project (name, rclone remote path, local path, filter, `sweep_seconds`).
2. Dry run first and read the file counts and what would be deleted. Then baseline each job once: `rclone bisync ... --resync --resync-mode newer` (no deletes, newer wins). Run it detached for a big tree.
3. `sudo systemctl enable --now ws-rt`. Test both directions with a throw-away file, then delete it and confirm it vanishes everywhere.
4. In each project's git repo on the VM: `git config core.autocrlf true` if files also come from a Windows computer.

## What was tested (2026-12-04)

A throwaway Ubuntu 24.04 ARM VM (2 CPU, 8 GB) on another cloud, deleted afterwards. Steps 1, 2, 3 (install only), 5, 6, 7, 8
(files and units), 9, 10 (up to the login), 14 and `verify.sh` ran; a reboot brought the alert timer, memory guard and
earlyoom back by themselves. The sync filter was tested with a local folder standing in for Drive: no secret-looking file
reached the other side, and files moved both ways.

Not tested, because they need a human or the real service: the Tailscale login, step 4 on an Oracle image, the Google Drive
authorisation and live sync (`ws-rt` against Drive), the Claude login, a real Remote Control session from a phone, and the
x86 download names (checked against the release lists only).

## Day-2 operations

| Task | Command |
|---|---|
| Is sync healthy? | `journalctl -u ws-rt -n 30`, `bash scripts/verify.sh`; look for `ERR`, `ATTENTION`, `.conflict` files |
| Restart sync | `sudo systemctl restart ws-rt` (state survives) |
| Add a project | add a job to `rt.json`, copy and baseline it, add a line to `rc.table`, `sudo systemctl enable --now claude-rc@<Name>` |
| A bisync run says "must run --resync" | read the log first; a blind `--resync` never deletes but can undo a delete |
| Recover something removed by sync | `~/.ws-trash/<job>/<date>/`, or the Drive trash (30 days) |
| Update tools | Claude Code updates itself (native installer; `claude doctor` should say `Auto-updates: enabled`); `sudo apt-get update && sudo apt-get full-upgrade`, then reboot |

## Gotchas

- Test every sync exclusion so it can fail: `rclone lsf <remote> -R --filter-from <file> | grep -c "^secrets/"` must print 0, and compare with the unfiltered count.
- Services read their environment only at start: restart `claude-rc@<Name>` after changing its env file.
- Services start with a minimal PATH, so per-user CLIs are linked into `/usr/local/bin` (step 6).
- Two machines editing the same file within seconds: one edit is lost (it survives only in Drive's version history).
- Drive-native documents (`.gdoc`, `.gsheet`) are skipped.
- A project's own hooks may be Windows-only and make every new phone session fail ("Remote Control didn't finish connecting"). Read a repo's hooks before the first phone session.
- Virtual environments are never synced. Rebuild each on the VM.
- `MemoryMax` in `systemd/claude-rc@.service` is sized for about 8 GB or more. On a small VM lower it to roughly 60 to 70% of RAM divided by the number of servers.
- A free VM that stays almost idle for about 7 days can be reclaimed by the cloud provider; `extras/oci-keepalive.sh` keeps it busy.
- `rclone config update` hangs without a terminal; edit `rclone.conf` directly.

## Security notes

- Everything assumes a private tailnet and owner-only Drive. Keep the VM Tailscale-only.
- `--permission-mode auto` accepts commands from your phone without prompts on that machine.
- Keep `.env`, `rclone.conf` and `~/.claude.json` at mode 600. Never commit them.
- Never copy a token between machines. Each machine signs in on its own.
