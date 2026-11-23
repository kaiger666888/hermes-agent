# 桌面 GUI 自动化（v2 Wayland / v1 X11 遗产）

回答"Hermes 如何操作 Kai 的桌面 GUI"这一类任务。

## ⚠️ v2 现状（2026-08-29）：本机已切 Wayland

8/23 重启后 session type=wayland（GNOME 46 + Xwayland rootless 兼容层）。**v1 的 X11 工具链（`import -window root`、xdotool XTEST 注入）对原生 Wayland 窗口全部失效**——v1 的命令模式只适用于纯 X11 session 或 Xwayland 窗口。

新栈已打通 80%：截图 = xdg-desktop-portal，输入 = ydotool 1.0.4 + udev 规则。剩余收尾见文末「接续点」。

## Wayland 栈（v2）

### 截图通道（已验证可用）

`xdg-desktop-portal` Screenshot，`interactive:false` 在本机 GNOME 46 免确认直接放行，落盘 `~/图片/Screenshot-N.png`（三屏拼接 7296x3840，~9MB/张）。

坑：
- **PNG 写盘慢（~2s+）**，调用返回≠文件写完。必须轮询 mtime + 文件大小稳定后再读（见 `scripts/wayland-shot.py`）。
- gdbus 的 GVariant 参数引号极易被 shell/python 吃掉，报 `解析"a{sv}"类型错误`。可靠写法：参数整体用双引号包，内层单引号 `{'handle_token':<'xx'>,'interactive':<false>}`，且**每次 token 必须唯一**（重复 token 静默失败）。
- **Wayland 截图不渲染鼠标指针**——所有"截图中找指针"的验证思路全部无效。指针/点击是否生效只能靠 UI 状态变化判断（hover 变色、日历弹窗、窗口焦点变化 + AE diff）。
- 判读基线：全图 AE 噪声 ~16万/2.2s（时钟跳动），局部裁剪 ~700。AE 超出基线数量级才算真变化。

### 输入注入（ydotool 1.0.4）

```bash
# 服务（systemd user，开机自启，已配置）
systemctl --user status ydotool    # ydotoold 常驻, socket /run/user/1000/.ydotool_socket
ydotool mousemove -a <X> <Y>       # X,Y = 逻辑坐标（GNOME 显示坐标，非截图像素）
ydotool click 0xC0                 # ★ 完整左键 down+up（见编码表）
ydotool key <keycode>:1 <keycode>:0  # 按键，如 Super=125
```

**click 按钮编码表（1.0.4，evdev 捕获实证）**：

| 值 | 行为 |
|---|---|
| `0x00` | **静默忽略，无事件** |
| `0x40` | 只发 down，**按键卡死**（后续点击全乱） |
| `0xC0` | ✅ 完整左键（BTN_LEFT down+up） |
| `0xC1` | 完整右键 |
| `0xC2` | 完整中键 |

`mousemove -a` 语义（evdev 捕获实证）：先发一对 INT_MIN 相对位移把指针归零（mutter clamp 到 0,0），再 1:1 透传 REL_X/REL_Y=发送值 → **发送值=目标逻辑坐标**。

### 部署要点（重建机器时按序）

1. `sudo modprobe uinput` —— **内核模块重启后可能丢失**（8/23 重启后就丢了，ydotoold 建不出虚拟设备）
2. ydotool ≥1.0.4（Ubuntu 24.04 pool 有 deb：`ydotool_1.0.4-3_amd64.deb`；22.04 仓库的 0.1.8 是无 daemon 旧架构，Wayland 下不可用）
3. systemd user 服务 `ydotool.service`（官方包自带，enable --now）
4. **udev 规则 `/etc/udev/rules.d/99-ydotoold-mouse.rules`**（见下方根因）：
   ```
   KERNEL=="event*", ATTRS{name}=="ydotoold virtual device", ENV{ID_INPUT_MOUSE}="1", ENV{ID_INPUT_POINTER}="1"
   ```
   然后 `sudo udevadm control --reload-rules && sudo systemctl --user restart ydotool`
5. 验证设备就位：`/proc/bus/input/devices` 有 `ydotoold virtual device`（两个：event28 键盘 + event29 鼠标），`udevadm info -q property /sys/class/input/event29/device | grep ID_INPUT_MOUSE` 必须出现
6. 调试用：`sudo setfacl -m u:kai:r /dev/input/event29` 后跑 `scripts/evdev-capture.py` 抓原始事件流

## 五层故障链（2026-08-29 实战，每层都有独立"假象"）

| 层 | 症状 | 根因 | 修复 |
|---|---|---|---|
| 1 | ydotoold 启动报 `unable to find device pointer` | uinput 内核模块未加载 | `sudo modprobe uinput` |
| 2 | 鼠标事件发出但无效 | ydotool 0.1.8 旧架构 | 升级 1.0.4 |
| 3 | **键盘注入通（Super 键实测开合 Activities）但鼠标完全无效** | udev 只给设备打了 `ID_INPUT_KEYBOARD`，没有 `ID_INPUT_MOUSE` → libinput/mutter 不认领为指针 | udev 规则（上面第 4 步）。**这是 Wayland 下"键盘通鼠标不通"的通用根因** |
| 4 | 点击"成功"但 UI 无反应 | click 0x00 被忽略 / 0x40 只 down 不 up | 用 `0xC0` |
| 5 | 坐标全偏 | 误以为 `-a` 是 2048 归一化或截图像素坐标 | 实为逻辑坐标 1:1 |

诊断心法：每层修复后必须用**可观察的阳性对照**重测（键盘=Super 开 Activities；鼠标=点顶栏时钟看日历弹窗），不能凭"命令 EXIT=0"判成功——ydotool 所有失败模式都是 EXIT=0 静默的。

## 环境事实（2026-08-29 探明）

- GNOME 46.0，`org.gnome.Shell.Eval` 不可用（unsafe-mode off）
- 三屏异构 scale：HDMI-1 2560x1440@1.5 逻辑(0,0)；DP-2 2048x1152@1.25 逻辑(3152,0)；HDMI-2 1706x960@1.5 逻辑(0,1440)。物理截图 7296x3840 与逻辑桌面**非线性**对应（物理=逻辑×各屏scale）
- portal 截图落盘 `~/图片/`（XDG 用户目录已本地化为中文）
- `/dev/uinput` 有 kai 的 ACL rw；`/dev/input/eventN` 默认无，调试需 setfacl
- 顶栏时钟物理位置 ≈ (3492, 40)（像素级列簇扫描定位，vision 定位误差 ±100px 不如像素扫描可靠）

## 验证工具（本 skill scripts/ 目录）

- `scripts/wayland-shot.py <token>` — portal 截图 + 写盘完成轮询，stdout 返回最终文件路径
- `scripts/evdev-capture.py <秒数>` — 抓 event29 原始输入事件流到 /tmp/cap_final.out（注入调试的权威手段：ydotool 一切静默失败都用它看"到底发没发、发了什么"）

## 接续点（2026-08-29 未完成，下次直接从这里继续）

1. **坐标标定最后一步**：x=2328（时钟逻辑 x）固定、扫 y 时 `vy=15` 出现 AE=385876（时间跳动基线仅 ~700），高度疑似日历弹窗被点开但未截图确认。下次：发 `ydotool mousemove -a 2328 15 && ydotool click 0xC0` → 截图 → 确认弹窗后按 Esc 清场 → 公式定案。
2. `gui-agent.py`（/home/kai/zcode-task/，v1 X11 版）打 Wayland transport 补丁：portal 截图 + ydotool(0xC0) + 逻辑坐标，接口保持不变。
3. 沉淀后跑一次端到端（截图→vision 定位→逻辑坐标换算→点击→再截图验证）。

## v1 X11 遗产（纯 X11 session 时仍适用）

环境：`DISPLAY=:0` 下 xdotool 可注入、ImageMagick `import` 可抓图（已装；未装 pyautogui/wmctrl/scrot）。工具 `/home/kai/zcode-task/gui-agent.py`（screenshot/click/type_text/key/find_window/activate_window，纯标准库）。

核心命令模式：
```bash
DISPLAY=:0 import -window root /tmp/full.png          # 全屏截图
DISPLAY=:0 import -window <wid> /tmp/win.png          # 窗口级截图（推荐）
DISPLAY=:0 xdotool search --name "标题"               # 找窗口
DISPLAY=:0 xdotool windowactivate <wid>               # 激活（不要 --sync！本机 WM 挂起）
DISPLAY=:0 xdotool mousemove <x> <y> click 1          # 左键点击
```

v1 Pitfalls（仍有效）：`windowactivate --sync` 挂起；按名字搜窗口会误命中 CopyQ/Chrome 标签；全屏截图 4.5MB vs 窗口级 212KB（喂 vision 用小图）；截图缩放显示时坐标要换算回原始像素。

## Wayland 进阶路线（未做，按需）

- AT-SPI2 语义树（`/run/user/1000/at-spi/bus_0` 已存在）比截图+vision 便宜可靠，Electron 应用可读
- libei / xdg-desktop-portal RemoteDesktop：GNOME 官方输入注入 portal，可绕过全部 uinput 标记问题，但要写 D-Bus 会话协商
- Flutter/Electron 应用加 `--force-renderer-accessibility` 才暴露 a11y 树

关联报告：`/home/kai/zcode-task/OFFPEAK-GUI-REPORT.md`（Off-Peak GUI 提交架构）
