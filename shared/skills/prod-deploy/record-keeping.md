# Record keeping for a production deploy

Detail for step 4 of `SKILL.md`. Two gates stay in `SKILL.md` itself: write the result file
before the first mutating command, and commit the code before you upload it.

## Before the first mutating command

- Create a result file for this deploy. Fill it in as you go, not at the end.
- Start an append-only command log. Record each mutating command and what it returned. Never
  edit or reorder earlier lines.
- Fill in a proof table: one row per claim the deploy depends on (tests passed, artifact id,
  lower environment verified it), each with the evidence you saw. Treat a full table as the
  entry condition. If a row is empty, do not deploy.
- Add a review step: read the proof table and the preview once more before you start.
- The code is committed before it is uploaded. The artifact must trace to a commit.
- The lower environment must be able to exercise the same features as production. A feature it
  cannot run was not verified there.

## During the deploy

- On a retry, read an existing secret. Never generate a new one: the first attempt may already
  have used the old value.
- When you start a copy of a live system, disable its schedulers and webhooks first. A copy
  that fires them acts on real data.
- When several components change, write the deploy order down before you start and follow it.
  For cutover order, see step 5 of `SKILL.md`.

## After the deploy

- Finish the result file with the evidence from step 6.
- A break-glass change goes back into the template or release definition in the same session.
