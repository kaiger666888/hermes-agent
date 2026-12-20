# Codex 多模型路由（任务级分流）

四层路由机制（官方 config-reference + 0.177 本体核证）：

| 层级 | 配置键 | 路由语义 |
|---|---|---|
| 会话/调用级 | `--profile <p>` / `-m <model>` / `-c model_reasoning_effort=<档>` | 每次调用选模型与强度 |
| 子代理角色级 | `[agents.<角色>]`：`config_file`（独立 TOML 层：模型+强度+权限）、`description`（编排器据此按任务自动选角色）；`agents.default_subagent_model` 兜底。⚠️ **子代理继承父会话的 provider/权限/MCP——config_file 切不了 provider**（官方子代理文档实证）：同 provider 内分角色用此层；跨 provider 调度必须开独立 codex 进程（`--profile` 多进程） | 同 provider 多角色分流 |
| 专项任务级 | `review_model`（评审；**不自动升强度**，沿用当前会话档——终审要升档必须独立新会话显式 `-m`/`-c`）、memories extract/consolidation model、`plan_mode_reasoning_effort`。⚠️ 0.177 无 `compact_model`（strict 加载报 unknown field）；压缩控制=`model_auto_compact_token_limit`（阈值）+`compact_prompt`（摘要要求），廉价摘要独立跑 light profile | 评审/压缩/记忆等功能任务分流 |
| 模型目录级 | models.json 的 `model_specialty` / `supported_reasoning_levels` / `service_tiers` | 同端点多模型按特长参与路由 |

强度档位官方口径：`low / medium / high / xhigh / max / ultra`（可用档随模型能力而定）。

## GLM 侧适配

- `/api/v1` 同口多模型通用（目录 4 项，flash 实跑验证）→ 同 provider 内角色分流成立；**跨 provider（智谱↔ChatGPT 账号）子代理切不了 provider——唯一正道是独立进程双通道**（operator 按任务档位选 `--profile`），即 codex 老司机现役形态。
- **现役池拍板（Kai 令）**：GLM 位=`glm-5.3-flash + max`；glm-5.3 / glm-5.4 出池禁用；账号池 luna 系（gpt-6-luna / gpt-5.6-luna）出池禁用。调度选型一律从现役池取，禁引用旧推荐组合。
- 专项任务级（评审/守护类）在第三方 Responses 端点的生效性**未逐一探针**：官方门控字样（如 Encrypted MCP review requires OpenAI Responses）提示部分特性疑似 OpenAI 后端专属——启用前先用小任务探针验证，勿假设全绿。

## 模型池枚举真值法

- 唯一真值 = `codex debug models`（或 app-server `model/list`）：逐模型返回可见性/默认档/支持强度/上下文窗。**禁凭记忆或网文猜模型名**——隐藏态≠可手动调用，目录仍在≠未退役。
- ChatGPT 账号通道快照（随账号目录变动，以实时枚举为准）：9 个选择器可见 + 4 个 hide。调度主力（现役池）：`gpt-6.3-astra`（唯一全六档 low→ultra，架构+终审）、`gpt-6.2-sol`（low→ultra，日常）；luna 系已拍板出池；`gpt-5.5` 已退役——发现残留在 `review_model` 即换 astra/xhigh 独立会话终审。
- 智谱通道 effort 档语义（minimal/none 等）未与智谱公布档位逐一对表，按探针实测为准。

## 四档调度映射（质量保持的成本调度）

| 档位 | 判定信号 | 模型×强度 | 升级/停机条件 |
|---|---|---|---|
| 轻量改动 | 注释/拼写/机械替换/已知报错定位，易复核 | glm-5.3-flash/max（智谱池现役档，资料允许外发时）或 gpt-6.2-sol/low（仅账号池时） | diff 必查+跑相关检查；涉行为变化或无证据即升常规 |
| 常规开发 | 单模块缺陷/清晰功能/局部测试 | gpt-6.2-sol/low 起步，多步用 medium；独立调查可外包 glm-5.3-flash/max（独立只读进程） | 测试反复失败/影响面扩大/接口含糊 → 升 high 或转架构档 |
| 复杂架构 | 跨服务契约/关键重构/权限隔离/并发一致性/数据迁移/不可逆操作 | gpt-6.3-astra/xhigh 起步，单项难题升 max | **禁降档**；不变量+备选方案+回滚步骤必备，契约测试+迁移演练 |
| 最终评审 | 合并/发布前最终 diff（含轻量改动） | astra/xhigh **独立新会话只读审**；重大争议升 max | 对照基线+需求+原始 diff；证据缺失或模型不可用即暂停合并 |

**红线律**：先识别终审与高风险再看变更大小（一行权限判断也按架构档处理）；架构/关键重构/终审禁止因限额、排队、超时自动降档——强模型不可用时保留现场等恢复或交负责人，禁跳过原定验收；必要测试与人工审批设为受保护分支合并条件；模型回 OK ≠ 验收通过。

**成本口径**：节省集中在重复检索/整理/草稿类工序；终审升档会增加总用量——禁承诺具体节省比例，落地前做项目级对照（基线 vs 混编，同一任务集逐项过质量门）。

**执行形态**：固定组合写 profile（通用 `-c` 已标弃用；effort 覆盖在同线程后续轮次持续生效，用完须恢复或另起线程）。

## 现役部署形态（已落地并探针验证）

- `~/.codex/roles/`：`glm-scan.toml`（ZAI+flash+max+read-only，只读调查/草稿，输出带 文件:行号 证据）、`oai-scan.toml` / `oai-check.toml`（openai+gpt-6.2-sol+medium 只读，调用点扫描 / 测试缺口核查）——同池 fan-out 专用，角色文件各写全 model+effort+sandbox。
- `~/.codex/light.config.toml`（ZAI+flash+max+read-only，轻量只读相）、`~/.codex/final.config.toml`（openai+astra+xhigh+read-only，终审独立会话）——read-only 相 profile 禁带 danger-full-access。
- `config.toml` 末尾 `[agents]` 注册块指向上述角色（`max_concurrent_threads_per_session=2`）；增改角色=新建角色文件+注册块追加，既有行禁动。
- 分工律：跨池调度（选 profile/通道）归 Hermes 编排层；同池 phase 内并行归 codex `[agents]` fan-out——两层各管各的，角色文件不写跨池语义。

