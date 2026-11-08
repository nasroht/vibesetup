#!/usr/bin/env bash
CPU_USAGE=$(top -l 1 -n 0 | grep "CPU usage" | awk '{print $3}' | tr -d '%')
sketchybar --set "$NAME" label="CPU: ${CPU_USAGE}%" icon=""
