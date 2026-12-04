---
name: x-read
description: Read X/Twitter content IN FULL. STANDING ORDER - whenever the user sends an x.com or twitter.com link (post, thread or long-form Article), run scripts/x_read.py on it BEFORE summarising, judging or proposing actions. Never use WebFetch on x.com or its mirrors (402, or a small model returns a summary that drops sections). Never ask the user to paste the text or top up the paid X API (deliberately off).
---

# Read X content in full

Why this exists: on 2026-11-18 an article was judged from a `WebFetch` summary and about six sections were missed. `x.com` returns HTTP 402 (the paid API is switched off on purpose), and `WebFetch` runs a small model over every page, so even a working mirror comes back condensed. Read the raw text first, judge second.

## Steps

1. Run the reader: `python3 -I <base>/scripts/x_read.py "<link or status id>" /tmp/x_<id>.md`. It pulls raw JSON from `api.fxtwitter.com/<user>/status/<id>` (any placeholder user works; it resolves by id) and rebuilds the Article body (`.tweet.article.content.blocks` plus `entityMap` links) or the post text. Output goes outside the working tree. `<base>` is the "Base directory for this skill" that Claude Code prints when the skill loads (for a plain copy, `~/.claude/skills/x-read`).
2. Read the whole output file with Read. If it is long, read in parts; do not rely on a head or a summary.
3. Cross-check a long Article or a thread against `curl -sSL https://twitter-thread.com/t/<id>`: it returned the same text for the Article tested, and unrolls real multi-post threads that fxtwitter shows as one post. It answers "Thread Not Found" for most single posts; that is normal, fxtwitter then stands alone.
4. Open every link the post contains and read it raw: `curl -sSL <url>` and strip tags, or the `.md` version for `code.claude.com/docs` pages. A `WebFetch` result is a gist, never evidence for a rule or a number. If the raw page and a summary disagree, the raw page wins (2026-11-18: a summary quoted statistics that are not in the page).
5. Delete the scratch file when done.

## Limits

- Replies, quote context and logged-in content need a signed-in browser (chrome-devtools MCP on a remote VM, a logged-in session on the PC).
- Images arrive as `[image/embed]`; media URLs are in the JSON (`.tweet.media`, `pbs.twimg.com/...?name=orig`).
- Free mirrors can go dark without notice. If the script fails, say so and try `twitter-thread.com`; never fall back to judging from a snippet.
- Deleted or protected posts return an error. Report that; do not guess.

## Self-test

`python3 -I <base>/scripts/x_read.py 2122590683055993308 /tmp/x_test.md` should print `wrote /tmp/x_test.md: ~2258 words` (Addy Osmani, "How the Claude Code team thinks about verification"). A result under 300 words means the Article body was not found.

