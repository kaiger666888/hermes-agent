# Deferred skill patches — 2026-09-02 会话

## P-1: ~~agent-iteration-design-principles~~ — verify-sources.sh 回灌总纲仓真源（✅ DONE 2026-09-18，随 kais-rsi 合并自动解决）

**状态更新（2026-09-02 晚）**：skill 真源当日两次迁移——先 `~/.hermes` wild → kki（0fd547f），再 kki → **kais-iteration 总纲仓**（`/data/workspace/kais-iteration/skills/agent-iteration-design-principles/`；kki 侧目录已 `git rm`，kki commit bc5f124）。本 P-1 最初以 kki 为回灌目标，**该路径已随 git rm 失效**；以下步骤已改指总纲仓。

**漂移现状**：`~/.hermes/skills/kmc-iteration/agent-iteration-design-principles/scripts/verify-sources.sh`（批量引用来源可达性核验：arXiv ID/URL → HTTP 状态码、超时重试 ×3；2026-09-02 调研实战 45/45 通过）只存在于兼容层——总纲仓真源无 `scripts/`。成因细节：迁移清理时 `rmdir scripts 2>/dev/null` 因目录非空**静默失败**，残件留在兼容层。教训：清理兼容层后必须 `ls` 核实无残件——rmdir 对非空目录的失败不会到达不看 stderr 的调用方。

**回灌步骤**（需 terminal 的会话执行）：

```bash
SRC=/home/kai/.hermes/skills/kmc-iteration/agent-iteration-design-principles
DST=/data/workspace/kais-iteration/skills/agent-iteration-design-principles

# 1. 同步脚本到总纲仓真源
mkdir -p $DST/scripts
cp $SRC/scripts/verify-sources.sh $DST/scripts/ && chmod +x $DST/scripts/verify-sources.sh

# 2. 两侧 SKILL.md 附件清单各补一行（真源 + 兼容层同批改，防再漂移）：
#    - `scripts/verify-sources.sh` — 批量核验引用来源可达性（arXiv ID/URL → HTTP 状态，超时重试）；引用落地前必跑

# 3. 总纲仓提交推送
cd /data/workspace/kais-iteration && git add skills/agent-iteration-design-principles/ && \
git commit -m "chore(principles): 补录verify-sources.sh来源核验脚本+SKILL指针(兼容层漂移回灌)" && git push origin master

# 4. 验证：真源侧跑一次脚本抽 2 个 arXiv ID
bash $DST/scripts/verify-sources.sh 2303.11366 2507.19457
```

**完成判据**：总纲仓 `ls skills/agent-iteration-design-principles/scripts/` 有脚本 + 两侧 SKILL.md 指针行一致 + 步骤4 抽验 200。

**防复发规则**（已写入本 skill SKILL.md）：对「仓真源 + ~/.hermes 兼容层」模式的 skill，任何 `skill_manage` 按名写入都只到兼容层——写完必须 diff 两侧并回灌仓（terminal/patch），再 commit。真源**可跨仓二次迁移**，迁移后所有 deferred-patch 的目标路径要重审一遍（本次 P-1 即因二次迁移而改址）。


> **2026-09-18 关账**：三份 agent-iteration-design(-principles) 拷贝按 Kai 令以 kais-rsi 为主导合并为单真源
> `/data/workspace/kais-iteration/skills/kais-rsi/`（v2.0，dense feedback 主导 × 18 原则约束层）。
> verify-sources.sh 已随迁 `skills/kais-rsi/scripts/`；根级与 kmc-iteration 兼容层已删；
> `~/.hermes/skills/kais-rsi` 为 symlink。旧名引用仅存历史记录（本文件及 kais-skills-repo SKILL.md 案例段）。
