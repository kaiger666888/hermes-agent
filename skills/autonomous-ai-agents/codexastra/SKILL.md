---
name: codexastra
description: "codexastra关键词：调度codex用gpt-6.3-astra按任务自动选强度发车。"
version: 1.0.0
author: Hermes Agent
license: MIT
platforms: [linux]
metadata:
  hermes:
    tags: [Codex, Astra, coding-agent, dispatch]
    category: autonomous-ai-agents
    related_skills: [autonomous-ai-agents/codex-driver, orchestration/kais-cto]
---

# codexastra — Codex Astra 自动调档发车

**触发词：codexastra, codexastra跑, astra发车, astra司机**

Kai 说「codexastra 跑X」时走本 skill：调度 OpenAI Codex CLI 使用 **gpt-6.3-astra**（模型钉死），reasoning effort 按任务类型**自动选档**，无需 Kai 点档。

## 调度语义

| 维度 | 值 |
|---|---|
| Agent | codex CLI（0.177+，nvm node bin） |
| 模型 | **gpt-6.3-astra 钉死**（`--profile cto`，profile 真源 `~/.codex/cto.config.toml`） |
| effort | 自动选档（工单分类器），可显式覆盖 |
| 守卫 | `~/.hermes/scripts/codexastra_driver.sh`（分类包装器，底层=`kais_cto_driver.sh`） |
| 通道 | openai 池走 api.openai.com，守卫内置 mihomo 7890 代理前置 |
| 退出码 | 0=成功；86=上游配额/拒绝；91=codex 非零；90=环境/参数错误 |

底层守卫复用 `kais_cto_driver.sh`（proxy 前置 / 86 改判 / resume 链 / 沙箱审批双覆写全继承），禁另写守卫防漂移。模型身份以日志头 `model: gpt-6.3-astra` 行为准（astra 自报模型名不可信，对称身份双确认律）。

## 快速启动（Kai 说「codexastra 跑X」时）

```bash
# 1. 写工单（可选：头行写「模式: <M>」显式钉档，见调档表）
PROMPT=/tmp/codexastra-$(date +%s).md
cat > $PROMPT <<'EOF'
<任务内容 + 验收标准>
EOF

# 1.5（可选）干跑看选档结果，零配额：
/home/kai/.hermes/scripts/codexastra_driver.sh --classify-only $PROMPT

# 2. 发车：Hermes terminal(background=true, notify=true)
/home/kai/.hermes/scripts/codexastra_driver.sh $PROMPT /tmp/codexastra-run.log <WORKDIR>

# 3. 冒烟（约 75s 后一次）：日志头 model 行 + effort 行 + 进程活 + 日志在涨
# 4. 收车：grep -E 'SESSION_ID|DRIVER_EXIT' /tmp/codexastra-run.log + 工件闸验收
```

## effort 自动选档

分类器两级判定：**①工单「模式:」头优先**（前 15 行，`模式: X` / `Mode: X`）→ **②关键词启发**（全文首中即定）→ 缺省 high。发工单时把任务形态写成模式头是最可靠的钉档方式。

| 工单形态 | 模式头 | 关键词族 | effort |
|---|---|---|---|
| 快问快答、单点澄清、探针冒烟 | CONSULT | 只回复/一句话/单点澄清 | **low** |
| 常规咨询、代码解读、机械实施 | （缺省） | — | **high** |
| 调研、评审、根因、选型、代码审查 | RESEARCH / REVIEW | 调研/评审/根因/RCA/选型/对比 | **xhigh** |
| 全局规划、重构方案、架构设计、仲裁、拆单 | PLAN / ARBITRATE / EXECUTE / DIRECT-EDIT | 规划族/仲裁/拆单 | **max** |
| 持续监督、持续推理、重审 | SUPERVISE / RETHINK | persistent/持续推理/重审 | **persistent**（24h 预算，慎用） |

显式覆盖：第 4 参直接给档位（`low|medium|high|xhigh|max|persistent`），跳过分类器。升档规则与降档禁律对称 kais-cto（交付不达验收升一档重发；连升两档停机报 Kai）。

## 续会话

```bash
# 上一棒日志 grep 'SESSION_ID:' 取 sid，续作工单只写缺口交付物
CODEXASTRA_SESSION_ID=<sid> /home/kai/.hermes/scripts/codexastra_driver.sh \
  $PROMPT /tmp/codexastra-run2.log <WORKDIR>
```

resume 链全继承（`-m gpt-6.3-astra` 显式钉模、`-c model_provider` 等坑由底层守卫处理）。

## 与 kais-cto 的分工

| | codexastra | orchestration/kais-cto |
|---|---|---|
| 定位 | 通用 astra 棒（编码/咨询/调研/实施） | CTO 身份专项（决策/规划/裁决） |
| 工单头 | 无身份要求，直接写任务 | 必带 CTO 身份+模式契约+交付物路径 |
| effort | 自动选档 | 按模式契约选档 |
| 状态外置 | 无强制 | `<WORKDIR>/cto/` 三件套 |

架构决策/技术仲裁/发布质量判断类任务**仍走 kais-cto**（身份与决策产物纪律在那边）；codexastra 是轻入口，别把 CTO 专项工单降格到这里。

## 收车纪律

工件闸、会话头双确认、禁改区审计、commit 盘点、429 退避接力、坑全量（PATH/stdin/沙箱覆写/守卫热编辑/pkill 自匹配等）**沿用 codex-driver skill 不复读**。本 skill 特有三条：

1. **选档只作初筛**：自动选档偏低时（high 棒反复空转/浅答），先查工单是否该带模式头，再显式升档重发；禁自动档反复重试烧配额。
2. **--classify-only 先干跑**：拿不准档位时先零配额看分类结果，再决定直发还是改工单。
3. **persistent 自动档慎用**：24h 预算档只在工单明确持续监督/重审语义时才会被选到；误选立即停车查工单措辞。

## 版本

- v1.0.0（2026-12-19）：首版。守卫 `codexastra_driver.sh` 落地（分类器 10 离线用例全过 + E2E 冒烟 astra 通道真跑验证），三拷贝纪律同 codex-driver（`~/.hermes/scripts/` + 本 skill `scripts/` + hermes-agent 仓侧）。
