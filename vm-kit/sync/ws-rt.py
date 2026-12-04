#!/usr/bin/env python3
"""Event-driven two-way Drive <-> local sync (seconds, not minutes).

How it works
- Local changes: inotifywait streams file events; the directory that holds the changed item is marked dirty.
- Drive changes: the Drive changes feed is polled every few seconds; the folder that holds the changed item is marked dirty.
- A dirty directory is synced alone (not recursively) with `rclone bisync`, which keeps rclone's own rules for
  conflicts (newer wins, loser kept as .conflictN) and deletions (Drive deletes go to the Drive trash,
  local deletes caused by Drive go to ~/.ws-trash).
- Safety net, two kinds (per job, rt.json):
  - sweep_seconds > 0 (2026-11-03): this daemon sweeps the job itself. It lists both sides, marks folders that differ
    (they then get the normal per-folder run, so there is ONE bisync state per folder), and handles folders that exist
    on one side only. Do NOT also run ws-sync@<job>: a second full bisync with its own state sees every file this
    daemon synced as "changed in both paths" and can split a file into NAME.conflict1 + NAME.conflict2.
  - sweep_seconds = 0: the old slow full `ws-sync@<job>` pass is the safety net (moves, removals, overflow).
Config: ~/.config/ws-sync/rt.json. README: linux/sync/README.md in the kit.
"""
import concurrent.futures as cf
import datetime, fnmatch, json, os, posixpath, re, shutil, subprocess, sys, tempfile, threading, time
import urllib.parse, urllib.request, urllib.error, configparser

HOME = os.path.expanduser("~")
# The WS_RT_* variables exist for the scratch tests (README); the service never sets them.
CD = os.environ.get("WS_RT_CONFIG_DIR", HOME + "/.config/ws-sync")
CFG = json.load(open(CD + "/rt.json"))
POLL = float(CFG.get("poll_seconds", 3))
DEBOUNCE = float(CFG.get("debounce_seconds", 1.2))
WORKERS = int(CFG.get("workers", 3))
STATE_FILE = CD + "/rt.state.json"
BASE_FILE = CD + "/rt.baselined.json"
TRASH = os.environ.get("WS_RT_TRASH", HOME + "/.ws-trash")
WORKDIR = os.environ.get("WS_RT_WORKDIR", HOME + "/.cache/rclone/bisync-rt")
LOGDIR = os.environ.get("WS_RT_LOGDIR", HOME + "/logs")
RCLONE = os.environ.get("WS_RT_RCLONE", "rclone").split()
RECENT = 900   # a folder with a file changed in the last 15 min is never removed by the sweep
GLOBAL_EXCL = r"(^|/)(\.git|node_modules|\.venv[^/]*|venv[^/]*|__pycache__|\.pytest_cache|\.mypy_cache|\.ruff_cache|\.claude/worktrees)(/|$)|\.partial$"


def log(*a):
    print(time.strftime("%H:%M:%S"), *a, flush=True)


_file_lock = threading.Lock()


def jlog(job, *a):
    """A journal line, also kept in ~/logs/ws-rt-<job>.log (conflicts, errors, sweep actions; 5 MB rotation)."""
    log(job.name, *a)
    try:
        os.makedirs(LOGDIR, exist_ok=True)
        p = LOGDIR + "/ws-rt-" + job.name + ".log"
        with _file_lock:
            if os.path.exists(p) and os.path.getsize(p) > 5 << 20:
                os.replace(p, p + ".1")
            with open(p, "a", encoding="utf-8") as f:
                f.write(time.strftime("%Y-%m-%dT%H:%M:%S ") + " ".join(str(x) for x in a) + "\n")
    except OSError:
        pass


# ---------- phone alerts (ntfy) ----------
# Added 2026-11-08: a Google OAuth app in "Testing" mode killed every rclone token after 7 days (invalid_grant) and
# the sweep logged "listing failed" 202 times over 11 hours with nobody told. Alerts reuse rc-health's topic file,
# so no new secret exists. State is in memory only: a restart can repeat one alert, never lose a problem.
NTFY_TOPIC_FILE = os.environ.get("WS_RT_NTFY_TOPIC_FILE", HOME + "/.config/rc-health/ntfy-topic")
NTFY_URL = os.environ.get("WS_RT_NTFY_URL", "https://ntfy.sh")
ALERT_EVERY = 6 * 3600   # at most one alert per job and problem in this time
ALERT_SAME_EVERY = 24 * 3600   # a one-sided deletion that stays the same (same folders) reminds once a day, not every 6 hours
SWEEP_FAILS = 2          # failed sweep listings in a row before the first alert
alert_state = {}         # (job name, kind) -> time the last alert was sent
sweep_fails = {}         # job name -> failed sweeps in a row
alert_lock = threading.Lock()


def now():
    return time.time()   # one place, so the test can move the clock


def send_alert(title, body, priority=4, tags="warning"):
    """One push through ntfy. Returns True if ntfy took it. Never raises. Titles must be plain ASCII (HTTP header)."""
    topic = ""
    try:
        topic = open(NTFY_TOPIC_FILE, encoding="utf-8").read().strip()
        if not topic:
            raise OSError("topic file is empty")
        req = urllib.request.Request(NTFY_URL + "/" + topic, data=body.encode("utf-8"),
                                     headers={"Title": title, "Priority": str(priority), "Tags": tags})
        urllib.request.urlopen(req, timeout=20).read()
        return True
    except Exception as e:
        log("ALERT not sent:", title, "|", type(e).__name__, str(e).replace(topic, "<topic>")[:150] if topic else str(e)[:150])
        return False


def alert(job, kind, title, body, priority=4, tags="warning", key="", every=ALERT_EVERY):
    """Throttled alert: one per (job, kind, key) per `every` seconds. A send that failed is not counted, so the next call
    retries. `key` names the exact condition (for example the set of folders): a different key alerts at once."""
    with alert_lock:
        last = alert_state.get((job.name, kind, key))
        if last is not None and now() - last < every:
            return False
        if send_alert(title, body, priority, tags):
            alert_state[(job.name, kind, key)] = now()
            return True
        return False


def fix_hint(job):
    return ("If the error says invalid_grant, Google refused the rclone login. Fix: publish the Google OAuth app if it is "
            "in Testing (tokens die after 7 days there), then run: rclone config reconnect %s:" % job.remote.split(":")[0])


def sweep_failed(job, err):
    with alert_lock:
        n = sweep_fails[job.name] = sweep_fails.get(job.name, 0) + 1
    if n >= SWEEP_FAILS:
        alert(job, "sweep", "ws-rt %s: sync is failing" % job.name,
              "%d sweeps in a row could not list %s, so nothing is syncing. Last error: %s\n%s"
              % (n, job.name, " ".join((err or "").split())[-300:] or "(none)", fix_hint(job)))


def sweep_ok(job):
    with alert_lock:
        n = sweep_fails.pop(job.name, 0)
        alerted = alert_state.pop((job.name, "sweep", ""), None) is not None
    if alerted:   # only tell about recovery when the failure was told
        send_alert("ws-rt %s: sync recovered" % job.name,
                   "The sweep works again after %d failed sweeps." % n, 3, "white_check_mark")


# ---------- rclone filter matcher (only used to skip useless runs; rclone applies the real filter) ----------
def glob_to_re(p):
    anchored = p.startswith("/")
    p = p.lstrip("/")
    out, i = "", 0
    while i < len(p):
        c = p[i]
        if p[i:i + 2] == "**":
            out += ".*"; i += 2
        elif c == "*":
            out += "[^/]*"; i += 1
        elif c == "?":
            out += "[^/]"; i += 1
        else:
            out += re.escape(c); i += 1
    return re.compile(("^" if anchored else "^(?:.*/)?") + out + "$")


class Filt:
    def __init__(self, path):
        self.rules = []
        for line in open(path, encoding="utf-8"):
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            sign, pat = line[0], line[2:].strip()
            self.rules.append((sign == "+", glob_to_re(pat)))

    def excluded(self, rel):
        parts = rel.split("/")
        for n in range(1, len(parts) + 1):
            sub = "/".join(parts[:n])
            for inc, rx in self.rules:
                if rx.match(sub):
                    if inc:
                        break
                    return True
        return False


# ---------- Google Drive API (read-only: changes feed + parent lookups) ----------
class Api:
    def __init__(self):
        self.tok, self.exp = None, 0

    def token(self):
        if self.tok and time.time() < self.exp - 60:
            return self.tok
        cp = configparser.ConfigParser(interpolation=None)
        cp.read(HOME + "/.config/rclone/rclone.conf")
        s = cp["gd"]
        t = json.loads(s["token"])
        data = urllib.parse.urlencode({"client_id": s["client_id"], "client_secret": s["client_secret"],
                                       "refresh_token": t["refresh_token"], "grant_type": "refresh_token"}).encode()
        r = json.load(urllib.request.urlopen("https://oauth2.googleapis.com/token", data, timeout=30))
        self.tok, self.exp = r["access_token"], time.time() + int(r.get("expires_in", 3000))
        return self.tok

    def get(self, path, **params):
        params.setdefault("supportsAllDrives", "true")
        url = "https://www.googleapis.com/drive/v3/" + path + "?" + urllib.parse.urlencode(params)
        for attempt in range(4):
            try:
                req = urllib.request.Request(url, headers={"Authorization": "Bearer " + self.token()})
                return json.load(urllib.request.urlopen(req, timeout=30))
            except urllib.error.HTTPError as e:
                if e.code == 401:
                    self.tok = None
                elif e.code in (403, 404):
                    return None
                time.sleep(1 + attempt * 2)
            except Exception:
                time.sleep(1 + attempt * 2)
        return None


api = Api()


def rc(args, timeout=300, inp=None):
    p = subprocess.run(RCLONE + args, capture_output=True, text=True, timeout=timeout)
    err = "\n".join(l for l in p.stderr.splitlines() if "shared Google Drive client_id" not in l)
    return p.returncode, p.stdout, err


# ---------- jobs ----------
class Job:
    def __init__(self, c):
        self.name, self.remote, self.local = c["name"], c["remote"], c["local"].rstrip("/")
        self.filt_file = CD + "/" + c["filter"]
        self.d1_file = CD + "/" + c["filter"].replace(".txt", "-d1.txt")
        self.extra_excl = c.get("extra_exclude")
        self.filt = Filt(self.filt_file)
        self.sweep_s = float(c.get("sweep_seconds", CFG.get("sweep_seconds", 0)))
        self.sweep_remove = c.get("sweep_remove", CFG.get("sweep_remove", "report"))   # report | act
        self.max_removals = int(c.get("sweep_max_removals", CFG.get("sweep_max_removals", 3)))
        self.next_sweep = 0.0
        self.dirs = {}  # drive folder id -> rel path
        self.lock = threading.Lock()
        # one-level filter: this directory's files only
        with open(self.filt_file, encoding="utf-8") as f:
            base = f.read().rstrip("\n")
        with open(self.d1_file, "w", encoding="utf-8") as f:
            f.write(base + "\n- /*/**\n")

    def load_dirs(self):
        # the folder's own ID is not reported by `--stat`; read it from the parent's listing
        parent, _, leaf = self.remote.rpartition("/")
        rcode, out, err = rc(["lsjson", "--dirs-only", "--max-depth", "1", "--no-mimetype", "--no-modtime", parent], 120)
        if rcode != 0:
            log(self.name, "cannot list parent of remote:", err[-200:]); return False
        match = [e for e in json.loads(out) if e["Name"] == leaf]
        if not match or "ID" not in match[0]:
            log(self.name, "cannot find folder id for", leaf); return False
        self.root_id = match[0]["ID"]
        d = {self.root_id: ""}
        rcode, out, err = rc(["lsjson", "-R", "--dirs-only", "--fast-list", "--no-mimetype", "--no-modtime",
                              "--filter-from", self.filt_file, self.remote], 600)
        if rcode == 0:
            for e in json.loads(out):
                d[e["ID"]] = e["Path"]
        else:
            log(self.name, "dir listing failed:", err[-200:])
        self.dirs = d
        log(self.name, "folders mapped:", len(d))
        return True


jobs = [Job(c) for c in CFG["jobs"]]
byname = {j.name: j for j in jobs}
dirty = {}          # (job, rel) -> last mark time
dirty_lock = threading.Lock()
running = set()
baselined = set(tuple(x) for x in (json.load(open(BASE_FILE)) if os.path.exists(BASE_FILE) else []))
baselined_at = {}   # (job, rel) -> time it was baselined by THIS process (older ones count as 0)
low = []            # (job, rel) background baseline queue
low_running = set()
refresh_q = []      # (job, rel) one-time forced runs that bring this daemon's state up to date (cutover)
force_keys = set()  # keys whose next run uses --force (refresh pass)
stats = {"runs": 0, "errors": 0}


def mark(job, rel, prio=True):
    with dirty_lock:
        dirty[(job.name, rel)] = time.time()


def save_baselined():
    with dirty_lock:
        json.dump(sorted(baselined), open(BASE_FILE, "w"))


# ---------- resolve a Drive folder id to (job, rel) ----------
memo = {}


def resolve_folder(fid, depth=0):
    for j in jobs:
        if fid in j.dirs:
            return j, j.dirs[fid]
    if fid in memo:
        return memo[fid]
    if depth > 30:
        return None
    meta = api.get("files/" + fid, fields="id,name,parents")
    res = None
    if meta and meta.get("parents"):
        r = resolve_folder(meta["parents"][0], depth + 1)
        if r:
            j, prel = r
            rel = (prel + "/" + meta["name"]) if prel else meta["name"]
            if not j.filt.excluded(rel):
                j.dirs[fid] = rel
                res = (j, rel)
    memo[fid] = res
    return res


def handle_change(ch):
    f = ch.get("file")
    if not f:
        return  # permanent removal without metadata: left to the slow safety-net pass
    for pid in f.get("parents", []) or []:
        r = resolve_folder(pid)
        if not r:
            continue
        j, rel = r
        if f.get("mimeType") == "application/vnd.google-apps.folder":
            nrel = (rel + "/" + f["name"]) if rel else f["name"]
            if not j.filt.excluded(nrel):
                j.dirs[f["id"]] = nrel
                mark(j, nrel)
        elif not j.filt.excluded((rel + "/" + f.get("name", "x")) if rel else f.get("name", "x")):
            mark(j, rel)
        mark(j, rel)


def poll_loop():
    st = json.load(open(STATE_FILE)) if os.path.exists(STATE_FILE) else {}
    tok = st.get("page_token")
    if not tok:
        r = api.get("changes/startPageToken")
        tok = r["startPageToken"]
    log("changes feed from token", tok)
    while True:
        try:
            while True:
                r = api.get("changes", pageToken=tok, pageSize=200, includeRemoved="true",
                            includeItemsFromAllDrives="true", restrictToMyDrive="false",
                            fields="nextPageToken,newStartPageToken,changes(fileId,removed,file(id,name,mimeType,trashed,parents))")
                if r is None:
                    break
                for ch in r.get("changes", []):
                    handle_change(ch)
                if "nextPageToken" in r:
                    tok = r["nextPageToken"]; continue
                tok = r.get("newStartPageToken", tok)
                json.dump({"page_token": tok}, open(STATE_FILE, "w"))
                break
        except Exception as e:
            log("poll error", repr(e)[:200])
        time.sleep(POLL)


# ---------- local watcher ----------
def watch(job):
    excl = GLOBAL_EXCL if not job.extra_excl else "(" + GLOBAL_EXCL + ")|(" + job.extra_excl + ")"
    cmd = ["inotifywait", "-m", "-r", "-q", "--format", "%w%f|%e", "-e",
           "close_write,create,delete,moved_from,moved_to", "--exclude", excl, job.local]
    while True:
        p = subprocess.Popen(cmd, stdout=subprocess.PIPE, text=True, errors="replace")
        log(job.name, "watching", job.local)
        for line in p.stdout:
            path, _, ev = line.rstrip("\n").rpartition("|")
            if not path.startswith(job.local):
                continue
            rel = path[len(job.local):].strip("/")
            isdir = "ISDIR" in ev
            if job.filt.excluded(rel) and rel:
                continue
            if isdir:
                mark(job, rel)
                mark(job, os.path.dirname(rel))
            else:
                mark(job, os.path.dirname(rel))
        log(job.name, "inotifywait ended; restarting in 5 s")
        time.sleep(5)


# ---------- sync one directory ----------
def bisync_args(job, rel, resync, force=False):
    r = (job.remote + "/" + rel) if rel else job.remote
    l = (job.local + "/" + rel) if rel else job.local
    a = ["bisync", r, l, "--filter-from", job.filt_file, "--max-depth", "1", "--workdir", WORKDIR, "--drive-skip-gdocs", "--modify-window", "2s",
         "--conflict-resolve", "newer", "--conflict-loser", "num", "--resilient", "--recover",
         "--create-empty-src-dirs", "--max-lock", "2m", "--log-level", "INFO",
         "--backup-dir2", TRASH + "/" + job.name + "/" + time.strftime("%Y-%m-%d")]
    if resync:
        a += ["--resync", "--resync-mode", "newer"]
    if force:
        a.append("--force")
    return a, r, l


NOTE_RX = re.compile(r"Renaming|changed in both|[Ww]inner|Safety abort|too many deletes|ERROR")
ANSI_RX = re.compile(r"\x1b\[[0-9;]*m")


def notes(err):
    """rclone's conflict and error lines from one run, without colour codes."""
    return [ANSI_RX.sub("", l).strip() for l in err.splitlines() if NOTE_RX.search(l)]


def forget(job, rel):
    """Drop the baselines of rel and every folder under it, so a later re-creation counts as new."""
    if not rel:
        return   # never the job root
    with dirty_lock:
        for k in [k for k in baselined if k[0] == job.name and (k[1] == rel or k[1].startswith(rel + "/"))]:
            baselined.discard(k); baselined_at.pop(k, None)


def sync_dir(job, rel):
    key = (job.name, rel)
    # A per-folder run uses the folder as its root, so a path rule such as secrets/** can no longer match inside it.
    # Never sync a folder the filter excludes (found 2026-10-28: private keys under secrets/<sub> were pulled down).
    if rel and job.filt.excluded(rel):
        return "ok 0.0s (baseline)"
    t0 = time.time()
    first = key not in baselined
    r = (job.remote + "/" + rel) if rel else job.remote
    l = (job.local + "/" + rel) if rel else job.local
    local_exists = os.path.isdir(l)
    if first or not local_exists:   # existence check costs about 1.3 s, so only when needed
        code, out, err = rc(["lsf", "--max-depth", "1", r], 60)
        remote_exists = code == 0
        if not local_exists and not remote_exists:
            forget(job, rel)
            return "gone"
        if first:
            if local_exists and not remote_exists:
                rc(["mkdir", r], 60)
            if remote_exists and not local_exists:
                os.makedirs(l, exist_ok=True)
        elif not local_exists:
            return "local dir gone; left to safety-net pass"
    with dirty_lock:
        force = key in force_keys and not first
        force_keys.discard(key)
    args, _, _ = bisync_args(job, rel, first, force)
    code, out, err = rc(args, 180)
    tag = " (refresh, forced)" if force else ""
    if (code != 0 and not first and not force and job.sweep_s > 0
            and "all files were changed" in err and "too many deletes" not in err):
        # Every file in this folder changed (a one-file folder trips this on each edit). rclone's guard is meant for a
        # whole tree (DST shifts); the aborted run already passed the 50% delete check, which rclone runs first.
        # Only for swept jobs: their state is current, so a forced run cannot see stale two-sided changes.
        args, _, _ = bisync_args(job, rel, False, True)
        code, out, err = rc(args, 180)
        tag = " (forced: all files changed)"
    m_rs = re.search(r"must run --resync|empty prior path[12] listing", err, re.I) if code != 0 and not first else None
    if m_rs:
        # Only for lost state, or a folder baselined while empty (rclone refuses every later run; an empty prior listing
        # means nothing can have been deleted since, so a resync brings nothing back). Not on a bare "retryable without
        # --resync": that retry put Drive-deleted folders back (2026-11-03).
        rcode, _, _ = rc(["lsf", "--max-depth", "1", r], 60)
        if rcode != 0:
            stats["runs"] += 1; stats["errors"] += 1
            jlog(job, rel or ".", "ERR", m_rs.group(0), "and the Drive folder is missing; not resyncing (the sweep handles removed folders)")
            alert(job, "resync", "ws-rt %s: folder needs a resync" % job.name,
                  "rclone says '%s' for folder '%s' and the Drive folder is missing, so nothing was resynced." % (m_rs.group(0), rel or "."))
            return "ERR rc=%d %s, Drive folder missing" % (code, m_rs.group(0))
        args, _, _ = bisync_args(job, rel, True)
        code, out, err = rc(args, 180)
        tag = " (resync: %s)" % m_rs.group(0).lower()
    stats["runs"] += 1
    n = notes(err)
    if any("Renaming" in x or "changed in both" in x for x in n) or (code != 0 and n):
        jlog(job, rel or ".", "rclone%s:" % tag, " | ".join(n)[-2000:])
    if code != 0 and "too many deletes" in err:
        jlog(job, rel or ".", "ATTENTION many deletes in one folder; not forced. If intended, run by hand: rclone",
             " ".join("'%s'" % x if " " in x else x for x in bisync_args(job, rel, False, True)[0]))
        alert(job, "deletes", "ws-rt %s: many deletes held back" % job.name,
              "rclone refused folder '%s' (too many deletes) and nothing was forced. If the deletes are intended, the "
              "command to run by hand is in ~/logs/ws-rt-%s.log." % (rel or ".", job.name),
              key=rel, every=ALERT_SAME_EVERY)
    if code == 0:
        with dirty_lock:
            baselined.add(key); baselined_at[key] = time.time()
        return "ok %.1fs%s%s" % (time.time() - t0, " (baseline)" if first else "", tag)
    stats["errors"] += 1
    return "ERR rc=%d %s" % (code, " ".join(err.split())[-240:])


def worker(job, rel):
    key = (job.name, rel)
    try:
        res = sync_dir(job, rel)
        if not res.startswith("ok") or "baseline" not in res:
            log(job.name, rel or ".", res)
    except Exception as e:
        log(job.name, rel, "EXC", repr(e)[:200])
    finally:
        with dirty_lock:
            running.discard(key)
            low_running.discard(key)


def scheduler():
    ex = cf.ThreadPoolExecutor(max_workers=WORKERS + 1)
    last_save = time.time()
    while True:
        now = time.time()
        pick = []
        with dirty_lock:
            for key, t in list(dirty.items()):
                if now - t >= DEBOUNCE and key not in running:
                    pick.append(key)
            for key in pick:
                del dirty[key]
                running.add(key)
            # background baselining and the cutover refresh share ONE slot, so live events are never stuck behind them
            while len(low_running & running) < 1 and (low or refresh_q):
                if low:
                    key = low.pop(0)
                    if key in running or key in baselined:
                        continue
                else:
                    key = refresh_q.pop(0)
                    if key in running or key in dirty:
                        continue   # it has a normal run coming anyway
                    force_keys.add(key)
                running.add(key); low_running.add(key); pick.append(key)
        for key in pick:
            ex.submit(worker, byname[key[0]], key[1])
        if now - last_save > 60:
            save_baselined(); last_save = now
        time.sleep(0.4)


# ---------- sweep: the safety net, using this daemon's own state (no second bisync) ----------
def mtime(s):
    m = re.match(r"(\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d)(\.\d+)?(Z|[+-]\d\d:\d\d)$", s or "")
    if not m:
        return 0.0
    tz = "+00:00" if m.group(3) == "Z" else m.group(3)
    return datetime.datetime.fromisoformat(m.group(1) + tz).timestamp() + float(m.group(2) or 0)


def tree(job, path):
    """Recursive listing with the job's filter from the job root, as the old full pass saw it.
    Returns (({folder: {name: (size, mtime)}}, {folders}), None) or (None, error)."""
    code, out, err = rc(["lsjson", "-R", "--no-mimetype", "--drive-skip-gdocs", "--filter-from", job.filt_file, path], 1800)
    if code != 0:
        return None, err
    files, dirs = {}, {""}
    for e in json.loads(out or "[]"):
        p = e["Path"]
        if re.search(GLOBAL_EXCL, p):
            continue
        if e.get("IsDir"):
            dirs.add(p)
        else:
            files.setdefault(posixpath.dirname(p), {})[posixpath.basename(p)] = (e.get("Size", -1), mtime(e.get("ModTime")))
    return (files, dirs), None


def same(a, b):
    return a.keys() == b.keys() and all(a[k][0] == b[k][0] and abs(a[k][1] - b[k][1]) <= 2.0 for k in a)


def under(d, x):
    return x == d or x.startswith(d + "/")


def sweep(job, refresh=False):
    """Compare both sides; folders that differ get the normal per-folder run (one state); folders on one side only are
    new (synced) or removed on the other side (report, or act with guards). Returns a summary dict, or None."""
    t0 = time.time()
    rt_, err = tree(job, job.remote)
    lt_ = None
    if rt_ is not None:
        lt_, err = tree(job, job.local)
    if rt_ is None or lt_ is None:
        jlog(job, "SWEEP ATTENTION a listing failed, nothing done:", " ".join((err or "").split())[-240:])
        sweep_failed(job, err)
        return None
    sweep_ok(job)
    (rf, rd), (lf, ld) = rt_, lt_
    both = rd & ld
    differ = sorted(d for d in both if not same(rf.get(d, {}), lf.get(d, {})))
    new, cands = set(), []
    with dirty_lock:
        old = {k[1] for k in baselined if k[0] == job.name and baselined_at.get(k, 0) < t0}
    for side, mine, other in (("drive", rd, ld), ("local", ld, rd)):
        for d in sorted(mine - other):
            if posixpath.dirname(d) not in other:
                continue                                  # an ancestor is one-sided too; handled there
            sub = [x for x in mine if under(d, x)]
            if any(x in old for x in sub):
                cands.append((side, d))                   # synced before, gone on the other side now: removed there
            else:
                new.update(sub)                           # new: sync it and every folder under it
    with dirty_lock:   # folders gone from both sides: forget them, so a re-creation later counts as new
        for k in [k for k in baselined if k[0] == job.name and k[1] and k[1] not in rd and k[1] not in ld
                  and baselined_at.get(k, 0) < t0]:
            baselined.discard(k); baselined_at.pop(k, None)
    for d in differ + sorted(new):
        mark(job, d)
    if refresh:
        with dirty_lock:
            refresh_q.extend((job.name, d) for d in sorted(both) if d not in differ)
    removed = handle_removals(job, cands, rf, lf) if cands else 0
    res = {"folders": len(rd | ld), "differ": len(differ), "new": len(new), "gone_one_side": len(cands),
           "removed": removed, "refresh": len(both) - len(differ) if refresh else 0, "seconds": round(time.time() - t0, 1)}
    if differ or new or cands or refresh:
        jlog(job, "SWEEP", json.dumps(res), "differ:", ", ".join(differ[:20]), "new:", ", ".join(sorted(new)[:20]))
    else:
        log(job.name, "SWEEP", json.dumps(res))
    return res


def handle_removals(job, cands, rf, lf):
    if job.sweep_remove != "act":
        for side, d in cands:
            jlog(job, "SWEEP REPORT", d, "is gone on", "devVM" if side == "drive" else "Drive",
                 "and would be removed on", "Drive" if side == "drive" else "devVM", "(sweep_remove is report)")
        return 0
    if len(cands) > job.max_removals:
        jlog(job, "SWEEP ATTENTION", len(cands), "folders are gone on one side, more than sweep_max_removals =",
             job.max_removals, "so nothing was removed:", ", ".join(d for _, d in cands)[:800])
        alert(job, "gone", "ws-rt %s: folders gone on one side" % job.name,
              "%d folders are gone on one side (limit %d), so nothing was removed. Check ~/logs/ws-rt-%s.log: %s"
              % (len(cands), job.max_removals, job.name, ", ".join(d for _, d in cands)[:300]),
              key=",".join(sorted(d for _, d in cands)), every=ALERT_SAME_EVERY)
        return 0
    n = 0
    for side, d in cands:
        try:
            n += remove_folder(job, side, d, rf if side == "drive" else lf)
        except Exception as e:
            jlog(job, "SWEEP EXC removing", d, repr(e)[:200])
    return n


def remove_folder(job, side, d, fmap):
    """side 'drive': the folder is only on Drive (devVM removed it); 'local': only on devVM (Drive removed it).
    Drive side: deletes exactly the files the filtered listing showed (to the Drive trash), never excluded files.
    devVM side: moves the folder to ~/.ws-trash. Nothing is deleted for good."""
    with dirty_lock:
        busy = any(k[0] == job.name and under(d, k[1]) for k in list(running) + list(dirty))
    if busy:
        jlog(job, "SWEEP skip", d, ": a sync of it is pending"); return 0
    listed = [(sub + "/" + nm, mt) for sub, fm in fmap.items() if under(d, sub) for nm, (sz, mt) in fm.items()]
    if any(time.time() - mt < RECENT for _, mt in listed):
        jlog(job, "SWEEP skip", d, ": a file in it changed in the last", RECENT // 60, "min"); return 0
    r, l = job.remote + "/" + d, job.local + "/" + d
    if side == "local":
        code, _, _ = rc(["lsf", "--max-depth", "1", r], 60)
        if code != 3:   # 3 = directory not found; it exists again, or the check failed: hands off
            jlog(job, "SWEEP skip", d, ": Drive check gave exit code", code); return 0
        dest = TRASH + "/" + job.name + "/" + time.strftime("%Y-%m-%d") + "/sweep/" + d
        if os.path.lexists(dest):
            dest += "." + time.strftime("%H%M%S")
        os.makedirs(os.path.dirname(dest), exist_ok=True)
        shutil.move(l, dest)
        jlog(job, "SWEEP removed", d, "on devVM (gone on Drive):", len(listed), "synced files, folder moved to", dest)
    else:
        if os.path.lexists(l) or not os.path.isdir(os.path.dirname(l)):
            jlog(job, "SWEEP skip", d, ": the devVM folder is back, or its parent is missing"); return 0
        code, _, _ = rc(["lsf", "--max-depth", "1", r], 60)
        if code != 0:
            jlog(job, "SWEEP skip", d, ": Drive check gave exit code", code); return 0
        if listed:
            with tempfile.NamedTemporaryFile("w", delete=False, suffix=".txt", encoding="utf-8") as f:
                f.write("\n".join(p for p, _ in listed) + "\n")
                lst = f.name
            try:
                code, _, err = rc(["delete", job.remote, "--files-from-raw", lst, "--drive-use-trash=true"], 900)
            finally:
                os.unlink(lst)
            if code != 0:
                jlog(job, "SWEEP ERR deleting", d, "on Drive:", " ".join(err.split())[-240:]); return 0
        rc(["rmdirs", r, "--drive-use-trash=true"], 300)   # empty folders only; PC-only excluded files keep theirs
        jlog(job, "SWEEP removed", d, "on Drive (gone on devVM):", len(listed), "files to the Drive trash")
    forget(job, d)
    return 1


def sweep_loop():
    time.sleep(float(CFG.get("sweep_start_delay", 120)))
    while True:
        for j in jobs:
            if j.sweep_s <= 0 or time.time() < j.next_sweep:
                continue
            flag = CD + "/refresh-" + j.name
            refresh = os.path.exists(flag)
            try:
                if sweep(j, refresh) is not None and refresh:
                    os.remove(flag)
            except Exception as e:
                jlog(j, "SWEEP EXC", repr(e)[:300])
                alert(j, "exc", "ws-rt %s: sweep crashed" % j.name,
                      "The sweep raised an error and did nothing this round: %s\nSee ~/logs/ws-rt-%s.log." % (repr(e)[:300], j.name))
            j.next_sweep = time.time() + j.sweep_s
        time.sleep(5)


def seed_baselines():
    for j in jobs:
        rels = set(j.dirs.values())
        for dp, dn, fn in os.walk(j.local):
            dn[:] = [d for d in dn if not re.search(GLOBAL_EXCL, os.path.join(dp, d) + "/")]
            rel = os.path.relpath(dp, j.local)
            rels.add("" if rel == "." else rel)
        for rel in sorted(rels):
            if rel and j.filt.excluded(rel):
                continue
            if (j.name, rel) not in baselined:
                low.append((j.name, rel))
    log("baseline queue:", len(low))


if __name__ == "__main__":
    only = sys.argv[1:] or None
    if only:
        jobs[:] = [j for j in jobs if j.name in only]
        byname.clear(); byname.update({j.name: j for j in jobs})
    for j in jobs:
        if not j.load_dirs():
            sys.exit(2)
    seed_baselines()
    threading.Thread(target=poll_loop, daemon=True).start()
    for j in jobs:
        threading.Thread(target=watch, args=(j,), daemon=True).start()
    threading.Thread(target=sweep_loop, daemon=True).start()
    log("ws-rt running: jobs", [j.name for j in jobs], "poll", POLL, "debounce", DEBOUNCE,
        "swept:", {j.name: (j.sweep_s, j.sweep_remove) for j in jobs if j.sweep_s > 0})
    scheduler()
