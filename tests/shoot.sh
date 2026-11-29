#!/bin/sh
# Headless screenshots (needs xvfb + a Vulkan driver). Usage: ./shoot.sh GODOT OUTDIR [extra args]
G="$1"; O="$2"; shift 2
xvfb-run -a -s "-screen 0 1280x720x24" "$G" --path "$(dirname "$0")/.." --rendering-driver vulkan --audio-driver Dummy --resolution 1280x720 -- --run=shots --out="$O" "$@"
