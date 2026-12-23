#!/bin/bash
set -u

UNIT=object-detection-custom-camera-capture

# This script must run as user "detector".
: "${XDG_RUNTIME_DIR:=/run/user/$(id -u)}"

DROPIN_DIR="${XDG_RUNTIME_DIR}/containers/systemd/${UNIT}.container.d"
DROPIN="${DROPIN_DIR}/10-video-devices.conf"

prev="__init__"
for _ in 1 2 3 4 5; do
  sleep 2
  cur=$(ls /dev/video* 2>/dev/null | sort | tr '\n' ' ')
  [ "$cur" = "$prev" ] && break
  prev="$cur"
done

mkdir -p "$DROPIN_DIR"
{
  echo "[Container]"
  for d in /dev/video*; do
    [ -e "$d" ] && echo "AddDevice=$d"
  done
} > "${DROPIN}.new"

if ! cmp -s "${DROPIN}.new" "$DROPIN" 2>/dev/null; then
  mv "${DROPIN}.new" "$DROPIN"
  systemctl --user daemon-reload
  systemctl --user --no-block try-restart "${UNIT}.service"
else
  rm -f "${DROPIN}.new"
fi