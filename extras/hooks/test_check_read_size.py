#!/usr/bin/env python3
"""Tests for check-read-size.py. Run: python3 -I ~/.claude/hooks/test_check_read_size.py
Env READGATE_MAX_BYTES is passed through so the suite can be shown failing with the gate disabled."""
import json
import os
import subprocess
import sys
import tempfile
import unittest

HOOK = os.path.join(os.path.dirname(os.path.abspath(__file__)), "check-read-size.py")


def run(payload, env_extra=None):
    env = dict(os.environ)
    env["HOME"] = TMP_HOME  # keep the decision log out of the real one
    if env_extra:
        env.update(env_extra)
    p = subprocess.run([sys.executable, "-I", HOOK], input=json.dumps(payload), capture_output=True, text=True, env=env)
    assert p.returncode == 0, p.stderr
    return json.loads(p.stdout) if p.stdout.strip() else None


def denied(out):
    return bool(out) and out["hookSpecificOutput"]["permissionDecision"] == "deny"


class Gate(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.d = tempfile.mkdtemp(prefix="readgate_test_")
        cls.big = os.path.join(cls.d, "big.php")
        cls.small = os.path.join(cls.d, "small.php")
        cls.bin = os.path.join(cls.d, "x.dat")
        with open(cls.big, "w") as f:
            f.write("".join(f"line {i} " + "x" * 60 + "\n" for i in range(1, 2001)))  # ~140 KB
        with open(cls.small, "w") as f:
            f.write("".join(f"line {i}\n" for i in range(1, 51)))
        with open(cls.bin, "wb") as f:
            f.write(b"\0" * 100000)

    def bash(self, cmd, **kw):
        return run({"tool_name": "Bash", "tool_input": {"command": cmd}, "cwd": self.d, **kw})

    def read(self, path, **ti):
        return run({"tool_name": "Read", "tool_input": {"file_path": path, **ti}, "cwd": self.d})

    # --- must block
    def test_read_big_no_limit(self): self.assertTrue(denied(self.read(self.big)))
    def test_cat_big(self): self.assertTrue(denied(self.bash(f"cat {self.big}")))
    def test_cat_relative(self): self.assertTrue(denied(self.bash("cat big.php")))
    def test_cd_chain_cat(self): self.assertTrue(denied(self.bash(f"cd {self.d} && cat big.php")))
    def test_head_many_lines(self): self.assertTrue(denied(self.bash(f"head -n 5000 {self.big}")))
    def test_tail_many_lines(self): self.assertTrue(denied(self.bash(f"tail -n 2000 {self.big}")))
    def test_sed_big_range(self): self.assertTrue(denied(self.bash(f"sed -n '1,1500p' {self.big}")))
    def test_rtk_read(self): self.assertTrue(denied(self.bash(f"rtk read {self.big}")))
    def test_two_files_one_big(self): self.assertTrue(denied(self.bash(f"cat {self.small} {self.big}")))
    def test_message_without_agent_does_not_offer_it(self):
        m = self.bash(f"cat {self.big}")["hookSpecificOutput"]["permissionDecisionReason"]
        for word in ("grep -n", "# fullread", "limit"):
            self.assertIn(word, m)
        self.assertNotIn("bulk-reader", m)

    def test_message_with_agent_in_project_offers_it(self):
        proj = tempfile.mkdtemp(prefix="readgate_proj_")
        os.makedirs(os.path.join(proj, ".claude", "agents"))
        open(os.path.join(proj, ".claude", "agents", "bulk-reader.md"), "w").write("x")
        sub = os.path.join(proj, "src"); os.makedirs(sub)
        out = run({"tool_name": "Read", "tool_input": {"file_path": self.big}, "cwd": sub})
        m = out["hookSpecificOutput"]["permissionDecisionReason"]
        self.assertIn("bulk-reader", m)
        self.assertIn("(3)", m)

    # --- must allow
    def test_read_small(self): self.assertIsNone(self.read(self.small))
    def test_read_with_limit(self): self.assertIsNone(self.read(self.big, limit=200))
    def test_read_with_offset(self): self.assertIsNone(self.read(self.big, offset=100))
    def test_cat_small(self): self.assertIsNone(self.bash(f"cat {self.small}"))
    def test_head_default(self): self.assertIsNone(self.bash(f"head {self.big}"))
    def test_head_small_n(self): self.assertIsNone(self.bash(f"head -n 50 {self.big}"))
    def test_tail_small_n(self): self.assertIsNone(self.bash(f"tail -20 {self.big}"))
    def test_sed_small_range(self): self.assertIsNone(self.bash(f"sed -n '100,160p' {self.big}"))
    def test_sed_single_line(self): self.assertIsNone(self.bash(f"sed -n '5p' {self.big}"))
    def test_sed_in_place_untouched(self): self.assertIsNone(self.bash(f"sed -i 's/a/b/' {self.big}"))
    def test_pipe_passes(self): self.assertIsNone(self.bash(f"cat {self.big} | grep line"))
    def test_redirect_passes(self): self.assertIsNone(self.bash(f"cat {self.big} > /dev/null"))
    def test_grep_passes(self): self.assertIsNone(self.bash(f"grep -n line {self.big}"))
    def test_fullread_escape(self): self.assertIsNone(self.bash(f"cat {self.big} # fullread"))
    def test_bulk_reader_exempt(self): self.assertIsNone(self.bash(f"cat {self.big}", agent_type="bulk-reader"))
    def test_missing_file(self): self.assertIsNone(self.bash("cat /nonexistent/file.txt"))
    def test_binary_file(self): self.assertIsNone(self.bash(f"cat {self.bin}"))
    def test_image_ext(self): self.assertIsNone(self.read(os.path.join(self.d, "a.png")))
    def test_other_tool(self): self.assertIsNone(run({"tool_name": "Write", "tool_input": {"file_path": self.big}}))
    def test_malformed_quote_fails_open(self): self.assertIsNone(self.bash("cat 'unterminated"))
    def test_garbage_stdin_fails_open(self):
        p = subprocess.run([sys.executable, "-I", HOOK], input="not json", capture_output=True, text=True)
        self.assertEqual((p.returncode, p.stdout), (0, ""))


if __name__ == "__main__":
    TMP_HOME = tempfile.mkdtemp(prefix="readgate_home_")
    os.makedirs(os.path.join(TMP_HOME, ".claude", "hooks"), exist_ok=True)
    unittest.main(verbosity=1)
