#!/bin/bash
# WANTED: if the host has a camera, the capture container must have seen it
# (the problem this image already had: device missing inside the container).
ls /dev/video* >/dev/null 2>&1 || { echo "No camera on host, video fallback expected"; exit 0; }
n=$(podman exec object-detection-custom-camera-capture sh -c 'ls /dev/video* 2>/dev/null | wc -l' 2>/dev/null)
[ "${n:-0}" -gt 0 ] && { echo "OK: camera visible in container"; exit 0; }
echo "WARN: camera on host but not visible in capture container"; exit 1