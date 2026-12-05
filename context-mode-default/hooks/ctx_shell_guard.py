#!/usr/bin/env python3
"""PreToolUse guard for context-mode's shell tools (ctx_execute, ctx_batch).

Those tools run shell commands outside the Bash tool, so your Bash PreToolUse hooks and your Bash deny rules
never see them. This guard closes that gap: it reads your user, project and local settings files and replays
every PreToolUse hook whose matcher matches "Bash", with the code as a Bash command. A hook that exits 2, or
answers permissionDecision "deny", blocks the call.
It fails closed: unreadable input, unreadable settings, or a hook that cannot run all block the call.
With no Bash hooks there is nothing to bypass, and the call is allowed.

Bash deny rules are not replayed: context-mode applies permissions.deny itself.
Not covered: managed (organisation) settings and hooks that plugins ship. See the README.
"""
import json
import os
import re
import subprocess
import sys
import time

MAX_COMMANDS = 10  # each command runs every hook in turn; the total deadline below bounds the whole call


def _seconds(name, default):
    try:
        v = float(os.environ.get(name, ""))
        return v if v > 0 else default
    except ValueError:
        return default


# Seconds one replayed hook may run. A hook's own "timeout" is NOT used: hooks declare short ones (often 5 s)
# for a quiet machine, and several sessions starting together push them past it. Raise or lower it here.
HOOK_TIMEOUT = _seconds("CTX_SHELL_GUARD_HOOK_TIMEOUT", 20)
# Seconds the whole guard run may take. Keep it below the timeout in hooks.json.
TOTAL_TIMEOUT = _seconds("CTX_SHELL_GUARD_TOTAL_TIMEOUT", 100)
DEADLINE = time.monotonic() + TOTAL_TIMEOUT


def block(msg):
    sys.stderr.write("ctx-shell-guard: " + msg.rstrip() + "\n")
    sys.exit(2)


def commands(tool_name, ti):
    if tool_name.endswith("ctx_execute"):
        return [ti.get("code", "")]  # python or node code can shell out too, so check it whatever the language
    if tool_name.endswith("ctx_batch"):
        out = []
        for c in ti.get("commands") or []:
            out.append(c if isinstance(c, str) else str(c.get("command", json.dumps(c))))
        return out
    return []


def settings_files(cwd):
    cfg = os.environ.get("CLAUDE_CONFIG_DIR") or os.path.join(os.path.expanduser("~"), ".claude")
    proj = os.environ.get("CLAUDE_PROJECT_DIR") or cwd
    return [os.path.join(cfg, "settings.json"),
            os.path.join(proj, ".claude", "settings.json"),
            os.path.join(proj, ".claude", "settings.local.json")]


def load(path):
    if not os.path.exists(path):
        return {}
    try:
        with open(path, encoding="utf-8") as f:
            data = json.load(f)
        if not isinstance(data, dict):
            raise ValueError("top level is not an object")
        return data
    except Exception as e:
        block(f"cannot read {path} ({e}); blocked")


def bash_hooks(data):
    for entry in (data.get("hooks") or {}).get("PreToolUse") or []:
        matcher = entry.get("matcher") or "*"
        if matcher == "*" or re.fullmatch(matcher, "Bash"):
            for h in entry.get("hooks") or []:
                if h.get("type", "command") == "command" and h.get("command"):
                    yield h


def run_hook(hook, payload, project):
    env = dict(os.environ, CLAUDE_PROJECT_DIR=project)
    left = DEADLINE - time.monotonic()
    if left <= 0:
        block(f"total time limit of {TOTAL_TIMEOUT:g} s used up before all Bash hooks ran; blocked")
    try:
        r = subprocess.run(hook["command"], shell=True, input=json.dumps(payload), capture_output=True,
                           text=True, timeout=min(HOOK_TIMEOUT, left),
                           cwd=project, env=env)
    except Exception as e:
        block(f"Bash hook could not run ({e}); blocked")
    if r.returncode == 127:  # shell reports a missing command this way
        block(f"Bash hook command not found: {hook['command']}; blocked")
    if r.returncode == 2:
        block(r.stderr or r.stdout or "blocked by a Bash hook")
    try:
        out = json.loads(r.stdout) if r.stdout.strip().startswith("{") else {}
    except ValueError:
        out = {}
    decision = (out.get("hookSpecificOutput") or {}).get("permissionDecision") or out.get("decision")
    if decision in ("deny", "block"):
        block(str((out.get("hookSpecificOutput") or {}).get("permissionDecisionReason") or out.get("reason") or "denied by a Bash hook"))


def main():
    try:
        data = json.load(sys.stdin)
    except Exception as e:
        block(f"unreadable hook input ({e}); blocked")
    cmds = commands(data.get("tool_name", ""), data.get("tool_input") or {})
    if len(cmds) > MAX_COMMANDS:
        block(f"{len(cmds)} commands in one call (limit {MAX_COMMANDS}); blocked")
    cwd = data.get("cwd") or os.getcwd()
    project = os.environ.get("CLAUDE_PROJECT_DIR") or cwd
    hooks = []
    for path in settings_files(cwd):
        s = load(path)
        hooks.extend(bash_hooks(s))
    for cmd in cmds:
        if not cmd:
            continue
        payload = dict(data, tool_name="Bash", tool_input={"command": cmd})
        for h in hooks:
            run_hook(h, payload, project)
    sys.exit(0)


if __name__ == "__main__":
    main()
