#!/bin/bash
# codex_driver.sh — Codex 老司机守卫启动器（2026-12-02 落地，对称 glm_driver.sh）
#
# 用法: codex_driver.sh <prompt_file> <log_file> [workdir]
#
# 驱动: codex exec --profile glm (glm-5.3-flash via open.bigmodel.cn/api/v1 Responses)
#   profile 真源: ~/.codex/glm.config.toml (0.139.0 新 profile 语义)
#   模型目录:     ~/.codex/models.json (glm-5.3-flash slug 必须声明)
#
# 守卫语义（对称 glm_driver.sh）:
#   1. 不经 tee 管道 —— 直接重定向，$? 即 codex 真实退出码
#   2. 日志级守卫: 即使 codex 自报 0，只要日志含上游拒绝/断流特征
#      → 强制改判非零
#   3. 每次运行覆写日志（防旧失败特征污染下一轮守卫判定）
#
# 退出码约定: 0=成功; 86=上游配额/拒绝/断流; 91=codex 进程自身非零; 90=环境错误
set -u
PROMPT="$1"; LOG="$2"; WORKDIR="${3:-$PWD}"

# PATH 守卫: codex 本体在 nvm node v24.13.0，不在默认 PATH
export PATH="$HOME/.nvm/versions/node/v24.13.0/bin:$PATH"
command -v codex >/dev/null || { echo "CODEX_NOT_FOUND" ; exit 90; }
[ -f "$PROMPT" ] || { echo "PROMPT_FILE_MISSING:$PROMPT" ; exit 90; }
cd "$WORKDIR" || { echo "WORKDIR_UNREACHABLE:$WORKDIR" ; exit 90; }

: > "$LOG"
echo "== codex_driver start $(date '+%F %T %z') prompt=$PROMPT ==" >> "$LOG"

codex --profile glm exec --skip-git-repo-check -C "$WORKDIR" \
  "Read $PROMPT and execute" </dev/null >> "$LOG" 2>&1
RC=$?

# 上游拒绝/断流特征（Responses 端点 429/限流/断流重试耗尽/配额窗）
# 0915 根修同款(对齐 glm_driver.sh): 仅 rc!=0 才做日志特征定罪; rc=0 时日志内的合法提及(报告引用429文本/工单内容)不再误判 86
if [ "$RC" -ne 0 ] && grep -qE 'Request rejected|(^|[^0-9])429([^0-9]|$)|usage limit|rate limit|insufficient|quota|exceeded|ERROR: Reconnecting|stream disconnected|unexpected status' "$LOG"; then
    echo "[GUARD] upstream-rejection pattern in log; codex_rc=$RC -> forced 86" >> "$LOG"
    RC=86
fi
echo "DRIVER_EXIT_$RC" >> "$LOG"
exit "$RC"
