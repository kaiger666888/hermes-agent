# ZCode 升级流程 (2026-08-14 验证通过；2026-10-12 增补 3.15.1 三处新坑)

## ⚠️ 3.15.1 起解压替换后必做三步接线（10-12 实证）

**坑 A — node_modules 清空**（0.16.5 已有，复现）：解压会清空 `ZCode-app/resources/glm/node_modules/`，`--browser-use headless` 会报 pinned Playwright runtime 缺失。修复：
```bash
mkdir -p ~/Applications/ZCode-app/resources/glm/node_modules
ln -sfn ~/.nvm/versions/node/v24.13.0/lib/node_modules/playwright-core \
        ~/Applications/ZCode-app/resources/glm/node_modules/playwright-core
```

**坑 B — Built-in provider 配置错位**（3.15.1 新增，卡死 `-p` 模式）：CLI 启动即报
`无法定位 CLI ZCode Built-in Provider Config：.../resources/glm/provider/zcode-builtin.json, ...` 且 EXIT=1，
任何 prompt 都跑不了。根因：新版把内置 provider 模板打在 `resources/config/provider/zcode-builtin.json`（185KB，
含 zai/bigmodel/openrouter/kimi/minimax/deepseek/qwen/openai/anthropic/xai 全部 provider 模板），
但 CLI 源码查找路径是 `resources/glm/provider/`（相对 realpath 的 zcode.cjs）——AppImage 解压布局与查找路径错位。
官方 deb/AppImage 直跑（squashfs 内相对路径自洽）可能没这问题，解压替换布局就会踩。
修复（相对 symlink，升级后依然需要重做）：
```bash
mkdir -p ~/Applications/ZCode-app/resources/glm/provider
ln -sfn ../../config/provider/zcode-builtin.json \
        ~/Applications/ZCode-app/resources/glm/provider/zcode-builtin.json
```
替代方案：`ZCODE_BUILTIN_PROVIDER_CONFIG_FILE` env 指定任意路径。接线后 stderr 仍会有一行
`ZCode Built-in missing` 警告（无害，自建 bigmodel provider 走 `~/.zcode/cli/config.json`），可忽略。

**坑 C — chrome-sandbox 权限丢失 → 桌面图标打不开**（3.15.1 新增，10-12 实证）：解压出的 `chrome-sandbox` 变成
`kai:kai 755`（原应为 root:root 4755 SUID）。Electron 启动时 SUID sandbox 检查失败直接自爆（SIGTRAP `The SUID sandbox
helper binary was found, but is not configured correctly`）——桌面图标点了没反应就是这个。CLI（`zcode -p`）和
launcher.sh 均带 `--no-sandbox`/node 直跑所以不受影响，只有 desktop 入口踩雷。修复：
```bash
sudo -n chown root:root ~/Applications/ZCode-app/chrome-sandbox
sudo -n chmod 4755 ~/Applications/ZCode-app/chrome-sandbox
```
⚠️ kernel `apparmor_restrict_unprivileged_userns=1` 时不能靠 `--no-sandbox` 兜底以外的 userns 路径，4755 是正解。

**从 agent shell 拉起桌面端（会话 env 提取，10-12 实证）**：agent shell 无会话 env 时直接跑报
`Authorization required, but no authorization protocol specified` + `Missing X server or $DISPLAY`（ozone X11
init 失败，随后退出路径上可能有次生 segfault——别被 SIGSEGV 带偏，真信号是这两行 ERROR）。会话 env 的正确
取法：`systemctl --user show-environment`（或 `/proc/<gnome-shell-pid>/environ`），现成脚本
`scripts/zcode-desktop-session-launch.sh`。⚠️ **禁手打日志/对话里被掩码的值**（如 `XAUTHORITY=***`）：
假值会让进程完成 deep-link 注册、`electron initialized` 后静默退出，与真故障难分（10-12 两次踩，浪费三轮排查）。
判活双信号：log `creating main window (app-ready)` + `ps` 树出现 `chrome-sandbox ... --type=zygote`。
桌面日志位置：`~/.zcode/v2/logs/YYYY-MM-DD.log`（日期断档 = 桌面端那几天没起来过，状态考古线索）。

**升级后验证序列**：`zcode --version` → `zcode doctor` → `zcode -p "回复OK" --json`（EXIT=0 + sessionId）→
yolo 建文件冒烟 → **桌面入口验证**（带会话 env 跑 `ZCode-app/zcode` 裸二进制，log 应见
`creating main window (app-ready)`；这也是坑 C 的检测点）。

## 背景

ZCode 以 Electron AppImage 形式分发。CLI wrapper (`~/.local/bin/zcode`) 指向解压后的 `ZCode-app/resources/glm/zcode.cjs`。升级 = 下载新 AppImage + 重新解压替换。

## 版本号体系

| 版本类型 | 示例 | 来源 |
|----------|------|------|
| App 版本 | 3.7.7 | AppImage 文件名 / 官网下载页 |
| CLI 子版本 | 0.16.3 | `zcode --version` |

两者独立，升级 App 不改变 CLI 子版本号。

## 发现最新版本

官网 `https://zcode.z.ai/cn` 底部「全部下载」区域列出所有平台最新版本。用浏览器工具获取：

```javascript
// 在浏览器 console 中提取 Linux x64 AppImage 下载链接
document.querySelector('a[href*="AppImage"][href*="linux"]')?.href
// → https://cdn-zcode.z.ai/zcode/electron/releases/3.7.7/linux-x64/ZCode-3.7.7-linux-x64.AppImage
```

CDN URL 规律（可直接构造）：
```
https://cdn-zcode.z.ai/zcode/electron/releases/<VERSION>/linux-x64/ZCode-<VERSION>-linux-x64.AppImage
```

## 完整升级序列 (2026-08-14 实操)

从 v3.7.6 (GLM-5.2) 升级到 v3.7.7 (GLM-5.3)：

```bash
cd ~/Applications

# 1. 下载
curl -L -o ZCode-3.7.7-linux-x64.AppImage \
  "https://cdn-zcode.z.ai/zcode/electron/releases/3.7.7/linux-x64/ZCode-3.7.7-linux-x64.AppImage"

# 2. 赋权
chmod +x ZCode-3.7.7-linux-x64.AppImage

# 3. 备份旧版
mv ZCode-app ZCode-app-3.7.6-backup

# 4. 解压新版 (--appimage-extract 输出到 squashfs-root/)
./ZCode-3.7.7-linux-x64.AppImage --appimage-extract

# 5. 重命名
mv squashfs-root ZCode-app

# 6. 验证
zcode --version
ls -la ZCode-app/resources/glm/zcode.cjs
```

## 模型切换

升级后如有新模型（如 GLM-5.3），编辑 `~/.zcode/cli/config.json`：

```json
{
  "model": "bigmodel/GLM-5.3",
  "provider": {
    "bigmodel": {
      "kind": "anthropic",
      "options": {
        "apiKey": "<key>",
        "baseURL": "https://open.bigmodel.cn/api/anthropic"
      },
      "models": {
        "GLM-5.3": { "limit": { "context": 1048576, "output": 131072 } },
        "GLM-5.2": { "limit": { "context": 1048576, "output": 131072 } }
      }
    }
  }
}
```

保留旧模型配置作为 fallback。

## 注意事项

- **GLM-5.3 在智谱 API 模型列表中可能延迟出现**：ZCode 作为官方 Harness 可能优先接入新模型，API `/v4/models` 端点更新有延迟。如果 `zcode -p` 调用报模型不存在，可能需要等 API 端正式上线。
- **CLI wrapper 不需要修改**：`~/.local/bin/zcode` 指向 `ZCode-app/resources/glm/zcode.cjs`，路径在解压替换后自动指向新版。
- **旧版备份不自动清理**：`ZCode-app-<OLD>-backup` 需要手动删除释放空间（每个约 180MB+）。
