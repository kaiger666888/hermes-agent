---
name: zcode-driver
description: "ZCode 老司机：通过 tmux 控制 ZCode CLI (智谱AI编码agent) 做自动化开发。在 tmux session 内启动 ZCode，自主完成代码修改、bug修复、功能开发任务。触发词: zcode老司机, zcode, zcode驱动, 智谱agent"
version: 1.3.0
author: Hermes Agent
license: MIT
platforms: [linux]
metadata:
  hermes:
    tags: [Coding-Agent, Delegation, tmux, ZCode, GLM, BigModel]
    related_skills: [gsd-claude-code, coding-agent, claude-code]
---

# ZCode 老司机

**触发词：zcode老司机, zcode, zcode驱动, 智谱agent**

通过 tmux 控制 ZCode CLI（智谱AI编码agent）自主完成开发任务。类似 glm老司机 控制 Claude Code，但目标是 ZCode。

## 概述

ZCode 是智谱AI的编码 agent（VSCode/Cursor 类 IDE 的 agent 后端），底层调用 GLM 模型（现役 glm-5.3-flash；⛔ glm-5.4 全机禁用——1220 Kai 令，禁选禁切，llm-gate deny 兜底；历史：GLM-5.3/glm-5.3-flash/5.2）。它有完整的 CLI 接口，支持 headless（非交互）模式执行开发任务。**已在生产环境完成首个修复任务（2026-08-14，P10 indextts25 ref 断链），链路验证可用**——见 `references/zcode-driver-p10-ref-fix-case.md`。

**当前版本（2026-10-12 升级验证）**：App 3.15.1 + CLI 0.16.9（0.16.5 → 0.16.9）。端到端冒烟通过（yolo 建文件 EXIT=0）。0.16.9 新 CLI 面：`--workflow-mode disabled|onDemand|alwaysOn`（动态工作流）+ `/dwf list|cancel|resume`、`--force-mcs`、`--memory-bench`、`guarded` 权限模式。⚠️ 3.15.1 起解压布局有**三处**必接线：playwright-core symlink + provider 配置 symlink + chrome-sandbox SUID 权限（见 Pitfall 11-12 与 upgrade-procedure 参考）。

| 对比项 | glm老司机 (CC+GLM) | zcode老司机 (ZCode CLI) |
|--------|-------------------|----------------------|
| Agent | Claude Code CLI | ZCode CLI (智谱原生) |
| Model | glm-5.3-flash (08-26切换, via Anthropic API) | glm-5.3-flash（1123 曾切 glm-5.4；⛔ glm-5.4 全机禁用 1220 Kai 令） |
| 启动 | `claude -p '...'` | `zcode -p '...'` |
| 权限跳过 | `--dangerously-skip-permissions` | `--mode yolo` |
| 工作目录 | `cd dir && claude ...` | `--cwd dir` |
| 交互模式 | `claude` (TUI) | `zcode` (TUI) 或 `zcode tui` |

## 环境要求

```bash
# ZCode CLI wrapper（已在 ~/.local/bin/zcode 创建）
# config 在 ~/.zcode/cli/config.json
# API key 复用 claude-glm 的 BigModel key
```

验证可用性：
```bash
zcode version    # 应输出 0.16.3+
zcode doctor     # 检查运行环境
```

## ZCode CLI 关键参数

| 参数 | 说明 |
|------|------|
| `-p, --print <prompt>` | 非交互模式：执行单个 prompt 后退出 |
| `--prompt <text>` | 同上（别名） |
| `--cwd <path>` | 指定工作目录 |
| `--mode <mode>` | 权限模式：`build` / `edit` / `plan` / `yolo`（默认 yolo for --prompt） |
| `--max-turns <n>` | 最大轮次 |
| `--locale <locale>` | UI 语言：`zh-CN` / `en-US` |
| `-c, --continue` | 恢复最近的 session |
| `--resume <sessionId>` | 按 sessionId 恢复 session |
| `--json` | 输出 JSON 格式 |
| `--verbose` | 详细日志 |
| `--attach <path>` | 附加文件 |

## 核心工作流

### Step 1: 写 prompt 到文件

```bash
PROMPT_FILE="/tmp/zcode-task-$(date +%s).md"
cat > "$PROMPT_FILE" << 'TASKEOF'
# 任务描述
<具体的开发任务>

## 要求
- 只修改相关文件
- 每个改动都要能解释原因
- 完成后输出 git diff 摘要
TASKEOF
```### Step 2: 启动 ZCode

**方案 A（推荐，CLI 0.16.5+）：`--json` 后台直跑，无需 tmux**：

```bash
PROJECT_DIR="/path/to/project"
LOG="/tmp/zcode-run-$(date +%s).log"

# 用 Hermes terminal(background=true, notify_on_complete=true) 执行：
cd "$PROJECT_DIR" && zcode -p "$(cat $PROMPT_FILE)" --mode yolo --locale zh-CN --json > "$LOG" 2>&1

# 完成通知到达后解析（正常输出是纯 JSON；若有噪声从后往前找最后的 '{'）：
python3 << PYEOF
import json
raw = open("$LOG").read()
try:
    d = json.loads(raw)
except json.JSONDecodeError:
    d, start = None, raw.rfind('{')
    while start != -1 and d is None:
        try: d = json.loads(raw[start:])
        except Exception: start = raw.rfind('{', 0, start)
print(d.get('response', ''))
print('tokens:', d.get('usage', {}).get('totalTokens'))
PYEOF
```

方案 A 收益：`response`=agent 结报全文、`usage`=token 成本、完成检测确定性（进程退出即完成）、彻底绕开 capture-pane buffer 盲区（Pitfall 9）。⚠️ timeout 放宽：flash 模型偶发请求失败自动重试，复杂任务别抠太紧（实测 browser 任务 28 次模型请求跑 280s+）。

**方案 B：tmux 交互观察**（Kai 要 attach 围观时用）：

```bash
TIMESTAMP=$(date +%s)
SESSION_NAME="zc-$(echo $TASK | head -c20 | tr ' ' '-' | tr -cd 'a-zA-Z0-9-')-${TIMESTAMP}"
PROJECT_DIR="/path/to/project"

# 启动纯 bash tmux session
tmux new-session -d -s "$SESSION_NAME" -x 200 -y 50

# 发送 zcode 命令
tmux send-keys -t "$SESSION_NAME" "zcode -p \"\$(cat $PROMPT_FILE)\" --cwd $PROJECT_DIR --mode yolo" Enter
```

> **PITFALL**: 和 Claude Code 一样，`tmux new-session -d -s S "command"` 直接带命令会 silent-exit。必须先启动纯 bash，再 `send-keys` 发命令。

### Step 3: 监控进度

```bash
# 检查是否在运行
tmux list-panes -t "$SESSION_NAME" -F '#{pane_current_command}'
# "node" = 运行中, "bash"/"zsh" = 已退出

# 查看最新输出
tmux capture-pane -t "$SESSION_NAME" -p -S -50
```

### Step 4: 完成 + 清理

```bash
# 检查结果
tmux capture-pane -t "$SESSION_NAME" -p -S -100

# 审查 git diff
cd $PROJECT_DIR && git diff --stat HEAD

# 延迟清理（30分钟后 kill session）
# 不立即 kill，给 Kai 时间 attach 查看
```

## 快速启动模板

当 Kai 说 "zcode老司机" 时，立即执行：

```bash
# 1. 准备 prompt
PROMPT_FILE="/tmp/zcode-task-$(date +%s).md"
cat > "$PROMPT_FILE" << 'EOF'
<任务内容>
EOF

# 2. 启动 tmux session
SESSION="zc-$(head -c4 /dev/urandom | xxd -p)"
tmux new-session -d -s "$SESSION" -x 200 -y 50
tmux send-keys -t "$SESSION" "zcode -p \"\$(cat $PROMPT_FILE)\" --cwd <PROJECT_DIR> --mode yolo --locale zh-CN" Enter

# 3. 设置 cron 监控
# 4. 报告 session 名 + attach 命令
echo "ZCode 老司机已启动！"
echo "Session: $SESSION"
echo "查看: tmux attach -t $SESSION"
```

## Cron 监控模板

**方案 A（`--json` 后台直跑）不需要 cron 监控**——`terminal(background=true, notify_on_complete=true)` 完成即通知，解析 log 拿结报。仅在 tmux 方案 B 时用下面的 cron：

```python
# 用 cronjob 工具创建
# schedule: "2m" (每2分钟)
# prompt 内容：
"""
检查 ZCode 老司机进度 <SESSION_NAME>：
1. tmux has-session -t <SESSION_NAME> 2>/dev/null 确认是否运行
2. 运行中 → 不打扰，仅查文件系统变化（git status --short / 目标文件 ls）
3. pane_current_command 不是 zcode-cli → 任务已结束
   a. 检查 git diff --stat HEAD 看改动
   b. 发送完成通知
   c. 创建30min延迟清理 cron
   d. 禁用本监控 cron
4. 无实质变化 → 不发消息
"""
```

## 快速启动模板（方案 A 完整版）

当 Kai 说 "zcode老司机" 时，默认走方案 A：

```bash
# 1. 准备 prompt
PROMPT_FILE="/tmp/zcode-task-$(date +%s).md"
cat > "$PROMPT_FILE" << 'EOF'
<任务内容>
EOF

# 2. Hermes terminal(background=true, notify_on_complete=true) 执行：
#    cd <PROJECT_DIR> && zcode -p "$(cat $PROMPT_FILE)" --mode yolo --locale zh-CN --json > /tmp/zcode-run.log 2>&1
#    （复杂任务加 --max-turns 上限控制；需限定工具面时加 --allowed-tools/--disallowed-tools）

# 3. 完成通知后解析 log → 汇报 response + token 用量 + git diff 审验
# 4. 报告 Kai
```

## 多棒链式接力（工件闸门）

大批拆多棒（前棒产共享模块+前半工件、后棒产后半+汇总页类）时，单 background bash 串行接力，段间用**工件存在性**做闸门：

```bash
cd <REPO> && zcode -p "$(cat order_a.md)" --mode yolo --locale zh-CN --json > run_a.log 2>&1; echo "EXIT_A=$?" >> run_a.log
ls <A棒末工件> >/dev/null 2>&1 && zcode -p "$(cat order_b.md)" --mode yolo --locale zh-CN --json > run_b.log 2>&1; echo "EXIT_B=$?" >> run_b.log
```

- 闸门判 `ls` 不判 EXIT——EXIT=0 零工件 = 空转棒，工件在位才是真完成（与 429 守卫的「rc=0 且工件断言」同律）。
- 下游工单自带前置断言双保险：开工前断言上游工件+共享件在位，缺任一输出 `WAIT_FOR_<上游>` 标记退出，**禁自补上游的活**（自行补造绕过上游自验链，两棒职责边界即失守）。
- 完成哨兵：后台轮询尾棒 log 的 `EXIT_<尾棒>=` 标记 + `kill -0 <壳PID>` 判壳存活，2 分钟步进足够；哨兵醒来按工件清单验收，禁裸等固定 sleep。

## 与 glm老司机的协作

**生产实战案例**：`references/zcode-driver-p10-ref-fix-case.md` — 首个 ZCode 老司机生产任务（P10 indextts25 ref 断链修复）完整链路：prompt 五段模板、cron 监控、tmux buffer 盲区用文件系统变化判断进度、验收 checklist。

ZCode 和 Claude Code 可以并行工作在不同 tmux session 中：

| 场景 | 推荐 |
|------|------|
| 需要 GSD 完整工作流 | glm老司机 (CC + GSD slash commands) |
| 智谱原生 agent 能力 | zcode老司机 |
| 需要多文件复杂重构 | glm老司机 (GSD batch) |
| 快速单文件修改 | zcode老司机 (更轻量) |
| 需要中文原生理解 | zcode老司机 (GLM 中文优势) |

## 「App 连不上 coding plan」诊断入口

CLI 正常但桌面端 coding plan 连不上 = **双通道拓扑问题**：CLI 走 API-key 直连 bigmodel，App 走 OAuth 账号通道（zcode.z.ai 订阅判定 + bigmodel getCustomerInfo）。老 token 长期不刷新会被服务端风控**静默拦截（200+空body 而非 401）**。取证流程、风控签名判读、credentials.json 解密格式与重登修复见 `references/zcode-oauth-credential-forensics.md`；配套解密器 `scripts/zcode-cred-decrypt.py`。

## 关键配置

### ~/.zcode/cli/config.json

```json
{
  "model": "bigmodel/glm-5.3-flash",
  "provider": {
    "bigmodel": {
      "kind": "anthropic",
      "options": {
        "apiKey": "<BigModel API key>",
        "baseURL": "https://open.bigmodel.cn/api/anthropic"
      },
      "models": {
        "GLM-5.2": {
          "limit": { "context": 1048576, "output": 131072 }
        },
        "GLM-5.3": {
          "limit": { "context": 1048576, "output": 131072 }
        },
        "glm-5.3-flash": {
          "limit": { "context": 1048576, "output": 131072 }
        },
        "glm-5.4": {
          "limit": { "context": 1048576, "output": 131072 }
        }
      }
    }
  }
}
```

> **注意**：`kind` 字段是 **required**，缺少会导致 "Model config is missing" 错误。

### 切换默认模型（验证流程，每次切模型照此走）

1. **端点探针先行**：直接 curl anthropic 端点测新模型名（加 `--noproxy '*'`），响应正常才动手改配置——provider 模板/官方发布不卡新模型可用性，端点吃名字就能用
2. **改两处**：`model` 字段 + `models` 列表加新条目（旧条目保留为 fallback，勿删）
3. **E2E 冒烟**：`zcode -p "只回复:OK" --json` 前台跑，确认 response 正常且 EXIT=0
4. **同步本 SKILL.md**：对比表、config 模板、切换历史三处

> **⚠️ `--json` 输出是多行 pretty JSON，禁 `| tail -1` 接管道**：CLI 按行 pretty 打印，`tail -1` 只拿到收尾的 `}`，JSON 解析必得空对象（假「探针失败」）。全量重定向到文件再整体解析（解析容错 = 从后往前找最后一个可解析的 `{`）。

> **⚠️ Token 预算看 projection，不看 config 声明**：`models.limit.context` 里的声明值（如 1048576）不是真实会话窗口——实测 glm-5.4 声明 1M，`--json` 的 `projection.contextWindow` 实报 **200000**。派长任务时按冒烟拿到的 projection 值做预算，勿按配置声明估。
> **⚠️ 真源仓同步律**：runtime `~/.hermes/skills/autonomous-ai-agents/zcode-driver/` 是真目录拷贝非 symlink——改 runtime 后必须 cp 回仓 commit+push，改仓后必须 cp 回 runtime（新会话才生效），防漂移。归属判定与 fork push 细则见 `software-development/kais-skills-repo` §真源仓两种。
> **⚠️ 使用纪律两条件**：①zcode 默认请求面额度大（单任务耗 token 10⁷ 量级正常），成本敏感任务先议预算再发车；②工单里 audio/、out/ 类相对路径易被司机当成 repo 根下路径去搜——工单引用项目子目录时一律写全相对路径（如 `episodes/<ep>/audio/`），零上下文司机在根下找不到会白烧一轮侦察（自纠偏合法但费时）。
> **2026-11-23 切换**：default 模型改为 `glm-5.4`（当时 Kai 指令；已随 1220 令废止）。
> ⛔ **2026-12-20 Kai 硬令：glm-5.4 全机禁用**——zcode 侧禁切禁选；config 须保持 flash；自报探针回 GLM-5.4 = 服务端映射异常 → 停派并报 Kai，禁按旧 Pitfall14「config 对齐现实」切过去。
> **2026-11-30 切回**：Kai 指令 default 回 `glm-5.3-flash`（E2E 冒烟通过）。~~glm-5.4 保留在 models 列表可随时切~~（⛔ 1220 令废止：glm-5.4 全机禁用，models 存档条目禁选）。
> **实测 contextWindow=200000**（--json projection 实报）：config models 里的 1M limit 只是声明，会话真实窗口以服务端返回为准——长任务 token 预算按 ~200K 规划。
> **2026-08-27 切换**：default 模型从 `GLM-5.3` 改为 `glm-5.3-flash`（与 ~/.claude-glm CC profile 对齐）。模型名区分大小写，与 glm老司机 settings.json 的 `ANTHROPIC_DEFAULT_OPUS_MODEL=glm-5.3-flash` 同源同端点，已端到端实测（zcode -p 创建文件任务 EXIT=0）。`GLM-5.2`/`GLM-5.3` 保留为 fallback 条目。
> **真源位置与双拷贝同步**：本 skill 真源已入库 hermes-agent fork 仓 `skills/autonomous-ai-agents/zcode-driver/`（remote 名 `fork`、分支 main）；runtime `~/.hermes/skills/autonomous-ai-agents/zcode-driver/` 是**真目录拷贝非 symlink**——改 runtime 后必须 cp 回仓 commit+push，改仓后必须 cp 回 runtime（新会话才生效），防漂移。归属判定与 fork push 细则见 `software-development/kais-skills-repo` §真源仓两种。

### ~/.local/bin/zcode (CLI wrapper)

```bash
#!/bin/bash
export GLM_BINARY_PATH="/home/kai/Applications/ZCode-app/resources/glm/zcode.cjs"
export ZCODE_AGENT_WORKDIR="/home/kai/Applications/ZCode-app/resources"
exec node /home/kai/Applications/ZCode-app/resources/glm/zcode.cjs "$@"
```

## ZCode 特有功能

- **Skills**: `zcode skills list` — 列出本地 skills（3.10.1 实测 23 个，来自官方 plugin 生态）
- **Plugins**: `zcode plugins list` — 列出插件（官方源 zcode-plugins-official：browser-use / document-skills / skill-creator / zcode-guide / github / android-emulator / ios-simulator / restore-legacy-sessions 等，按需 enable）
- **Slash commands**: `/help`, `/compact`, `/mode`, `/model`, `/mcp`, `/login`, `/new`, `/resume`, `/rewind`（checkpoint 恢复工作区文件）, `/fork`（从 checkpoint 分叉新 session）, `/expert`（专家工作流）, `/skill`, `/goal`
- **Session 持久化**: `--resume <sessionId>` 或 `-c` 恢复之前的工作
- **app-server 模式**: `zcode app-server` — stdio 协议服务器（可被其他工具集成）
- **Headless 浏览器**: `--browser-use headless --browser-executable <chrome路径>` — CLI 层浏览器控制
- **工具白/黑名单**: `--allowed-tools` / `--disallowed-tools` 精确控制 headless 任务可用工具
- **目标注入**: `--target <text>` 在 headless 模式设置 session goal；`--max-turns` 控制轮次上限

## 版本升级

当 Kai 要求升级 ZCode 时，按以下流程操作。详见 `references/zcode-upgrade-procedure.md`。

### 查看当前版本

```bash
zcode --version          # CLI 子版本 (如 0.16.3)
ls ~/Applications/ZCode-*.AppImage  # App 版本文件名含主版本
```

### 升级步骤

1. **查最新版本** — 打开 `https://zcode.z.ai/cn`，底部「全部下载」区域列出所有平台最新版本号 + 下载链接
2. **提取 AppImage URL** — CDN 格式：`https://cdn-zcode.z.ai/zcode/electron/releases/<VERSION>/linux-x64/ZCode-<VERSION>-linux-x64.AppImage`
3. **下载 + 替换**：
   ```bash
   cd ~/Applications
   curl -L -o ZCode-<NEW>-linux-x64.AppImage "<CDN_URL>"
   chmod +x ZCode-<NEW>-linux-x64.AppImage
   mv ZCode-app ZCode-app-<OLD>-backup       # 备份旧版
   ./ZCode-<NEW>-linux-x64.AppImage --appimage-extract  # 解压到 squashfs-root/
   mv squashfs-root ZCode-app
   ```
4. **验证（完整序列）**：`zcode --version` → **三步接线**（playwright-core symlink / provider 配置 symlink / chrome-sandbox 4755，3.15.1 起每次解压升级必做）→ `zcode doctor` → CLI 冒烟（`zcode -p "回复OK" --json`）→ **桌面入口验证**（会话 env 跑裸 ELF，log 见 `creating main window`）。⚠️ CLI 冒烟通过 ≠ 桌面端能启动——两者失败面不同（见 Pitfall 12）。详见 `references/zcode-upgrade-procedure.md` §3.15.1
5. **更新模型配置**：如有新模型（如 GLM-5.3），编辑 `~/.zcode/cli/config.json` 的 `model` 字段和 `models` 列表

> **注意**：ZCode App 版本（如 3.7.7）和 CLI 子版本（如 0.16.3）是独立的版本号。**2026-08-29 起注意：3.10.1 起 CLI 子版本随 App 一起更新（0.16.3→0.16.5），升级后要重新核对 CLI 面变化。**

### 3.7.7 → 3.10.1 新功能速览（2026-08-29 更新日志实读）

| 版本 | 关键新能力 |
|------|-----------|
| 3.8.1 | 算力闲时 5h 额度重置；工作区级 Hooks 配置；插件市场；内置浏览器录屏；docx/pdf/xlsx/pptx 文档能力增强；PPT 自动预览 |
| 3.9.1 | 默认展示思考过程+实时耗时 |
| 3.9.2 | **GLM-5.3-Flash 多模态模型**；Computer Use（电脑控制）；浏览器优先复用已有标签页 |
| 3.10.1 | Weekend Plan 免费领取；提示词模板插件一键安装；输入框技能快捷入口；思考轨迹可搜索；MCP 协议版本配置；回合结束执行摘要+耗时；登录回调修复（Linux OAuth 死循环或有救） |

### 3.10.1 CLI 面实测新增（0.16.5）

- 新 CLI 选项：`--browser-use headless`、`--browser-executable`、`--surface terminal|desktop`、`--target`、`--target-replace`、`--allowed-tools/--disallowed-tools`、`--settings`
- 新 slash 命令：`/rewind`（checkpoint 恢复工作区文件）、`/fork`（从 checkpoint 分叉 session）、`/expert`（专家工作流）、`/skill`、`/goal`、`/mcp`
- 官方插件生态 `zcode-plugins-official`：browser-use（headless 浏览器控制）、document-skills、skill-creator、zcode-guide（hooks/mcp/plugins/commands 自诊断 skills）、github（codespace/commit）、android-emulator、ios-simulator

## 3.10.1 / CLI 0.16.5 实测发现（2026-08-29 探索）

### ⭐ `--json` 输出 = tmux buffer 盲区的终极解法
`zcode -p "..." --json` 返回结构化 JSON：`sessionId` / `response`（最终回复全文）/ `usage`（token 明细）/ `projection`（状态+contextWindow）。**老司机监控从此不需要 capture-pane**——headless 任务直接前台跑 `--json` 拿结构化结果，或后台跑完读完整输出。实测 response 字段含 agent 的完整结报。

### headless 浏览器（`--browser-use headless`）
- 语法：`zcode -p "..." --browser-use headless --browser-executable /usr/bin/google-chrome --mode yolo`
- **首次运行必踩**：报 `Managed headless Chromium is unavailable: failed to load the pinned Playwright runtime`——CLI 路径缺 playwright-core 包。修复：把全局 playwright-core symlink 到 `/home/kai/Applications/ZCode-app/resources/glm/node_modules/`（2026-08-29 实测 ZCode 自己完成此修复，升级/解压替换后 node_modules/ 被清空需重做）。修复后端到端通过（打开 example.com 读标题成功）。
- 架构：browser 能力是 **skill 驱动**（browser-use plugin 的 control-browser skill 注入 prompt），非原生工具。
- ⚠️ 首次调用偶发模型请求网络抖动导致 turn cancelled——别用激进 timeout（实测 280s 跑完 28 次模型请求）。

### `--disallowed-tools` 黑名单语义
- 机制生效：列出的工具确实从模型工具列表移除。
- **坑：Edit 可新建文件**（Claude Code 语义里 Edit 只能改已有文件，ZCode 的 Edit 兼具新建）。禁写文件要 `--disallowed-tools "Write Edit Bash"` 三连禁。单个禁 Write 会被 Edit 绕过。
- 配套 `--allowed-tools` 白名单可用于最小权限派工。

### 版本号体系变化
3.10.1 起 CLI 子版本随 App 一起更新（0.16.3→0.16.5，史上首次），升级后需重新核对 CLI 面（help 输出）。

### 桌面启动与 Wayland 会话环境（2026-10-12 实证）
桌面图标路径 = 直接跑 `ZCode-app/zcode` ELF（desktop entry Exec=）。两个拦路虎：
1. **会话 env**：Hermes shell 无 DISPLAY/XAUTHORITY/WAYLAND_DISPLAY；且工具输出会把 XAUTHORITY 掩码（`***`、`/run/u...I2W3`）——**手打掩码值 = 必败**（假 X 认证 → ozone "Missing X server" → SIGSEGV，是干扰项不是根因）。正确做法 = 从 `systemctl --user show-environment` 程序化解析，勿内联手打（Hermes 对含裸 `'` 的命令会 eval 报 EOF，长命令写脚本文件跑）。现成启动器：`scripts/zcode-session-launch.sh`
2. **chrome-sandbox SUID**：见 Pitfall 12

## Pitfalls

1. **Electron binary 在 headless 环境崩溃** — 必须用 `node zcode.cjs` 而非直接运行 Electron binary。launcher.sh 启动的 Electron 在无 X server 时崩溃。

2. **config.json 的 kind 字段必须存在** — provider 配置必须包含 `"kind": "anthropic"`，否则 ZCode 无法识别 provider 类型。

3. **API key 来源** — 复用 claude-glm 的 BigModel API key (`~/.claude-glm/settings.json` 中的 `ANTHROPIC_AUTH_TOKEN`)。

4. **tmux 启动方式** — 不要在 `tmux new-session -d -s S "command"` 中直接带命令。先启动 bash，再 `send-keys`。

5. **长 prompt 处理** — 超过 ~800 字节的 prompt 写到文件再 `cat | zcode -p`，避免 shell quoting 问题。或用 `zcode -p "$(cat /tmp/prompt.md)"` 格式。

7. **完成检测** — `pane_current_command` 返回 `zcode-cli`（运行中）或 `bash`/`zsh`（已退出）。实测确认是 `zcode-cli` 不是 `node`。

8. **Linux 上 `zcode://` OAuth 回调失败（HEADLESS/远程环境）** — ZCode Desktop app 在 Linux 上注册 `zcode://` 自定义协议**始终失败**（日志：`[deep-link] 注册协议失败 { scheme: 'zcode' }`）。浏览器完成授权后回调 `zcode://oauth/callback?authCode=...&state=...` 无法到达 Desktop app，导致 OAuth 登录死循环（`oauth.startOAuth` → `oauth.cancelPending` 反复）。**解决方案**: 从浏览器地址栏复制完整的 `zcode://oauth/callback?authCode=...&state=...` URL，然后手动传给正在运行的 ZCode 实例：
   ```bash
   DISPLAY=:0 "/home/kai/Applications/ZCode-app/zcode" --no-sandbox \
     "zcode://oauth/callback?authCode=YOUR_CODE&state=YOUR_STATE"
   ```
   Electron 的 second-instance 机制会把 URL 转发给主实例，日志显示 `OAuth 回调路由成功`。详见 `references/zcode-oauth-linux-fix.md`。

9. **运行中 zcode-cli 的 tmux capture-pane 几乎无输出**（2026-08-14 实测）：工作期间 `capture-pane -S -40` 只回显启动命令，无任何进度信息（输出 buffer 严重，与 CC `-p` 同病）。判断进度看文件系统变化——目标 repo `git status --short`、新文件出现（如测试文件）、`git log`。完成检测仍可靠：`pane_current_command` = `zcode-cli`（运行中）/ `bash`（已退出）。配 cron 监控时让监控脚本查文件系统而非 capture-pane 输出。

9. **headless `-p` 模式 tmux 输出全程 buffer** — 任务运行期间 `tmux capture-pane` 可能始终只显示启动命令行（CLI stdout 严重 buffer），不代表卡死。进度判断靠**文件系统变化**（`git status --short` / 目标文件 `ls -la` / 新测试文件出现），`pane_current_command == zcode-cli` 只用于存活检测。小修复任务 zcode 会按 prompt 指示直接在分支上 commit——验收 = `git log` + 跑相关测试，不等 pane 输出。

10. **诊断对称信号：CC 报「model 不存在」而 zcode 同 shell 正常** — shell 带 `http_proxy=127.0.0.1:15721`（cc-switch）时 CC 连 BigModel 会被代理 CONNECT 404 拦死、假报模型不存在；node 默认不读 http_proxy 所以 zcode 不受影响。遇到这个组合先查代理层（`env -i` 干净环境复测 CC），别改模型配置。ZCode 侧确认模型可用性用 curl 直连须加 `--noproxy '*'`（2026-08-27）。

11. **3.15.1 解压替换后 `-p` 直接 EXIT=1** — 报 `无法定位 CLI ZCode Built-in Provider Config`：新版内置 provider 模板打在 `resources/config/provider/zcode-builtin.json`，CLI 却找 `resources/glm/provider/`，解压布局错位。修复 = 相对 symlink 接线；同批还要重做 playwright-core symlink（node_modules 被解压清空）。两步完整命令与升级后验证序列见 `references/zcode-upgrade-procedure.md` §3.15.1（2026-10-12 实证）。

12. **chrome-sandbox 权限丢失 → 桌面图标打不开（CLI 却正常）** — 解压出的 `chrome-sandbox` 是 kai:kai 755，Electron SUID sandbox 检查失败自爆（SIGTRAP "The SUID sandbox helper binary was found, but is not configured correctly"）。CLI/launcher.sh 因 `--no-sandbox`/node 直跑不受影响——「老司机能用 ≠ 桌面端能开」。修复：`sudo -n chown root:root chrome-sandbox && sudo -n chmod 4755 chrome-sandbox`。验证进程树应见 `chrome-sandbox ... --type=zygote`。

13. **OAuth 老化被 WAF 静默拦截 → App coding plan 整体失联（CLI 正常）**（2026-10-12 定谳）：App 侧 `entitled:false / availability:unknown` + 日志刷 `project_token_request_failed` / `coding_plan_system_busy`，但 API-key 直连模型全通。决定性判别（凭据解密 + getCustomerInfo 探针）与重登修复（`zcode login bigmodel --no-browser` 无超时常驻）详见 `references/zcode-off-peak-diagnosis.md` §OAuth 老化。要点：credentials 无 refresh_token 时不自动续期，~2 个月老 token 会被服务端按「异常活动」拦号；App 不热加载凭据，重登后须重启。

14. **点名模型 ≠ config 字段对上就完事：生产批发车前双确认模型身份** — config `model` 字段只证明 CLI 请求面，服务端实际路由以实测自报为准：`zcode -p "用一句话报出你当前的模型名" --json` 看 response 文本（实报形如 `account:bigmodel-individual-coding-plan/GLM-5.4`，~6s 成本）。Kai 点名「要确认用的模型是 X」是 dispatch 前置硬门：config 读取 + 自报探针双证一致才发车——`只回复:ZC_OK` 冒烟只证通道健康，不证模型身份，别拿它顶替。⚠️ 探针解析坑（1202 实证）：`--json` 是多行 pretty JSON，`| tail -1` 只拿到尾行 `}` 必解析失败——全量落文件再解析。同日实证：config=bigmodel/glm-5.3-flash + 自报=GLM-5.3-Flash 双证一致发车全批正确。会话中途 Kai 令「继续用 zcode 老司机，确保切好模型 X」= 同一双证门照跑（config 字段已对也要跑自报探针，两证独立）。**双证不一致时 config 无胜算，现实以自报为准**：服务端可能已把旧模型名静默映射到新模型（1210 实录 config=flash 自报=GLM-5.4）——处置=config 显式改成自报核实到的现实模型再发车。⛔ 1220 令例外：自报为 **GLM-5.4** 一律停派报 Kai，不得按本条把 config 切向 glm-5.4（全机禁用）。

15. **headless 批撞 bigmodel 429 限流（配额窗拒）** — `-p` 批 EXIT=1、run.json 尾部错误对象带 `responseStatus: 429`、目标工件零落盘 = coding plan 配额窗拒（晚间高发，非 prompt/工单病；429 在客户端重试耗尽后才退出，单轮可跑数分钟才报）。识别后禁手等禁降级：挂退避接力器循环重发（~180s 间隔、上限 ~40 轮），SUCCESS 判定 = rc=0 **且工件断言命中**（rc=0 零工件 = 空转轮，继续退避）；秒拒轮 <1min 退回，单轮跑满 ~10min = 窗已开、车在干活（守卫心跳期不误判卡死）。现成脚本 `scripts/zcode_429_guard.sh`（调用方先 cd 仓库根，参数化工单/log/工件断言）。

16. **守卫壳被 gateway 重启杀 ≠ 司机活白干**（1202 zc6 批实证）— zcode_429_guard.sh 后台进程遇 Hermes gateway 重启/会话回收会 GUARD_EXIT=143(killed)，但司机 zcode 子进程可能已完成并落盘工件。恢复序：先盘点工件（work.log 尾部/目标文件内容断言），司机已 PASS 则只做 operator 独立复核，禁盲目重发车——work.log 会记「接手先查 log 确认已完成」，重复派发产生复验噪声轮。

17. **60-publish-review.sh 大媒体 VPS 自种截断病**（1202 v4.1 批定谳，zc6 修复）— `curl -m 300` 硬超时把 ≥50MB 种媒体截断在半途（58MB 只到 53MB）+ `SKIP(已有)` 只查 `-s` 非空不查大小 → 半截文件被误 SKIP 永远缺，③字节对账 ✗ 验收禁交付。修复四条款：`-C - --retry 3` 断点续传 + `--speed-time 30 --speed-limit 10240` 涓流判活替硬超时 + SKIP 改字节级(==)判 + 种后 stat 自证三轮重试 SEED_FAIL=1。修后真发车复跑：full_v41.mp4 58366891B 跨端 size+md5 双证一致（fff3376a48…）、页面 VPS 200。工装路径 /home/kai/derp-deploy/（非 git 仓，改动留 .bak-日期）。⚠️ 跨端对账以交付页 HTML 实际引用的文件名为准——factory 的 faststart 重封装会改件名（本地母带 fe_full_v41.mp4 → 镜像实存 full_v41.mp4），拿本地母带名直查镜像会误判「文件缺失」；先 grep 页引用名再对账。续传红利：截断件下次跑发布器会被 `-C -` 自动补齐而非误 SKIP——「镜像偏小/缺失」先重跑发布器复验再开诊断，禁上来就查根因。

18. **停批/杀车的孤儿清理序** — 杀守卫壳（zcode_429_guard.sh）≠ 杀司机：kill 守卫后 zcode 子进程仍在飞继续烧配额，必须 `ps aux | grep '[z]code'` 点名 PID 逐个 kill。禁 `pkill -f "<工单关键词>"` 宽 pattern 清理——pattern 会匹配执行命令自身的 shell 链，SIGTERM 自杀带走整条命令（含后续清场步骤）。弃跑批的清场纪律：工作日志改名归档（`_v1_<原因>.log`）非删除，工件目录整删前先确认无 PASS 工件（防误删可收货遗产）。

## 动态工作流（/workflow · dwf）

3.15.1 起 CLI 带 `--workflow-mode disabled|onDemand|alwaysOn`（默认 disabled）+ `/dwf list|cancel|resume`。模型现场写 `.dwf.ts` 脚本（`export const meta` + agent()/parallel()/pipeline()/phase()）编排子代理并行。⚠️ 一次编排拉 N 个子代理，coding plan 配额数倍～数十倍消耗——建议 onDemand 手动触发勿开 alwaysOn。脚本 API/参数表/作用域/hole() 交互暂停全录：`references/zcode-dynamic-workflows.md`。

12. **CLI 冒烟通过 ≠ 桌面端能启动（chrome-sandbox SUID 权限）** — `zcode -p` 走 node 直跑不碰 Electron sandbox，桌面图标 exec 裸 `ZCode-app/zcode` ELF 则要求 `chrome-sandbox` 为 root:root 4755；解压升级后权限回落 kai:kai 755 → Electron SIGTRAP 自爆（`The SUID sandbox helper binary ... not configured correctly`），图标点了没反应。修复：`sudo chown root:root && sudo chmod 4755`。同坑延伸：agent shell 无会话 env，直接拉桌面端必报 `Authorization required`+`Missing X server`——DISPLAY/XAUTHORITY/WAYLAND_DISPLAY 从 `systemctl --user show-environment` 程序化提取（现成脚本 `scripts/zcode-desktop-session-launch.sh`），**禁手打日志里被掩码的值**（假 XAUTHORITY → deep-link 注册后静默退出的混淆假象，10-12 两次踩）。判活双信号：log `creating main window (app-ready)` + 进程树出现 `chrome-sandbox ... --type=zygote`。

## 闲时任务 / 自动化

ZCode 内置两套自动化系统（agent tool 层，非 CLI 命令）。详见 `references/zcode-automation-system.md`。Off-Peak 诊断详见 `references/zcode-off-peak-diagnosis.md`，运维操作（提交/监控/取消/串行解卡）详见 `references/zcode-off-peak-operations.md`。OAuth 回调修复详见 `references/zcode-oauth-linux-fix.md`。桌面 GUI 自动化详见 `references/desktop-gui-automation.md`。

### Cron Automation（定时任务）
ZCode agent 可在 prompt 中调用 `CronCreate` tool 创建持久化定时任务，存储在 SQLite `~/.zcode/v2/tasks-index.sqlite` 的 `automations` 表中。支持标准 cron 表达式、delayMinutes 相对延迟、interval 间隔。任务在 ZCode 重启后恢复。

### Off-Peak Task（闲时排队）
闲时排队执行系统：用户提交任务 → 排队 → 服务端分配 ticket → 空闲时调度执行 → 通知。使用特殊 provider `offpeak-idle-plan`，走智谱服务端闲时算力通道。需要 ZCode 进程常驻 + 服务端支持。

### 在 zcode老司机中的推荐方案
- **方案 A**: 在 prompt 中指示 ZCode 调 CronCreate（ZCode 内部调度，需 ZCode 常驻）
- **方案 C（推荐）**: Hermes cronjob 外部触发 `zcode -p`（不依赖 ZCode 内部调度）

### Off-Peak 模式 — ✅ 已端到端实测可用 (2026-08-14)

**状态：可用。** 前提：Coding Plan 订阅 + OAuth 登录成功 + Desktop app 常驻运行。

**OAuth 回调坑（Linux）**：ZCode Desktop 注册 `zcode://` 协议失败（`注册协议失败 { scheme: 'zcode' }`），浏览器授权后回调到不了 app。**修复**（已验证两次）：
```bash
DISPLAY=:0 "/home/kai/Applications/ZCode-app/zcode" --no-sandbox "zcode://oauth/callback?authCode=XXX&state=YYY"
```
Electron second-instance 机制转发给主实例。authCode 有效期短，授权后立即执行。

**激活验证**：`~/.zcode/v2/config.json` 中 `builtin:bigmodel-coding-plan` 的 `enabled=true`、`systemDisabledReason` 不存在、apiKey 非空。⚠️ 日志中 `hasActiveStartPlan:false` 是 start-plan（另一产品）的检查，与 coding-plan 无关，勿被误导。

**提交架构**（host 源码逆向 + 实测，channel `off-peak-task` 走 Electron MessagePort 外部无法直连）：
1. `POST https://zcode.z.ai/api/v1/off-peak/ticket` `{task_id}` — 鉴权=本地 credentials.json 解密 jwt (AES-256-GCM, key=sha256("zcode-credential-fallback:linux:{HOME}:{USER}")) + x-coding-plan-api-key
2. INSERT `off_peak_tasks` 表 (status=queued, schedulable=ticket ready?1:0)
3. App 内 scheduler (20s tick) + host sync cycle (5s) 自动接管 → 模型走 `offpeak-idle-plan/GLM-5.3` → settle + 通知

**⚠️ 最关键坑：permissionMode 必须 `yolo`（或 `auto`）**。UI 表单默认 `build` 无人值守会卡工具审批，LLM 返回 Write 调用但文件永不落盘、任务停在 running。yolo 实测完整闭环。

**现成脚本**：`/home/kai/zcode-task/offpeak_submit.py`（takeTicket+INSERT，复刻 UI，未绕付费墙）。服务端 API：GET `/ticket/availability`、POST `/ticket`、POST `/ticket/status`、POST `/ticket/{id}/settle`。错误码 3101 无资格/3103 配额/3102,3001 过期/3105,429 重试。排队 position~16，~40s ready；ticket active_deadline ~80min 过期自动 requeue。CLI `-p` 和 `zcode app-server` 均无提交命令（sendText 的 offPeakTaskId 只是执行段参数）。

详细报告：`/home/kai/zcode-task/OFFPEAK-GUI-REPORT.md`

### 桌面 GUI 自动化 (2026-08-14 交付；2026-08-29 Wayland 迁移更新)
### 桌面 GUI 自动化 (2026-08-14 交付；⚠️ 2026-08-29 已重写为 v2 Wayland 版)

**⚠️ 本机 8/23 重启后已切 Wayland session**——下述 v1 X11 命令模式（xdotool/import）对原生 Wayland 窗口失效。**v2 栈（portal 截图 + ydotool 1.0.4 + udev ID_INPUT_MOUSE 规则）已打通 80%**，含五层故障链修复、click 编码表（0xC0=完整左键）、两个调试脚本。**详见 `references/desktop-gui-automation.md` v2 章节（权威）**，遗留一步坐标标定（x=2328, vy=15 疑似已命中日历弹窗，待截图确认）。

v1 工具：`/home/kai/zcode-task/gui-agent.py` — screenshot/click/mousemove/type_text/key/find_window/activate_window，纯标准库+subprocess 调 xdotool+ImageMagick，DISPLAY=:0。

**Off-Peak 运维（提交/监控/取消/解卡）详见 `references/zcode-off-peak-operations.md`**。要点：任务**串行执行**——一个卡在 running 的任务（典型：build 模式审批挂起）会阻塞全部 queued 任务，直到取消或 ticket ~80min 到期；解卡=复刻官方 cancelTask（UPDATE status='cancelled' + POST `/ticket/{id}/settle` {"outcome":"cancelled"}），settle 成功后 20s 内下一个任务被接管（实测验证）。

**前置条件检查清单**（修正版 2026-08-14）:
1. Desktop app 正在运行 (`ps aux | grep ZCode`)
2. `coding-plan-subscription.getOffPeakClientConfig` RPC 成功（查日志）
3. `v2/config.json` 中 `builtin:bigmodel-coding-plan` 的 `enabled=true`、`systemDisabledReason` 不存在、apiKey 非空 ← **这才是权威判据**
4. OAuth 登录成功（见 Pitfall #8 的回调修复）

> ⚠️ **不要用 `hasActiveStartPlan` 判断 Off-Peak 可用性**。它是 start-plan（另一产品）的检查项；本机实测 coding-plan 完全激活、Off-Peak 全链路跑通时，日志中 `hasActiveStartPlan: false` 依然存在。

**诊断命令**（Off-Peak 不可用时按序执行）:
```bash
# 1. Desktop app 是否在跑
ps aux | grep -E "ZCode|zcode-host" | grep -v grep

# 2. provider 启用状态（权威判据）
python3 -c "
import json, os
cfg = json.load(open(os.path.expanduser('~/.zcode/v2/config.json')))
p = cfg['provider'].get('builtin:bigmodel-coding-plan', {})
print('enabled:', p.get('enabled'))
print('disabled reason:', p.get('systemDisabledReason', 'none'))
print('apiKey set:', bool(p.get('options', {}).get('apiKey')))
"

# 3. off-peak 调度痕迹
grep -E "off-peak dispatch|off-peak-task.list" ~/.zcode/v2/logs/$(date +%Y-%m-%d).log | tail -3

# 4. 任务排队/执行状态
sqlite3 ~/.zcode/v2/tasks-index.sqlite "SELECT off_peak_task_id, status, permission_mode, schedulable FROM off_peak_tasks ORDER BY created_at DESC;"
```

## Web Remote（remote/v4 远程接管）日志判读

Desktop App「远程接管」功能：生成 `https://zcode.z.ai/remote/v4?sid=...&hash=...` 链接，浏览器打开即实时操控本机 agent 会话。判读入口 `~/.zcode/v2/logs/<date>.log` 搜 `web-remote-control`：

- **状态机**：`authenticating → waiting_terminal → paired`（`pairStatus:matched` = 配对成功）；随后 `attaching workspace bridge ... workspace=<dir>` 表示接管面已挂到该目录
- **瞬时降级自愈签名**：`raw relay bridge degraded ... reasonCode=remote.rpcFrame.replayGraceExceeded` → 数十秒后新的 `attaching workspace bridge`（bridgeSessionId 换代）= 已自动恢复，无需干预
- **安全**：URL 的 `hash` 参数即会话凭据本体，勿外传；链接随会话失效
- 诊断「远程连不上」：先查日志有无 `paired`，无则链接已过期/被取消，重新从 App 生成
