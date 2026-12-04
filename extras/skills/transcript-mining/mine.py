#!/usr/bin/env python3
"""mine.py - READ-ONLY. Condense recent Claude Code transcripts into the signals worth reviewing.

Scans ~/.claude/projects/**/*.jsonl (main sessions and subagents) for the last N days and prints:
  1. repeated failing commands (same Bash command start failing 3+ times)
  2. files that were edited 4+ times in one session (churn)
  3. user messages that look like corrections ("no", "don't", "wrong", "stop", "again", ...)
  4. tool errors grouped by first line
Python 3 stdlib only. Writes nothing, makes no network calls.
"""
import argparse, json, os, re, sys
from collections import Counter, defaultdict
from datetime import datetime, timedelta, timezone

CORRECTION = re.compile(
    r"^\s*(no[,. !]|nope|wrong|don'?t|do not|stop|that'?s not|not what|again|i said|i told you|why did you|undo|revert)",
    re.I)


def parse_ts(s):
    try:
        return datetime.fromisoformat(str(s).replace("Z", "+00:00"))
    except Exception:
        return None


def files_under(path):
    if os.path.isfile(path):
        return [path]
    out = []
    for root, _, fs in os.walk(path):
        out += [os.path.join(root, f) for f in fs if f.endswith(".jsonl")]
    return sorted(out)


def text_of(content):
    if isinstance(content, str):
        return content
    if isinstance(content, list):
        return " ".join(b.get("text", "") for b in content if isinstance(b, dict) and b.get("type") == "text")
    return ""


def main():
    ap = argparse.ArgumentParser(description="Condense recent transcripts (read-only).")
    ap.add_argument("--days", type=float, default=7)
    ap.add_argument("--path", default=os.path.expanduser("~/.claude/projects"))
    ap.add_argument("--project", default="", help="substring filter on the transcript path")
    ap.add_argument("--top", type=int, default=15)
    a = ap.parse_args()

    since = datetime.now(timezone.utc) - timedelta(days=a.days)
    fail_cmds = Counter()
    edits = defaultdict(Counter)       # session file -> {path: count}
    corrections = []
    errors = Counter()
    sessions = 0
    for f in files_under(a.path):
        if a.project and a.project.lower() not in f.lower().replace("\\", "/"):
            continue
        try:
            if datetime.fromtimestamp(os.path.getmtime(f), timezone.utc) < since:
                continue
            fh = open(f, "r", encoding="utf-8", errors="replace")
        except OSError:
            continue
        sessions += 1
        tool_cmd = {}                   # tool_use_id -> command text
        with fh:
            for line in fh:
                try:
                    o = json.loads(line)
                except Exception:
                    continue
                if not isinstance(o, dict):
                    continue
                ts = parse_ts(o.get("timestamp"))
                if ts is not None:
                    if ts.tzinfo is None:
                        ts = ts.replace(tzinfo=timezone.utc)
                    if ts < since:
                        continue
                msg = o.get("message") if isinstance(o.get("message"), dict) else {}
                content = msg.get("content")
                if o.get("type") == "user" and not o.get("isSidechain") and not o.get("isMeta"):
                    t = text_of(content).strip()
                    if t and len(t) < 400 and CORRECTION.match(t) and not t.startswith("<"):
                        corrections.append((os.path.basename(os.path.dirname(f)), t[:200].replace("\n", " ")))
                if not isinstance(content, list):
                    continue
                for b in content:
                    if not isinstance(b, dict):
                        continue
                    if b.get("type") == "tool_use":
                        inp = b.get("input") or {}
                        name = b.get("name")
                        if name in ("Bash", "PowerShell"):
                            tool_cmd[b.get("id")] = (inp.get("command") or "")[:120].split("\n")[0]
                        elif name in ("Edit", "Write", "MultiEdit"):
                            p = inp.get("file_path")
                            if p:
                                edits[f][p] += 1
                    elif b.get("type") == "tool_result" and b.get("is_error"):
                        out = text_of(b.get("content")).strip().split("\n")[0][:140]
                        if out:
                            errors[out] += 1
                        cmd = tool_cmd.get(b.get("tool_use_id"))
                        if cmd:
                            fail_cmds[cmd] += 1

    print("Transcript mining | last %g d | %d session files" % (a.days, sessions))
    print("\n== Commands that failed 3+ times ==")
    for c, n in [x for x in fail_cmds.most_common(a.top) if x[1] >= 3] or [("(none)", 0)]:
        print("%4d  %s" % (n, c))
    print("\n== Files edited 4+ times in one session ==")
    churn = Counter()
    for f, cnt in edits.items():
        for p, n in cnt.items():
            if n >= 4:
                churn[p] += n
    for p, n in churn.most_common(a.top) or [("(none)", 0)]:
        print("%4d  %s" % (n, p))
    print("\n== Most common tool errors (first line) ==")
    for e, n in errors.most_common(a.top) or [("(none)", 0)]:
        print("%4d  %s" % (n, e))
    print("\n== Possible user corrections (%d found, showing %d) ==" % (len(corrections), min(len(corrections), a.top * 2)))
    for proj, t in corrections[-a.top * 2:]:
        print("  [%s] %s" % (proj[-40:], t))
    return 0


if __name__ == "__main__":
    sys.exit(main())
