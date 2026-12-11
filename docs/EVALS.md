# Evaluating agents and releasing them

Tests prove code. An agent is code plus a model plus tools, and it can pass every code test and still do the wrong thing. This page is the minimum for proving an agent works before it acts for real.

## What to score

- **Outcome, not the last message.** A booking agent that says "booked" has proven nothing; check that the reservation exists in the system it was meant to change. Grade the end state of the environment.
- **The path when the path matters.** Read the transcript (every tool call and result) for tasks where a wrong route is costly: a forbidden tool, a skipped confirmation, a wrong account.
- **Allow a better answer.** A grader that only accepts one phrasing marks a smarter solution as a failure. Grade what must be true, not how it is worded.

## Pick graders in this order

| Grader | Use for | Limit |
|---|---|---|
| Code (string or regex match, tests, lint, state check, tool-call check) | Anything with a checkable result | Brittle against valid variation |
| Model (rubric, pass or fail per criterion) | Tone, completeness, instruction following | Needs calibration against human grades |
| Human (spot check, sampled) | Calibrating the model grader, new failure types | Slow, costly |

## Build the set

1. Start with 20 to 50 tasks taken from real failures and real requests. Do not invent them first.
2. Write each task so two people would agree on pass or fail. Add a control task the agent must refuse or leave alone.
3. Run each task several times (trials). Report the pass rate, not one run.
4. Read the transcripts of failures before changing the prompt. Decide whether the task, the grader or the agent was wrong.
5. Keep the set. Re-run it after every model, prompt or tool change.

## Release gate

Before an agent acts for real:

- [ ] Written acceptance criteria exist, each one a check that can fail.
- [ ] The eval set passes at the stated rate, with the run output cited.
- [ ] The agent ran in shadow mode (it proposed, a human or the old process acted) for a stated period, and the differences were reviewed.
- [ ] A go or no-go is recorded with the evidence, the name of the person who decided, and the rollback.
- [ ] The agent's permissions are the least that do the job.

## Sources

Anthropic, "Demystifying evals for AI agents"; Anthropic, "How Anthropic's engineers turn ideas into AI agents".
