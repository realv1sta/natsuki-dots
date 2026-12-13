#!/usr/bin/env bash

# Start PipeWire, PipeWire-Pulse and WirePlumber, but only the ones that are
# installed and not already running.

if command -v pipewire >/dev/null 2>&1 && ! pgrep -x pipewire >/dev/null; then
    pipewire &
fi
sleep 0.2
if command -v pipewire-pulse >/dev/null 2>&1 && ! pgrep -x pipewire-pulse >/dev/null; then
    pipewire-pulse &
fi
if command -v wireplumber >/dev/null 2>&1 && ! pgrep -x wireplumber >/dev/null; then
    wireplumber &
fi
