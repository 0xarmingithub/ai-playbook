#!/bin/bash
# STEP 1 - full package upgrade inside the current Ubuntu LTS (no release upgrade).
# Run ON THE VM, detached, because the upgrade may restart tailscaled/sshd and kill your SSH session:
#   ssh VM 'cat > /tmp/upgrade.sh' < 01-upgrade.sh
#   ssh VM 'nohup sudo -n bash /tmp/upgrade.sh > /tmp/upgrade.log 2>&1 < /dev/null & echo started'
#   ssh VM 'tail -4 /tmp/upgrade.log'          # wait for the UPGRADE-DONE line
# Then reboot (see README step 1). NEEDRESTART_MODE=a lets services restart themselves.
# On a 1 GB VM that runs live bots, watch `dmesg | grep -i "out of memory"` during the run.
export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
echo "START $(date -u +%FT%TZ) kernel=$(uname -r)"
apt-get -o DPkg::Lock::Timeout=300 update -qq
apt-get -o DPkg::Lock::Timeout=300 -o Dpkg::Options::=--force-confold -y full-upgrade
apt-get -o DPkg::Lock::Timeout=300 -y autoremove
echo "pending after: $(apt list --upgradable 2>/dev/null | grep -vc '^Listing')"
echo "reboot-required: $([ -f /var/run/reboot-required ] && echo yes || echo no)"
echo "UPGRADE-DONE $(date -u +%FT%TZ)"
