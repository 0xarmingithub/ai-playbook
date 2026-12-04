#!/bin/bash
# STEP 9 - Claude Code plugins, MCP servers, helper binaries and workspace trust on the VM.
# Run on the VM AFTER you unpacked the ported ~/.claude (README step 9) and logged in (`claude`, then /login; also
# `codex login --device-auth` and `~/.grok/bin/grok login --device-auth`), and after `gh auth login`.
#   bash 09-claude-config.sh
# Image generation is no longer a local MCP server here (mcp-image removed 2026-11-06): the org's claude.ai image connector replaces it.
# EDIT the lists below to match your PC (`claude plugin marketplace list`, `claude plugin list`, `claude mcp list`).
# Tested on arm64. The x86_64 asset name for rtk is a best guess: check `gh release view -R rtk-ai/rtk` if the download fails.
set -u
export PATH="$HOME/.local/bin:$HOME/.grok/bin:$PATH"
MARKETS=(https://github.com/openai/codex-plugin-cc.git https://github.com/ayghri/i-have-adhd.git https://github.com/mattpocock/skills.git
         https://github.com/anthropics/claude-plugins-official.git https://github.com/anthropics/knowledge-work-plugins.git
         https://github.com/humanlayer/skills.git anthropics/claude-plugins-community QingYunA/answer-me-with-html)
PLUGINS=(codex@openai-codex i-have-adhd@i-have-adhd mattpocock-skills@mattpocock show-me@skills visual-pr@skills
         improve-claude-md@skills answer-me-with-html@answer-me-with-html)
WORKSPACES=("$HOME"/ws/*/)          # folders whose trust prompt must be pre-accepted (a hung prompt blocks a headless server)

echo "== helper binaries (rtk, codebase-memory-mcp) from GitHub releases"
case "$(uname -m)" in aarch64|arm64) RT=aarch64-unknown-linux-gnu; CB=linux-arm64;; x86_64) RT=x86_64-unknown-linux-musl; CB=linux-amd64;; esac
mkdir -p "$HOME/.local/bin" /tmp/bin-dl && cd /tmp/bin-dl
gh release download -R rtk-ai/rtk -p "rtk-$RT.tar.gz" -p checksums.txt --clobber 2>&1 | tail -1
grep " rtk-$RT.tar.gz" checksums.txt | sha256sum -c - && tar -xzf "rtk-$RT.tar.gz" -C "$HOME/.local/bin" && chmod +x "$HOME/.local/bin/rtk"
rm -f checksums.txt
gh release download -R DeusData/codebase-memory-mcp -p "codebase-memory-mcp-$CB.tar.gz" -p checksums.txt --clobber 2>&1 | tail -1
grep " codebase-memory-mcp-$CB.tar.gz" checksums.txt | sha256sum -c - && tar -xzf "codebase-memory-mcp-$CB.tar.gz" -C "$HOME/.local/bin" && chmod +x "$HOME/.local/bin/codebase-memory-mcp"
cd / && rm -rf /tmp/bin-dl
rtk --version; codebase-memory-mcp --version

echo "== npm MCP servers (tree-sitter needs C++20 on Node 24)"
sudo -n env CXXFLAGS="-std=c++20" npm install -g --no-fund --no-audit @arabold/docs-mcp-server 2>&1 | tail -1

echo "== plugin marketplaces and plugins"
for m in "${MARKETS[@]}"; do timeout 120 claude plugin marketplace add "$m" 2>&1 | tail -1; done
for p in "${PLUGINS[@]}"; do timeout 180 claude plugin install "$p" 2>&1 | tail -1; done

echo "== MCP servers (user scope)"
CH=$(ls -d "$HOME"/.cache/ms-playwright/chromium-*/chrome-linux*/chrome 2>/dev/null | head -1)
claude mcp add -s user codebase-memory-mcp -- "$HOME/.local/bin/codebase-memory-mcp" 2>&1 | tail -1
claude mcp add -s user docs-mcp-server -- node /usr/lib/node_modules/@arabold/docs-mcp-server/dist/index.js --telemetry=false 2>&1 | tail -1
# Default: isolated headless browser. Step 13 (11-browser-desktop.sh) replaces this registration with ~/bin/browser-mcp (the one shared desktop Chrome).
claude mcp add -s user chrome-devtools -- node /usr/lib/node_modules/chrome-devtools-mcp/build/src/bin/chrome-devtools-mcp.js \
  --headless --isolated --executablePath="$CH" --chromeArg=--no-sandbox --chromeArg=--disable-setuid-sandbox 2>&1 | tail -1

echo "== pre-accept workspace trust"
cp "$HOME/.claude.json" "$HOME/.claude.json.pre-trust"
for w in "${WORKSPACES[@]}"; do w="${w%/}"
  jq --arg p "$w" '.projects[$p] = ((.projects[$p] // {}) + {hasTrustDialogAccepted:true, hasCompletedProjectOnboarding:true})' "$HOME/.claude.json" > "$HOME/.claude.json.tmp" && mv "$HOME/.claude.json.tmp" "$HOME/.claude.json"
done
chmod 600 "$HOME/.claude.json"
echo "== result"; claude mcp list 2>&1 | grep -E "codebase|docs-mcp|chrome-devtools" | cut -c1-120
