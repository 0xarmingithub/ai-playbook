---
name: unslop
description: Cut AI tells from writing. Use when drafting or editing prose others will read (docs, posts, letters, reports, handoffs), or when asked to unslop or humanize text.
---

# Unslop

Edit text to remove AI patterns and add human voice.

## Process

1. Scan for the patterns below.
2. Rewrite. Preserve meaning, match intended tone.
3. Add soul (see next section).
4. Self-audit: "What makes this obviously AI generated?" Fix remaining tells.

## Adding soul

Removing patterns is half the job. Sterile, voiceless writing is just as obvious.

- **Have opinions.** React to facts instead of neutrally listing pros and cons.
- **Vary rhythm.** Short sentences. Then longer ones that take their time. Mix it up.
- **Acknowledge complexity.** "Impressive but also kind of unsettling" beats "impressive."
- **Use "I" when it fits.** First person isn't unprofessional.
- **Let some mess in.** Perfect structure looks machine-made.
- **Be specific.** Not "this is concerning" but "there's something unsettling about agents churning away at 3am."

## Patterns to detect and fix

### Content

1. **Puffery.** "pivotal moment", "testament to", "evolving landscape", "setting the stage for", "indelible mark", "deeply rooted". Cut puffery, state what happened.
2. **Name-dropping.** Listing media outlets without context. Pick one, say what was said.
3. **Superficial -ing phrases.** "highlighting...", "ensuring...", "reflecting...", "showcasing...", "fostering...". Delete or expand with real sources.
4. **Promotional language.** "nestled", "vibrant", "breathtaking", "groundbreaking", "renowned", "stunning", "must-visit". Use neutral descriptions.
5. **Vague attributions.** "Experts believe", "Industry reports suggest", "Some critics argue". Name the source or delete.
6. **Formulaic challenges.** "Despite challenges... continues to thrive." Replace with specific facts.

### Language

7. **AI vocabulary.** Additionally, crucial, delve, enduring, enhance, fostering, garner, interplay, intricate, landscape (abstract), pivotal, showcase, tapestry (abstract), testament, underscore, vibrant. Replace with plain words.
8. **Fancy ways to say "is".** "serves as", "stands as", "boasts", "features". Just say "is" or "has".
9. **"Not just X, but Y."** State the point directly instead.
10. **Rule of three.** Forcing ideas into groups of three. Use the natural number.
11. **Synonym cycling.** Protagonist, main character, central figure, hero all in one paragraph. Pick one, repeat it.
12. **False ranges.** "from X to Y" where X and Y aren't on a meaningful scale. List topics directly.

### Style

13. **Em dash overuse.** Avoid em dashes entirely. Use periods or commas only (no parentheses, no en dashes, no hyphen-as-dash substitutes). Em dashes are an AI tell, and reaching for parentheses instead just trades one tell for another. If a thought needs separation, end the sentence or use a comma.
14. **Colon overuse.** Colons are fine before a list or example. Not as mid-sentence connectors. "If you're coming from traditional automation: instead of registering event handlers, you describe conditions" adds nothing with the colon. Rewrite to let the point stand on its own without comparison framing. "Describing when the scheduler should fire works best as plain English." Same meaning, no crutch punctuation.
15. **Boldface overuse.** Don't bold every proper noun or acronym.
16. **Inline-header lists.** The tell is a bold label and colon that restates the line: "**Performance:** Performance improved...". Convert those to prose. A bold lead-in that ends in a period, names the item, and is followed by genuinely new detail ("**Schema in TypeScript.** Tables live in one file.") is fine, not a tell.
17. **Title case headings.** Use sentence case.
18. **Decorative emojis.** Remove from headings and bullets.
19. **Curly quotes.** Replace with straight quotes.

### Communication artifacts

20. **Chatbot phrases.** "I hope this helps!", "Let me know if...", "Of course!", "Certainly!", "Found the smoking gun!" Remove.
21. **Cutoff disclaimers.** "While specific details are limited..." Find sources or remove.
22. **Sycophantic tone.** "Great question! You're absolutely right!" Respond directly.

### Filler

23. **Filler phrases.** "In order to" becomes "To". "Due to the fact that" becomes "Because". "It is important to note that" gets deleted.
24. **Excessive hedging.** "could potentially possibly be argued that it might" becomes "may".
25. **Generic conclusions.** "The future looks bright." State specific plans or facts.

### Jargon

26. **Abstract metaphor nouns.** Substrate, wedge, vector, locus, vantage, nexus, primitive (as noun), harness (as metaphor), surface (as in "API surface"), bedrock, scaffolding (as metaphor), modality, paradigm, gold-plating, ratchet (as metaphor), evacuate (for moving code), endgame, north star, flywheel. These read as technical but usually have a plainer concrete word. "Substrate" becomes "base". "Wedge in" becomes "add". "Vector" becomes "way" or "method". "Gold-plating" becomes "more than the job needs". "Ratchet" becomes the mechanism's real name or "a limit that only tightens". "Evacuate" becomes "move out". "Endgame" becomes "the last phase". Pick the concrete word.

### Plain speech

27. **Say what it does, not how it feels.** "the database stays close at hand", "SQL you can read", "types that follow your schema" name a feeling. The fix names the mechanism or a number: "`.toSQL()` returns the exact string sent to the database", "a column rename fails the build". Ask what the sentence tells the reader to do or know, then write that. If you can't restate it as a concrete instruction, fact, or number, cut it. One more check: if the sentence could appear unchanged in another project's docs, it says nothing about this one. Cut it.
28. **Shorten or split dense sentences.** If the reader has to backtrack to parse a sentence, break it in two or drop clauses. One idea per sentence.
29. **Active voice.** Prefer it. Catch "is/are/was/were + past participle" and name the actor: "queries are validated" becomes "the compiler validates queries", "the file is parsed by the loader" becomes "the loader parses the file". Passive is fine only when the actor is unknown or genuinely doesn't matter.
30. **Cut adverbs, or use a stronger verb.** "runs quickly" becomes "is fast" or the number. "significantly improves" becomes the measured delta. An adverb propping up a weak verb means the verb is wrong.
31. **Prefer the plain word.** "utilize" becomes "use", "leverage" becomes "use", "facilitate" becomes "help", "numerous" becomes "many", "in the event that" becomes "if". The fancier synonym is rarely clearer.

### Staged rhetoric

32. **Fake deeper truth.** "The real question is", "at its core", "in reality", "what really matters", "the deeper issue", "the heart of the matter". These dress an ordinary point as a hidden one. Delete the frame, keep the claim. "The real question is whether teams can adapt" becomes "The question is whether teams can adapt."
33. **Announcing the next point.** "Let's dive in", "let's break this down", "here's what you need to know", "now let's look at", "without further ado", "quick note", "heads up". State the point instead of introducing it. The casual version is the same move in a different register: "one thing that bit me hard, so pay attention" becomes the fact itself.
34. **Forced punchlines and dramatic fragments.** One short sentence for emphasis is fine. A row of them is the tell. "It had no preference for symmetry. No aesthetic prior. No nostalgia for human taste." becomes one sentence saying what actually changed.
35. **Formulaic sayings.** "X is the Y of Z", "the language of", "the currency of", "the architecture of", "X becomes a trap". They sound deep and add no detail. Replace each with the specific claim.
36. **Fake-candid openings.** "Honestly?", "Look,", "Here's the thing", "The thing is", "Let's be honest", "Real talk" used as a staged pause before a routine point. State the point. The words are ordinary mid-sentence; the tell is the theatrical standalone opener.
37. **Answering an objection nobody raised.** "I'm not saying", "I'm not arguing that", "To be clear", "Don't get me wrong", "This is not to say", "You could frame this differently, but". Cut the defense and keep any real claim inside it. A direct statement like "the API is not thread-safe" is not this pattern.
38. **Rejecting a fake alternative.** "A tempting approach would be", "One might be tempted to", "An obvious approach would be", "You might think X, but", "It would be easy to just". These usually preserve a discarded drafting idea. Remove the fake option and state the real constraint. One rejected option can be genuine; several short unrelated ones are the tell.

### Style and docs

39. **Hyphen pairs everywhere.** third-party, cross-functional, client-facing, data-driven, decision-making, well-known, high-quality, real-time, long-term, end-to-end. Keep the hyphen before a noun, as in "a high-quality report". Drop it after the noun, as in "the report is high quality".
40. **A heading restated by its first sentence.** A heading followed by a one-line paragraph that only repeats it, such as "## Performance" then "Speed matters." Delete the restatement and start with the content.
41. **Writing about the previous version.** Docs and comments describe what the code does now. "This replaces the old loop, which was O(n^2)" belongs in a changelog, release note or migration guide, not in the docstring.

## What not to strip

These rules cut AI tells. They must not cut content. Never remove:

- **Quoted material.** A watched phrase inside a quotation, log line, API response, error string, title, proper name, or an example being discussed is not yours to rewrite. Quote it exactly, comment underneath.
- **Caveats, scope limits and safety notices.** A sample size, a confidence interval, a detection floor, a "not tested on X", a kill-switch warning. Brevity never deletes required evidence.
- **Real alternatives.** An option a reader would genuinely weigh in a design doc or a verdict stays. Rule 38 removes only the option nobody would pick that the text drops and never uses again.
- **A named objection with its answer.** Rule 37 removes the unattributed self-defense, not a real counterargument you then address.
- **Formal or exact words that are correct.** Rule 7 lists words that are usually inflated, not words that are forbidden. Keep the formal word when it is the accurate one.
- **One transition, one fragment, one repeated opening.** A single "however", one short sentence for emphasis, or a deliberate repeated opening for rhythm is normal writing. The pile-up is the tell, not the instance.
- **Specific, odd or dated details.** A real address, a strange quote, a year-specific reference, a genuine aside or self-correction. These carry the voice and are usually the most human part of the draft.
- **Mixed feelings and unresolved tension.** "Mostly good, but it bothers me and I cannot fully say why" reads as a person. Flattening it into a clean verdict removes information.

Judging whether someone else's text is AI-written needs several patterns together. One em dash, one curly quote, clean formatting or good grammar proves nothing alone. That test is separate from editing your own output, where rules 13 and 19 still apply.

## Source

Rules 1 to 31 and the "adding soul" section come from [`unslop`](https://www.skills.sh/cursor/plugins/unslop) (MIT, real path `pstack/skills/unslop/SKILL.md`), adopted 2026-08-23.

Rules 32 to 41 and "what not to strip" were added 2026-08-28 from [blader/humanizer](https://github.com/blader/humanizer) 2.11.2 (MIT). Rules 1 to 25 of that skill duplicate rules 1 to 25 here almost exactly; only these ten patterns and its false-positive guard were missing.

Both skills draw their patterns from [Wikipedia: Signs of AI writing](https://en.wikipedia.org/wiki/Wikipedia:Signs_of_AI_writing), maintained by WikiProject AI Cleanup.

This skill has no exact-term guard. Nothing in it stops a rewrite from softening `-4130` or a tick-size sentence. It runs UNDER `~/.claude/skills/plain-language/SKILL.md`, whose "not jargon" list is that guard. If the two disagree, plain-language wins.
