#!/bin/bash
# STEP 6 - developer tools for a Claude workstation (tested on Ubuntu 24.04, arm64; the code is architecture-neutral).
# Run detached (the lean set takes about 3 minutes; WITH_EXTRAS=1 adds about 7 minutes and 600 MB):
#   scp scripts/06-dev-tools.sh <vm>:/tmp/dev-tools.sh
#   ssh <vm> 'nohup bash /tmp/dev-tools.sh > /tmp/dev-tools.log 2>&1 < /dev/null &'          # lean set
#   ssh <vm> 'WITH_EXTRAS=1 nohup bash /tmp/dev-tools.sh > /tmp/dev-tools.log 2>&1 < /dev/null &'   # plus the extras
#   ssh <vm> 'grep -E "^(STEP|FAILED|SETUP)" /tmp/dev-tools.log'                               # wait for SETUP-DONE
# Lean set: build tools, git, gh, Node 24 (NodeSource repo), Python venv ~/venvs/base with a few common libraries,
# Claude Code (native installer, linked into /usr/local/bin).
# WITH_EXTRAS=1 adds: PHP CLI, ffmpeg, pandoc, ImageMagick, OCR, Playwright with headless chromium, chrome-devtools-mcp,
# bun, and other vendors' command-line tools (Codex, Gemini CLI). Edit the lists to your own needs.
set -o pipefail
export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
ARCH="$(dpkg --print-architecture)"
step(){ echo "STEP $1 $(date -u +%T)"; }
fail(){ echo "FAILED-AT $1"; }

step apt-base
sudo -n apt-get -o DPkg::Lock::Timeout=300 update -qq
sudo -n apt-get -o DPkg::Lock::Timeout=300 install -y -qq build-essential git curl wget jq unzip zip ripgrep tmux htop ncdu inotify-tools rsync \
  python-is-python3 python3-venv python3-pip python3-pytest python3-dev pipx sqlite3 gnupg ca-certificates apt-transport-https || fail apt-base

step repos
sudo -n install -d -m 0755 /etc/apt/keyrings
curl -fsSL https://deb.nodesource.com/gpgkey/nodesource-repo.gpg.key | sudo -n gpg --dearmor --yes -o /etc/apt/keyrings/nodesource.gpg
echo "deb [arch=$ARCH signed-by=/etc/apt/keyrings/nodesource.gpg] https://deb.nodesource.com/node_24.x nodistro main" | sudo -n tee /etc/apt/sources.list.d/nodesource.list >/dev/null
curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg | sudo -n tee /etc/apt/keyrings/githubcli-archive-keyring.gpg >/dev/null
echo "deb [arch=$ARCH signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" | sudo -n tee /etc/apt/sources.list.d/github-cli.list >/dev/null
sudo -n apt-get -o DPkg::Lock::Timeout=300 update -qq
sudo -n apt-get -o DPkg::Lock::Timeout=300 install -y -qq nodejs gh || fail repos
echo "node $(node -v) npm $(npm -v) gh $(gh --version | head -1)"

step claude-native
# Anthropic's native installer: puts claude in ~/.local/bin (a link into ~/.local/share/claude/versions) and keeps it
# updated by itself. Runs as the login user, no sudo (never install it with npm). Services and non-interactive SSH have no
# ~/.local/bin on PATH, so /usr/local/bin/claude links to it (claude-rc@.service runs /usr/local/bin/claude).
if [ ! -x "$HOME/.local/bin/claude" ]; then curl -fsSL https://claude.ai/install.sh | bash 2>&1 | tail -3 || fail claude-native; fi
sudo -n ln -sfn "$HOME/.local/bin/claude" /usr/local/bin/claude
echo "claude $(/usr/local/bin/claude --version 2>&1 | head -1)"
timeout 30 "$HOME/.local/bin/claude" doctor </dev/null 2>&1 | grep -E 'Running:|Auto-updates:'   # want "Running: native" and "Auto-updates: enabled"

step python-venv
python3 -m venv "$HOME/venvs/base"
"$HOME/venvs/base/bin/pip" install -q --upgrade pip wheel
"$HOME/venvs/base/bin/pip" install -q pandas numpy pytest pyyaml requests python-dotenv pypdf matplotlib openpyxl python-docx || fail python-venv
echo "venv packages: $("$HOME/venvs/base/bin/pip" list 2>/dev/null | wc -l)"

if [ "${WITH_EXTRAS:-0}" = 1 ]; then
  step extras-apt
  sudo -n apt-get -o DPkg::Lock::Timeout=300 install -y -qq php-cli php-xml php-mbstring php-curl php-zip ffmpeg pandoc imagemagick poppler-utils tesseract-ocr \
    xvfb fonts-noto-core fonts-noto-color-emoji fonts-liberation fonts-dejavu-core fonts-freefont-ttf libnss3 libatk-bridge2.0-0 libxkbcommon0 libgbm1 || fail extras-apt
  step extras-npm
  sudo -n npm install -g --no-fund --no-audit @openai/codex@latest @google/gemini-cli@latest playwright chrome-devtools-mcp@latest 2>&1 | tail -3 || fail extras-npm
  step extras-bun
  if [ ! -x "$HOME/.bun/bin/bun" ]; then curl -fsSL https://bun.sh/install -o /tmp/bun-install.sh && bash /tmp/bun-install.sh >/dev/null 2>&1; rm -f /tmp/bun-install.sh; fi
  # Services start with a minimal PATH: link the per-user CLIs into /usr/local/bin so every service finds them.
  [ -x "$HOME/.bun/bin/bun" ] && sudo -n ln -sf "$HOME/.bun/bin/bun" /usr/local/bin/bun
  step playwright
  sudo -n env "PATH=$PATH" playwright install-deps chromium 2>&1 | tail -2 || fail playwright-deps
  playwright install chromium 2>&1 | tail -4 || fail playwright-browsers
  ls "$HOME/.cache/ms-playwright" 2>/dev/null
fi

step path
grep -q '.local/bin' "$HOME/.profile" || echo 'export PATH="$HOME/.local/bin:$PATH"' >> "$HOME/.profile"
echo "SETUP-DONE $(date -u +%T)"
