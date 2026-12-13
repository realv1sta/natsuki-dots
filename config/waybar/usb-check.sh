#!/usr/bin/env bash

# Find mounted removable or external drives under /run/media or /media
mount_point=$(lsblk -rn -o MOUNTPOINT,RM,TRAN | awk '$1 ~ /^\/(run\/)?media\// && ($2 == "1" || $3 == "usb") {print $1; exit}')

open_file_manager() {
    local target="$1"
    local fm
    for fm in dolphin thunar nautilus pcmanfm nemo caja; do
        if command -v "$fm" >/dev/null 2>&1; then
            "$fm" "$target" >/dev/null 2>&1 &
            return 0
        fi
    done
    if command -v xdg-open >/dev/null 2>&1; then
        xdg-open "$target" >/dev/null 2>&1 &
    fi
}

if [ "$1" = "open" ]; then
    if [ -n "$mount_point" ]; then
        open_file_manager "$mount_point"
    else
        open_file_manager "/run/media/$USER"
    fi
    exit 0
fi

if [ -n "$mount_point" ]; then
    name=$(basename "$mount_point")
    printf '{"text":"󱊞 %s","tooltip":"Mounted at %s — Click to open","class":"connected"}\n' "$name" "$mount_point"
else
    printf '{"text":"󱊟","tooltip":"No removable drive detected — Click to open file manager","class":"empty"}\n'
fi
