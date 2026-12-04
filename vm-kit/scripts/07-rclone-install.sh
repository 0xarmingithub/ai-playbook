#!/bin/bash
# STEP 7a - install the official rclone package (Ubuntu's apt version is too old: bisync conflict flags need 1.66+),
# verifying the download against the SHA256SUMS published beside it.
#   ssh VM 'bash -s' < 07-rclone-install.sh
# STEP 7b - authorize Google Drive WITHOUT a browser on the VM (the token never leaves the VM):
#   1. on the VM (detached):   rclone authorize drive "<client_id>" "<client_secret>" --auth-no-open-browser > /tmp/rclone_auth.txt 2>&1 &
#      (use your OWN Google OAuth client id: Cloud console -> Drive API -> OAuth consent screen External, PUBLISH to
#       production so the login does not expire after 7 days -> Credentials -> Desktop app. rclone's shared id is being retired.)
#   2. on the PC:              ssh -N -L 53682:127.0.0.1:53682 <vm>        (leave it running)
#   3. on the PC browser:      open the http://127.0.0.1:53682/auth?state=... link printed in /tmp/rclone_auth.txt, sign in, allow
#   4. on the VM:              put the printed {"access_token":...} JSON line into ~/.config/rclone/rclone.conf, see sync/rclone.conf.example,
#                              then `shred -u /tmp/rclone_auth.txt`, `chmod 600 ~/.config/rclone/rclone.conf`, close the tunnel.
# Do not use `rclone config update` for this: it starts its own web server and hangs without a terminal.
set -e
case "$(uname -m)" in aarch64|arm64) A=arm64;; x86_64) A=amd64;; *) echo "unsupported arch"; exit 1;; esac
cd /tmp
V=$(curl -fsSL https://downloads.rclone.org/version.txt | awk '{print $2}')
echo "latest: $V ($A)"
curl -fsSLO "https://downloads.rclone.org/$V/rclone-$V-linux-$A.deb"
curl -fsSL "https://downloads.rclone.org/$V/SHA256SUMS" -o rclone.SHA256SUMS
grep "rclone-$V-linux-$A.deb" rclone.SHA256SUMS | sha256sum -c -
sudo -n dpkg -i "rclone-$V-linux-$A.deb" >/dev/null
rm -f "rclone-$V-linux-$A.deb" rclone.SHA256SUMS
rclone version | head -1
