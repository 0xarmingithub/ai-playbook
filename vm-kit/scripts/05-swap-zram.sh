#!/bin/bash
# STEP 5 - swapfile on disk plus zram (compressed swap in RAM), and earlyoom. For the big VM only.
# Defaults suit a 12 GB machine: 8 GB swapfile (priority 10) and zram = 33% of RAM (priority 100, zstd).
# Swap is a safety net, not extra RAM: zram gives roughly 2x to 3x for Python/Node data at some CPU cost.
# Do NOT use zram on the 1 GB micro shapes (1/8 OCPU baseline, compression would slow them).
#   ssh VM 'SWAP_GB=8 ZRAM_PERCENT=33 bash -s' < 05-swap-zram.sh
set -e
export DEBIAN_FRONTEND=noninteractive
SWAP_GB="${SWAP_GB:-8}"; ZRAM_PERCENT="${ZRAM_PERCENT:-33}"
if ! swapon --show | grep -q '^/swapfile'; then
  sudo -n fallocate -l "${SWAP_GB}G" /swapfile
  sudo -n chmod 600 /swapfile
  sudo -n mkswap /swapfile >/dev/null
  grep -q '^/swapfile' /etc/fstab || echo '/swapfile none swap sw,pri=10 0 0' | sudo -n tee -a /etc/fstab >/dev/null
  sudo -n swapon -p 10 /swapfile
fi
sudo -n apt-get -o DPkg::Lock::Timeout=120 install -y -qq zram-tools >/dev/null
sudo -n tee /etc/default/zramswap >/dev/null <<EOF
ALGO=zstd
PERCENT=${ZRAM_PERCENT}
PRIORITY=100
EOF
printf 'vm.swappiness=100\nvm.page-cluster=0\n' | sudo -n tee /etc/sysctl.d/99-zram.conf >/dev/null
sudo -n sysctl -q -p /etc/sysctl.d/99-zram.conf
sudo -n systemctl restart zramswap
# earlyoom (added 2026-11-14, found by a sweep of the live VM): when memory and swap run out it kills the biggest process
# at once, instead of the box freezing until the kernel OOM killer wakes up. Same setting as the live VM: report every hour.
sudo -n apt-get -o DPkg::Lock::Timeout=120 install -y -qq earlyoom >/dev/null
printf 'EARLYOOM_ARGS="-r 3600"\n' | sudo -n tee /etc/default/earlyoom >/dev/null
sudo -n systemctl enable --now earlyoom && sudo -n systemctl restart earlyoom
echo "--- swap now"; swapon --show; free -m | sed -n '1,3p'; echo "earlyoom $(systemctl is-active earlyoom)"
