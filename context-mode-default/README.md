# playbook-context-mode

Turns on [context-mode](https://github.com/mksglu/context-mode) for Claude Code, pinned to one reviewed version,
and adds a guard that its shell tools would otherwise skip.

context-mode keeps large tool output (logs, test runs, big files) out of the conversation: the output goes into a
local index and the model searches it. It is a third-party plugin under the Elastic License 2.0, and this
repository holds no copy of it. The marketplace entry `context-mode` points at the upstream repository and is pinned
to tag `v2.2.11` and to one commit. Read the licence and scan the source yourself before you turn it on for others.

## What is in this folder

| Part | What it does |
|---|---|
| `.claude-plugin/plugin.json` | Declares `context-mode` (same marketplace) as a dependency |
| `hooks/hooks.json` | Runs the guard before `ctx_execute` and `ctx_batch` |
| `hooks/ctx_shell_guard.py` | The guard. Tests: `python3 -I hooks/test_ctx_shell_guard.py` |

## Why a guard

`ctx_execute` and `ctx_batch` run shell commands outside the Bash tool. A hook whose matcher is `Bash` never sees
them. The guard reads your user, project and local `settings.json`, replays every `PreToolUse` hook whose matcher
matches `Bash` with the code as a Bash command, and blocks the call if one exits 2 or answers `deny`. It fails closed:
unreadable input or settings, or a hook that cannot run, block the call. With no Bash hooks it allows everything.

Time limits: each replayed hook may run `CTX_SHELL_GUARD_HOOK_TIMEOUT` seconds (default 20; the hook's own
`timeout` is ignored, because short ones fail when several sessions start together), and the whole guard run may take
`CTX_SHELL_GUARD_TOTAL_TIMEOUT` seconds (default 100, below the 120 in `hooks/hooks.json`). A hook or run that
exceeds its limit blocks the call. Set the variables in `env` of your settings to change them.

Not covered: managed (organisation) settings hooks, hooks shipped by other plugins, and Bash permission rules
(context-mode applies `permissions.deny` itself). Add a guard of your own for those.

## Turn it on

Put both lines in `enabledPlugins` (user settings, a project's `.claude/settings.json`, or managed settings), next to
the `ai-playbook` marketplace:

```json
{
  "enabledPlugins": {
    "context-mode@ai-playbook": true,
    "playbook-context-mode@ai-playbook": true
  }
}
```

- The plugins install in the background. The first one or two sessions after you enable them can start without
  the tools; the next one has them. Check with `claude plugin list`.
- Headless and remote-control sessions skip the folder-trust prompt. For a project-scope entry they load the plugin
  only after `claude plugin install --scope project context-mode@ai-playbook` ran for that folder.
- Its index lives in your Claude data folder, not in the project. Set `CONTEXT_MODE_DATA_DIR` to move it.

## Turn it off

Set `"context-mode@ai-playbook": false` in a project or user settings file. That also disables
`playbook-context-mode` (it depends on context-mode), so the guard goes with it. Do not disable only
`playbook-context-mode`: context-mode would then run without the guard. A managed (organisation) enable cannot be
overridden below the managed level, so keep an organisation-wide switch for a team decision.

## Change the pinned version

1. Read the upstream release notes and scan the new tag.
2. In `.claude-plugin/marketplace.json`, change `ref`, `sha` and `version` of the `context-mode` entry together
   (`git ls-remote --tags https://github.com/mksglu/context-mode.git` shows the commit).
3. Re-run the guard tests and start a fresh project to confirm the tools load.

Because the entry has an exact `sha`, an upstream change to the tag or to the default branch changes nothing here.
