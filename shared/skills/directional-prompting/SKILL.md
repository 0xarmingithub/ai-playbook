---
name: directional-prompting
description: >
  Write or review prompts, rule files, skill descriptions, agent briefs and slash commands so a
  model can act on them: open with the outcome (goal, checkable success, stop condition), then
  state every step as a positive action. Use when authoring or auditing CLAUDE.md, AGENTS.md, a
  SKILL.md, a sub-agent prompt, or any text an LLM will read as instructions. Also use on "write a prompt", "improve this prompt", "audit this system prompt" or "add success criteria".
---

# Directional prompting

Two layers. Use both.

1. **Outcome.** Name the destination before any step: what to produce, how "done" is checked,
   and when to stop.
2. **Direction.** Inside that frame, each sentence names an action that moves toward the
   outcome, led by a verb: trace, build, read, return, ask, run.

An outcome with no direction leaves the model guessing the path. Direction with no outcome
walks a clear path to nowhere.

## The outcome block

```
Goal: <one sentence>
Success means:
  - <checkable element 1>
  - <checkable element 2>
Stop when: <explicit condition>
Constraints: <only true invariants: safety, required fields, hard limits>
```

- One goal. Two goals are two prompts.
- Success is checkable. "Valid JSON matching schema X" beats "high quality". Put it in the first message of the task, so the model works toward it from the start and not from a later correction.
- A stop condition prevents a loop that keeps refining past usefulness.
- Match the detail to the reader. A strong model does best with the outcome block and the true constraints alone. A smaller worker model (Haiku or Sonnet class) also needs the steps in order and the shape of the output.
- An agent brief states a tool budget: the tools the agent may use, and the number of calls after which it stops and reports.
- Reserve ALWAYS, NEVER and MUST for things that truly cannot vary. Decorating ordinary advice
  with them drains the force from the ones that matter.

## Direction rules

1. Lead the sentence with the verb of the right action.
2. Describe the destination, not the failure: "return JSON matching this schema" beats "do not
   return prose".
3. Pair each prohibition with the positive action that makes the mistake impossible.
4. Fill the prompt with the correct path so the wrong one has no foothold.
5. Cut hedges and warnings ("be careful with", "make sure you do not"). Replace each with the
   concrete action.

| Plants the wrong action | Names the right action |
| --- | --- |
| Do not make assumptions. | Read the file before answering. |
| Avoid `any` types. | Type every parameter and return value. |
| Do not write tests that mock everything. | Call the real function and assert on its return value. |
| Do not be verbose. | Answer in one or two sentences. |
| Try not to break existing tests. | Run the suite after each edit and keep it green. |

## Deeper, not bigger (optional, for important briefs)

Before sending a brief for work where quality matters, name the field, then answer four questions and rewrite the brief to include the answers. Keep the goal and the scope; raise the standard only.

1. What would a top professional in this field do that the brief does not ask for?
2. What is the rawest source they would start from, instead of a summary of it?
3. Which specific methods and tools would they use?
4. What, other than the author or the model, would show the result is right?

Drop any suggestion that adds deliverables. Depth is better sources, sharper methods and a real check, not more output.

## Audit pass

Search the draft for: don't, do not, never, avoid, instead of, rather than, not allowed,
shouldn't, "be careful", "watch out", "make sure you don't". Rewrite each hit as its positive
replacement. If none exists, check the cases below, and if none apply, delete the line.

A negation is fine when:

1. It is a hard safety boundary the model must recognise to refuse (pair it with what to do
   instead).
2. It separates two near-identical paths: "use `pytest`, not `unittest`; this project is on
   pytest."
3. The allowed space is too large to list and the forbidden space is small.
4. A positive paraphrase would be vaguer than the plain ban.
5. The prohibition carries a stated reason or a real incident: "Never send a partial PATCH to
   the billing API; it wipes every omitted field." Keep the rule and put its reason beside it.

Then audit the absolute words. For each ALWAYS, NEVER and MUST, ask: is this a true invariant, one
that holds in every case? If a case exists where breaking it is right, rewrite the line as a default
and give the reason.

## Faults to look for

Use this list when you review a prompt. Do not paste it into the prompt you are fixing: a list of
faults plants them (direction rule 4).

- No outcome: steps with no goal and no success check.
- Success left vague ("high quality", "robust").
- No stop condition, so the work loops.
- Two goals in one prompt.
- Stacked negations, or ALWAYS and NEVER on ordinary advice.
- Detail pitched at the wrong reader: a bare outcome for a small model, a long script for a strong one.
- An agent brief with no tool budget.

## Worked example

Before:

```
Review this code. Don't be vague. Never suggest changes you are unsure about. Don't write too much.
```

After:

```
Goal: list the defects in the diff at <path> that would fail in production.
Success means:
  - each finding names a file and a line
  - each finding states how it fails and gives a one-line fix
Stop when: every changed file has been read. Report at most 10 findings, worst first.
Constraints: report only findings you verified in the code.
```

## Final read

Read the finished prompt through. Every sentence should name the destination or a step toward
it. Delete any that does neither.

Apply this when you write: system prompts, rule files, skill bodies and descriptions, tool
descriptions, slash commands, sub-agent prompts, eval rubrics.
