#!/usr/bin/env python3
"""rule_watch.py against a throwaway workspace: every check must report its planted fault and be silent once it is removed."""
import json
import os
import subprocess
import sys
import tempfile
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
CLEAN = "# Rules\nRead `docs/a.md`, run the `/deploy` command, query `wp_app_rows`.\n"


class T(unittest.TestCase):
    def setUp(self):
        self.t = tempfile.TemporaryDirectory()
        r = self.r = self.t.name
        self.w("docs/a.md", "x")
        self.w("rules/R.md", CLEAN)
        self.w("skills/deploy/SKILL.md", "deploy")
        self.w("src/db.php", 'CREATE TABLE {$wpdb->prefix}app_rows (')
        self.w("hooks/guard.py", "")
        self.settings()
        self.w("status.sh", "echo '  in-sync   all'\n")
        self.cfg = {"root": r, "texts": [r + "/rules/*.md"], "scripts": [r + "/bin/*.sh"], "path_prefixes": ["docs/"],
                    "settings": [r + "/settings.json"], "table_sources": [r + "/src/*.php"], "table_prefix": "wp_app_", "table_strip": "wp_",
                    "command_sources": [r + "/skills/*/SKILL.md"], "drift": {"cmd": ["bash", r + "/status.sh", "status"], "states": ["CONFLICT", "live-ahead"]},
                    "state_file": r + "/state/known.json", "needs_file": r + "/state/needs.md"}

    def tearDown(self):
        self.t.cleanup()

    def w(self, p, s):
        p = os.path.join(self.r, p)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        open(p, "w", encoding="utf-8").write(s)

    def settings(self, script="guard.py"):
        self.w("settings.json", json.dumps({"permissions": {"deny": ["Read(**/Private Repos/**)"]},
                                            "hooks": {"PreToolUse": [{"hooks": [{"command": 'python3 "%s/hooks/%s"' % (self.r, script)}]}]}}))

    def run_(self, *a):
        self.w("c.json", json.dumps({"rule_watch": self.cfg}))
        p = subprocess.run([sys.executable, "-B", "-I", HERE + "/rule_watch.py", *a, "--config", self.r + "/c.json"], capture_output=True, text=True)
        self.assertEqual("", p.stderr)
        return p.returncode, p.stdout

    def planted(self, kind, what):
        rc, out = self.run_("check")
        self.assertEqual(1, rc, out)
        self.assertRegex(out, r"NEW\s+%s .*%s" % (kind, what))
        self.assertIn("1 new", out)

    def test_clean_is_silent(self):
        rc, out = self.run_("check")
        self.assertEqual(0, rc, out)
        self.assertIn("0 new", out)

    def test_missing_file(self):
        self.w("rules/R.md", CLEAN + "See `docs/gone.md`.\n")
        self.planted("path", "docs/gone.md")

    def test_missing_table(self):
        self.w("rules/R.md", CLEAN + "SELECT x FROM wp_app_gone\n")
        self.planted("table", "wp_app_gone")

    def test_missing_command(self):
        self.w("rules/R.md", CLEAN + "Run `/gone-skill` first.\n")
        self.planted("command", "/gone-skill")

    def test_blocked_folder(self):
        self.w("rules/R.md", CLEAN + "Read `Private Repos/tool/SKILL.md`; skip `Private Repos/`.\n")
        self.planted("blocked", "Private Repos/tool/SKILL.md")

    def test_missing_hook_becomes_a_needs_row_and_cannot_be_baselined(self):
        self.settings("gone.py")
        self.planted("hook", "gone.py")
        self.run_("baseline")
        self.planted("hook", "gone.py")
        self.run_("run", "--dry-run")
        self.assertFalse(os.path.exists(self.cfg["needs_file"]))
        self.w("state/needs.md", "| D5 | kept row | reply |\n")
        for _ in range(2):  # a second run must not add the row twice
            self.run_("run")
        rows = open(self.cfg["needs_file"], encoding="utf-8").read()
        self.assertEqual(1, rows.count("| RW1 |"))
        self.assertIn("| D5 | kept row", rows)
        self.settings()
        self.run_("run")
        self.assertNotIn("| RW", open(self.cfg["needs_file"], encoding="utf-8").read())

    def test_key_print(self):
        for bad in ("$env:SOME_API_KEY", "echo $SOME_TOKEN", 'echo "key: ${SOME_API_KEY}"', "printenv DB_PASSWORD", 'python3 -c "import os; print(os.environ[\'SOME_SECRET\'])"'):
            self.w("rules/R.md", CLEAN + bad.replace('python3 -c "import os; ', "").rstrip('"' if bad.startswith("python3") else "") + "\n")
            rc, out = self.run_("check")
            self.assertRegex(out, r"NEW\s+keyprint", bad)
        for ok in ('if ($env:SOME_API_KEY) { "set" } else { "not set" }', 'echo "${#SOME_TOKEN}"', 'curl -H "x-api-key: $SOME_API_KEY" https://x.test', "export SOME_API_KEY=x"):
            self.w("rules/R.md", CLEAN + ok + "\n")
            rc, out = self.run_("check")
            self.assertEqual(0, rc, ok + "\n" + out)
        self.w("rules/R.md", CLEAN)
        self.w("bin/x.sh", "echo $SOME_TOKEN\n")
        self.planted("keyprint", "line ")

    def test_drift(self):
        self.w("status.sh", "echo '  CONFLICT      core|hooks/guard.py'\necho '  in-sync  rest'\n")
        self.planted("drift", r"CONFLICT core\|hooks/guard.py")

    def test_a_dead_status_command_is_a_finding_not_silence(self):
        self.w("status.sh", "exit 3\n")
        self.planted("drift", "no usable answer")

    def test_other_machine(self):
        inv = self.r + "/pc.json"
        self.cfg["drift"]["inventories"] = {"PC": inv}
        self.planted("drift", "missing or unreadable")
        json.dump({"playbook": ["live-ahead core|CLAUDE.md"], "missing_hooks": []}, open(inv, "w"))
        self.planted("drift", r"live-ahead core\|CLAUDE.md")
        json.dump({"playbook": [], "missing_hooks": []}, open(inv, "w"))
        self.assertEqual(0, self.run_("check")[0])
        os.utime(inv, (1, 1))
        self.planted("drift", "older than")

    def test_baseline_then_new(self):
        self.w("rules/R.md", CLEAN + "`docs/gone.md`\n")
        self.run_("baseline")
        self.assertEqual(0, self.run_("check")[0])
        self.w("rules/R.md", CLEAN + "`docs/gone.md` `docs/gone2.md`\n")
        self.planted("path", "docs/gone2.md")

    def test_find(self):
        self.w("rules/S.md", "Always   ask FIRST here\n")
        rc, out = self.run_("find", "always ask first")
        self.assertEqual(1, rc)
        self.assertIn("S.md:1", out)
        self.assertEqual(0, self.run_("find", "no such wording")[0])

    def test_switched_off(self):
        self.cfg["enabled"] = False
        self.assertIn("switched off", self.run_("run")[1])
        self.assertFalse(os.path.exists(self.cfg["needs_file"]))

    def test_empty_config_fails_loudly(self):
        self.cfg["texts"] = [self.r + "/nothing/*.md"]
        self.assertEqual(2, self.run_("check")[0])


if __name__ == "__main__":
    unittest.main(warnings="ignore")
