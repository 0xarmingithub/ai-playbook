#!/bin/bash
# STEP 4 - close public SSH on the VM firewall. ONLY run this AFTER you have logged in over the tailnet address
# (ssh <user>@100.x.y.z works from a NEW connection). Run it THROUGH the tailnet address, never the public IP.
#   ssh <user>@<tailnet-ip> 'bash -s' < 04-close-public-ssh.sh
# It aborts without changing anything unless Tailscale's own firewall chain (ts-input) accepts tailscale0,
# because that chain is what keeps SSH reachable over the tailnet once the port-22 rule is gone.
# It removes the port-22 ACCEPT rule from the live iptables and from /etc/iptables/rules.v4 (backup kept next to it).
# Also remove the port-22 rule at the Oracle cloud layer (security list / NSG), see README step 4.
# Recovery if Tailscale ever breaks: Oracle console -> instance -> Console connection (serial). Do not re-open public 22.
set -e
echo "host: $(hostname)"
sudo -n iptables -C INPUT -j ts-input || { echo "ABORT: no ts-input jump in INPUT"; exit 1; }
sudo -n iptables -S ts-input | grep -q -- '-i tailscale0 -j ACCEPT' || { echo "ABORT: ts-input does not accept tailscale0"; exit 1; }
sudo -n cp -a /etc/iptables/rules.v4 "/etc/iptables/rules.v4.bak-$(date +%Y%m%d)"
sudo -n iptables -D INPUT -p tcp -m state --state NEW -m tcp --dport 22 -j ACCEPT
sudo -n sed -i '/--dport 22 -j ACCEPT/d' /etc/iptables/rules.v4
echo "--- INPUT now"; sudo -n iptables -S INPUT
echo "--- rules.v4 port-22 lines left: $(sudo -n grep -c 'dport 22' /etc/iptables/rules.v4 || true)"
echo "--- tailscaled: enabled=$(systemctl is-enabled tailscaled) active=$(systemctl is-active tailscaled)"
