#!/bin/bash
# STEP 2 - set the Linux hostname and stop Oracle's cloud-init from renaming it back at boot.
# Usage (on the VM):   bash 02-set-hostname.sh NewName
# From the PC:         ssh VM 'bash -s NewName' < 02-set-hostname.sh
# Also rename the instance in the Oracle console / CLI separately (display name only; IP and disk do not change):
#   oci compute instance update --instance-id <OCID> --display-name NewName
set -e
NEW="$1"; [ -n "$NEW" ] || { echo "usage: $0 NewName"; exit 1; }
OLD="$(hostname)"
echo "old=$OLD new=$NEW"
sudo -n sed -i "/^127\.0\.1\.1/s/$OLD/$NEW/g" /etc/hosts
sudo -n hostnamectl set-hostname "$NEW"
printf 'preserve_hostname: true\n' | sudo -n tee /etc/cloud/cloud.cfg.d/99-preserve-hostname.cfg >/dev/null
echo "hostname now: $(hostname)"; cat /etc/hostname; grep '^127.0.1.1' /etc/hosts
sudo -n true && echo "sudo ok"
