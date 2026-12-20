---
name: first-principles
description: >
  Take a hard, new or stuck problem apart before solving it: write down every belief, mark each as
  checked or inherited, find where each limit comes from, rebuild from the checked parts, then run
  the five-step order (question, delete, simplify, speed up, automate). Use when a decision is big,
  a usual answer looks too expensive, everyone "just does it this way", or a fix keeps failing. Say
  "first principles", "why is it done this way", "challenge this requirement" or "what are we
  assuming". Skip it for small, familiar problems where copying what works is faster.
---

# First principles

Method summarised from a public thread of Elon Musk's interview remarks (source row in
`docs/THIRD-PARTY.md`). The wording here is ours.

Copying is fast and usually fine. It fails on hard, new or stuck problems because the old
answer carries every assumption that went into it, the wrong ones too. This skill replaces
the copy with an answer built from what you checked.

## When to use it

- Use: the problem is big, new or stuck; the usual answer is expensive; everyone in the field
  agrees on something nobody has checked lately.
- Skip: small familiar problems. The method costs real effort, so spend it where the copied
  answer hides the most assumptions.

## Pass 1: one page (about 10 minutes)

1. Write the problem in one sentence at the top. Write the goal as the result you want, not
   the tool you expect to use (people want the hole, not the drill).
2. List what you believe about it, one belief per line.
3. Mark each line `checked` (you measured it, it is a law of the system, or a primary source
   says so) or `inherited` ("it has always been this way", "everyone says so", a usual price).
4. For each limit, name where it comes from. A real limit (physics, law, a hard contract) you
   design around. An inherited limit (a supplier habit, a usual price, a past decision) can move.
5. Price or test the parts on their own: what is the thing made of, and what do those parts
   cost or do? A price is not a law. When it sits far above the cost of its parts, the gap
   holds hidden assumptions: look there first.
6. Rebuild the answer from the `checked` lines only. Write down at least one option nobody
   in the field is using.
7. Test the new answer small before committing to it.

Only `checked` lines may limit you. Output: the page, with each line marked.

## Pass 2: the five-step order, applied to whatever you build

Run in this order. Going backwards wastes the work.

1. **Make the requirements less dumb.** Question every requirement and name the person who set
   it, not a department. If nobody can name them, treat it as unchecked.
2. **Delete any part or process you can.** If you do not have to add back about 10% of what
   you deleted, you did not delete enough.
3. **Simplify or optimise**, only what survived deleting.
4. **Speed up the cycle time** of what survived.
5. **Automate last.** Never automate, speed up or polish a step before you asked whether it
   should exist.

## Five questions that find an assumption

- What am I sure is true? ("Everyone says so" is an assumption.)
- What is this made of? Price or test each part.
- Who set this requirement? If nobody can be named, question it.
- What happens if I delete this? If nothing breaks, it was never needed.
- What would I build if nobody had built it before?

## Guardrails

- A `checked` line needs evidence you can point at, not memory. Say which evidence.
- Do not delete a safeguard (security, payment guard, rollback, backup) because its owner is
  unknown or it is old. Chesterton's fence applies: find out why it exists first, and
  "nothing broke in a test" is not proof for a rare failure path.
- A dependence on a published source or an interview quote is an inherited belief until you
  check it. The worked examples in the source (battery cost, rocket materials) are reported
  claims, not facts to rely on.
- Overlaps: `grill-me` interrogates a plan, `double-critique` rewrites a deliverable twice.
  This skill comes before both: it decides what the plan should rest on.

## Done when

The page exists with every belief marked, each limit has a named source, the rebuilt answer
uses only `checked` lines, and the five-step order was run once on the result.
