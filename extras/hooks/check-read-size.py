#!/usr/bin/env python3
"""PreToolUse hook: stop a single huge file read from entering the context.

Why (2026-11-22 transcript measurement, 14 days, 314 sessions): reads done through Bash
cat/sed/head are about half of all carried tool output, and every token stays in the context
(re-read on each later turn). 390 cat outputs and 195 sed outputs were over 10k chars.

What it blocks, when the slice that would be returned is over READGATE_MAX_BYTES (default 24000
bytes, about 6k tokens):
  - Read of a file with no offset/limit
  - Bash: cat/head/tail/rtk read FILE..., sed -n 'A,Bp' FILE (one simple command, no pipe)
What it never blocks: pipes (cat f | grep x), redirects, grep/rg, small slices, binary files,
missing files, subagent type bulk-reader.
Escape hatch: add "# fullread" to the Bash command, or pass `limit` to Read.
Any error: exit 0 with no output (fail open).
Appends one line per decision to ~/.claude/hooks/.readgate.log (tool, bytes, decision, path) so
the saving can be measured; the file is local and capped at 1 MB.
"""
import json
import os
import re
import shlex
import sys
import time

MAX_BYTES = int(os.environ.get("READGATE_MAX_BYTES", "24000"))
LOG = os.path.expanduser("~/.claude/hooks/.readgate.log")
SKIP_EXT = {".png", ".jpg", ".jpeg", ".gif", ".webp", ".pdf", ".ipynb", ".svg", ".ico", ".zip", ".gz"}


def log(tool, nbytes, decision, path):
    try:
        if os.path.exists(LOG) and os.path.getsize(LOG) > 1_000_000:
            return
        with open(LOG, "a", encoding="utf-8") as f:
            f.write(f"{int(time.time())}\t{tool}\t{nbytes}\t{decision}\t{path}\n")
    except Exception:
        pass


def is_text(path):
    try:
        with open(path, "rb") as f:
            return b"\0" not in f.read(8192)
    except Exception:
        return False


def slice_bytes(path, first=None, last=None, tail=None):
    """Bytes of lines first..last (1-based, inclusive), or the last `tail` lines, or the whole file."""
    try:
        if first is None and last is None and tail is None:
            return os.path.getsize(path)
        total = 0
        if tail is not None:
            with open(path, "rb") as f:
                lines = f.readlines()
            return sum(len(x) for x in lines[-tail:]) if tail > 0 else 0
        with open(path, "rb") as f:
            for i, line in enumerate(f, 1):
                if i < (first or 1):
                    continue
                if last is not None and i > last:
                    break
                total += len(line)
        return total
    except Exception:
        return 0


def deny(reason):
    print(json.dumps({"hookSpecificOutput": {
        "hookEventName": "PreToolUse",
        "permissionDecision": "deny",
        "permissionDecisionReason": reason}}))
    sys.exit(0)


def agent_available(cwd):
    """True when a bulk-reader agent definition exists for this session (user level, or in the project tree)."""
    cands = [os.path.expanduser("~/.claude/agents/bulk-reader.md")]
    d = os.path.abspath(cwd or os.getcwd())
    for _ in range(8):
        cands.append(os.path.join(d, ".claude", "agents", "bulk-reader.md"))
        parent = os.path.dirname(d)
        if parent == d:
            break
        d = parent
    return any(os.path.isfile(c) for c in cands)


def message(path, nbytes, cwd=None):
    opts = ["find the part first with `grep -n PATTERN file`, then read only that range "
            "(`sed -n 'A,Bp' file` or Read with offset and limit)"]
    if agent_available(cwd):
        opts.append("to understand a file or 3+ files without editing them, start the `bulk-reader` agent "
                    "(Agent, subagent_type bulk-reader) and keep only its bullets")
    opts.append("if you truly need all of it, repeat the same call with `# fullread` at the end of the Bash command, "
                "or pass `limit` to Read")
    listed = "; ".join(f"({i}) {o}" for i, o in enumerate(opts, 1))
    return (
        f"Read gate: this would put {nbytes/1000:.0f} KB (about {nbytes//4000}k tokens) of {os.path.basename(path)} "
        f"into the context, over the {MAX_BYTES//1000} KB limit, and it would be re-read on every later turn. "
        f"Pick one: {listed}."
    )


def seg_slice(seg, cwd):
    """Return (path, bytes) for the largest read in a simple shell segment, or None."""
    seg = re.sub(r"\s2>&1|\s2>/dev/null|\s2>\S+", "", seg).strip()
    if not seg or any(c in seg for c in ("|", ">", "<", "`", "$(")):
        return None
    toks = shlex.split(seg)
    while toks and re.match(r"^\w+=\S*$", toks[0]):
        toks = toks[1:]
    if not toks:
        return None
    cmd = os.path.basename(toks[0])
    args = toks[1:]
    if cmd == "rtk" and args and args[0] == "read":
        cmd, args = "cat", args[1:]
    first = last = tail = None
    files = []
    if cmd == "cat":
        files = [a for a in args if not a.startswith("-")]
    elif cmd in ("head", "tail"):
        n = 10
        i = 0
        while i < len(args):
            a = args[i]
            if a in ("-n", "--lines") and i + 1 < len(args):
                n = args[i + 1]; i += 2; continue
            m = re.match(r"^-n(\d+)$|^-(\d+)$|^--lines=(\d+)$", a)
            if m:
                n = next(g for g in m.groups() if g); i += 1; continue
            if a.startswith("-"):
                i += 1; continue
            files.append(a); i += 1
        try:
            n = int(str(n).lstrip("+"))
        except ValueError:
            return None
        if cmd == "head":
            first, last = 1, n
        else:
            tail = n
    elif cmd == "sed":
        if "-n" not in args or "-i" in args or any(a.startswith("-i") for a in args):
            return None
        rest = [a for a in args if a not in ("-n", "-e", "-E", "-r")]
        if len(rest) < 2:
            return None
        m = re.match(r"^(\d+)(?:,(\d+))?p$", rest[0])
        if not m:
            return None
        first = int(m.group(1)); last = int(m.group(2) or m.group(1))
        files = rest[1:]
    else:
        return None
    best = None
    for fpath in files:
        p = os.path.expanduser(fpath)
        if not os.path.isabs(p):
            p = os.path.join(cwd or os.getcwd(), p)
        if not os.path.isfile(p) or os.path.splitext(p)[1].lower() in SKIP_EXT or not is_text(p):
            continue
        b = slice_bytes(p, first, last, tail)
        if best is None or b > best[1]:
            best = (p, b)
    return best


def main():
    data = json.load(sys.stdin)
    if data.get("agent_type") == "bulk-reader":
        return
    tool = data.get("tool_name")
    ti = data.get("tool_input") or {}
    cwd = data.get("cwd")
    if tool == "Read":
        if ti.get("limit") or ti.get("offset"):
            return
        p = ti.get("file_path") or ""
        if not p or os.path.splitext(p)[1].lower() in SKIP_EXT or not os.path.isfile(p) or not is_text(p):
            return
        nb = os.path.getsize(p)
        if nb > MAX_BYTES:
            log("Read", nb, "deny", p)
            deny(message(p, nb, cwd))
        return
    if tool == "Bash":
        cmd = ti.get("command") or ""
        if "# fullread" in cmd:
            log("Bash", 0, "fullread", "-")
            return
        text = re.sub(r"^(\s*cd\s+\S+\s*(&&|;)\s*)+", "", cmd)
        for seg in re.split(r"&&|;|\n", text):
            try:
                hit = seg_slice(seg, cwd)
            except Exception:
                hit = None
            if hit and hit[1] > MAX_BYTES:
                log("Bash", hit[1], "deny", hit[0])
                deny(message(hit[0], hit[1], cwd))


if __name__ == "__main__":
    try:
        main()
    except SystemExit:
        raise
    except Exception:
        pass
    sys.exit(0)
