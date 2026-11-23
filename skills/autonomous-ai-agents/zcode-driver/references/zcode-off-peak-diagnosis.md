# ZCode Off-Peak 闲时模式 — 源码逆向 + 诊断手册

## ⚠️ OAuth 老化被 WAF 静默拦截（2026-10-12 定谳，coding plan 整体失联的根因）

**症状**：App 内 coding plan 连不上（`entitled:false / availability:unknown`），日志刷
`project_token_request_failed` + `coding_plan_system_busy`；但 CLI 老司机（API-key 通道）完全正常——
「CLI 能用 ≠ 账号通道健康」。

**仪器签名（决定性判别）**：解密 `~/.zcode/v2/credentials.json`（AES-256-GCM，格式 `enc:v1:` + `iv.tag.ct` 三段
base64url，key=`sha256("zcode-credential-fallback:linux:$HOME:$USER")`，python 需 `AESGCM(key).decrypt(iv, ct+tag, b'')`）
拿 `oauth:bigmodel:access_token`，curl 打 `open.bigmodel.cn/api/biz/customer/getCustomerInfo`：
- 垃圾 token → 正常 401 JSON `令牌已过期`
- **老化 token → HTTP 200 + 空 body + `set-cookie: acw_tc=...`（阿里 WAF）= 风控静默拦截**
- 新 token → 200 + 完整账号 JSON

根因：token 是签发日起一直在用的老 JWT（本例 8/14→10/12 共 59 天），credentials 无 refresh_token 时不会自动续期，
服务端风控按「异常活动」静默拦号。`zcodejwttoken`（zcode.z.ai 会话）同期 401 `令牌已过期`。

**修复**：CLI device-flow 重登（不需要 zcode:// 回调，headless 可用）：
```bash
zcode login bigmodel --no-browser   # 打印授权 URL，浏览器登录后自动落盘
```
⚠️ 登录进程必须**无超时常驻**（`terminal(background=true)`），超时杀掉后 state 失效，用户点击必报
`Authorization Failed`（2026-10-12 首次尝试即栽在 5min timeout 上）。登录后重启 App（App 不热加载凭据）。

**修复后验证**：日志 `account:bigmodel-individual-coding-plan":{"availability":"available","entitled":true` +
`provider/model 就绪，允许 ZCode agent 模型执行`；同批解锁 offpeak-idle-plan / highspeed-card 的 entitled。

---

逆向自 ZCode v3.7.6 / CLI v0.16.3 + app.asar (283MB) + SQLite schema。2026-08-14 两轮深度调研。

## 架构总览

```
用户提交闲时任务
→ off_peak_tasks 表 (status=queued)
→ 服务端分配 ticket (server_ticket_id)
→ off-peak scheduler 每30s轮询 off-peak-task.list
→ 空闲时触发 (off-peak-scheduler-wake-request)
→ ZCode Protocol sendText 命令携带 offPeakTaskId + offPeakRunType="init"
→ agent 执行，走 offpeak-idle-plan provider（闲时算力通道）
→ off-peak-run-result 回调
→ 结果通知 (botDeliveryTarget: feishu/lark/weixin)
```

## 关键源码位置

### zcode.cjs (13.1MB, CLI bundle)

| 功能 | 位置/标识符 | 说明 |
|------|------------|------|
| `offpeak-idle-plan` | `ZHo` 变量 | 闲时算力 provider ID |
| `resolveOffPeakFailureDecision` | `HG` 函数 | 错误处理：3102/3001=ticket过期, 3105/429=排队等待 |
| `offPeakTicketExpiredMessage` | `KG` 函数 | ticket 过期消息 |
| `off-peak-ticket-expired` | `VHo` 常量 | 过期错误标识 |
| 5min 最大重试间隔 | `GHo = 5*6e4` | transient 错误最大延迟 |
| 1min 最小间隔 | `WHo = 6e4` | 默认排队等待 |

### app.asar (Electron host)

| 功能 | 文件 | 说明 |
|------|------|------|
| RPC channel | `OffPeakTask: "off-peak-task"` (chunk-O5YHTQBW.js) | channel 注册名 |
| offPeakTaskService | `RemoteServiceAccess` class (chunk-W4X6UZHY.js) | `this.offPeakTaskService = m.toService(t.getChannel(U.channelName))` |
| sendText + offPeak | `wo.sendText` schema | 支持 `offPeakTaskId` + `offPeakRunType: "init"|"resume"` |
| turn.started event | `Eo` schema | 携带 `offPeakTaskId` + `offPeakRunType` + `taskTrigger` |
| off-peak-run event | `C_` schema | `type: "off-peak-run"`, 含 `offPeakTaskId`, `prompt`, `permissionMode`, `serverTicketId` |
| off-peak-run-result | `ex` schema | 回调结果, `ok: boolean`, `failureKind: "transient"|"permanent"` |
| scheduler wake | `ox` schema | `type: "off-peak-scheduler-wake-request"`, 含可选 `offPeakTaskId` |

### ZCode Protocol sendText 命令 (关键触发入口)

```typescript
sendText: {
  text: string,
  // ... 标准 sendText 参数 ...
  automationId: string.optional(),      // 与 offPeakTaskId 互斥
  offPeakTaskId: string.optional(),     // 闲时任务 ID
  offPeakRunType: enum(["init","resume"]).optional(),  // 必须搭配 offPeakTaskId
  botDeliveryTarget: BotDeliveryTarget.optional(),     // 完成通知目标
  toolDisallowlist: string[].optional(),
}
// Zod 校验：
// - automationId && offPeakTaskId → 报错 "mutually exclusive"
// - offPeakRunType && !offPeakTaskId → 报错 "offPeakRunType requires offPeakTaskId"
```

## SQLite Schema (off_peak_tasks 表)

```sql
CREATE TABLE off_peak_tasks (
  off_peak_task_id   TEXT PRIMARY KEY,
  server_ticket_id   TEXT,
  title              TEXT NOT NULL DEFAULT '',
  conversation_id    TEXT,
  session_id         TEXT,
  prompt             TEXT NOT NULL,
  permission_mode    TEXT NOT NULL,
  model              TEXT,
  thought_level      TEXT,
  workspace_key      TEXT NOT NULL,
  workspace_path     TEXT NOT NULL,
  workspace_identity TEXT,
  status             TEXT NOT NULL,  -- queued|running|completed|failed
  queued_at          INTEGER NOT NULL,
  started_at         INTEGER,
  ended_at           INTEGER,
  failure_reason     TEXT,
  files_changed      INTEGER,
  settled_at         INTEGER,
  history_deleted_at INTEGER,
  registered_at      INTEGER,
  schedulable        INTEGER NOT NULL DEFAULT 0,
  queue_position     INTEGER,
  next_poll_at       INTEGER,
  claim_running      INTEGER NOT NULL DEFAULT 0,
  claimed_at         INTEGER,
  attempt_count      INTEGER NOT NULL DEFAULT 0,
  last_error         TEXT,
  created_at         INTEGER NOT NULL,
  updated_at         INTEGER NOT NULL
);
```

## Provider 体系 (v2/config.json)

| Provider ID | 名称 | 说明 |
|------------|------|------|
| `builtin:bigmodel` | BigModel - API Key | 直接 API Key 认证 |
| `builtin:zai` | Z.ai - API Key | Z.ai 平台 API Key |
| `builtin:bigmodel-start-plan` | BigModel - Start Plan | 入门 Coding Plan |
| `builtin:bigmodel-coding-plan` | BigModel - Coding Plan | 标准 Coding Plan |
| `builtin:zai-start-plan` | Z.ai - Coding Plan | Z.ai Coding Plan |
| `builtin:zai-coding-plan` | Z.ai - Coding Plan | Z.ai 标准 Coding Plan |

### systemDisabledReason 值

| 值 | 含义 | 修复方式 |
|----|------|---------|
| `oauth_provider_inactive` | OAuth 未激活 | Desktop app 中重新登录 |
| `coding_plan_not_entitled` | 账号无 Coding Plan 权限 | 购买 Coding Plan |
| `coding_plan_not_connected` | Coding Plan 未绑定 | Settings → Model Provider → 连接 |
| (无) | 正常 | — |

## 诊断流程

### Step 1: Desktop app 运行状态
```bash
ps aux | grep -E "ZCode|zcode-host" | grep -v grep
# 应看到: ZCode (主进程) + zcode-host-local-1 (host 进程)
```

### Step 2: Off-Peak RPC 通道状态
```bash
grep "off-peak-task.list" ~/.zcode/v2/logs/$(date +%Y-%m-%d).log | tail -3
# 应看到每30秒一次的 OK 返回
```

### Step 3: Billing/Entitlement 状态（最关键）
```bash
grep "hasActiveStartPlan\|coding_plan_not\|billing/balance" ~/.zcode/v2/logs/$(date +%Y-%m-%d).log | tail -10
# hasActiveStartPlan: true → Off-Peak 可用
# hasActiveStartPlan: false → 需要检查 Coding Plan 订阅
```

### Step 4: Provider 配置检查
```bash
python3 -c "
import json
with open('$HOME/.zcode/v2/config.json') as f:
    c = json.load(f)
for pid, p in c['provider'].items():
    reason = p.get('systemDisabledReason', 'none')
    print(f'{pid}: enabled={p.get(\"enabled\", \"N/A\")} disabled={reason}')
"
```

### Step 5: Setting 检查
```bash
python3 -c "
import json
with open('$HOME/.zcode/v2/setting.json') as f:
    s = json.load(f)
print('Family modes:', s.get('modelProviderFamilyModes'))
print('Selected keys:', s.get('modelProviderFamilySelectedKeys'))
print('Domain:', s.get('providerFamilyDomain'))
"
```

## 常见阻断（按优先级排序）

### 0. **OAuth 登录未完成（最常见阻断）** — Linux 上 `zcode://` 协议注册失败
   - 症状：billing 返回 `hasActiveStartPlan: false`，所有 Coding Plan provider 显示 disabled
   - 但这**不一定是订阅问题**，而是 OAuth 回调从未到达 Desktop app
   - 诊断：`grep "deep-link.*注册协议失败" ~/.zcode/v2/logs/*.log`
   - 修复：见 `references/zcode-oauth-linux-fix.md` — 手动传递 OAuth 回调 URL
   - **先修复 OAuth 再检查订阅状态**

1. **`coding_plan_system_busy`** — 智谱服务端暂时不可用，重启 Desktop app 可能解决
2. **`hasActiveStartPlan: false`**（OAuth 修复后仍存在）— Coding Plan 未在服务端激活。可能买在不同账号（BigModel vs Z.ai）
3. **`coding_plan_not_connected`** — 买了 Coding Plan 但未在 Desktop app 中连接。Settings → Model Provider → Coding Plan → 点击连接
4. **OAuth token 过期** — `resolveJwtExpiration()` 检查 JWT 过期时间，需要重新登录

## CLI vs Desktop 触发能力对比

| 功能 | CLI `-p` 模式 | Desktop app |
|------|:---:|:---:|
| 普通 prompt 执行 | ✅ | ✅ |
| CronCreate/List/Update/Delete | ✅ (agent tool) | ✅ |
| Off-Peak Task 提交 | ❌ | ✅ |
| Off-Peak scheduler 常驻 | ❌ | ✅ (每30s轮询) |
| Coding Plan billing 检查 | ❌ | ✅ |
| Provider registry 同步 | ❌ | ✅ |

**根本原因**: CLI `-p` 不启动 ZCode Protocol 层（无 host RPC、无 offPeakTaskService），只直接调用 LLM provider。
