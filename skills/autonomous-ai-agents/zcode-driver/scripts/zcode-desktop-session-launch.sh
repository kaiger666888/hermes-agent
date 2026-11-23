#!/bin/bash
# ZCode 桌面端会话环境启动器（agent shell 用）
# 用途：agent shell（无 DISPLAY/XAUTHORITY 等会话 env）里拉起 ZCode 桌面端。
# 原理：会话 env 从 systemd user environment 程序化提取——禁手打日志/对话里被掩码的值
#      （假 XAUTHORITY → 进程 electron initialized 后静默退出的混淆假象，2026-10-12 两次踩）。
# 前置：chrome-sandbox 必须是 root:root 4755（见 upgrade-procedure.md 坑C），否则 SIGTRAP 自爆。
# 验证：2026-10-12, ZCode 3.15.1 / GNOME Wayland (XWayland)。
# 判活：~/.zcode/v2/logs/<日期>.log 出现 "creating main window (app-ready)"
#      + ps 树出现 "chrome-sandbox ... --type=zygote"。
set -e
UID_NUM=$(id -u)
export XDG_RUNTIME_DIR="/run/user/$UID_NUM"
export DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/$UID_NUM/bus"
eval "$(systemctl --user show-environment 2>/dev/null | grep -E '^(DISPLAY|WAYLAND_DISPLAY|XAUTHORITY)=' | sed 's/^/export /')"
APPDIR="${ZCODE_APPDIR:-$HOME/Applications}"
cd "$APPDIR"
exec ./ZCode-app/zcode "$@"
