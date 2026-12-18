#!/bin/bash
# codex_astra_resume_driver.sh — codex exec resume 会话续作守卫 (1218 建档, 零热编辑纪律)
# 用法: codex_astra_resume_driver.sh <session_id> <prompt_text_or_file> <log_file> [workdir]
set -u
SID="$1"; PROMPT="$2"; LOG="$3"; WORKDIR="${4:-$PWD}"
export PATH="$HOME/.nvm/versions/node/v24.13.0/bin:$PATH"
export https_proxy="${https_proxy:-http://127.0.0.1:7890}" http_proxy="${http_proxy:-http://127.0.0.1:7890}"
command -v codex >/dev/null || { echo "CODEX_NOT_FOUND"; exit 90; }
[ -f "$PROMPT" ] && PROMPT_TEXT="Read $PROMPT and execute it" || PROMPT_TEXT="$PROMPT"
cd "$WORKDIR" || { echo "WORKDIR_UNREACHABLE:$WORKDIR"; exit 90; }
: > "$LOG"
echo "== codex exec resume start $(date '+%F %T %z') sid=$SID ==" >> "$LOG"
codex exec resume "$SID" \
  -m gpt-6.3-astra \
  -c 'model_reasoning_effort="persistent"' \
  -c 'sandbox_mode="danger-full-access"' \
  -c 'approval_policy="never"' \
  --skip-git-repo-check \
  "$PROMPT_TEXT" >> "$LOG" 2>&1 </dev/null
RC=$?
echo "== DRIVER_EXIT rc=$RC $(date '+%F %T') ==" >> "$LOG"
if [ $RC -eq 0 ]; then exit 0; fi
if grep -qE 'Request rejected|(^|[^0-9])429([^0-9]|$)|usage limit|rate limit|insufficient|quota|exceeded|ERROR: Reconnecting|stream disconnected|unexpected status' "$LOG"; then
  exit 86
fi
exit 91
