#!/bin/bash
# Capture frames from every detected CSI camera using yavta.
# All cameras are captured at the same time, -n frames from each one.
# usage: csi_yavta_capture.sh [-n <num_frames>]
# returns 0 if all cameras captured successfully, 1 otherwise
source "common.sh"

NUM_FRAMES=1000
while getopts ":n:" opt; do
    case $opt in
        n) NUM_FRAMES=$OPTARG ;;
        \?) die "Invalid option: -$OPTARG" ;;
    esac
done

CAM_INFO=`setupcamera.sh`
[ -n "$CAM_INFO" ] || die "No cameras detected!"

ret=0
pids=()
names=()
while IFS= read -r cam; do
    video_node=$(echo "$cam" | cut -d',' -f1)
    case "$video_node" in
        *imx390*) resolution=1936x1100; pixfmt=SRGGB12 ;;
        *imx219*) resolution=1920x1080; pixfmt=SRGGB8 ;;
        *ov5640*) resolution=640x480;   pixfmt=UYVY ;;
        *) echo "Unknown camera $video_node"; ret=1; continue ;;
    esac

    name=$(basename "$video_node")
    echo "Capturing $NUM_FRAMES frames from $video_node ($pixfmt $resolution)"
    yavta -s "$resolution" -f "$pixfmt" -c"$NUM_FRAMES" "$video_node" > /dev/null 2>&1 &
    pids+=($!)
    names+=("$name")
done <<< "$CAM_INFO"

# wait for every camera and collect the results
for i in "${!pids[@]}"; do
    if wait "${pids[i]}"; then
        echo "Capture done on ${names[i]}"
    else
        echo "Capture failed on ${names[i]}"
        ret=1
    fi
done

exit $ret
