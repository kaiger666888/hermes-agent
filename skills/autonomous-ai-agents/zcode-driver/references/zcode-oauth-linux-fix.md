# ZCode OAuth `zcode://` 回调在 Linux 上失败 — 根因 + 修复

2026-08-14 实战诊断。ZCode Desktop v3.7.6 on Ubuntu 24.04 (headless/远程)。

## 症状

- ZCode Desktop app 中点击登录 → 浏览器打开授权页面 → 用户授权 → 浏览器尝试打开 `zcode://oauth/callback?...` → **失败/无反应**
- Desktop app 日志显示 OAuth 登录循环：`oauth.startOAuth` → `oauth.cancelPending` → `oauth.startOAuth` → ...
- `billing/balance` 返回 `hasActiveStartPlan: false`
- Coding Plan providers 显示 `coding_plan_not_connected` / `coding_plan_not_entitled`

## 根因

Electron 的 `setAsDefaultProtocolClient('zcode')` 在 Linux 上**注册失败**：

```
[deep-link] 注册协议失败 { scheme: 'zcode' }
```

虽然 `mimeapps.list` 和 `zcode.desktop` 中 `zcode://` 协议注册正确（`x-scheme-handler/zcode=zcode.desktop`），但 Electron 内部的 protocol注册失败导致浏览器回调无法到达 Desktop app。

> 注：`zcode.desktop` 中的 Linux 用户级注册（`.desktop` 文件更新）显示"成功"，但 Electron 的 `setAsDefaultProtocolClient` 返回 false。两者是不同的注册路径。

## 修复方案（已验证）

### 方法：命令行手动传递 OAuth 回调 URL

OAuth 授权码有效期很短（约 2-5 分钟），需要快速操作：

**Step 1**: 在 ZCode Desktop app 中点击登录，浏览器打开授权页面

**Step 2**: 在浏览器中完成授权，浏览器会跳转到 `zcode://oauth/callback?authCode=...&state=...`
（浏览器会显示"无法打开此链接"或类似错误，这是正常的）

**Step 3**: 从浏览器地址栏复制完整的 `zcode://oauth/callback?authCode=...&state=...` URL

**Step 4**: 在终端执行（确保 Desktop app 正在运行）：

```bash
DISPLAY=:0 "/home/kai/Applications/ZCode-app/zcode" --no-sandbox \
  "zcode://oauth/callback?authCode=AUTHCODE_HERE&state=STATE_HERE"
```

### 验证成功

日志应显示：

```
[deep-link] OAuth 回调路由成功 {"state":"...","windowId":1,"provider":"bigmodel","completed":true}
[bigmodelOAuth] zcode token request {"method":"POST","url":"https://zcode.z.ai/api/v1/oauth/token",...}
```

然后检查 billing 状态恢复正常：

```bash
grep "hasActiveStartPlan" ~/.zcode/v2/logs/$(date +%Y-%m-%d).log | tail -3
# 应看到 hasActiveStartPlan:true
```

## 技术原理

Electron 的 `requestSingleInstanceLock()` + `second-instance` 事件机制：

1. 新启动的 ZCode 实例检测到已有实例在运行
2. 新实例通过 IPC 把命令行参数（OAuth URL）转发给主实例
3. 主实例的 `second-instance` 事件处理器解析 URL
4. 调用 `oauth.handleCallback(url)` 完成 token exchange

关键代码路径（app.asar 中）：
```
second-instance event → parse argv for zcode:// URL
→ ipc to main window → deep-link handler
→ oauth.handleCallback(url) → exchangeToken → saveTokenSet → setActiveProvider
```

## 注意事项

- `--no-sandbox` 参数必需（否则 SUID sandbox 报错崩溃）
- `DISPLAY=:0` 必需（即使 headless，Electron 需要 DISPLAY 环境变量）
- authCode 有效期短，如果超时需要重新在 Desktop app 中发起登录获取新的 code
- 如果 token exchange 返回 HTTP 500 `http error`，说明 authCode 已过期，需要重新获取
- OAuth token exchange 不需要 appSecret，格式为 `{provider: "bigmodel", code: authCode, redirect_uri: ..., state: ...}`
