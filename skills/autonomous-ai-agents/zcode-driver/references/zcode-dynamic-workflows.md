# ZCode 动态工作流 (Dynamic Workflow / dwf) — 源码挖掘笔记

来源：CLI bundle `zcode.cjs` + app.asar 字符串考古（2026-10-12，App 3.15.1 / CLI 0.16.9）。官方文档缺位，本文件为机制真相。

## 是什么

「让模型用脚本编排大量子代理并行工作，处理复杂任务、交付专业结果」。模型现场生成自含式 TypeScript 工作流脚本（`.dwf.ts`），用 `agent()` / `parallel()` / `pipeline()` / `phase()` 原语编排子代理执行图；UI 实时渲染阶段图（phases + alongside 并行标记 + holes）与 agentsWorking 计数。

## 开关与触发

- CLI：`--workflow-mode disabled|onDemand|alwaysOn`（默认 disabled。disabled 下调用报 "Dynamic workflows are disabled in this session. Restart with --workflow-mode onDemand or --workflow-mode alwaysOn"）
- env：`ZCODE_DYNAMIC_WORKFLOW_MODE`
- App：设置 → 动态工作流（关闭 / 通过命令启用 / 始终开启；alwaysOn = 模型可根据意图自主启动）
- onDemand 语义：只有用户输入 `/workflow` 才运行新工作流；Agent 工具描述内置规则「用户明确要求 workflow（'use a workflow' / '使用 workflow' / '用工作流'）时 CreateWorkflow 工具是强制的，任务再小也不许降级」
- 管理：`/dwf list`、`/dwf cancel [runId]`、`/dwf resume <runId>`

## Workflow 工具参数（模型面 schema 实读）

| 参数 | 说明 |
|---|---|
| `script` | 自含脚本，≤512KB；必须以 `export const meta = { name, description, phases }` **纯字面量**开头（禁止计算值），正文用 agent()/parallel()/pipeline()/phase() |
| `scriptPath` | 磁盘脚本路径，优先级最高（> script > name）。每次调用都会把脚本持久化到 session 目录并在工具结果里返回路径——**迭代 = Edit 该文件后同 scriptPath 重发**，不必重发全文 |
| `name` | 预定义工作流名（内置或 `.zcode/workflows/` 下） |
| `args` | 暴露为脚本全局 `args` 的 JSON 值。必须传真 JSON 值而非字符串化 JSON（字符串会让 `args.filter`/`args.map` 炸） |
| `resumeFromRunId` | 格式 `wf_[a-z0-9-]{6,}`；未改动 (prompt, opts) 的 agent() 调用命中缓存秒回，只有编辑/新增的重跑；仅同 session 可用；先 TaskStop 旧 run |
| `title` / `description` | 忽略——写进脚本的 meta 块 |

## 脚本落盘与作用域

- 项目级 `.zcode/workflows/*.dwf.ts`；全局 `~/.zcode/workflows/`；草稿 `.zcode/workflow-drafts/`
- 名字：`^[A-Za-z0-9_.-]+$`，≤64 字符，不能全是点
- meta 可含 `whenToUse`；args 声明 `{type: string|number|boolean|json, description, required, default}`
- 作用域 project|global，项目遮蔽全局（hides_global / hidden_by_project）
- SaveWorkflow 工具把 run 存成模板；「提升为全局」五步法（内置 prompt）：读脚本理解因果结构（哪些子代理、顺序、交接）→ 找出 repo 绑定点（路径/命令/目录布局/命名/分支）→ 抽成 args 声明或改写为项目中性表述 → SaveWorkflow scope:global → 总结概括了什么；本质绑定项目则要求说明原因并停
- **类型检查门**：脚本必须过 TS 编译才执行；失败 → 编译反馈回模型修（"Typecheck did not pass, so nothing ran"），存档版同理

## 交互暂停：hole()

- `hole<T>(name, prompt?, body?)` —— **显式类型参数必须**（类型 = 填坑编译契约，推断 unknown 无契约）；名字在 holes + phase 标记间唯一；必须 await
- 填坑一次成型：循环体内的 hole 每次迭代都跑已填 body；body 在 hole 处编译、能看到之前所有绑定，但**禁止读 hole 之后才声明的量**（编译器报错）
- UI：waiting hole 状态（open/waiting）；通知给出 run draft 路径；固定逻辑可先 `EvalWorkflowSnippet` 排练

## 运行面

- runId `wf_*` 前缀；生命周期事件 `workflow.lifecycle`: actor-spawned / run-settled（带 agentId + childSessionId）
- 后台工作 kinds：bash / subagent / workflow
- 并发与模型可调：`{subagent_model, max_concurrency, concurrency_ceiling}`（≤64 模型名）；run 级 amend（subagentModel from/to、maxConcurrency from/to、ceiling）
- 会话投影 workflowRuns：最多展示 4 个（running 优先，其余按 endedAt 排序）；phase 项 `{name, status: pending|running|done|failed, alongside[], hole: open|waiting}`

## 与 Agent 工具的边界

- Agent/Task（Claude Code 兼容别名）= 单个子代理（sync 完成或 async_launched + outputFile 轮询）
- Workflow = 多子代理编排脚本；用户点名 workflow 时必须走 Workflow/CreateWorkflow

## Kai 使用提示

- **费额度**：一次编排并行拉 N 个子代理，coding plan 配额数倍～数十倍消耗。建议 `--workflow-mode onDemand` + 显式 `/workflow` 触发，勿开 alwaysOn 放闸
- 好用场景：多仓并行调研对比、批量逐镜处理、多臂 A/B 汇总——与 kmc 批次驱动同构
