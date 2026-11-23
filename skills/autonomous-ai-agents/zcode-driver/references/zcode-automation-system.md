# ZCode 闲时任务 / 自动化系统

逆向自 ZCode v3.7.6 / CLI v0.16.3 源码 (zcode.cjs) + SQLite schema。2026-08-13 调研。

## 概览

ZCode 有两套自动化系统，都是 agent tool 层实现（不是 CLI 子命令）：

| 系统 | 机制 | SQLite 表 | 需要常驻 |
|------|------|-----------|----------|
| Cron Automation | 定时排程 (cron/delay/interval) | `automations` | ✅ ZCode 进程 |
| Off-Peak Task | 闲时排队 (server ticket) | `off_peak_tasks` | ✅ ZCode + 服务端 |

## Cron Automation

### Agent Tools (4个)

| Tool | 功能 |
|------|------|
| `CronCreate` | 创建定时任务 |
| `CronList` | 列出所有定时任务 |
| `CronUpdate` | 更新任务参数 |
| `CronDelete` | 删除任务 |

### CronCreate 参数

```typescript
{
  prompt: string,           // 自包含执行指令（禁止嵌套创建 cron）
  title: string,            // 保留用户自然语言时间描述
  cron?: string,            // 标准5字段 cron (本地时区)
  delayMinutes?: number,    // 相对延迟（"8分钟后"=8）
  recurring?: boolean,      // true=无限(默认), false=有限次
  maxRuns?: number,         // 最大执行次数 (recurring=false 时)
  intervalUnit?: "minute"|"hourly"|"daily"|"weekly"|"monthly"|"yearly",
  interval?: number,        // 1-200，与 intervalUnit 配合
  model?: string,           // 指定模型
  mode?: "build"|"edit"|"plan"|"yolo",
  thoughtLevel?: string,
  botDeliveryTarget?: {     // 完成通知
    provider: "feishu"|"lark"|"weixin",
    botId: string,
    providerUserId: string,
    chatType: "private"|"group"
  }
}
```

### 关键约束

- `cron` 和 `delayMinutes` 互斥
- `intervalUnit` 和 `interval` 必须同时设置
- `recurring=true` 不能配 `maxRuns`
- 定时任务的 tool denylist 自动加入 `CronCreate`（防止嵌套）
- `concurrentSafe: false` — 不能并发执行
- `needsApproval: true` — 但 `--mode yolo` 下跳过

### 数据库 schema (automations 表)

```sql
CREATE TABLE automations (
  automation_id TEXT PRIMARY KEY,
  title TEXT, cron_expr TEXT, prompt TEXT,
  model TEXT, provider TEXT, mode TEXT, thought_level TEXT,
  workspace_key TEXT, workspace_path TEXT, workspace_identity TEXT,
  target_task_id TEXT, bot_delivery_target TEXT,
  location_kind TEXT DEFAULT 'local',
  recurring INTEGER DEFAULT 1, max_runs INTEGER,
  schedule_rule TEXT, schedule_edited_by_user INTEGER DEFAULT 0,
  run_count INTEGER DEFAULT 0, scheduled_run_count INTEGER DEFAULT 0,
  enabled INTEGER DEFAULT 1,
  lifecycle_status TEXT DEFAULT 'active',  -- active|completed|failed|paused
  next_run_at INTEGER, last_run_at INTEGER,
  running INTEGER DEFAULT 0, claimed_at INTEGER,
  dispatch_status TEXT DEFAULT 'idle',  -- idle|claimed|running
  dispatch_attempts INTEGER DEFAULT 0, retry_at INTEGER,
  last_error TEXT,
  created_at INTEGER, updated_at INTEGER
);
```

### automation_runs 表（执行历史）

```sql
CREATE TABLE automation_runs (
  run_id TEXT PRIMARY KEY,
  automation_id TEXT,
  workspace_key TEXT,
  scheduled_at INTEGER,
  trigger TEXT DEFAULT 'schedule',  -- schedule|manual
  dispatch_status TEXT DEFAULT 'claimed',
  outcome TEXT,                      -- success|failure|cancelled
  session_id TEXT,
  error TEXT,
  attempts INTEGER DEFAULT 0,
  created_at INTEGER, updated_at INTEGER
);
```

## Off-Peak Task（闲时排队）

### 架构

```
用户提交闲时任务 → off_peak_tasks 表 (status=queued)
→ 服务端分配 ticket (server_ticket_id)
→ off-peak scheduler 轮询 → 空闲触发 (off-peak-scheduler-wake-request)
→ agent 执行 (off-peak-run, offPeakRunType=init|resume)
→ 结果通知 (botDeliveryTarget)
```

### 特殊 provider

使用 `offpeak-idle-plan` provider，走智谱服务端闲时算力通道（非本地模型）。

### 错误处理 (resolveOffPeakFailureDecision)

| Provider Error | 处理 |
|----------------|------|
| 3102 / 3001 | ticket 过期 (permanent) |
| 3105 / HTTP 429 | 排队等待，延迟 60s-5min (transient) |

### 数据库 schema (off_peak_tasks 表)

```sql
CREATE TABLE off_peak_tasks (
  off_peak_task_id TEXT PRIMARY KEY,
  server_ticket_id TEXT,
  title TEXT, conversation_id TEXT, session_id TEXT,
  prompt TEXT, permission_mode TEXT,
  model TEXT, thought_level TEXT,
  workspace_key TEXT, workspace_path TEXT, workspace_identity TEXT,
  status TEXT,                     -- queued|running|completed|failed
  queued_at INTEGER, started_at INTEGER, ended_at INTEGER,
  failure_reason TEXT, files_changed INTEGER, settled_at INTEGER,
  registered_at INTEGER,
  schedulable INTEGER DEFAULT 0,
  queue_position INTEGER, next_poll_at INTEGER,
  claim_running INTEGER DEFAULT 0, claimed_at INTEGER,
  attempt_count INTEGER DEFAULT 0, last_error TEXT,
  created_at INTEGER, updated_at INTEGER
);
```

## CLI 可用性

| 功能 | CLI `-p` 模式 | Desktop app |
|------|--------------|-------------|
| CronCreate/List/Update/Delete | ✅ agent tool | ✅ UI + agent |
| Off-Peak Task | ❌ CLI 不经过 ZCode Protocol | ✅ (需 Coding Plan + 服务端验证) |
| Cron scheduler 常驻调度 | ❌ CLI 退出即停 | ✅ |

**关键限制**: Cron scheduler 需要 ZCode 进程常驻。CLI `-p` 模式执行完即退出，不会持续调度。要让定时任务持续运行，需要：
1. ZCode Desktop app 保持打开
2. 或 `zcode tui` 在 tmux 中保持运行
3. 或用 Hermes cronjob 外部触发 `zcode -p`（推荐，不依赖 ZCode 内部调度）

**Off-Peak 详细诊断**: 见 `references/zcode-off-peak-diagnosis.md`（源码逆向 + 诊断命令 + provider 体系）。

## 查看现有自动化任务

```bash
# 查看所有定时任务
sqlite3 ~/.zcode/v2/tasks-index.sqlite "SELECT automation_id, title, cron_expr, lifecycle_status, enabled FROM automations;"

# 查看执行历史
sqlite3 ~/.zcode/v2/tasks-index.sqlite "SELECT run_id, automation_id, trigger, outcome, error FROM automation_runs ORDER BY created_at DESC LIMIT 10;"

# 查看闲时排队任务
sqlite3 ~/.zcode/v2/tasks-index.sqlite "SELECT off_peak_task_id, title, status, queue_position FROM off_peak_tasks;"
```
