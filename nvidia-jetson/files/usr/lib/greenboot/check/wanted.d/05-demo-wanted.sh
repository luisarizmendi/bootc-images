#!/bin/bash
# DEMO (wanted): warns only, never causes a rollback.
if [ -e /usr/lib/greenboot-demo/fail-wanted ]; then
  echo "DEMO WARN: fail-wanted flag present in this image -> warning only, no rollback"
  exit 1
fi
echo "DEMO OK: wanted check passed"