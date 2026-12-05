# Area gotchas (template)

Copy this to `gotchas-<area>.md`, one file per area. Read it before non-trivial work in that area.
Add an entry in the same turn a correction lands or a non-obvious trap is diagnosed.

Rules for entries:

- One entry per trap. The title is a short imperative: "Sequential writes time out", not
  "Performance issue".
- Verified facts only. Delete an entry that turns out to be wrong.
- No dates, ticket numbers or change stories in the entry. Say what is durably true. History goes
  in the changelog.
- No resource ids, internal host names or credentials. Keep the pattern and the fix.
- Link to the working reference for values that change. A value copied into two places goes stale
  in one of them.
- Past about 40 KB, turn this file into an index of headings and move detail into part files.

Where the mechanism is the lesson (why a check passed when it should have failed), flowing prose
under the heading reads better than the four labels. Use the labels for a trap with one crisp
cause and one fix.

---

## <<FILL: Imperative trap title>>

**Symptom:** What you see. The exact error text, or the unexpected behaviour, and where.

**Root cause:** The mechanism, not the symptom.

**Fix:** What to do. Copy-pasteable where possible.

**Verified:** The evidence, and what result would have made the check red. "Tests pass" is not
evidence if the tests could not have failed.

---

## Wait for the ready flag, not for a 200

*Example only. The service, endpoint and numbers are invented. Delete this entry when you copy the file.*

**Symptom:** The deploy script prints "warm-up done", yet the first requests after it still take
eight seconds. The script exited 0.

**Root cause:** The script sends the warm-up requests and checks only that each returned 200. The
service answers 200 from a placeholder page while its cache is still loading, so the check cannot
tell loaded from loading.

**Fix:** Poll the status endpoint until it reports `cache: ready`, stop after 60 seconds, and fail
the script on timeout.

**Verified:** Pointed the new check at a service started with its cache switched off. The old check
passed and the new one failed after 60 seconds. A check that passed in both cases would have proved
nothing.

---

## Suggested sections for a service

- Startup traps: environment variables that must be set, order of loading.
- Auth and token lifetime.
- Writes and consistency.
- Retries and timeouts.
- Dependency pinning.
- Pipeline behaviour.
- Gaps in monitoring.
