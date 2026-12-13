# playbook-context-mode

A guard for [context-mode](https://github.com/mksglu/context-mode) on Claude Code: it covers the shell tools
that context-mode adds and that a normal `Bash` hook would skip.

context-mode keeps large tool output (logs, test runs, big files) out of the conversation: the output goes into a
local index and the model searches it. It is a third-party plugin under the Elastic License 2.0. This repository
holds no copy of it and no version pin: install it from its own source, and keep your pin and settings in your own
private marketplace or settings. Read the licence and scan the source yourself before you turn it on for others.

## What is in this folder

| Part | What it does |
|---|---|
| `.claude-plugin/plugin.json` | Plugin manifest. No dependency is declared: enable context-mode yourself |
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

1. Install context-mode from its own source, or from a marketplace of your own that pins it by commit.
2. Enable the guard next to it, in `enabledPlugins` (user settings, a project's `.claude/settings.json`, or managed
   settings):

```json
{
  "enabledPlugins": {
    "context-mode@<your-marketplace>": true,
    "playbook-context-mode@ai-playbook": true
  }
}
```

- The plugins install in the background. The first one or two sessions after you enable them can start without
  the tools; the next one has them. Check with `claude plugin list`.
- Headless and remote-control sessions skip the folder-trust prompt. For a project-scope entry they load the plugin
  only after `claude plugin install --scope project <plugin>@<marketplace>` ran for that folder.
- Its index lives in your Claude data folder, not in the project. Set `CONTEXT_MODE_DATA_DIR` to move it.

## Turn it off

Set both ids to `false`. Do not disable only the guard: context-mode would then run without it. A managed
(organisation) enable cannot be overridden below the managed level.

## Moving context-mode to a new version

That is done where you keep the pin (your own marketplace), not here. Read the release notes, scan the new tag, change
`ref`, `sha` and `version` of the entry together, and start a fresh project to confirm the tools load. With an exact
`sha`, an upstream change to the tag or to the default branch changes nothing.
