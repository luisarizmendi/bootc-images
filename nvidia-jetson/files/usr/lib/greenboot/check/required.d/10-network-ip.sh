#!/bin/bash
# REQUIRED: the device must get an IP address and a default route.
TIMEOUT=${GB_NET_TIMEOUT:-120}
end=$((SECONDS + TIMEOUT))
while [ $SECONDS -lt $end ]; do
  addr=$(ip -o addr show scope global 2>/dev/null | awk '$3=="inet"||$3=="inet6"{print $2" "$4}' | grep -v -E '^(podman|cni|veth|virbr|docker)' | head -1)
  route=$(ip route show default 2>/dev/null | head -1)
  if [ -n "$addr" ] && [ -n "$route" ]; then
    echo "OK: IP ($addr) and default route ($route)"
    exit 0
  fi
  sleep 3
done
echo "FAIL: no global IP address and default route after ${TIMEOUT}s"
ip -br addr; ip route
exit 1