"""Stop-hook structural enforcement of the plain-language ruleset (~/.claude/skills/plain-language/
SKILL.md) - added 2026-07-30. The existing SessionStart hook (plain-language-always.sh) only
INJECTS the ruleset as a prompt; the operator reported it isn't reliably followed under context
pressure. This hook checks the actual sent response text against rule 1 (banned jargon words) and
rule 5 (vague size words), deterministically - no LLM judgment call, no cost, no latency added on
the common case.

Uses a bounded-block pattern: blocks (exit 2, rewakes the model with the
violation list) on the first few offenses per session, then fails open with a visible flag rather
than risk wedging a session forever. Also appends every check (violation or clean) to a running
compliance log the operator can glance at.

Respects the same off-flag as plain-language-always.sh: ~/.claude/.plain-language-off.
"""
from __future__ import annotations

import json
import re
import sys
import time
from pathlib import Path

CLAUDE_DIR = Path(__file__).resolve().parent.parent
OFF_FLAG = CLAUDE_DIR / ".plain-language-off"
STATE_DIR = Path(__file__).resolve().parent / ".plain_language_state"
LOG_PATH = CLAUDE_DIR / "plain-language-compliance.log"
STALE_SEC = 24 * 3600
MAX_BLOCKS = 2  # bounded - fail-open beats a hard wedge

# Rule 1 (everyday words) - word-boundary, case-insensitive. "surface"/"orchestrate" only flagged
# as verbs is impossible to detect reliably without real parsing, so these fire on any occurrence;
# a human skim of the log distinguishes real hits from rare false positives (e.g. "Codex CLI
# orchestrates subagents" as a plain factual description) cheaply enough to not need NLP here.
JARGON = {
    "utilize": "use", "utilizes": "uses", "utilizing": "using", "utilized": "used",
    # Bare "leverage" removed 2026-08-18 (harvest proposal A1, operator-approved). The skill this
    # gate enforces lists "leverage" under "What is NOT jargon (never soften these)" as a domain
    # term the reader uses themselves - and rule 1 bans only "leverage (as a verb)". Flagging the
    # bare noun contradicted the skill on a repo where leverage is a fixed number written into
    # its risk rules: about half of all flags in a two-week sample were the finance term, and one
    # fired on the message reporting the defect. The three inflected forms stay - they are the verb
    # in almost every real sentence, and the noun has no -s/-ing/-ed form to collide with.
    "leverages": "uses", "leveraging": "using", "leveraged": "used",
    "facilitate": "help, let", "facilitates": "helps, lets", "facilitating": "helping",
    "holistic": "whole, or name the parts",
    # Hint sharpened 2026-08-18 (harvest proposal A2, operator-approved). The rule itself is right
    # and stays. What changed is the replacement: "whole, or name the parts" is generic, and 14 hits
    # in 14 days produced no habit change because it never named what to write instead. The standing
    # repo phrase is "end-to-end testnet-verified", so the hint now names its concrete replacement.
    "end-to-end": "name the span: e.g. 'verified on testnet from signal to fill', not 'end-to-end'",
    "delve into": "look at, read", "delving into": "looking at",
    "seamless": "say what actually happens", "seamlessly": "say what actually happens",
    "frictionless": "say what actually happens",
    "performant": "fast, or give the number",
    "orchestrate": "run, coordinate", "orchestrates": "runs, coordinates", "orchestrating": "running",
    "non-trivial": "hard, or say how hard",
}
# Rule 7 (filler/hype).
FILLER = ["essentially", "fundamentally", "at the end of the day", "it's worth noting that",
          "importantly"]
# Rule 5 (vague size words) - only the clearest, lowest-false-positive set; "several"/"many" alone
# are too common in legitimate non-quantifiable contexts to flag without real parsing.
VAGUE_SIZE = ["a significant", "a substantial", "much faster", "much slower", "a large number of"]

ALL_TERMS = {**{k: v for k, v in JARGON.items()}, **{f: "cut it" for f in FILLER},
             **{v: "give the real number" for v in VAGUE_SIZE}}

CODE_FENCE = re.compile(r"```.*?```", re.DOTALL)
INLINE_CODE = re.compile(r"`[^`]*`")
# Quote-awareness added 2026-08-23 (operator decision O1). The gate fired on a response that was
# QUOTING the cursor/plugins `unslop` skill's own ban list - the words sat in a markdown table cell
# and a blockquote, neither of which strip_code() stripped. Naming a banned word is not using it.
BLOCKQUOTE = re.compile(r"^[ \t]*>.*$", re.MULTILINE)
# Straight and curly double-quoted spans. Single-line and length-bounded so one stray quote mark
# cannot blank a whole response.
DQUOTED = re.compile("[\"\u201c][^\"\u201c\u201d\n]{0,200}[\"\u201d]")
TABLE_ROW = re.compile(r"^[ \t]*\|.*\|[ \t]*$", re.MULTILINE)
SENTENCE_PUNCT = re.compile(r"[.:;!?]")


def _strip_word_list_cells(text: str) -> str:
    """Blank table cells that are bare term lists, e.g. a cell reading `word1, word2, word3`.

    A cell with 2+ commas and no sentence-ending punctuation is a VOCABULARY LIST - the shape a
    ban list, a glossary, or a "cut these words" column takes. Prose cells keep their punctuation
    and stay checked, so this does not blind the gate on the tables the operator contract asks for.
    Known blind spot, accepted: a comma-heavy prose cell written without a period escapes the check.
    """

    def scrub_row(m: "re.Match") -> str:
        cells = m.group(0).split("|")
        out = []
        for cell in cells:
            stripped = cell.strip()
            is_term_list = (
                stripped.count(",") >= 2
                and not SENTENCE_PUNCT.search(stripped)
                and len(stripped) <= 200
            )
            out.append(" " * len(cell) if is_term_list else cell)
        return "|".join(out)

    return TABLE_ROW.sub(scrub_row, text)


def strip_code(text: str) -> str:
    """Quoted code/output/exact terms are explicitly NOT jargon per the skill's own rules."""
    text = CODE_FENCE.sub(" ", text)
    text = INLINE_CODE.sub(" ", text)
    text = BLOCKQUOTE.sub(" ", text)
    text = _strip_word_list_cells(text)
    text = DQUOTED.sub(" ", text)
    return text


def find_violations(text: str) -> list[str]:
    clean = strip_code(text)
    hits = []
    for term in ALL_TERMS:
        pattern = re.compile(r"(?<!\w)" + re.escape(term) + r"(?!\w)", re.IGNORECASE)
        if pattern.search(clean):
            hits.append(term)
    return hits


def main() -> int:
    if OFF_FLAG.exists():
        return 0
    try:
        payload = json.load(sys.stdin)
    except Exception:
        return 0

    msg = payload.get("last_assistant_message") or ""
    if not isinstance(msg, str) or not msg.strip():
        return 0

    sid = str(payload.get("session_id", "unknown"))
    STATE_DIR.mkdir(exist_ok=True)
    for old in STATE_DIR.glob("*.json"):
        try:
            if time.time() - old.stat().st_mtime > STALE_SEC:
                old.unlink()
        except OSError:
            pass
    state_file = STATE_DIR / (re.sub(r"[^A-Za-z0-9_-]", "_", sid)[:64] + ".json")
    try:
        state = json.loads(state_file.read_text()) if state_file.exists() else {"blocks": 0}
    except Exception:
        state = {"blocks": 0}

    violations = find_violations(msg)
    ts = time.strftime("%Y-%m-%d %H:%M:%S")

    with LOG_PATH.open("a", encoding="utf-8") as f:
        if violations:
            f.write(f"{ts} session={sid[:8]} VIOLATION: {', '.join(sorted(set(violations)))}\n")
        else:
            f.write(f"{ts} session={sid[:8]} clean\n")

    if not violations:
        state["blocks"] = 0
        state_file.write_text(json.dumps(state))
        return 0

    if state["blocks"] >= MAX_BLOCKS:
        # Fail-open: don't wedge the session forever over wording. Visible flag instead.
        print(json.dumps({
            "systemMessage": f"[plain-language] jargon flagged but not blocked (limit reached): "
                              f"{', '.join(sorted(set(violations)))} - see {LOG_PATH}"
        }))
        return 0

    state["blocks"] += 1
    state_file.write_text(json.dumps(state))
    lines = [f'- "{w}" -> {ALL_TERMS[w]}' for w in sorted(set(violations))]
    sys.stderr.write(
        "Plain-language check failed on the response you just sent.\n"
        "Rewrite the flagged words in your NEXT message (you can't edit what's already sent):\n"
        + "\n".join(lines) + "\n"
        f"(Block {state['blocks']}/{MAX_BLOCKS} this session; after that this becomes a log-only flag.)\n"
    )
    return 2


if __name__ == "__main__":
    sys.exit(main())
