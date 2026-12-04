#!/bin/sh
# oci-keepalive: keeps this VM from looking idle to Oracle's reclamation rules.
#
# Oracle reclaims an Always Free instance it judges idle: over 7 days, 95th
# percentile CPU below 20% AND network below 20% (and, on ARM shapes only, memory
# below 20%). A heartbeat is far too small to clear that line, so this keeps every
# CPU core busy for BURN seconds out of every PERIOD seconds. Defaults: 20 of 60,
# so about 33% CPU, with nothing else running. It runs at the lowest priority, so
# any real work on this VM takes the CPU first. It uses no disk, network or memory
# worth measuring. Change BURN or PERIOD in
# /etc/systemd/system/oci-keepalive.service.d/override.conf, not here.
BURN="${BURN:-20}"
PERIOD="${PERIOD:-60}"
CORES="$(nproc)"

while true; do
    i=0
    while [ "$i" -lt "$CORES" ]; do
        timeout "$BURN" sh -c 'while :; do :; done' &
        i=$((i + 1))
    done
    wait
    sleep $((PERIOD - BURN))
done
