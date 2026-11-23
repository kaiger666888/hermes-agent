#!/usr/bin/env python3
"""Wayland portal 截图（GNOME 46 验证可用）。

用法: wayland-shot.py [token]
  stdout 返回最终截图文件的绝对路径。

坑位（全部实证过）:
- interactive:false 在本机免确认直接放行
- portal 调用返回 ≠ 文件写完（~9MB PNG 要 2s+），必须轮询 mtime+size
- gdbus 的 GVariant 参数引号极易被 shell 吃掉报 "解析a{sv}错误"；
  此处用 subprocess 列表参数 + 双引号包单引号的写法，稳定
- handle_token 每次必须唯一，重复 token 会静默失败
"""
import subprocess, time, sys, glob, os

def shot(token=None):
    token = token or "t%03d" % (int(time.time()) % 100000)
    arg = "{'handle_token':<'" + token + "'>,'interactive':<false>}"
    picdir = os.path.expanduser("~/图片")  # 本机 XDG 图片目录已本地化为中文
    files = glob.glob(os.path.join(picdir, "*.png"))
    before = max(files, key=os.path.getmtime) if files else None
    r = subprocess.run(["gdbus", "call", "--session",
        "--dest", "org.freedesktop.portal.Desktop",
        "--object-path", "/org/freedesktop/portal/desktop",
        "--method", "org.freedesktop.portal.Screenshot.Screenshot", "", arg],
        capture_output=True, text=True)
    if "objectpath" not in (r.stdout or ""):
        print("PORTAL_FAIL:", (r.stderr or "").strip()[:200], file=sys.stderr)
        sys.exit(1)
    # 轮询: 等新文件出现 + 大小稳定（写盘完成）
    for _ in range(50):
        time.sleep(0.4)
        files = glob.glob(os.path.join(picdir, "*.png"))
        if not files:
            continue
        m = max(files, key=os.path.getmtime)
        if m != before:
            s1 = os.path.getsize(m)
            time.sleep(0.5)
            if os.path.getsize(m) == s1 and s1 > 1000000:
                print(m)
                return m
    print("TIMEOUT waiting for screenshot", file=sys.stderr)
    sys.exit(1)

if __name__ == "__main__":
    shot(sys.argv[1] if len(sys.argv) > 1 else None)
