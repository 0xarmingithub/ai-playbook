#!/usr/bin/env python3
"""Rule watch: finds rules, skills, agents, commands and memory notes that no longer match reality. Read-only, no model.

Checks (all paths and names come from the config, none from this file):
  path      a backticked path that does not exist
  blocked   a path inside a folder the agent's own deny rules forbid it to read
  table     a database table that no CREATE TABLE in the source defines
  command   a backticked /command that is neither a skill nor a command file nor in known_commands
  hook      a hook command in a settings file whose script is gone          (urgent)
  keyprint  an instruction or script line that would print a key or token   (urgent)
  drift     an installed copy that differs from its playbook original (the playbook's own `status` command, this machine;
            other machines through the inventory file they write)
A broken reference is caught here; a rule that is merely out of date is not (that is the monthly audit's job).

  rule_watch.py check                 every finding, known ones marked; exit 1 if any is new
  rule_watch.py run [--dry-run]       one summary line for the daily run; urgent new findings become rows in needs_file
  rule_watch.py baseline              record today's non-urgent findings as known
  rule_watch.py find "old wording"    every copy of a wording in the watched files (use it when a decision changes); exit 1 if any
  --config FILE (section "rule_watch")   default: config.json beside this file
"""
import fnmatch
import glob
import hashlib
import json
import os
import re
import subprocess
import sys
import time

URGENT = {"hook", "keyprint"}
TICK = re.compile(r"`([^`\n]+)`")
PLACEHOLDER = re.compile(r"[*<>{}\[\]$%|?\"'=;,]|\.\.\.|\u2026|YYYY|XXX|NNN|\bNAME\b|/path/|/your")
KEYNAME = r"\w*(?:API_?KEY|TOKEN|SECRET|PASSWORD|PASSWD)\w*"
KEYPRINT = re.compile(
    r"^\s*\$env:" + KEYNAME + r"\s*$"                                              # PowerShell: a bare variable prints it
    r"|^\s*(?:echo|printf|Write-Host|Write-Output)\b[^|>#]*\$(?:env:|\{)?" + KEYNAME + r"\b(?![^\s\"]*:\+)"
    r"|\bprintenv\s+" + KEYNAME + r"\s*$"
    r"|\bprint\([^)]*(?:environ|getenv)[^)]*" + KEYNAME + r"[\"'\])]+\s*\)\s*$", re.I)
SAFE_PRINT = re.compile(r"\$\{#|\blen\(|:0:\d|\bset\b.*\bnot set\b|sha256|wc -c", re.I)


def ex(p):
    return os.path.expanduser(os.path.expandvars(p))


def load(argv):
    path = argv[argv.index("--config") + 1] if "--config" in argv else os.path.join(os.path.dirname(os.path.abspath(__file__)), "config.json")
    return json.load(open(path, encoding="utf-8"))["rule_watch"]


def read(p):
    return open(p, encoding="utf-8", errors="replace").read()


def files(c, key="texts"):
    out = []
    for g in c[key]:
        out += glob.glob(ex(g), recursive=True)
    skip = [ex(x) for x in c.get("skip_files", [])]
    return sorted({p for p in out if os.path.isfile(p) and not any(fnmatch.fnmatch(p, s) for s in skip)})


def short(p):
    h = os.path.expanduser("~")
    return "~" + p[len(h):] if p.startswith(h) else p


def denied(c):
    """Folder names from Read(**/NAME/**) deny rules."""
    out = set()
    for s in c["settings"]:
        if os.path.isfile(ex(s)):
            for r in json.loads(read(ex(s))).get("permissions", {}).get("deny", []):
                m = re.fullmatch(r"Read\(\*\*/([^*]+)/\*\*\)", r)
                if m:
                    out.add(m.group(1))
    return out


def text_findings(c):
    roots = [ex(c["root"])] + [ex(r) for r in c.get("other_roots", [])]
    blocked = denied(c) - set(c.get("blocked_ok", []))
    tables = set()
    for p in files(c, "table_sources"):
        for m in re.finditer(r"CREATE TABLE(?: IF NOT EXISTS)?\s+(?:\{\$wpdb->prefix\}|\"?\s*\.\s*\$wpdb->prefix\s*\.\s*\"|\$\w+|`?wp_)?(\w+)?", read(p)):
            if m.group(1):
                tables.add(m.group(1))
        for m in re.finditer(r"\$wpdb->prefix\s*\.\s*['\"](\w+)['\"]|\{\$wpdb->prefix\}(\w+)", read(p)):
            tables.add(m.group(1) or m.group(2))
    names = set(c.get("known_commands", []))
    for g in c["command_sources"]:
        for p in glob.glob(ex(g)):
            names.add(os.path.basename(os.path.dirname(p)) if os.path.basename(p) == "SKILL.md" else os.path.basename(p)[:-3])
    tprefix = c.get("table_prefix", "")
    for p in files(c):
        lines = read(p).splitlines()
        here = os.path.dirname(p)
        for n, line in enumerate(lines, 1):
            if any(w in line for w in c.get("skip_lines_with", [])):
                continue
            for tok in TICK.findall(line):
                t = tok.strip().rstrip(".:").split("#")[0]
                hit = next((b for b in blocked if t.startswith(b + "/") or "/" + b + "/" in t), None)
                if hit and not t.endswith("/"):  # a bare folder name ("skip vendor/") is not an instruction to read it
                    yield "blocked", p, n, t
                    continue
                if hit:
                    continue
                if re.fullmatch(r"/[a-z][a-z0-9-]*[a-z0-9]", t):
                    if t[1:] not in names and re.search(r"\b(command|skill|slash|run|invoke|type|use)\b", line, re.I):
                        yield "command", p, n, t
                    continue
                if " " in t or PLACEHOLDER.search(t):
                    continue
                t = re.sub(r":\d+(?:-\d+)?$", "", t)
                if t.startswith("~/"):
                    ok = os.path.exists(ex(t))
                elif any(t.startswith(x) for x in c["path_prefixes"]):
                    ok = any(os.path.exists(os.path.join(r, t)) for r in roots + [here])
                else:
                    continue
                if not ok:
                    yield "path", p, n, t
            if tprefix:
                for t in set(re.findall(r"\b" + re.escape(tprefix) + r"\w+", line)):
                    if t[len(c.get("table_strip", "")):] not in tables and not t.endswith("_"):
                        yield "table", p, n, t
    for p in files(c) + files(c, "scripts"):
        for n, line in enumerate(read(p).splitlines(), 1):
            if KEYPRINT.search(line) and not SAFE_PRINT.search(line):
                yield "keyprint", p, n, "line " + hashlib.sha256(line.strip().encode()).hexdigest()[:8]


def hook_findings(c):
    root = ex(c["root"])
    for s in c["settings"]:
        p = ex(s)
        if not os.path.isfile(p):
            continue
        for event, groups in (json.loads(read(p)).get("hooks") or {}).items():
            for g in groups:
                for h in g.get("hooks", []):
                    cmd = " ".join([h.get("command", "")] + [str(a) for a in h.get("args", [])])
                    cmd = re.sub(r"\$\{?CLAUDE_PROJECT_DIR\}?", root, cmd)
                    cmd = re.sub(r"\$\{?HOME\}?|(?<![\w/])~(?=/)", os.path.expanduser("~"), cmd)
                    for m in re.findall(r"\"(/[^\"]+)\"|'(/[^']+)'|(?<![\w.])(/[^\s\"';|&<>)]+)", cmd):
                        f = next(x for x in m if x)
                        if re.search(r"\.(py|sh|js|mjs|ps1|php)$", f) and "$" not in f and not os.path.exists(f):
                            yield "hook", p, 0, "%s: %s" % (event, short(f))


def drift_findings(c):
    d = c.get("drift") or {}
    if d.get("cmd"):
        try:
            out = subprocess.run([ex(x) for x in d["cmd"]], capture_output=True, text=True, timeout=d.get("timeout_s", 300))
            rows = re.findall(r"^\s+(%s)\s+(\S.*?)\s*$" % "|".join(d["states"]), out.stdout, re.M)
            if out.returncode not in (0, 1) or "in-sync" not in out.stdout + out.stderr and not rows:
                yield "drift", ex(d["cmd"][-2]), 0, "status command gave no usable answer (exit %d)" % out.returncode
            for st, key in rows:
                if "|" in key:
                    yield "drift", "this machine", 0, "%s %s" % (st, key)
        except (OSError, subprocess.TimeoutExpired) as e:
            yield "drift", "this machine", 0, "status command failed: %s" % type(e).__name__
    for name, inv in (d.get("inventories") or {}).items():
        p = ex(inv)
        try:
            j = json.loads(open(p, encoding="utf-8-sig").read())
        except (OSError, ValueError):
            yield "drift", name, 0, "inventory file is missing or unreadable"
            continue
        if time.time() - os.path.getmtime(p) > 86400 * d.get("inventory_max_days", 4):
            yield "drift", name, 0, "inventory is older than %d days" % d.get("inventory_max_days", 4)
        if "playbook" not in j:
            yield "drift", name, 0, "inventory holds no playbook status yet"
        for row in j.get("playbook") or []:
            yield "drift", name, 0, row
        for row in j.get("missing_hooks") or []:
            yield "hook", name, 0, row


def scan(c):
    seen, out = set(), []
    for kind, p, n, what in [*text_findings(c), *hook_findings(c), *drift_findings(c)]:
        key = "%s|%s|%s" % (kind, short(p), what)
        if key not in seen and what not in c.get("ignore", []):
            seen.add(key)
            out.append((kind, short(p), n, what, key))
    return out


def state_file(c):
    return ex(c["state_file"])


def known(c):
    try:
        return set(json.load(open(state_file(c), encoding="utf-8")))
    except (OSError, ValueError):
        return set()


def main(argv):
    cmd = argv[1] if len(argv) > 1 else "check"
    c = load(argv)
    if cmd == "find":
        want = re.sub(r"\s+", " ", argv[2]).lower()
        hits = 0
        for p in files(c):
            for n, line in enumerate(read(p).splitlines(), 1):
                if want in re.sub(r"\s+", " ", line).lower():
                    hits += 1
                    print("%s:%d: %s" % (short(p), n, line.strip()[:200]))
        print("rule-watch: %d copies in %d watched files" % (hits, len(files(c))))
        return 1 if hits else 0
    if cmd == "run" and not c.get("enabled", True):
        print("rule-watch: switched off")
        return 0
    if not files(c):
        print("rule-watch: FAILED (no file matched the config, nothing was checked)")
        return 2
    base, res = known(c), scan(c)
    new = [r for r in res if r[4] not in base]
    if cmd == "baseline":
        keep = sorted({r[4] for r in res if r[0] not in URGENT} | {k for k in base if k.split("|")[0] in URGENT})
        os.makedirs(os.path.dirname(state_file(c)), exist_ok=True)
        json.dump(keep, open(state_file(c), "w", encoding="utf-8"), indent=0, ensure_ascii=False)
        print("rule-watch: %d findings recorded as known; %d urgent ones are never recorded" % (len(keep), sum(r[0] in URGENT for r in res)))
        return 0
    if cmd == "check":
        for r in res:
            print("%s %-8s %s:%s  %s" % ("known" if r[4] in base else "NEW  ", r[0], r[1], r[2], r[3]))
    counts = {}
    for r in new:
        counts[r[0]] = counts.get(r[0], 0) + 1
    print("rule-watch: %d files, %d new (%s), %d known%s" % (len(files(c)), len(new), ", ".join("%s %d" % kv for kv in sorted(counts.items())) or "none",
          len(res) - len(new), "; first: %s in %s" % (new[0][3][:90], new[0][1]) if new else ""))
    if cmd == "run" and "--dry-run" not in argv:
        nf = ex(c["needs_file"])
        old = read(nf).splitlines() if os.path.isfile(nf) else []
        rows = [l for l in old if not l.startswith("| RW")]
        for i, r in enumerate([r for r in new if r[0] in URGENT], 1):
            what = "A safety script is missing, so the check it does is off" if r[0] == "hook" else "A line could print a key or token"
            rows.append("| RW%d | %s: %s in %s | a session fixes it; reply `no RW%d` to leave it |" % (i, what, r[3].replace("|", "/"), r[1], i))
        if rows != old:
            os.makedirs(os.path.dirname(nf), exist_ok=True)
            open(nf, "w", encoding="utf-8").write("\n".join(rows) + ("\n" if rows else ""))
    return 1 if new and cmd == "check" else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
