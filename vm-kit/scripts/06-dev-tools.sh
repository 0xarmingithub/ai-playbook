#!/bin/bash
# STEP 6 - developer tools for a Claude workstation (tested on Ubuntu 24.04, arm64; the code is architecture-neutral).
# Run detached (takes about 6 minutes, downloads about 600 MB incl. browsers):
#   ssh VM 'cat > /tmp/dev-tools.sh' < 06-dev-tools.sh
#   ssh VM 'nohup bash /tmp/dev-tools.sh > /tmp/dev-tools.log 2>&1 < /dev/null &'
#   ssh VM 'grep -E "^(STEP|FAILED|SETUP)" /tmp/dev-tools.log'       # wait for SETUP-DONE
# Installs: build tools, git, gh, Node 24 (NodeSource repo), PHP CLI, ffmpeg, pandoc, ImageMagick, poppler, tesseract, Xvfb,
# fonts, Claude Code (native installer, linked into /usr/local/bin), Codex (npm), Grok (vendor installer), a Python venv ~/venvs/base, Playwright with headless
# chromium + firefox + webkit, chrome-devtools-mcp. Edit the lists below for your own needs.
# Also: bun, pytest, google-genai (system python), Gemini CLI. NOT here: TeX Live, PowerShell 7, Azure CLI, WARP, the Oracle keep-alive
# and the playbook engine are optional items in 12-machine-extras.sh. Not scripted at all: LibreOffice, Docker.
set -o pipefail
export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
ARCH="$(dpkg --print-architecture)"
step(){ echo "STEP $1 $(date -u +%T)"; }
fail(){ echo "FAILED-AT $1"; }

step apt-base
sudo -n apt-get -o DPkg::Lock::Timeout=300 update -qq
sudo -n apt-get -o DPkg::Lock::Timeout=300 install -y -qq build-essential git curl wget jq unzip zip ripgrep tmux htop ncdu inotify-tools rsync \
  python-is-python3 python3-venv python3-pip python3-pytest python3-dev pipx php-cli php-xml php-mbstring php-curl php-zip ffmpeg pandoc imagemagick poppler-utils tesseract-ocr \
  xvfb sqlite3 gnupg ca-certificates apt-transport-https fonts-noto-core fonts-noto-color-emoji fonts-liberation fonts-dejavu-core fonts-freefont-ttf \
  libnss3 libatk-bridge2.0-0 libxkbcommon0 libgbm1 || fail apt-base

step repos
sudo -n install -d -m 0755 /etc/apt/keyrings
curl -fsSL https://deb.nodesource.com/gpgkey/nodesource-repo.gpg.key | sudo -n gpg --dearmor --yes -o /etc/apt/keyrings/nodesource.gpg
echo "deb [arch=$ARCH signed-by=/etc/apt/keyrings/nodesource.gpg] https://deb.nodesource.com/node_24.x nodistro main" | sudo -n tee /etc/apt/sources.list.d/nodesource.list >/dev/null
curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg | sudo -n tee /etc/apt/keyrings/githubcli-archive-keyring.gpg >/dev/null
echo "deb [arch=$ARCH signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" | sudo -n tee /etc/apt/sources.list.d/github-cli.list >/dev/null
sudo -n apt-get -o DPkg::Lock::Timeout=300 update -qq
sudo -n apt-get -o DPkg::Lock::Timeout=300 install -y -qq nodejs gh || fail repos
echo "node $(node -v) npm $(npm -v) gh $(gh --version | head -1)"

step npm-globals
# Claude Code is NOT installed with npm (owner rule: native installer only, no sudo). See step claude-native below.
sudo -n npm install -g --no-fund --no-audit @openai/codex@latest @google/gemini-cli@latest playwright chrome-devtools-mcp@latest 2>&1 | tail -3 || fail npm-globals
echo "codex $(codex --version 2>&1 | head -1) | gemini $(gemini --version 2>&1 | head -1)"

step claude-native
# Anthropic's native installer: puts claude in ~/.local/bin (a link into ~/.local/share/claude/versions) and keeps it
# updated by itself. Runs as the login user, no sudo. Services and non-interactive SSH have no ~/.local/bin on PATH,
# so /usr/local/bin/claude links to it (claude-rc@.service runs /usr/local/bin/claude).
if [ ! -x "$HOME/.local/bin/claude" ]; then curl -fsSL https://claude.ai/install.sh | bash 2>&1 | tail -3 || fail claude-native; fi
sudo -n ln -sfn "$HOME/.local/bin/claude" /usr/local/bin/claude
echo "claude $(/usr/local/bin/claude --version 2>&1 | head -1)"
timeout 30 "$HOME/.local/bin/claude" doctor </dev/null 2>&1 | grep -E 'Running:|Auto-updates:'   # want "Running: native" and "Auto-updates: enabled"

step grok
# Grok's own installer (curl | bash from x.ai, same as the vendor README). Skip this block if you do not want that.
if [ ! -x "$HOME/.grok/bin/grok" ]; then curl -fsSL https://x.ai/cli/install.sh | bash 2>&1 | tail -3; fi
echo "grok $($HOME/.grok/bin/grok --version 2>&1 | head -1)"

step bun-and-system-python
# bun (some workspaces call it), google-genai for system python3 (Debian owns typing_extensions, so ignore the installed copy).
if [ ! -x "$HOME/.bun/bin/bun" ]; then curl -fsSL https://bun.sh/install -o /tmp/bun-install.sh && bash /tmp/bun-install.sh >/dev/null 2>&1; rm -f /tmp/bun-install.sh; fi
sudo -n pip3 install -q --break-system-packages --ignore-installed typing_extensions google-genai 2>&1 | tail -1
# Services start with a minimal PATH: link the per-user CLIs into /usr/local/bin so every service finds them.
sudo -n ln -sf "$HOME/.bun/bin/bun" /usr/local/bin/bun
[ -x "$HOME/.grok/bin/grok" ] && sudo -n ln -sf "$HOME/.grok/bin/grok" /usr/local/bin/grok
echo "bun $(bun --version 2>&1 | head -1) | pytest $(python3 -m pytest --version 2>&1 | head -1)"

step python-venv
python3 -m venv "$HOME/venvs/base"
"$HOME/venvs/base/bin/pip" install -q --upgrade pip wheel
"$HOME/venvs/base/bin/pip" install -q pandas numpy pyarrow scipy statsmodels pytest pyyaml requests websockets aiohttp ccxt websocket-client python-dotenv \
  anthropic openai google-genai pypdf pymupdf fonttools matplotlib joblib tqdm xlrd openpyxl python-docx python-pptx oci-cli py-spy || fail python-venv
echo "venv packages: $("$HOME/venvs/base/bin/pip" list 2>/dev/null | wc -l)"

step playwright-deps
sudo -n env "PATH=$PATH" playwright install-deps chromium firefox webkit 2>&1 | tail -2 || fail playwright-deps
step playwright-browsers
playwright install chromium firefox webkit 2>&1 | tail -4 || fail playwright-browsers
ls "$HOME/.cache/ms-playwright" 2>/dev/null

step path
grep -q '.grok/bin' "$HOME/.profile" || echo 'export PATH="$HOME/.grok/bin:$HOME/.local/bin:$PATH"' >> "$HOME/.profile"
echo "SETUP-DONE $(date -u +%T)"
