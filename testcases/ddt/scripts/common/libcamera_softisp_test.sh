#!/bin/sh
#
# Copyright (C) 2026 Texas Instruments Incorporated - http://www.ti.com/
#
# This program is free software; you can redistribute it and/or
# modify it under the terms of the GNU General Public License as
# published by the Free Software Foundation version 2.
#
# This program is distributed "as is" WITHOUT ANY WARRANTY of any
# kind, whether express or implied; without even the implied warranty
# of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
#

# Measures capture FPS through libcamera (software ISP, CPU mode) and checks it
# against an expected value.
# Usage: libcamera_softisp_test.sh <cam|gst> <width> <height> <expected_fps>

MODE=${1:?Usage: $0 <cam|gst> <width> <height> <expected_fps>}
WIDTH=${2:?}
HEIGHT=${3:?}
EXPECTED_FPS=${4:?}

SENSOR_NAME=imx219
CAM_TOTAL_FRAMES=30      # cam frames to capture
GST_TOTAL_FRAMES=60      # gst frames to capture
WARMUP_FRAMES=10     # cam mode: leading frames ignored while the sensor settles
FPS_TOLERANCE=2      # allowed deviation from EXPECTED_FPS, in fps
export LIBCAMERA_SOFTISP_MODE=cpu

# Find the camera in libcamera
CAM_LINE=$(cam -l 2>&1 | grep -m1 "External camera '${SENSOR_NAME}'")
[ -z "$CAM_LINE" ] && { echo "Camera ${SENSOR_NAME} not found by libcamera"; exit 1; }

CAM_INDEX=$(echo "$CAM_LINE" | cut -d':' -f1)
CAM_ID=$(echo "$CAM_LINE" | sed -n 's/.*(\(.*\))$/\1/p')
echo "Using camera: sensor=$SENSOR_NAME index=$CAM_INDEX id=$CAM_ID"

# Capture and compute average FPS
case "$MODE" in
    cam)
        output=$(cam -c "${CAM_INDEX}" --capture="${CAM_TOTAL_FRAMES}" \
            -s "width=${WIDTH},height=${HEIGHT}" 2>&1)

        # Per-frame lines look like: "81554.30 (15.00 fps) cam0-stream0 seq: ..."
        # Skip the warmup frames, then average the per-frame fps values.
        avg_fps=$(echo "$output" | grep ' fps)' | tail -n +$((WARMUP_FRAMES + 1)) | awk '
            { gsub(/[()]/, ""); sum += $2; count++ }
            END { if (count > 0) printf "%.2f", sum / count }')
        ;;
    gst)
        output=$(gst-launch-1.0 \
            libcamerasrc camera-name="${CAM_ID}" ! \
            identity eos-after="${GST_TOTAL_FRAMES}" ! \
            video/x-raw,format=RGBA,width="${WIDTH}",height="${HEIGHT}" ! \
            fpsdisplaysink video-sink=fakesink sync=false -v 2>&1)

        # Extract the last reported average FPS from fpsdisplaysink
        avg_fps=$(echo "$output" | grep 'average:' | tail -n 1 | \
                  sed -n 's/.*average: \([0-9.]*\).*/\1/p')
        avg_fps=$(printf "%.2f" "$avg_fps")
        ;;
    *)
        echo "Unknown mode '$MODE': use cam or gst"; exit 1 ;;
esac
echo "$output"

[ -z "$avg_fps" ] && { echo "Could not determine FPS"; exit 1; }

# Check result against expected range
min_fps=$(awk "BEGIN {printf \"%.2f\", ${EXPECTED_FPS} - ${FPS_TOLERANCE}}")
max_fps=$(awk "BEGIN {printf \"%.2f\", ${EXPECTED_FPS} + ${FPS_TOLERANCE}}")

echo "Average FPS at ${WIDTH}x${HEIGHT} (${MODE}): $avg_fps (expected ~${EXPECTED_FPS})"

if awk "BEGIN {exit !(${avg_fps} >= ${min_fps} && ${avg_fps} <= ${max_fps})}"; then
    echo "PASS: $avg_fps fps within [$min_fps, $max_fps]"
    exit 0
else
    echo "FAIL: $avg_fps fps outside [$min_fps, $max_fps]"
    exit 1
fi
