# ZCode Off-Peak 运维手册（提交 / 监控 / 取消 / 解卡）

2026-08-14 端到端实测验证（OAuth 修复后）。诊断流程见 `zcode-off-peak-diagnosis.md`，OAuth 回调修复见 `zcode-oauth-linux-fix.md`。

## 提交（复刻 UI 两步）

现成脚本：`/home/kai/zcode-task/offpeak_submit.py`。核心流程：

1. `GET /api/v1/off-peak/ticket/availability` → 确认 `can_take_number: true`
2. `POST https://zcode.z.ai/api/v1/off-peak/ticket` body `{task_id}` → 返回 `{ticket_id, state: queued|ready, position, next_poll_after}`
3. INSERT `~/.zcode/v2/tasks-index.sqlite` 表 `off_peak_tasks`（status='queued', schedulable = ticket.state=="ready" ? 1 : 0）
4. 无需 IPC 通知 App：scheduler（20s tick）+ host sync cycle（5s 轮询 ticket state）双向收敛于共享 DB

**鉴权**（两个 header）：
- `Authorization: Bearer <jwt>` — 从 `~/.zcode/v2/credentials.json` 的 `zcodejwttoken` 解密（AES-256-GCM；key = sha256(f"zcode-credential-fallback:linux:{HOME}:{USER}")，需 `cryptography` 包）
- `x-coding-plan-api-key: <apiKey>` — 从 `~/.zcode/v2/config.json` → `provider["builtin:bigmodel-coding-plan"].options.apiKey`

**draft 关键字段**：
- `permissionMode`: **必须 `yolo`（或 `auto`）**。UI 默认 `build` 在无人值守时 Write 工具审批无人放行 → LLM 已返回写文件调用但文件永不落盘、任务永远停在 running（实测确认）
- `model`: `None` → host 自动解析为 OffPeakClientConfig.allowedModels[0]（本机= GLM-5.3，走 `offpeak-idle-plan` provider）
- `workspace_key` = `json.dumps({"workspacePath": path}, separators=(",", ":"), sort_keys=True)`

## 监控

```bash
# 任务状态
sqlite3 ~/.zcode/v2/tasks-index.sqlite \
  "SELECT off_peak_task_id, status, permission_mode, schedulable, session_id IS NOT NULL FROM off_peak_tasks ORDER BY created_at DESC;"

# 调度/执行痕迹（日志）
grep -E "off-peak dispatch|off-peak-run|offpeak-idle-plan" ~/.zcode/v2/logs/$(date +%Y-%m-%d).log | tail
```

正常时序：INSERT → ~40s 内 ticket ready → host 置 schedulable=1 → `[cron-scheduler] off-peak dispatch requested` → `session/resume` 且 `modelCurrent: offpeak-idle-plan/GLM-5.3`。

## ⚠️ 串行执行阻塞（重要）

Off-Peak 任务**串行执行**。一个卡在 `running` 的任务（如 build 模式审批挂起）会**阻塞所有 queued 任务**，直到被取消或 ticket active_deadline（~80min）到期。

症状：新任务 `status=queued, schedulable=0` 长时间不动 + 另一行 `status=running` 长期不变。

## 取消 / 解卡（官方 cancelTask 路径，非 hack）

Host `cancelTask` = `markTerminal(cancelled)` +（running 时 stopRunningTask）+ `settleOne`。手动复刻：

```python
# 1. markTerminal（本地表）
UPDATE off_peak_tasks SET status='cancelled', ended_at=<now_ms>, settled_at=<now_ms>, updated_at=<now_ms>
WHERE off_peak_task_id='<task_id>';

# 2. settle ticket（服务端，释放排队位）
POST /api/v1/off-peak/ticket/<server_ticket_id>/settle  body {"outcome": "cancelled"}
# 期望返回 {"code":0, "data":{"state":"settled"}}
```

settle 成功后，下一个 queued 任务在 scheduler 20s tick 内被接管。实测：settle 返回 200 `state: settled`，串行阻塞解除。

## 服务端 API 摘要

| 端点 | 用途 |
|------|------|
| `GET /ticket/availability` | `can_take_number` + `next_take_at` |
| `POST /ticket` `{task_id}` | 取排队票 |
| `POST /ticket/status` `{ticket_ids[]}` | 批量查询票状态 |
| `POST /ticket/{id}/settle` `{outcome}` | 终态结算（completed/failed/cancelled） |

错误码：3101 无资格 / 3103 配额 / 3102、3001 ticket 过期（permanent）/ 3105、429 并发饱和（transient，60s-5min 重试）。

## 实测数据点（2026-08-14）

- 排队 position=16，~40s → ready
- scheduler tick 20s，host sync cycle 5s
- build 模式：LLM 返回 Write 调用但审批挂起 → 任务卡 running（此即串行阻塞源头）
- credential 解密 fallback secret 格式仅适用于默认未设 `ZCODE_CREDENTIAL_SECRET` 的情况
