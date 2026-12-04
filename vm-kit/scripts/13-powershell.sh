#!/bin/bash
# STEP 13 - PowerShell 7 (`pwsh`), which the playbook engine (tools/playbook.ps1) needs on Linux.
# From the GitHub release tarball (Microsoft's apt repository has no arm64 package), checksum-checked, linked as /usr/local/bin/pwsh.
#   bash 13-powershell.sh                  (about 1 minute)
set -e
case "$(dpkg --print-architecture)" in arm64) PA=arm64;; amd64) PA=x64;; *) echo "unsupported CPU"; exit 1;; esac
TAG=$(curl -fsSL https://api.github.com/repos/PowerShell/PowerShell/releases/latest | jq -r .tag_name)
V=${TAG#v}; F="powershell-$V-linux-$PA.tar.gz"; D=/tmp/pwsh-dl
[ -n "$V" ] && [ "$V" != null ] || { echo "FAILED: release lookup"; exit 1; }
if [ "$(/usr/local/bin/pwsh -NoProfile -Command '$PSVersionTable.PSVersion.ToString()' 2>/dev/null)" = "$V" ]; then echo "pwsh $V already installed"; exit 0; fi
rm -rf "$D"; mkdir -p "$D"
curl -fsSL -o "$D/$F" "https://github.com/PowerShell/PowerShell/releases/download/$TAG/$F"
curl -fsSL "https://github.com/PowerShell/PowerShell/releases/download/$TAG/hashes.sha256" | iconv -f UTF-16 -t UTF-8 | tr -d '\r' > "$D/hashes"
WANT=$(awk -v f="*$F" '$2 == f {print tolower($1)}' "$D/hashes"); GOT=$(sha256sum "$D/$F" | awk '{print $1}')
[ -n "$WANT" ] && [ "$WANT" = "$GOT" ] || { echo "FAILED: checksum (want '$WANT', got '$GOT')"; exit 1; }
sudo -n rm -rf /opt/microsoft/powershell/7 && sudo -n mkdir -p /opt/microsoft/powershell/7
sudo -n tar -xzf "$D/$F" -C /opt/microsoft/powershell/7 && sudo -n chmod +x /opt/microsoft/powershell/7/pwsh
sudo -n ln -sfn /opt/microsoft/powershell/7/pwsh /usr/local/bin/pwsh
rm -rf "$D"
echo "pwsh $(/usr/local/bin/pwsh -NoProfile -Command '$PSVersionTable.PSVersion.ToString()' 2>&1 | head -1)"
