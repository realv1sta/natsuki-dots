#!/bin/sh
# Launch whichever polkit authentication agent is installed.
# Distros put the same binary in different libexec locations, so probe the
# common ones instead of hardcoding a single path.

for agent in \
    polkit-kde-authentication-agent-1 \
    /usr/lib/polkit-kde-authentication-agent-1 \
    /usr/libexec/polkit-kde-authentication-agent-1 \
    /usr/lib/*/libexec/polkit-kde-authentication-agent-1 \
    polkit-gnome-authentication-agent-1 \
    /usr/lib/polkit-gnome-authentication-agent-1 \
    /usr/libexec/polkit-gnome-authentication-agent-1 \
    /usr/lib/*/libexec/polkit-gnome-authentication-agent-1 \
    lxpolkit \
    /usr/lib/lxpolkit/lxpolkit
do
    if command -v "$agent" >/dev/null 2>&1; then
        exec "$agent"
    elif [ -x "$agent" ]; then
        exec "$agent"
    fi
done

exit 0
