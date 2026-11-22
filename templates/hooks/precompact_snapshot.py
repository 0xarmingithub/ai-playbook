#!/usr/bin/env python3
"""PreCompact hook: save the last messages of the conversation before Claude Code compacts it.

Writes ~/.cache/claude-precompact/<UTC time>-<session id 8>.md (folder 700, file 600, outside any
synced or web folder). Keeps the newest KEEP files. Never blocks compaction: always exits 0.
The file can hold personal data from the conversation, so it never leaves this machine.
"""
import json
import os
import sys
import time
from pathlib import Path

KEEP = 40          # files kept in the folder
LAST = 60          # messages kept per snapshot
MAX_CHARS = 4000   # per message

def text_of(content):
    if isinstance(content, str):
        return content
    parts = []
    for block in content or []:
        if isinstance(block, dict) and block.get("type") == "text":
            parts.append(block.get("text", ""))
    return "\n".join(parts)

def main():
    try:
        data = json.load(sys.stdin)
    except Exception:
        return
    path = data.get("transcript_path") or ""
    sid = (data.get("session_id") or "unknown")[:8]
    if not path or not os.path.isfile(path):
        return
    msgs = []
    with open(path, encoding="utf-8", errors="replace") as fh:
        for line in fh:
            try:
                row = json.loads(line)
            except Exception:
                continue
            role = row.get("type")
            if role not in ("user", "assistant") or row.get("isSidechain"):
                continue
            text = text_of((row.get("message") or {}).get("content")).strip()
            if not text:
                continue
            msgs.append((role, row.get("timestamp", ""), text[:MAX_CHARS]))
    msgs = msgs[-LAST:]
    out_dir = Path.home() / ".cache" / "claude-precompact"
    out_dir.mkdir(parents=True, exist_ok=True)
    os.chmod(out_dir, 0o700)
    stamp = time.strftime("%Y%m%dT%H%M%SZ", time.gmtime())
    out = out_dir / f"{stamp}-{sid}.md"
    lines = [f"# Pre-compaction snapshot {stamp}", f"session {data.get('session_id', '')}",
             f"trigger {data.get('trigger', '')}", f"cwd {data.get('cwd', '')}", f"transcript {path}", ""]
    for role, ts, text in msgs:
        lines += [f"## {role} {ts}", text, ""]
    fd = os.open(out, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w", encoding="utf-8") as fh:
        fh.write("\n".join(lines))
    files = sorted(out_dir.glob("*.md"))
    for old in files[:-KEEP]:
        old.unlink(missing_ok=True)

if __name__ == "__main__":
    try:
        main()
    except Exception:
        pass
    sys.exit(0)
