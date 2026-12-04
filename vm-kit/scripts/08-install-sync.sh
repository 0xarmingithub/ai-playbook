#!/bin/bash
# STEP 8 - install the Drive sync daemon, its filters, example configs and the systemd units. Does NOT start anything.
# Upload the kit first (the whole vm-kit folder), for example: scp -r vm-kit <vm>:~/
#   (KIT defaults to the folder above this script.)
# Then on the VM:   bash ~/vm-kit/scripts/08-install-sync.sh
# Afterwards (README step 8): edit ~/.config/ws-sync/rt.json and ws.conf, create ~/.config/rclone/rclone.conf, make the
# baseline runs, and only then `sudo systemctl enable --now ws-rt ws-sync@<Job> ...`.
set -e
KIT="${KIT:-$(cd "$(dirname "$0")/.." && pwd)}"
[ -d "$KIT/sync" ] && [ -d "$KIT/systemd" ] || { echo "missing $KIT/sync or $KIT/systemd"; exit 1; }
mkdir -p "$HOME/bin" "$HOME/.config/ws-sync" "$HOME/.config/claude-rc" "$HOME/ws" "$HOME/.cache/rclone/bisync-rt"
install -m 755 "$KIT/sync/ws-rt.py" "$KIT/sync/ws-sync.sh" "$HOME/bin/"
cp -n "$KIT/sync/filter.txt" "$HOME/.config/ws-sync/filter.txt"
cp -n "$KIT/sync/filter-nodata.example.txt" "$HOME/.config/ws-sync/filter-nodata.txt"
[ -f "$HOME/.config/ws-sync/rt.json" ] || cp "$KIT/sync/rt.json.example" "$HOME/.config/ws-sync/rt.json"
[ -f "$HOME/.config/ws-sync/ws.conf" ] || cp "$KIT/sync/ws.conf.example" "$HOME/.config/ws-sync/ws.conf"
for u in ws-sync@.service ws-rt.service claude-rc@.service; do
  sed -e "s#User=ubuntu#User=$(id -un)#" -e "s#/home/ubuntu#$HOME#g" "$KIT/systemd/$u" | sudo -n tee "/etc/systemd/system/$u" >/dev/null
done
printf 'fs.inotify.max_user_watches=524288\n' | sudo -n tee /etc/sysctl.d/98-inotify.conf >/dev/null
sudo -n sysctl -q -p /etc/sysctl.d/98-inotify.conf
sudo -n systemctl daemon-reload
echo "installed. inotify watches: $(cat /proc/sys/fs/inotify/max_user_watches). Edit ~/.config/ws-sync/rt.json and ws.conf next."
