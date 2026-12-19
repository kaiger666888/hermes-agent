#!/bin/bash
# codexastra_driver.sh — 「codexastra」关键词调度入口（2026-12-19 建）
#
# 调度 codex 使用 gpt-6.3-astra（profile cto，模型钉死），reasoning effort 按任务自动选档。
# 底层守卫复用 kais_cto_driver.sh（proxy 前置 / 86 改判 / resume 链全继承，禁另写守卫防漂移）。
#
# 用法: codexastra_driver.sh <prompt_file> <log_file> [workdir] [effort]
#   effort=auto(缺省): 自动选档 —— 工单「模式:」头 > 关键词启发 > 缺省 high
#   显式档位: low|medium|high|xhigh|max|persistent 直接透传
#   调试: codexastra_driver.sh --classify-only <工单文件>   # 只打印选档结果不发车
#   续会话: 环境变量 CODEXASTRA_SESSION_ID=<sid>（透传 CTO_SESSION_ID 亦可）
#   退出码: 0=成功; 86=上游配额/拒绝; 91=codex 非零; 90=环境/参数错误
set -u

DRIVER=/home/kai/.hermes/scripts/kais_cto_driver.sh

# --- 档位自动分类器：输出 "effort|reason" ---
classify() {
  local pf="$1" head_txt mode
  [ -f "$pf" ] || { echo "high|default(no-file)"; return; }
  # ① 模式头优先（工单前 15 行，模式: X / Mode: X）
  head_txt=$(head -n 15 "$pf" 2>/dev/null)
  mode=$(printf '%s\n' "$head_txt" | grep -oiE '(模式|mode)[:：][[:space:]]*[A-Za-z-]+' | head -1 | grep -oiE '[A-Za-z-]+$' | tr '[:lower:]' '[:upper:]')
  case "$mode" in
    CONSULT)                 echo "high|mode-header:$mode"; return ;;
    RESEARCH|REVIEW)         echo "xhigh|mode-header:$mode"; return ;;
    PLAN|ARBITRATE|EXECUTE|DIRECT-EDIT) echo "max|mode-header:$mode"; return ;;
    SUPERVISE|RETHINK)       echo "persistent|mode-header:$mode"; return ;;
  esac
  # ② 关键词启发（全文，首中即定，优先级从高到低）
  if grep -qiE 'persistent|持续推理|持续监督|RETHINK|重审' "$pf" 2>/dev/null; then
    echo "persistent|kw:持续推理族"
  elif grep -qE '全局规划|重构方案|方案设计|架构设计|全面重构|先提方案|仲裁|拆单' "$pf" 2>/dev/null; then
    echo "max|kw:规划族"
  elif grep -qiE '评审|审核|调研|根因|RCA|选型|对比|REVIEW|RESEARCH|代码审查' "$pf" 2>/dev/null; then
    echo "xhigh|kw:评审族"
  elif grep -qiE '快问快答|单点澄清|一句话|只回复|reply with exactly|respond with only|ASTRA_OK|CX_OK|FLASHMAX_OK' "$pf" 2>/dev/null; then
    echo "low|kw:快答族"
  else
    echo "high|default"
  fi
}

# --- --classify-only 调试模式 ---
if [ "${1:-}" = "--classify-only" ]; then
  [ -n "${2:-}" ] || { echo "usage: $0 --classify-only <file>"; exit 90; }
  classify "$2"
  exit 0
fi

PROMPT="${1:-}"; LOG="${2:-}"; WORKDIR="${3:-$PWD}"; EFFORT="${4:-auto}"
[ -n "$PROMPT" ] && [ -n "$LOG" ] || { echo "usage: $0 <prompt_file> <log_file> [workdir] [effort]"; exit 90; }

case "$EFFORT" in
  auto|AUTO)
    IFS='|' read -r RESOLVED REASON <<< "$(classify "$PROMPT")"
    echo "[codexastra] auto-effort: $RESOLVED (reason: $REASON)"
    ;;
  low|medium|high|xhigh|max|persistent)
    RESOLVED="$EFFORT"; REASON="explicit"
    echo "[codexastra] explicit effort: $RESOLVED"
    ;;
  *)
    echo "BAD_EFFORT:$EFFORT (allowed: auto low medium high xhigh max persistent)"; exit 90 ;;
esac

# 续会话链：CODEXASTRA_SESSION_ID → CTO_SESSION_ID（底层守卫读取）
export CTO_SESSION_ID="${CODEXASTRA_SESSION_ID:-${CTO_SESSION_ID:-}}"

exec "$DRIVER" "$PROMPT" "$LOG" "$WORKDIR" "$RESOLVED"
