#!/usr/bin/env bash
set -e

source /opt/ros/jazzy/setup.bash

if [ -f /workspace/ros2_ws/install/setup.bash ]; then
    source /workspace/ros2_ws/install/setup.bash
fi

if [ "${ENABLE_NOVNC:-0}" = "1" ]; then
    export DISPLAY="${DISPLAY:-:99}"
    SCREEN_RESOLUTION="${SCREEN_RESOLUTION:-1280x720x24}"
    DISPLAY_NUM="${DISPLAY#:}"

    if [ ! -e "/tmp/.X11-unix/X${DISPLAY_NUM}" ]; then
        Xvfb "${DISPLAY}" -screen 0 "${SCREEN_RESOLUTION}" -ac +extension GLX +render -noreset >/tmp/xvfb.log 2>&1 &
        sleep 0.5
    fi

    if ! pgrep -x fluxbox >/dev/null 2>&1; then
        fluxbox >/tmp/fluxbox.log 2>&1 &
    fi

    if ! pgrep -x x11vnc >/dev/null 2>&1; then
        x11vnc -display "${DISPLAY}" -nopw -forever -shared -rfbport 5900 -quiet >/tmp/x11vnc.log 2>&1 &
    fi

    if ! pgrep -f "websockify.*6080" >/dev/null 2>&1; then
        websockify --web /usr/share/novnc 6080 localhost:5900 >/tmp/websockify.log 2>&1 &
    fi
fi

exec "$@"
