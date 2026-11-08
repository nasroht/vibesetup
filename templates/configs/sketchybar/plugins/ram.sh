#!/usr/bin/env bash
RAM_USAGE=$(memory_pressure | grep "System-wide memory free percentage" | awk '{print 100 - $5}')
sketchybar --set "$NAME" label="RAM: ${RAM_USAGE}%" icon=""
