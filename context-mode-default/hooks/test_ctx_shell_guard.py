#!/usr/bin/env python3
"""Tests for ctx_shell_guard.py. Run: python3 -I hooks/test_ctx_shell_guard.py"""
import json, os, stat, subprocess, sys, tempfile, unittest

GUARD = os.path.join(os.path.dirname(os.path.abspath(__file__)), "ctx_shell_guard.py")
EXEC = "mcp__plugin_context-mode_context-mode__ctx_execute"
BATCH = "mcp__plugin_context-mode_context-mode__ctx_batch"


class Env:
    """A throwaway home folder and project folder with settings files."""

    def __init__(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.home = os.path.join(self.tmp.name, "home")
        self.proj = os.path.join(self.tmp.name, "proj")
        os.makedirs(os.path.join(self.home, ".claude"))
        os.makedirs(os.path.join(self.proj, ".claude"))

    def settings(self, where, data):
        base = self.home + "/.claude" if where == "user" else self.proj + "/.claude"
        name = "settings.local.json" if where == "local" else "settings.json"
        with open(os.path.join(base, name), "w") as f:
            f.write(data if isinstance(data, str) else json.dumps(data))

    def script(self, name, body):
        p = os.path.join(self.tmp.name, name)
        with open(p, "w") as f:
            f.write("#!/bin/sh\n" + body + "\n")
        os.chmod(p, os.stat(p).st_mode | stat.S_IXUSR)
        return p

    def run(self, tool, tool_input, extra_env=None):
        env = {"PATH": os.environ["PATH"], "HOME": self.home, **(extra_env or {})}
        payload = {"tool_name": tool, "tool_input": tool_input, "cwd": self.proj}
        r = subprocess.run([sys.executable, "-I", GUARD], input=json.dumps(payload),
                           capture_output=True, text=True, env=env, cwd=self.proj, timeout=60)
        return r.returncode, r.stderr


def bash_hook(cmd, matcher="Bash"):
    return {"hooks": {"PreToolUse": [{"matcher": matcher, "hooks": [{"type": "command", "command": cmd}]}]}}


class GuardTests(unittest.TestCase):
    def setUp(self):
        self.e = Env()

    def tearDown(self):
        self.e.tmp.cleanup()

    def test_nothing_configured_allows(self):
        self.assertEqual(self.e.run(EXEC, {"language": "shell", "code": "ls"})[0], 0)

    def test_bash_hook_exit2_blocks_execute(self):
        h = self.e.script("deny.sh", "cat >/dev/null; echo nope >&2; exit 2")
        self.e.settings("user", bash_hook(h))
        rc, err = self.e.run(EXEC, {"language": "shell", "code": "ls"})
        self.assertEqual(rc, 2)
        self.assertIn("nope", err)

    def test_bash_hook_sees_the_code_as_a_bash_command(self):
        h = self.e.script("peek.sh", 'grep -q "rm -rf /tmp/x" && exit 2; exit 0')
        self.e.settings("project", bash_hook(h))
        self.assertEqual(self.e.run(EXEC, {"language": "shell", "code": "rm -rf /tmp/x"})[0], 2)
        self.assertEqual(self.e.run(EXEC, {"language": "shell", "code": "ls"})[0], 0)

    def test_hook_deny_decision_json_blocks(self):
        h = self.e.script("json.sh", 'cat >/dev/null; echo \'{"hookSpecificOutput":{"permissionDecision":"deny","permissionDecisionReason":"no"}}\'')
        self.e.settings("local", bash_hook(h))
        self.assertEqual(self.e.run(EXEC, {"language": "python", "code": "print(1)"})[0], 2)

    def test_hook_with_other_matcher_is_ignored(self):
        h = self.e.script("deny.sh", "exit 2")
        self.e.settings("user", bash_hook(h, matcher="Write"))
        self.assertEqual(self.e.run(EXEC, {"language": "shell", "code": "ls"})[0], 0)

    def test_matcher_alternation_with_bash_applies(self):
        h = self.e.script("deny.sh", "exit 2")
        self.e.settings("user", bash_hook(h, matcher="Bash|PowerShell"))
        self.assertEqual(self.e.run(EXEC, {"language": "shell", "code": "ls"})[0], 2)

    def test_batch_checks_every_command(self):
        h = self.e.script("peek.sh", 'grep -q "git push" && exit 2; exit 0')
        self.e.settings("user", bash_hook(h))
        rc, _ = self.e.run(BATCH, {"commands": [{"label": "a", "command": "ls"}, {"label": "b", "command": "git push origin main"}]})
        self.assertEqual(rc, 2)

    def test_unreadable_settings_fail_closed(self):
        self.e.settings("user", "{not json")
        self.assertEqual(self.e.run(EXEC, {"language": "shell", "code": "ls"})[0], 2)

    def test_hook_that_cannot_run_fails_closed(self):
        self.e.settings("user", bash_hook("/nonexistent/hook-binary"))
        self.assertEqual(self.e.run(EXEC, {"language": "shell", "code": "ls"})[0], 2)

    def test_unreadable_input_fails_closed(self):
        r = subprocess.run([sys.executable, "-I", GUARD], input="not json", capture_output=True, text=True,
                           env={"PATH": os.environ["PATH"], "HOME": self.e.home}, timeout=60)
        self.assertEqual(r.returncode, 2)

    def test_too_many_batch_commands_blocked(self):
        cmds = [{"label": str(i), "command": "ls"} for i in range(11)]
        self.assertEqual(self.e.run(BATCH, {"commands": cmds})[0], 2)

    def test_other_tools_untouched(self):
        h = self.e.script("deny.sh", "exit 2")
        self.e.settings("user", bash_hook(h))
        self.assertEqual(self.e.run("mcp__plugin_context-mode_context-mode__ctx_search", {"queries": ["x"]})[0], 0)

    def test_slow_hook_not_cut_by_its_own_short_timeout(self):
        h = self.e.script("slow.sh", "cat >/dev/null; sleep 2")
        self.e.settings("user", {"hooks": {"PreToolUse": [{"matcher": "Bash", "hooks": [
            {"type": "command", "command": h, "timeout": 1}]}]}})
        self.assertEqual(self.e.run(EXEC, {"language": "shell", "code": "ls"})[0], 0)

    def test_hook_timeout_is_configurable_and_fails_closed(self):
        h = self.e.script("slow.sh", "cat >/dev/null; sleep 3")
        self.e.settings("user", bash_hook(h))
        rc, _ = self.e.run(EXEC, {"language": "shell", "code": "ls"}, {"CTX_SHELL_GUARD_HOOK_TIMEOUT": "1"})
        self.assertEqual(rc, 2)

    def test_total_timeout_blocks_before_next_hook(self):
        h = self.e.script("slow.sh", "cat >/dev/null; sleep 1.5")
        self.e.settings("user", bash_hook(h))
        cmds = [{"label": str(i), "command": "ls"} for i in range(3)]
        rc, err = self.e.run(BATCH, {"commands": cmds}, {"CTX_SHELL_GUARD_TOTAL_TIMEOUT": "2"})
        self.assertEqual(rc, 2)
        self.assertIn("time", err)


if __name__ == "__main__":
    unittest.main()
