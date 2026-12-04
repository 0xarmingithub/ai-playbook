#!/usr/bin/env python3
"""Read an X/Twitter post or Article IN FULL. Usage: python3 -I x_read.py <x.com URL or numeric status id> [outfile]
Raw JSON from api.fxtwitter.com (never through WebFetch: its small model summarises). Prints markdown.
Cross-check against https://twitter-thread.com/t/<id> when a multi-post thread matters."""
import html, json, re, sys, urllib.request

def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    arg = sys.argv[1]
    m = re.search(r"x\.com/([^/]+)/status/(\d+)|twitter\.com/([^/]+)/status/(\d+)|/i/article/(\d+)|^(\d+)$", arg)
    if not m:
        sys.exit("no status id found in: " + arg)
    user = m.group(1) or m.group(3) or "i"          # any placeholder user works; fxtwitter resolves by id
    sid = m.group(2) or m.group(4) or m.group(5) or m.group(6)
    req = urllib.request.Request(f"https://api.fxtwitter.com/{user}/status/{sid}", headers={"User-Agent": "x-read/1"})
    t = json.load(urllib.request.urlopen(req, timeout=30))["tweet"]
    out = [f"<!-- {t['url']} | @{t['author']['screen_name']} | {t['created_at']} | views {t.get('views')} -->"]
    a = t.get("article")
    if a and a.get("content"):
        c = a["content"]
        em = {str(e["key"]): e["value"] for e in c.get("entityMap", [])}
        out.append(f"# {a['title']}\n")
        for b in c["blocks"]:
            txt = b["text"]
            for r in sorted(b.get("entityRanges", []), key=lambda r: -r["offset"]):
                u = em.get(str(r["key"]), {}).get("data", {}).get("url")
                if u:
                    s, l = r["offset"], r["length"]
                    txt = txt[:s] + f"[{txt[s:s+l].strip()}]({u})" + txt[s+l:]
            k = b["type"]
            out.append({"header-two": f"\n## {txt}\n", "header-one": f"\n# {txt}\n", "header-three": f"\n### {txt}\n",
                        "unordered-list-item": f"- {txt}", "ordered-list-item": f"1. {txt}",
                        "blockquote": f"> {txt}", "atomic": "\n[image/embed]\n"}.get(k, txt + "\n"))
    else:
        out.append(t.get("raw_text", {}).get("text") if isinstance(t.get("raw_text"), dict) else t.get("text", ""))
    text = "\n".join(out)
    if len(sys.argv) > 2:
        open(sys.argv[2], "w", encoding="utf-8").write(text)
        print(f"wrote {sys.argv[2]}: {len(text.split())} words")
    else:
        print(text)

main()
