#!/bin/bash
# STEP 9 - Claude Code settings on the VM: optional helper tools, plugins, MCP servers, and workspace trust.
# Run on the VM AFTER you logged in (`claude`, then /login) and, if you use plugins from GitHub, `gh auth login`.
#   bash 09-claude-config.sh                    # only pre-accepts workspace trust (the part every VM needs)
#   WITH_HELPERS=1 bash 09-claude-config.sh     # also installs the optional helper tools below
# Everything optional is OFF by default. Read docs/THIRD-PARTY.md in this repository before you turn any of it on,
# and edit the lists below to the plugins and servers YOU chose. Examples are commented out.
# Tested on arm64. The x86_64 asset names were checked against the release lists (2026-12-04) but not run.
set -u
export PATH="$HOME/.local/bin:$HOME/.grok/bin:$PATH"
MARKETS=()      # e.g. MARKETS=(https://github.com/<owner>/<marketplace-repo>.git)
PLUGINS=()      # e.g. PLUGINS=(<plugin>@<marketplace>)
WORKSPACES=("$HOME"/ws/*/)          # folders whose trust prompt must be pre-accepted (a hung prompt blocks a headless server)

if [ "${WITH_HELPERS:-0}" = 1 ]; then
  echo "== optional helper tools (rtk, codebase-memory-mcp) from GitHub releases, checksum verified"
  case "$(uname -m)" in aarch64|arm64) RT=aarch64-unknown-linux-gnu; CB=linux-arm64;; x86_64) RT=x86_64-unknown-linux-musl; CB=linux-amd64;; *) echo "unsupported CPU"; exit 1;; esac
  mkdir -p "$HOME/.local/bin" /tmp/bin-dl && cd /tmp/bin-dl
  dl() { curl -fsSL -o "$2" "https://github.com/$1/releases/latest/download/$2"; }
  dl rtk-ai/rtk "rtk-$RT.tar.gz" && dl rtk-ai/rtk checksums.txt \
    && grep " rtk-$RT.tar.gz" checksums.txt | sha256sum -c - && tar -xzf "rtk-$RT.tar.gz" rtk && install -m 755 rtk "$HOME/.local/bin/rtk"
  rm -f checksums.txt
  dl DeusData/codebase-memory-mcp "codebase-memory-mcp-$CB.tar.gz" && dl DeusData/codebase-memory-mcp checksums.txt \
    && grep " codebase-memory-mcp-$CB.tar.gz" checksums.txt | sha256sum -c - && tar -xzf "codebase-memory-mcp-$CB.tar.gz" codebase-memory-mcp && install -m 755 codebase-memory-mcp "$HOME/.local/bin/codebase-memory-mcp"
  cd / && rm -rf /tmp/bin-dl
  rtk --version; codebase-memory-mcp --version
  claude mcp add -s user codebase-memory-mcp -- "$HOME/.local/bin/codebase-memory-mcp" 2>&1 | tail -1
fi

if [ "${#MARKETS[@]}" -gt 0 ]; then
  echo "== plugin marketplaces and plugins"
  for m in "${MARKETS[@]}"; do timeout 120 claude plugin marketplace add "$m" 2>&1 | tail -1; done
  for p in "${PLUGINS[@]}"; do timeout 180 claude plugin install "$p" 2>&1 | tail -1; done
fi

echo "== pre-accept workspace trust"
[ -f "$HOME/.claude.json" ] || echo '{}' > "$HOME/.claude.json"
cp "$HOME/.claude.json" "$HOME/.claude.json.pre-trust"
for w in "${WORKSPACES[@]}"; do w="${w%/}"; [ -d "$w" ] || continue
  jq --arg p "$w" '.projects[$p] = ((.projects[$p] // {}) + {hasTrustDialogAccepted:true, hasCompletedProjectOnboarding:true})' "$HOME/.claude.json" > "$HOME/.claude.json.tmp" && mv "$HOME/.claude.json.tmp" "$HOME/.claude.json" && echo "trusted: $w"
done
chmod 600 "$HOME/.claude.json"
echo "== default permission mode: auto"
# Every server and session in this kit runs in auto mode: sessions in different modes cannot message each other, and the
# phone and web pickers have no Bypass option. Auto mode accepts commands from your phone without prompts, so keep the VM private.
mkdir -p "$HOME/.claude"; [ -f "$HOME/.claude/settings.json" ] || echo '{}' > "$HOME/.claude/settings.json"
jq '.permissions.defaultMode = "auto"' "$HOME/.claude/settings.json" > "$HOME/.claude/settings.json.tmp" && mv "$HOME/.claude/settings.json.tmp" "$HOME/.claude/settings.json"
echo "== result"; claude mcp list 2>&1 | head -5 | cut -c1-120
