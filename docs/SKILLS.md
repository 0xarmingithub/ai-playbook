# Writing and testing a skill

A skill is a folder with a `SKILL.md`. Its short description is always in context. The body loads only
when the task matches the description, or when you run the skill by name. That makes it the right
home for a procedure that some tasks need and most do not.

## Where they live

| Place | Reaches |
|---|---|
| `~/.claude/skills/<name>/SKILL.md` | Every workspace on this machine |
| `<workspace>/.claude/skills/<name>/SKILL.md` | That workspace |
| `shared/skills/<name>/SKILL.md` in this repo | The canonical copy. Install it byte-identical where it is needed |

Skills with the same name collide, and the winner is not the closest one: a user-level skill beats a
project skill, and a skill beats a command file of the same name in `.claude/commands/`. So a generic
user-level `session-start` silently replaces a workspace's own `session-start`, including its
workspace-specific steps. Before you install a skill at user level, list the names already used in your
workspaces. Where one collides, install the generic skill only into the workspaces that lack that name.

## Anatomy

```yaml
---
name: my-skill
description: What it does, and WHEN to use it, with the phrases a person would type.
disable-model-invocation: true   # optional: only runs when invoked by name
---
```

The body is a procedure: numbered steps, checklists and decision tables. Put long reference
material in a neighbouring file the body points to, so it loads only when needed.

## What makes a good one

- **A sharp description.** The model matches on this text alone. Name the trigger phrases, and
  say what the skill is not for.
- **One domain per skill.** A skill that covers everything fires for everything.
- **Procedure over prose.** A numbered list is followed more reliably than a paragraph.
- **Few skills.** Every installed skill adds its description to every request, and overlapping
  descriptions make it harder to choose the right one. Install what you use.
- **Positive wording.** Write each step as an action. The `directional-prompting` skill shows how.
- **Specifics live beside the skill.** For a skill installed unchanged in several workspaces, put
  the differences in a `PROFILE.md` next to it. Never fork the shared file.
- **A check after every step.** Each step names one objective and a check that shows it worked before
  the next step starts.
- **A failure table.** List known failures and the fix for each; "try again" is not a fix.
- **A gate in the body.** If a rule must hold every time, state it in one line in `SKILL.md` itself,
  even when a reference file repeats it. A reference file loads only if the body sends the reader to
  it, and it may be skipped.
- **One owner per value.** A model name, path, version or id has one owning file or tool. Every
  other file points to it or says how to resolve the value live. A file that copies what its owning
  tool already resolves goes stale in one of the two places.
- **A hand-back guard.** When two skills can pass work to each other, say which one starts and which
  one ends the task, and add one line to each: do not start the other skill again for this task.
  Without it the two bounce.
- **Measured, not felt.** Replay the same real prompts with and without the skill and compare the
  answers blind. Report pass counts over several runs, not a single run, and retire or shorten a skill
  that no longer wins.

## Test that it fires

1. Ask for the task using words from the description.
2. Look for behaviour only the skill produces: a named check, a fixed output shape.
3. Ask for it again in different words. A skill that fires only for your exact phrase has a
   description that is too narrow.
4. If it does not fire, check the folder first, then the description, then restart the session.

## Fixing a skill that fails

1. Replay the failing prompts and write one line on what went wrong in each.
2. Change one thing: the description, one step or one check. Never two at once, or you cannot tell
   which one helped.
3. Replay the same prompts. Keep the change only if more of them pass.
4. Stop after three rounds in a row with no gain. The skill is probably doing two jobs: split it, or
   retire it.

## Writing an agent

An agent is a file in `.claude/agents/` that runs a task in its own context. Treat it like a skill
with a narrower job. `extras/agents/Explore.md` is a small example.

- **One job.** The description says what the agent does and when to hand it work.
- **Scoped tools.** List only the tools the job needs in `tools:`. A read-only agent gets no write tool.
- **A stop condition.** Say what "finished" looks like and what to return (a size, a shape), so the
  agent ends instead of exploring.
- **Model and effort in the frontmatter.** `model:` and `effort:` set the cost where the agent is
  defined, not where it is called. Pick the cheapest pair that passes your checks.

## Third-party skills

Treat a skill from someone else as code that will run with your permissions. Read it before you
install it. See "Vetting before adoption" in `THIRD-PARTY.md`. If you keep a frozen copy in a
repo, record where it came from, which version, whether upstream still ships it, and how to
refresh it, in a provenance table next to it, and keep the licence notice with the copy.
