# Deferred skill patches — 2026-08-16 canvas-sync session

本会话（画布同步审计+修复批次）产生两条 skill 补丁，因 symlink 写入门（Pitfall 2）无法经 skill_manage 落地。
下次有 terminal/patch 工具的会话：用 `patch` 工具直接改真源文件并 commit，然后删除本文件。

## Patch 1: canvas-sync-mandatory-launch — 补"纸面功能"验证历史

文件：`/data/workspace/kais-hermes-skills/skills/kais-movie-pipeline/canvas-sync-mandatory-launch/SKILL.md`

锚点（old）：`Since 2026-08-11, \`kais-movie-pipeline\` runner **refuses to start** without\ncanvas sync configuration. This was upgraded from a WARNING to a hard error\n(exit code 2) because too many episodes ran all phases successfully but had\nzero data in the infinite canvas.`

在其后插入：

```markdown
> ⚠️ **验证历史（2026-08-16 审计）**：上述 exit-2 行为在 08-11 写进本文档时**并未落地**——
> runner.py 里从未存在 `sys.exit(2)` / `--no-canvas`（"纸面功能"；commit 12b3f2f 号称落地实未触 runner.py）。
> 当日实装：commits `f794397`（实装）+ `c7c4efd`（契约测试）。教训：**文档先行的行为契约必须当天配测试守卫**。
> 冒烟命令（PYTHONPATH 指向 skills/kais-movie-pipeline，指仓库根会 ModuleNotFoundError）：
> `PYTHONPATH=/data/workspace/kais-hermes-skills/skills/kais-movie-pipeline python3 -m pipeline.runner --episode ep-smoke --workdir /tmp/smoke`
> 期望 exit 2 + "CANVAS SYNC REQUIRED"；`--no-canvas` → "CANVAS SYNC DISABLED" 后正常进入。
```

## Patch 2: glm-driver-fix-batch-workflow — Step 4 增补冒烟亲验

文件：`/data/workspace/kais-hermes-skills/skills/kais-movie-pipeline/glm-driver-fix-batch-workflow/SKILL.md`

锚点（old）：`- **只读探测约束**：验证只 curl 只读端点 + 故意构造的无效请求，不做真实写操作`

其后追加一行：

```markdown
- **冒烟亲验执行类修复（2026-08-16）**：CLI 行为修复（exit code / flag 旁路）不要只信测试——在 /tmp 空工作目录实跑命令看 exit code（`echo "EXIT_CODE=${PIPESTATUS[0]}"`）。PYTHONPATH 指向 `skills/kais-movie-pipeline`，指仓库根会 `No module named 'pipeline'`。
```

同会话已在 Step 1 领域验证过的补充（可直接并入）：修复 prompt 给老司机的**前置事实段**（Hermes 预侦查核实行号+DB 证据写进 prompt 让老司机直接采信）显著降低错修率；KAP 仓库先 `git status`、脏则保护性 commit（密钥文件 gitignore 不入库）。

## 关联状态（任务层，非 skill 层）

- 修复批次 #2（#4 声纹扇出/#5 retroactive/#6 subtype/#7 消费者/#8 v1 收口）派工后未及审验即结束——下次会话先 `git -C /data/workspace/kais-hermes-skills log --oneline -8` 与 `git -C /data/workspace/kais-aigc-platform log --oneline -6` 核对是否落地，逐条审验 diff+测试。
- 审计报告：`/home/kai/shared/2026-08-16/kmc-canvas-sync-auto-effect-review.md` §⑤ 是完整修复清单（#9 keyframe 自动化=中期项未做）。
- canvas-sync-reliability-audit SKILL.md 主体已在本会话经 patch 工具更新并 commit（37ff3fd），无需重复。
