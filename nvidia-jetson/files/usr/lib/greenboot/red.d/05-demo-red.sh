#!/bin/bash
# DEMO (red.d): runs only when the boot is declared failed.
# Leaves evidence that SURVIVES the rollback (/var is not rolled back).
LOG=/var/log/greenboot-demo.log
IMG=$(bootc status --json 2>/dev/null | python3 -I -c 'import sys,json; print(json.load(sys.stdin)["status"]["booted"]["image"]["image"]["image"])' 2>/dev/null)
MSG="$(date '+%F %T') DEMO red.d: boot FAILED on image '${IMG:-unknown}' - greenboot will retry or roll back"

echo "$MSG" >> "$LOG"
grub2-editenv list 2>/dev/null | grep -i boot_counter >> "$LOG" || true

# Visible to anyone watching the console or a logged-in terminal
echo "$MSG" > /dev/console 2>/dev/null || true
echo "$MSG" | wall 2>/dev/null || true
exit 0