#!/usr/bin/env python3
"""evdev 输入事件捕获器 — Wayland 输入注入调试的权威手段。

用法: evdev-capture.py <秒数> [event节点，默认/dev/input/event29]
  输出写入 /tmp/cap_final.out，每行 (type,code,value)。

用途: ydotool 的一切失败模式都是 EXIT=0 静默的（错的按钮编码、设备没被
libinput 认领、绝对坐标语义误解……）。唯一权威判据是看内核 evdev 层
到底收到了什么。用法:

  sudo setfacl -m u:kai:r /dev/input/event29   # 一次即可；设备重建后要重加
  python3 evdev-capture.py 6 &                 # 后台开始监听
  sleep 1.5; ydotool click 0xC0                # 发注入
  wait; cat /tmp/cap_final.out

事件解读速查（实证）:
  (2, 0, N)   EV_REL REL_X 相对移动 N（负值向左；ydotool -a 先发 INT_MIN 归零）
  (2, 1, N)   EV_REL REL_Y
  (1, 272, 1/0)  BTN_LEFT down/up   ← 完整左键点击应有这一对
  (1, 273, 1/0)  BTN_RIGHT
  (1, 125, 1/0)  Super 键

TOTAL=0 = ydotoold 根本没发出事件（服务/设备层问题）；
有 REL 无 BTN = 点击编码错（0x00 被忽略、0x40 只发 down）。

找当前设备节点: grep -A10 "ydotoold" /proc/bus/input/devices | grep Handlers
（键盘通常是 event28，鼠标 event29；ydotool 重启后编号会变，重新确认）
"""
import struct, time, sys, os

fmt = 'llHHI'
size = struct.calcsize(fmt)
duration = float(sys.argv[1]) if len(sys.argv) > 1 else 6.0
dev = sys.argv[2] if len(sys.argv) > 2 else '/dev/input/event29'

fd = os.open(dev, os.O_RDONLY | os.O_NONBLOCK)
end = time.time() + duration
events = []
while time.time() < end:
    try:
        data = os.read(fd, size)
        if len(data) == size:
            _, _, etype, ecode, evalue = struct.unpack(fmt, data)
            if etype in (1, 2, 3):  # EV_KEY, EV_REL, EV_ABS
                events.append((etype, ecode, evalue))
        else:
            time.sleep(0.05)
    except BlockingIOError:
        time.sleep(0.05)
os.close(fd)

with open('/tmp/cap_final.out', 'w') as f:
    for e in events:
        f.write(f"{e}\n")
    f.write(f"TOTAL={len(events)}\n")
