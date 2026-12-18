#!/bin/bash
# codex_astra_driver.sh — Codex 老司机 astra 终审档守卫（1216 kais-fleet 批转正，对称 codex_driver.sh）
#
# 用法: codex_astra_driver.sh <prompt_file> <log_file> [workdir]
#
# 驱动: codex --profile final (gpt-6.3-astra / xhigh / read-only→headless 显式覆写)
#   profile 真源: ~/.codex/final.config.toml
#   坑 6/13 律: headless 无 userns，read-only profile 沙箱初始化即死 → 必须显式
#   -c sandbox_mode="danger-full-access" -c approval_policy="never" 双覆写
#   （2026-12-16 kais-fleet 批实战验证：92K tokens 单棒完役，同一 argv 形态）
#
# 守卫语义（对称 codex_driver.sh，含 0916 假 86 根修）:
#   1. 不经 tee 管道，$? 即 codex 真实退出码
#   2. 仅 rc≠0 才做日志上游拒绝特征定罪（rc=0 的合法提及不改判）
#   3. 每次运行覆写日志
#
# 退出码: 0=成功; 86=上游配额/拒绝/断流; 91=codex 自身非零; 90=环境错误
set -u
PROMPT="$1"; LOG="$2"; WORKDIR="${3:-$PWD}"

export PATH="$HOME/.nvm/versions/node/v24.13.0/bin:$PATH"
# 1218修: openai 直连国内不通, codex 通道走 mihomo (7890 冒烟 rc=0 实证)
export https_proxy="${https_proxy:-http://127.0.0.1:7890}" http_proxy="${http_proxy:-http://127.0.0.1:7890}"
command -v codex >/dev/null || { echo "CODEX_NOT_FOUND" ; exit 90; }
[ -f "$PROMPT" ] || { echo "PROMPT_FILE_MISSING:$PROMPT" ; exit 90; }
cd "$WORKDIR" || { echo "WORKDIR_UNREACHABLE:$WORKDIR" ; exit 90; }

: > "$LOG"
echo "== codex_astra_driver start $(date '+%F %T %z') prompt=$PROMPT ==" >> "$LOG"

codex --profile final exec \
  -c 'sandbox_mode="danger-full-access"' \
  -c 'approval_policy="never"' \
  --skip-git-repo-check -C "$WORKDIR" \
  "Read $PROMPT and execute" </dev/null >> "$LOG" 2>&1
RC=$?

if [ "$RC" -ne 0 ] && grep -qE 'Request rejected|(^|[^0-9])429([^0-9]|$)|usage limit|rate limit|insufficient|quota|exceeded|ERROR: Reconnecting|stream disconnected|unexpected status' "$LOG"; then
    echo "[GUARD] upstream-rejection pattern in log; codex_rc=$RC -> forced 86" >> "$LOG"
    RC=86
fi
echo "DRIVER_EXIT_$RC" >> "$LOG"
exit "$RC"
