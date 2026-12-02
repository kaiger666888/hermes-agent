---
name: codex-driver
description: "Codex 老司机：codex CLI+glm-5.3-flash 守卫派工，听召唤发车。"
version: 1.0.0
author: Hermes Agent
license: MIT
platforms: [linux]
metadata:
  hermes:
    tags: [Coding-Agent, Delegation, Codex, GLM, BigModel]
    related_skills: [glm-driver-dispatch, autonomous-ai-agents/zcode-driver, openclaw-core/gsd-claude-code]
---

# Codex 老司机

**触发词：codex老司机, codex驱动, codex跑**

**When to Use**：Kai 点名「codex老司机」跑开发任务时；或需要 Responses 协议生态工具链、轻量单文件改动、与 glm/zcode 老司机并行分兵时。复杂 GSD 工作流归 glm老司机，智谱原生生态归 zcode老司机。

OpenAI Codex CLI（本机 0.139.0，nvm node v24.13.0）由 glm-5.3-flash 驱动，走智谱 **原生 Responses 协议**端点 `open.bigmodel.cn/api/v1`——无需 Responses→Chat 转换代理。2026-12-02 端到端定谳（探针 200 + codex exec agent 循环 + 守卫启动器 E2E DRIVER_EXIT_0）。

## 三老司机对比

| | glm老司机 | zcode老司机 | codex老司机 |
|---|---|---|---|
| Agent | Claude Code | ZCode CLI | Codex CLI 0.139 |
| 模型 | glm-5.3-flash | glm-5.4 | glm-5.3-flash |
| 协议 | Anthropic messages | anthropic kind | **OpenAI Responses**（`/api/v1`） |
| 启动 | `claude -p` | `zcode -p` | `codex --profile glm exec` |
| 权限 | `--dangerously-skip-permissions` | `--mode yolo` | profile 内 `approval_policy="never"` |
| 驱动器 | `~/.hermes/scripts/glm_driver.sh` | zcode_429_guard.sh | `~/.hermes/scripts/codex_driver.sh` |
| 适用 | GSD 工作流/复杂重构 | 智谱原生生态/多模态 | Responses 生态工具链/轻量派工 |

## 配置真源（三件套）

1. `~/.codex/glm.config.toml` — profile 真源。0.139 语义：`--profile glm` 读独立文件 `glm.config.toml`；主 config 里的 legacy `[profiles.glm]` 表会**硬报错拒绝启动**（12-02 实踩，已迁出）。
2. `~/.codex/models.json` — 模型目录。**glm-5.3-flash slug 必须在此声明**，官方默认目录只有 glm-5.4/glm-5-turbo。`model_catalog_json` 字段指路。
3. `~/.hermes/scripts/codex_driver.sh` — 守卫启动器，用法对称 glm_driver.sh：`codex_driver.sh <prompt_file> <log_file> [workdir]`，退出码 0=成功 / 86=上游拒绝(日志特征 grep 改判) / 91=codex 非零 / 90=环境错。内置 PATH 守卫（codex 不在默认 PATH）。版本化拷贝在本地 `scripts/codex_driver.sh`，改动须双向同步。

> **⚠️ 双拷贝同步义务**：本 skill 属 bundled 类别——runtime（`~/.hermes/skills/autonomous-ai-agents/codex-driver/`）与真源仓（`/data/workspace/hermes-agent/skills/autonomous-ai-agents/codex-driver/`）是两份独立文件。改任一侧后必须 cp 回另一侧 + 仓侧 commit+push（remote `fork`，分支 `main`），防漂移（对称 zcode-driver 同款条款）。

config.toml 关键字段：`base_url="https://open.bigmodel.cn/api/v1"` + `wire_api="responses"` + `experimental_bearer_token`；`model_context_window=262144`、`model_reasoning_effort="minimal"`、`approval_policy="never"`、`sandbox_mode="danger-full-access"`。

API key 单一真源 = `~/.hermes/config.yaml` 的 zhipu key（与其他 GLM 老司机同源）。

## 快速启动（Kai 说「codex老司机 跑X」时）

```bash
# 1. 写工单
PROMPT=/tmp/codex-task-$(date +%s).md
cat > $PROMPT <<'EOF'
<任务内容 + 验收标准>
EOF

# 2. Hermes terminal(background=true, notify_on_complete=true) 执行：
/home/kai/.hermes/scripts/codex_driver.sh $PROMPT /tmp/codex-run.log <PROJECT_DIR>

# 3. 完成通知后：tail log 看 DRIVER_EXIT_N + 最终回复 + tokens used；git diff / 工件断言验收
```

长 prompt 写文件（驱动器固定发 `Read <prompt_file> and execute`，flash 自己会 cat）。多棒链式接力用**工件存在性**闸门（对称 zcode-driver：判工件在位不判 EXIT，rc=0 零工件=空转棒）。

## 切换模型流程（每次换模型照走）

1. **端点探针先行**：`curl -sS https://open.bigmodel.cn/api/v1/responses -H "Authorization: Bearer $KEY" -d '{"model":"<名>","input":"回复ok","stream":false}'` — 200 才动手
2. `models.json` 加 slug 条目（context_window 按实测，勿抄声明值）
3. `glm.config.toml` 改 `model`
4. E2E 冒烟：`codex --profile glm exec --skip-git-repo-check "只回复CX_OK"`，EXIT=0 且回复正常
5. 同步本 SKILL.md（对比表 + 模型行 + 切换历史）

> 模型身份双确认律（对称 zcode-driver Pitfall 14）：`只回复CX_OK` 只证通道不证身份——点名模型时加发「自报你用的模型名」探针，flash 会自报 `glm-5.3-flash`。

## Pitfalls（12-02 定谳）

1. **⭐ reasoning_effort 继承挂死**：profile 不写 `model_reasoning_effort` 会继承主 config 顶层的 `xhigh`（gpt-5.5 的设定）→ flash 被迫超高推理档，简单任务也长考到 timeout（12-02 实录：RC=124，10 分钟零产出零报错）。profile 必须显式 `model_reasoning_effort = "minimal"`。**挂死特征：会话头打印 `reasoning effort: xhigh`**。
2. **Responses-only**：codex ≥0.134 删除 wire_api="chat"，配置直接报错；智谱 chat 口（`/api/v1/chat/completions`）对 flash 返 403 model_access_denied——**只有 `/api/v1/responses` 原生吃 flash**（200 实测）。网上旧教程的代理转换方案（codex-glm-proxy 等）对本代际已无必要。
3. **profile 语义**：0.139 要求独立 `<profile>.config.toml`；主 config 内 `[profiles.x]` legacy 表 = 启动即报错。
4. **PATH**：codex 只在 `~/.nvm/versions/node/v24.13.0/bin/`，默认 PATH 无——驱动器已内置导出。
5. **CODEX_HOME 覆盖**：`~/.codex/config.toml` 顶层 model=gpt-5.5/qch1 中转。**不带 `--profile glm` 会静默用 gpt-5.5**（12-02 首跑实录）。检查 session 头的 model/provider 行即知有没有走对。
6. **bubblewrap 沙箱**：headless 环境 Linux 沙箱要 userns，报 `needs access to create user namespaces` + 重连循环 → profile 用 `sandbox_mode = "danger-full-access"`（配 approval never；派工前确认 workdir 可信）。
7. **stdin**：`codex exec` 在无 tty 时读 stdin 挂起——驱动器/后台调用必须 `</dev/null`。
8. **上游拒绝特征**（86 改判 grep 串）：`Request rejected / 429 / usage limit / rate limit / quota / ERROR: Reconnecting / stream disconnected / unexpected status`。
9. **flash 无 reasoning 档**：models.json 里 `supported_reasoning_levels: []` 生效时 TUI 显示 effort: none；minimal 档仅是防继承保险，不影响。

## 切换历史

- 2026-12-02：建链定谳。glm-5.3-flash via `/api/v1` Responses，E2E（文件创建 agent 循环）+ 守卫驱动器双绿。context_window 实配 262144（探针未压上限，长任务按 ~200K 预算）。
