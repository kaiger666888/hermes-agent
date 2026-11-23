#!/bin/bash
# Launch ZCode desktop app with the GNOME session env (Wayland/XWayland).
# Lesson (2026-10-12, twice-bitten): never hand-type session env values such as
# XAUTHORITY — Hermes tool output masks them (*** / truncated like /run/u...I2W3)
# and passing the mask produces bogus "Missing X server" / SIGSEGV failures.
# Resolve programmatically instead.
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
export DBUS_SESSION_BUS_ADDRESS="${DBUS_SESSION_BUS_ADDRESS:-unix:path=$XDG_RUNTIME_DIR/bus}"
eval "$(systemctl --user show-environment 2>/dev/null | grep -E '^(DISPLAY|WAYLAND_DISPLAY|XAUTHORITY)=' | sed 's/^/export /')"
cd ~/Applications
exec ./ZCode-app/zcode
