#!/bin/bash
# REQUIRED: frames are really flowing (SHM sequence number increases) and the
# viewer answers on HTTP. Works with a camera or with the video fallback.
SHM=/dev/shm/${SHM_FRAME_NAME:-camera_frame}
TIMEOUT=${GB_PIPE_TIMEOUT:-120}

seq_now() { python3 -I -c "
import struct,sys
try:
    print(struct.unpack('=I', open('$SHM','rb').read(4))[0])
except Exception:
    print(-1)"; }

end=$((SECONDS + TIMEOUT)); frames_ok=0
while [ $SECONDS -lt $end ]; do
  a=$(seq_now); sleep 3; b=$(seq_now)
  if [ "$a" -ge 0 ] && [ "$b" -gt "$a" ]; then frames_ok=1; break; fi
done
[ $frames_ok -eq 1 ] || { echo "FAIL: SHM sequence not increasing ($SHM)"; exit 1; }
echo "OK: frames flowing (seq $a -> $b)"

until curl -fsS -m 5 -o /dev/null http://127.0.0.1:8080/; do
  [ $SECONDS -ge $end ] && { echo "FAIL: viewer HTTP :8080 not answering"; exit 1; }
  sleep 3
done
echo "OK: viewer answers on :8080"