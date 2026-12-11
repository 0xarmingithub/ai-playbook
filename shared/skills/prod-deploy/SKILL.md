---
name: prod-deploy
description: >
  Optional template. Production deployment sequence with falsifiable verification: confirm
  context, promote the artifact the lower environment verified, deploy by digest, verify by
  digest. Use when asked to deploy, promote, roll out or release to production. Fill in the
  placeholders for your stack before relying on it.
---

# Production deploy (template)

Stop at the first failed check. Replace every `<placeholder>` with your own values first. If
your stack has no container images, keep the structure and swap the digest steps for your
artifact's immutable identifier (a build id, a commit hash, a content hash).

## 1. Confirm context

Print the account, tenant and project you are about to act on, with a command, and compare it
with `<production account>`. Shared context is process state: another session can move it, so
read it again right before each mutating call.

## 2. Confirm the lower environment verified this exact artifact

- [ ] The test suite passed there. Cite what the run printed, not a remembered count.
- [ ] The same artifact, by digest or content hash, is deployed there. A rebuild of the same
      commit is a different artifact.
- [ ] It can exercise the same features as production.

## 3. State what is changing, then get consent

Component, artifact id, the change, your assumptions, the risks. If you cannot name the exact
artifact, stop.

Run the tool's preview first. Stop if it shows a destroy or replace you did not plan. If the
change could cut your own access (firewall, allow-list, auth rule), write the rollback command
and a recovery path that does not use that channel before you apply.

Consent for a production or irreversible command names that exact command and comes after the
risks and the conditional rollback are shown. It covers one item and one attempt. A retry or the
next item needs a fresh yes. An earlier "go ahead" does not count.

## 4. Record the ownership baseline

Anything unaccounted for in the tree or on the branch belongs to another session. State what
you found and ask.

Write the result file before the first mutating command, and commit the code before you upload
it. More in `record-keeping.md` in this folder.

## 5. Deploy through the path of record

Use the release definition that owns production. A build definition should not be able to
reach production; a manual command is break-glass only, and that change goes back into the
release definition in the same session.

Never reference a container image by a mutable tag. An unchanged tag creates no new revision,
so the command succeeds and ships nothing. Use `<registry>/<repo>@sha256:<digest>`.

Where two pipelines write the same resource, serialise them. They silently revert each other.

In templates and pipelines, make the digest a required parameter. A digest-or-tag default
deploys by tag.

Ship only an artifact built in this attempt: delete the old archive first, and stop if that
fails. Check that committing a pipeline change cannot itself trigger the live action.

Retry only a wrapped check-then-create, never a bare create. After an ambiguous error, read the
real state. If a check fails, never swap a value you chose (region, size, version): ask.

Cut over one unit at a time: switch the old side off and verify it before the new side goes on.
Never run both live. Reverse the order on rollback.

After a failed deploy, never create resources by hand or weaken a security control to pass.

## 6. Verify, and name the red case first

Write down what result would mean the deploy failed, and confirm that result was reachable.

- [ ] The digest on the live resource equals the promoted digest. Not the tag.
- [ ] A new revision or instance exists, created inside the deploy window.
- [ ] It reached a healthy state. Poll: rollouts are asynchronous and tens of seconds is normal.
      Name the platform's warm-up window first and wait it out. An early error inside it is
      unknown, not red.
- [ ] A request through the front door exercises the change.

A health endpoint returning success proves the previous instance is alive. A version string the
service reports is usually tracked apart from the artifact. A green pipeline result is not
evidence either: read the live resource.

## 6b. Security smoke check (apps an agent wrote)

Run each check against the live or staging app and cite what it printed. Each is a check that can fail.

- [ ] Row access: sign in as user A, request a record owned by user B by id. It must be refused.
- [ ] Account enumeration: submit login and password reset for a known and an unknown email. The replies must be identical.
- [ ] Keys in the page: search the served HTML, scripts and network calls for API keys and tokens. None may be present.
- [ ] Rate limits: repeat a costly or sensitive request (login, AI call, email send) past the limit. It must be throttled.
- [ ] Error pages: trigger a server error. The response must show no stack trace, query or table name.
- [ ] Run the built-in `/security-review` on the diff and read every finding.

## 7. Close out

- [ ] Switch context back to the default environment and confirm it.
- [ ] Changelog entry cites the evidence, including the promoted digest.
- [ ] The current-state reference holds durable facts only (names, routes), never a mutable tag.
- [ ] Any non-obvious fact is recorded in the notes file.
- [ ] Irreversible cleanup is offered only after its preconditions are written down and checked.
      Close the rollback window on evidence you accept.

## Rolling back

There is no rollback button: rolling back means promoting an earlier artifact. Find the last
known-good artifact, run the release definition pinned to it, verify from the child run's own
timeline. Do not rebuild from a source tree that has moved on.
