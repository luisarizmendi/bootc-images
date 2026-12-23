#!/bin/bash
# Runs when the boot is declared failed: keep evidence before the rollback.
D=/var/log/greenboot-failures; mkdir -p "$D"; f=$D/$(date +%Y%m%d-%H%M%S)
{ systemctl --failed --no-pager; ip -br addr; ip route; podman ps -a
  for u in camera-capture inference-tensorrt-jetson stream-viewer; do
    journalctl -b -u object-detection-custom-$u.service --no-pager -n 100; done
  journalctl -b -u greenboot-healthcheck.service --no-pager; } > "$f.log" 2>&1