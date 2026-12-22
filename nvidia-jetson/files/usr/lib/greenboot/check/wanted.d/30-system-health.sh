#!/bin/bash
# WANTED: disk space, time sync, flightctl-agent.
rc=0
for m in /var /sysroot; do
  use=$(df --output=pcent "$m" 2>/dev/null | tail -1 | tr -dc '0-9')
  [ -n "$use" ] && [ "$use" -ge 90 ] && { echo "WARN: $m is ${use}% full"; rc=1; }
done
chronyc tracking 2>/dev/null | grep -q 'Leap status *: Normal' || { echo "WARN: clock not synchronized"; rc=1; }
systemctl is-active --quiet flightctl-agent.service || { echo "WARN: flightctl-agent not active"; rc=1; }
exit $rc