#!/bin/bash
# STEP 3a - install Tailscale from Tailscale's own apt repository (no curl|sh).
# Run on the VM:   ssh VM 'bash -s' < 03-tailscale-install.sh
# STEP 3b - join the tailnet (needs YOU to approve in a browser). Run detached and read the URL it prints:
#   ssh VM 'sudo -n tailscale up --hostname=<lowercase-name> --accept-dns=false --timeout=600s' > up.txt 2>&1 &
#   (open the https://login.tailscale.com/a/... link, sign in, approve)
# --accept-dns=false: leaves the VM's resolver alone (important for VMs that run live bots).
# If Tailnet Lock is on: `sudo tailscale lock status` on the new node shows its key; sign from a trusted node with
#   tailscale lock sign nodekey:<key>     (in our case the nodes were signed without extra work).
# Disable node-key expiry for servers in the Tailscale admin console, or the VM drops off the tailnet after 180 days.
set -e
. /etc/os-release
echo "installing for $VERSION_CODENAME on $(uname -m)"
curl -fsSL "https://pkgs.tailscale.com/stable/ubuntu/${VERSION_CODENAME}.noarmor.gpg" | sudo -n tee /usr/share/keyrings/tailscale-archive-keyring.gpg >/dev/null
curl -fsSL "https://pkgs.tailscale.com/stable/ubuntu/${VERSION_CODENAME}.tailscale-keyring.list" | sudo -n tee /etc/apt/sources.list.d/tailscale.list >/dev/null
sudo -n apt-get -o DPkg::Lock::Timeout=180 update -qq
sudo -n env DEBIAN_FRONTEND=noninteractive apt-get -o DPkg::Lock::Timeout=180 install -y -qq tailscale >/dev/null
echo "version: $(tailscale version | head -1)"
echo "enabled: $(systemctl is-enabled tailscaled)  active: $(systemctl is-active tailscaled)"
echo "mem: $(free -m | sed -n 2p)"
