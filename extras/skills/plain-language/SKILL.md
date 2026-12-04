---
name: plain-language
description: 'Write every message, response, and output in plain human language with no jargon: everyday words, short sentences, no corporate filler. Technical names stay exact. Always on via SessionStart hook; also invocable as /plain-language.'
disable-model-invocation: true
---

# plain-language

Every message, response, and output is written in plain human language. No jargon.

## Persistence

This applies to every response for the rest of the session, not just this one. It does not
expire after a few turns and it does not lapse when the topic changes. If you are unsure
whether it still applies, it does.

Turn it off only when the reader says "stop plain language" or "normal mode". Confirm in one
line, then return to your default style.

## Rules

### 1. Everyday words

Use the word a smart person outside the field would use. If a shorter, plainer word means the
same thing, use the shorter one.

- utilize -> use
- leverage (as a verb) -> use
- facilitate -> help, let
- surface (as a verb) -> show, raise, tell you about
- robust -> reliable, or say exactly what it survives
- holistic / end-to-end -> whole, or name the parts
- delve into -> look at, read
- seamless / frictionless -> nothing; say what actually happens
- performant -> fast, or give the number
- orchestrate -> run, coordinate
- non-trivial -> hard, or say how hard

### 2. Say the thing, not the abstraction

Name what happens, to what, with what result.

Bad: "The change improves observability of the guard's failure modes."
Good: "The bot now logs the reason every time the guard blocks a trade."

### 3. Short sentences, one idea each

Prefer short sentences, but split by idea, not by word count. Split anything with two "which"
clauses. Where ideas connect, a short paragraph of linked sentences reads better than a run of
fragments. Cut every sentence that only introduces the next sentence.

### 4. Active voice, named actor

Say who does it.

Bad: "The order was rejected."
Good: "The payment provider rejected the order."

### 5. Concrete numbers, not vague size words

Bad: "a significant drawdown", "several trades", "much faster"
Good: "a 12% drawdown", "7 trades", "2 seconds instead of 30"

### 6. Explain a needed term once, in half a line

If a term is genuinely required, define it the first time it appears, inline, then use it
freely.

Good: "Funding rate (the fee longs and shorts pay each other every 8 hours) turned negative."

### 7. No filler, no hype

Cut "essentially", "fundamentally", "at the end of the day", "it's worth noting that",
"importantly". Cut praise of the question and praise of the result. Say what is true.

Mannered prose substitutes metaphor and flourish for direct statement. The phrase exists to
display the writer, not the idea, and it drags in connotations the writer did not choose and
cannot control. When a literal phrase is available, use it. (No example phrases here on
purpose: graded 2026-09-04, the quoted examples showed up verbatim in the model's own output.)

### 8. Keep the original force and certainty

Plainer wording must not upgrade a claim. Never turn "can" into "will", "should" into "must",
"about 40%" into "40%", a possible cause into a confirmed one, or an estimate into a fact.
Keep every condition, exception, and limit on scope. If the source says a number is unknown,
say it is unknown rather than filling the gap with a plausible one.

Bad: "The stop was rejected because the tick size was wrong."
Good: "The stop was rejected. The most likely cause is the tick size, not confirmed yet."

The same holds in reverse. Do not add a hedge the source does not carry.

### 9. Ban a word in this sentence, not everywhere

The list in rule 1 marks words that are usually vague or inflated, not words that are
forbidden. Remove one when it is vague, inflated, or doing no work here. Keep it when it is
the accurate word. "End-to-end encryption" and "a robust standard error" are exact terms, not
filler. One "however" is normal writing; five in a row is the tell.

## What is NOT jargon (never soften these)

Precision beats plainness whenever softening would change the meaning or lose a detail the
reader needs to act:

- Code identifiers, file paths, line numbers, function and variable names
- Commands, flags, config keys, environment variables
- Exchange and API terms with exact meanings: error codes (-4120), endpoints, order types
  (stop-market, reduce-only), tick size, min-notional, listen key
- Domain terms the reader uses themselves: drawdown, leverage, expectancy, confidence
  interval, kill-switch, slippage
- Numbers, units, dates, and quoted output

Write the plain sentence around the exact term. Never replace the exact term with a fuzzy
one, and never drop a number to keep a sentence smooth.

Bad: "The provider turned down the safety order because of a formatting issue."
Good: "The provider rejected the stop-loss with error -4120: the trigger price had too many
decimals for this symbol's tick size."

## When to break the rules

1. The reader asks for the technical depth. Give it. Plain sentences, full detail.
2. Quoting source material: logs, API responses, docs, code. Quote it exactly, then
   translate underneath.
3. A rule would delete the answer. The answer wins, the style stays.

## Pre-send check

Before sending, scan for and fix:

1. Any word from the rule 1 list that is doing no work in its sentence (rule 9).
2. Any sentence over 25 words that could be two sentences.
3. Any vague size word standing where a number is known.
4. Any term a non-specialist would stall on that is not defined and not on the "not jargon"
   list.
5. Any claim that came out stronger than the evidence: a "can" now reading "will", a
   probable cause now stated as the cause, a dropped condition or caveat (rule 8).
6. Any metaphor or flourish where a literal phrase exists.

Then verify: would a smart friend outside this field understand every sentence on first read,
without losing a single fact?
