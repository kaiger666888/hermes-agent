#!/bin/bash
# codex_astra_driver.sh — Codex 老司机 astra 家族守卫（1216 kais-fleet 批转正；1223v2 effort 接线）
#
# 用法: codex_astra_driver.sh <prompt_file> <log_file> [workdir] [effort]
#   effort ∈ {high|xhigh|max|persistent}，缺省=不覆写（沿用 profile 静态档 xhigh）
#   语义区分（1223 修正）：high/xhigh/max=强度档；persistent=持续模式（不可指定强度）。
#   fleet.yaml 中 mode=persistent 变体只有 mode 字段无 effort 字段——派单方传第 4 参
#   时由 mode 派生槽值 persistent（传输层 CLI 枚举借用该槽，非把 persistent 当强度）。
#   1223 病灶修复：v1 不接 effort——fleet.yaml 声明 astra_high/max/persistent 三档，
#   实际全跑 final.config.toml 静态 xhigh；persistent 从未接线。v2 补第 4 参
#   → -c model_reasoning_effort 显式覆写（形态=kais_cto_driver.sh 同款，
#   persistent 档 1223 sfx 批 4h 实跑验证可用）。工单/派发侧传档即生效，3 参旧调用不变。
#
# 驱动: codex --profile final (gpt-6.3-astra / read-only→headless 显式覆写)
#   profile 真源: ~/.codex/final.config.toml
#   坑 6/13 律: headless 无 userns，read-only profile 沙箱初始化即死 → 必须显式
#   -c sandbox_mode="danger-full-access" -c approval_policy="never" 双覆写
#   坑 1 律: effort 每次显式给（省略即继承顶层——本守卫缺省即故意继承 profile 档）
#
# 守卫语义（对称 codex_driver.sh，含 0916 假 86 根修）:
#   1. 不经 tee 管道，$? 即 codex 真实退出码
#   2. 仅 rc≠0 才做日志上游拒绝特征定罪（rc=0 的合法提及不改判）
#   3. 每次运行覆写日志
#
# 退出码: 0=成功; 86=上游配额/拒绝/断流; 91=codex 自身非零; 90=环境错误
set -u
PROMPT="$1"; LOG="$2"; WORKDIR="${3:-$PWD}"; EFFORT="${4:-}"

if [ -n "$EFFORT" ]; then
  case "$EFFORT" in
    high|xhigh|max|persistent) ;;
    *) echo "BAD_EFFORT:$EFFORT (allowed: high xhigh max persistent)"; exit 90 ;;
  esac
fi

export PATH="$HOME/.nvm/versions/node/v24.13.0/bin:$PATH"
# 1218修: openai 直连国内不通, codex 通道走 mihomo (7890 冒烟 rc=0 实证)
export https_proxy="${https_proxy:-http://127.0.0.1:7890}" http_proxy="${http_proxy:-http://127.0.0.1:7890}"
command -v codex >/dev/null || { echo "CODEX_NOT_FOUND" ; exit 90; }
[ -f "$PROMPT" ] || { echo "PROMPT_FILE_MISSING:$PROMPT" ; exit 90; }
cd "$WORKDIR" || { echo "WORKDIR_UNREACHABLE:$WORKDIR" ; exit 90; }

: > "$LOG"
echo "== codex_astra_driver start $(date '+%F %T %z') prompt=$PROMPT effort=${EFFORT:-profile-default} ==" >> "$LOG"

if [ -n "$EFFORT" ]; then
  codex --profile final exec \
    -c "model_reasoning_effort=\"$EFFORT\"" \
    -c 'sandbox_mode="danger-full-access"' \
    -c 'approval_policy="never"' \
    --skip-git-repo-check -C "$WORKDIR" \
    "Read $PROMPT and execute" </dev/null >> "$LOG" 2>&1
else
  codex --profile final exec \
    -c 'sandbox_mode="danger-full-access"' \
    -c 'approval_policy="never"' \
    --skip-git-repo-check -C "$WORKDIR" \
    "Read $PROMPT and execute" </dev/null >> "$LOG" 2>&1
fi
RC=$?

if [ "$RC" -ne 0 ] && grep -qE 'Request rejected|(^|[^0-9])429([^0-9]|$)|usage limit|rate limit|insufficient|quota|exceeded|ERROR: Reconnecting|stream disconnected|unexpected status' "$LOG"; then
    echo "[GUARD] upstream-rejection pattern in log; codex_rc=$RC -> forced 86" >> "$LOG"
    RC=86
fi
echo "DRIVER_EXIT_$RC" >> "$LOG"
exit "$RC"
