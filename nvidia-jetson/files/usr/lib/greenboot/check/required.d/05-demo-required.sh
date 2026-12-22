#!/bin/bash
# DEMO (required): fails only if THIS image was built with the flag.
echo "DEMO required check: running on image deployment $(bootc status --json 2>/dev/null | python3 -I -c 'import sys,json; print(json.load(sys.stdin)["status"]["booted"]["image"]["image"]["image"])' 2>/dev/null)"
if [ -e /usr/lib/greenboot-demo/fail-required ]; then
  echo "DEMO FAIL: fail-required flag present in this image -> boot will be declared failed"
  exit 1
fi
echo "DEMO OK: required check passed"