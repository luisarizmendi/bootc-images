#!/bin/bash
# REQUIRED: required rootless object-detection services must be active
# AND stable (continuously active for STABLE seconds) within TIMEOUT seconds.
# TensorRT inference is checked only when NVIDIA CDI devices exist.

#################### Configuration ####################

RUN_USER="detector"

TIMEOUT=${GB_SVC_TIMEOUT:-600}
STABLE=${GB_SVC_STABLE:-30}

UNITS="
object-detection-custom-camera-capture.service
object-detection-custom-stream-viewer.service
"

#################### Rootless environment ####################

RUN_UID=$(id -u "$RUN_USER" 2>/dev/null) || {
  echo "FAIL: user $RUN_USER does not exist"
  exit 1
}

RUN_HOME=$(getent passwd "$RUN_USER" | cut -d: -f6)
RUN_RUNTIME_DIR="/run/user/$RUN_UID"

echo "Checking rootless services for user $RUN_USER (UID=$RUN_UID)"
echo "Home directory: $RUN_HOME"
echo "Runtime directory: $RUN_RUNTIME_DIR"

# Execute commands using the rootless user's environment.
as_user() {
  runuser -u "$RUN_USER" -- env \
    HOME="$RUN_HOME" \
    XDG_RUNTIME_DIR="$RUN_RUNTIME_DIR" \
    DBUS_SESSION_BUS_ADDRESS="unix:path=$RUN_RUNTIME_DIR/bus" \
    "$@"
}

# Execute systemctl against the user's systemd manager.
user_systemctl() {
  as_user systemctl --user "$@"
}

#################### NVIDIA CDI detection ####################

# Check CDI availability at host level.
# An empty result, or a command failure, means CDI is not usable yet.

CDI_DEVICES=$(nvidia-ctk cdi list 2>/dev/null) || CDI_DEVICES=""
CDI_DEVICES=$(printf '%s\n' "$CDI_DEVICES" | sed '/^[[:space:]]*$/d')

if [ -n "$CDI_DEVICES" ]; then
  echo "NVIDIA CDI devices found; checking TensorRT inference service too:"
  echo "$CDI_DEVICES"

  UNITS="$UNITS
object-detection-custom-inference-tensorrt-jetson.service"
else
  echo "No NVIDIA CDI devices found; skipping TensorRT inference service check."
fi

#################### Service health check ####################

unit_ok() {
  local u=$1 state now enter name

  # Check that the rootless systemd service is active.
  state=$(user_systemctl show \
    -p ActiveState --value "$u" 2>/dev/null) || return 1

  [ "$state" = "active" ] || return 1

  # Check that the service has been continuously active
  # for at least STABLE seconds.
  now=$(awk '{printf "%.0f", $1 * 1000000}' /proc/uptime)

  enter=$(user_systemctl show \
    -p ActiveEnterTimestampMonotonic --value "$u" 2>/dev/null) || return 1

  [[ "$enter" =~ ^[0-9]+$ ]] || return 1
  [ "$enter" -gt 0 ] || return 1

  [ $(((now - enter) / 1000000)) -ge "$STABLE" ] || return 1

  # A Quadlet service can briefly be active even if its container exited.
  # Inspect the container using the rootless user's Podman storage.
  name=${u%.service}

  [ "$(as_user podman inspect \
    --type container \
    -f '{{.State.Running}}' "$name" 2>/dev/null)" = "true" ]
}

#################### Wait for services ####################

end=$((SECONDS + TIMEOUT))
bad="$UNITS"
waiting_for_session=0

while [ "$SECONDS" -lt "$end" ]; do

  # Wait for the rootless systemd user manager and D-Bus.
  if [ ! -S "$RUN_RUNTIME_DIR/bus" ] ||
     ! systemctl is-active --quiet "user@${RUN_UID}.service"; then

    if [ "$waiting_for_session" -eq 0 ]; then
      echo "Waiting for systemd user session for $RUN_USER..."
      waiting_for_session=1
    fi

    bad="$UNITS"
    sleep 5
    continue
  fi

  if [ "$waiting_for_session" -eq 1 ]; then
    echo "Systemd user session for $RUN_USER is available."
    waiting_for_session=0
  fi

  bad=""

  for u in $UNITS; do
    unit_ok "$u" || bad="$bad $u"
  done

  if [ -z "$bad" ]; then
    echo "OK: all selected rootless services active and stable >= ${STABLE}s"
    exit 0
  fi

  sleep 5
done

#################### Failure diagnostics ####################

echo "FAIL: not active/stable after ${TIMEOUT}s:$bad"

echo
echo "========== User session =========="

loginctl show-user "$RUN_USER" \
  -p State \
  -p Linger \
  -p RuntimePath

systemctl status "user@${RUN_UID}.service" --no-pager -n 15

echo
echo "========== Rootless containers =========="

as_user podman ps -a

echo
echo "========== Failed service status =========="

for u in $bad; do
  echo
  echo "----- $u -----"

  user_systemctl status "$u" --no-pager -n 15
done

exit 1