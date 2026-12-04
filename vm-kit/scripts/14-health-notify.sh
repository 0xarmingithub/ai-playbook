#!/bin/bash
# STEP 14 - phone alerts for this VM (added 2026-10-29). Installs rc-health.sh and a 5-minute systemd timer.
# Needs: the ntfy topic name (the same one the PC uses, so all machines land in one phone channel).
# Usage on the VM:  bash 14-health-notify.sh <file-with-topic>      (first time; the file is read once and copied)
#                   bash 14-health-notify.sh                        (re-run: refresh script and units, keep the topic)
# The topic is stored at ~/.config/rc-health/ntfy-topic, mode 600. Never put it in this folder or any repo.
# Run from the kit's linux/ folder copy (needs ../health/rc-health.sh and ../systemd/rc-health.*).
set -e
HERE="$(cd "$(dirname "$0")/.." && pwd)"
CONF="$HOME/.config/rc-health"
mkdir -p "$CONF" "$HOME/bin"
if [ -n "${1:-}" ]; then
  install -m 600 "$1" "$CONF/ntfy-topic"
fi
[ -s "$CONF/ntfy-topic" ] || { echo "no topic yet: run  bash $0 <file-with-topic>" >&2; exit 2; }
chmod 600 "$CONF/ntfy-topic"
install -m 755 "$HERE/health/rc-health.sh" "$HOME/bin/rc-health.sh"
install -m 755 "$HERE/health/mem-guard.sh" "$HOME/bin/mem-guard.sh"   # added 2026-11-19
sed -e "s|/home/ubuntu|$HOME|g" -e "s|User=ubuntu|User=$USER|" "$HERE/systemd/mem-guard.service" | sudo -n tee /etc/systemd/system/mem-guard.service >/dev/null
sudo -n systemctl daemon-reload && sudo -n systemctl enable --now mem-guard.service
for u in service timer; do
  sed -e "s|__USER__|$USER|g" -e "s|__HOME__|$HOME|g" "$HERE/systemd/rc-health.$u" | sudo -n tee "/etc/systemd/system/rc-health.$u" >/dev/null
done
sudo -n systemctl daemon-reload
sudo -n systemctl enable --now rc-health.timer
bash "$HOME/bin/rc-health.sh" --test
systemctl list-timers rc-health.timer --no-pager
