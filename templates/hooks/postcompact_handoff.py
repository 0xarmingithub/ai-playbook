#!/usr/bin/env python3
"""SessionStart hook (matcher "compact"): right after a compaction, tell the session where the
pre-compaction snapshot is and ask it to write a handoff before it continues.

Prints context text only; never blocks. Pairs with precompact_snapshot.py.
"""
import json
import sys
from pathlib import Path

def main():
    try:
        data = json.load(sys.stdin)
    except Exception:
        data = {}
    sid = (data.get("session_id") or "")[:8]
    folder = Path.home() / ".cache" / "claude-precompact"
    snaps = sorted(folder.glob(f"*-{sid}.md")) if sid else []
    where = str(snaps[-1]) if snaps else "(no snapshot found)"
    print(
        "CONTEXT WAS JUST COMPACTED. The last messages before compaction are saved in "
        f"{where} (private to this machine; never copy personal data out of it). "
        "If this session holds work worth resuming, write a handoff now, before other work: run the "
        "auto-handoff:handoff skill, or the workspace's own handoff format, and read that snapshot for "
        "details the summary dropped (exact ids, commands, open promises to other sessions). "
        "If nothing is worth resuming, skip it."
    )

if __name__ == "__main__":
    try:
        main()
    except Exception:
        pass
    sys.exit(0)
