#!/bin/bash
# REQUIRED: the device must get an IP address, a default route,
# and have a working local SSH server.
TIMEOUT=${GB_NET_TIMEOUT:-120}
end=$((SECONDS + TIMEOUT))

ssh_ok() {
  # Service must be active.
  systemctl is-active --quiet sshd.service || return 1

  # Port 22 must accept a connection and return an SSH protocol banner.
  timeout 5 bash -c '
    exec 3<>/dev/tcp/127.0.0.1/22 || exit 1
    IFS= read -r -t 3 banner <&3 || exit 1
    [[ "$banner" == SSH-* ]]
  '
}

while [ "$SECONDS" -lt "$end" ]; do
  addr=$(
    ip -o addr show scope global 2>/dev/null |
      awk '$3=="inet" || $3=="inet6" {print $2" "$4}' |
      grep -v -E '^(podman|cni|veth|virbr|docker)' |
      head -1
  )

  route=$(ip route show default 2>/dev/null | head -1)

  if [ -n "$addr" ] && [ -n "$route" ] && ssh_ok; then
    echo "OK: IP ($addr), default route ($route), and SSH are working"
    exit 0
  fi

  sleep 3
done

echo "FAIL: network or SSH not ready after ${TIMEOUT}s"
echo
echo "IP addresses:"
ip -br addr

echo
echo "Routes:"
ip route

echo
echo "sshd status:"
systemctl status sshd.service --no-pager -n 20 || true

echo
echo "SSH listeners:"
ss -ltnp 'sport = :22' || true

exit 1
