# ZCode OAuth/凭据取证 —「App 连不上 Coding Plan 而 CLI 正常」诊断 (2026-10-12 定谳)

## 双通道拓扑（心智模型，先分清再查）

| 通道 | 凭据 | 链路 | 谁在用 |
|------|------|------|--------|
| **CLI 通道** | `~/.zcode/cli/config.json` 的 API key | 直连 `open.bigmodel.cn/api/anthropic` | `zcode -p` / zcode老司机 |
| **App 账号通道** | `~/.zcode/v2/credentials.json` OAuth token | `zcode.z.ai`（订阅判定/billing）+ `open.bigmodel.cn/api/biz/*`（bigmodel family） | 桌面端 coding plan 可用性/用量/Off-Peak |

CLI 正常 + App 连不上 → 问题必在 App 账号通道。两把 API key（coding-plan 49ch + 个人 e04ce6...）直连测通≠OAuth 会话健康。

## 症状与根因签名（10-12 实证）

- **症状**：App 里 coding plan 连不上/看不到额度；CLI 一切正常。
- **日志签名**（`~/.zcode/v2/logs/<date>.log`）：
  - `[project-access-token] 项目 Token 获取失败 {"family":"bigmodel","stage":"resolve","code":"project_token_request_failed"}` 刷屏
  - `coding_plan_system_busy`（getEnterprisePricing 反复 FAIL）
  - provider 交付里 `account:bigmodel-individual-coding-plan: {"entitled":false, "availability":"unknown", "current":true}` ← availability=unknown 是「无法确认资格」不是「无资格」
- **根因**：OAuth access_token 长期不刷新（credentials.json **无 refresh_token 字段**，token 出身 iat 可追溯到数月前），服务端风控把老 token 静默拉黑。

## ⚠️ 风控静默拦截签名（本案例最关键认知）

用 curl 打 `https://open.bigmodel.cn/api/biz/customer/getCustomerInfo`（bigmodel family 的 Authorization 是**裸 token，无 Bearer 前缀**）：

| token | 返回 | 含义 |
|-------|------|------|
| 垃圾 token | `{"code":401,"msg":"令牌已过期或验证不正确"}` | 正常 401 通道 |
| **被风控的老 token** | `HTTP 200` + `content-length: 0` 空 body + `set-cookie: acw_tc=...` | **被 WAF/风控静默拦截，不是成功** |

别被 200 骗了——**空 body + 阿里云 WAF cookie（acw_tc）= 拦截**。JWT 打 bigmodel 得 401 属正常（zcodejwttoken 是 zcode.z.ai 域的会话 token，跨域本来就 401，勿误判）。

## 诊断流程（取证四步）

1. **解密 credentials.json 看 token 出身**：`scripts/zcode-cred-decrypt.py`。iat 距今 >30天 + 无 exp + 无 refresh_token = 高危。
2. **双通道分离验证**：curl 直连模型 API（API key，加 `--noproxy '*'`）✓；再打 getCustomerInfo（OAuth token）→ 空 body → 定位 App 账号通道被风控。
3. **修复（重登）**：`zcode login bigmodel --no-browser` → 打印 device-flow URL → 浏览器打开登录 → CLI 自动收到新 token 落盘。**device-flow 不需要 zcode:// 回调**（回调坑见 zcode-oauth-linux-fix.md，那是 desktop app 首次 OAuth 的路）。
4. **验证**：新实例日志里 project_token_request_failed 消失；provider 交付里 availability 不再 unknown。

## credentials.json 解密格式（asar 源码实读）

- key = `sha256("zcode-credential-fallback:linux:{HOME}:{USER}")`（env `ZCODE_CREDENTIAL_SECRET` 可覆盖）
- 值格式：`enc:v1:{iv_b64url}.{authtag_b64url}.{ct_b64url}`，AES-256-GCM，AAD 空，IV 12B / tag 16B
- JWT 无 exp 属正常（身份 token，iat=签发时刻是唯一时间线索）；时效/风控由服务端判定
- 关键条目：`oauth:bigmodel:access_token`（模型账号）、`zcodejwttoken`（zcode.z.ai 会话）、`oauth:active_provider`（当前登录族）

## 相关参考

- zcode:// 回调手动转发（desktop OAuth 首登）：`zcode-oauth-linux-fix.md`
- Off-Peak 可用性诊断：`zcode-off-peak-diagnosis.md`（`hasActiveStartPlan` 与 coding-plan 无关的老坑同源：都是账号通道探测，勿混淆）
