---
name: branch-hygiene
description: >
  Before opening a pull request or handing a session back: check that mirrored copies changed
  together, and remove scratch files from the repository. Use before a PR, before hand-back, or
  when a tmp_ or scratch file may be left in the tree.
---

# Branch hygiene

## Mirrored copies change together or not at all

Where the same logic exists twice, the diff shows only the copy you opened, so a one-sided
change is silent until something downstream breaks. Common pairs: a shell script and its
PowerShell twin, two host trees for one service, a rule enforced at two scopes, a script and
the diagnostic that inspects it, a project or manifest file and the files it lists, and any
file kept byte-identical in two repositories.

Keep the list of known pairs in the workspace rule file (add a pair the first time it is
named). Put a one-line pointer to the twin inside both copies, so the one you open names the
other. Before the pull request (without git, check each known pair by hand):

```powershell
git diff --name-only <default-branch>...HEAD
```

Confirm each known pair appears on both sides, or on neither. A sweep carries the same duty: an
encoding, version or security sweep that covered the scripts but not the documents shipped
beside them has not been run on the change.

## Scratch files

Write scratch scripts, dumps and captures outside the repository. Anything inside the tree can
be committed, picked up by a recursive publish pattern, or shipped. If one lands inside, name
it `tmp_<purpose>` and delete it before hand-back. Detect strays by prefix, never by extension:

```powershell
Get-ChildItem <repo> -File -Force | Where-Object { $_.Name -match '^(tmp|scratch|out|dbg)[-_.]' }
Get-ChildItem <repo> -File -Force | Where-Object Length -eq 0
```

The second line catches residue named after a real artifact, such as a truncated download.
Report what you find. Delete only what you created this session.

## Version numbers and pull request text

Two branches can each bump the same version number and still merge cleanly. Before you pick a
version number, list the highest value on every open branch.

Before you submit, grep the drafted title and body for `#\d+`. On some hosts a bare `#` and a
number links an unrelated item. Refer to another pull request by its URL, and number steps with
a list. Pass a long body as a file (`gh pr create --body-file <file>`), so the shell does not
parse its quotes and backticks.

## First push to a new host

Some hosts reject commits by author email. Before the first push, check which email the existing
commits there use (`git log --format=%ae -5`) and compare it with `git config user.email`. Fix
the author on unpushed commits first.

## Branch folders

Keep the folder that holds your clones for clones only. Make any other checkout with
`git worktree add <path> -b <branch>` in a sibling folder. When the PR completes, remove it with
`git worktree remove <path>`, then `git branch -d <branch>`, `git worktree prune` and
`git remote prune origin`. Never delete a worktree folder by hand before git has
unregistered it. If `worktree remove` refuses, the tree holds uncommitted work: report it, do
not force it.

In a cloud-synced folder, `worktree remove` can fail after git has already unregistered the
tree. Run `git worktree list` to confirm it is gone, and check that the folder holds no
uncommitted work. Then delete the folder and run `git worktree prune`.
