# 全量变更批量提交工作流 — 2026-08-16 执行记录

场景：Kai 指令「glm老司机评估khs中所有的变更 需要push的都push」。前一轮审计已发现 stash 半成品收口后，工作区仍积压 ~100 untracked + 3 处修改。

## 分工（Kai 规则：代码修改必须走老司机，Hermes 做审计+triage+派工+验收）

### Hermes 侧（派工前侦查）
1. 检查 voice_bank 已跟踪先例（42 个文件，含 .wav）→ 新 3 目录同构 = 可提交
2. 检查 .planning 已跟踪（MILESTONES/PROJECT/ROADMAP 在库）→ perf-evidence.json 修改可评估
3. root .pipeline-state.json 内容抽样（ep-default 陈旧状态）→ 定 D 组不提交
4. 2 个 canvas 测试与源码修复对应关系 grep 确认 → 定 A 组
5. 写分组派工 prompt 到 /tmp/prompt-khs-commits.md

### 老司机侧（执行）
- A组：测试先跑绿（hermes-agent 根目录）→ commit `6e15895`
- B组：74 个 skill 目录按类别 6 个 commit（`37e36ff`→`3b5cb05`），每组抽查零二进制零 secrets
- C组：voice_bank 3 目录 `9c1502c`；ep-demo-pixar 顶层 json 逐个 check-ignore 全命中 → 空集（见坑1）
- D组：perf-evidence 仅 3 行数值更新 → `af83287`；运行态全保留
- push `f7a9ac7..af83287`（20 commit，含并发会话 10 个顺带推上）

### 验收（Hermes 独立复核）
- `git log origin/master -1` + `git status -sb` = 0/0 同步
- 剩余 untracked 恰好 = D 组（2 个 pipeline-state + creation log + ep-demo-pixar 目录）
- 逐 commit `--stat` 体量检查：最大 16 文件纯文本（544KB/74 目录），无误提交二进制

## 关键坑（按重要性）

1. **check-ignore 必须实测**。派工前心算「episodes/**/assets/** 才被忽略，顶层 json 应该能进」——错。`.gitignore:46 **/episodes/**/*.json` 是 catch-all，8 个 p03 json + .canvas.json 全命中。预判写进 prompt 会让老司机在空集上困惑或冒险 `-f`。规则：**任何「应该可以提交」的判断都先跑 `git check-ignore -v <path>`**。
2. **push 区间含并发者 commit 是常态不是事故**。同仓库多会话（本例：canvas-sync P0×3 + shot-id 标准化 4 个 + p11a duration 等 10 个，08:37-11:23 产出）。验收动作 = 附带 commit 逐个 `git show --stat` 过目 + 相关测试复跑无害即放行，报告披露归属，绝不 revert。
3. **盘点期间新到的 untracked**：`h3-sigma-interpolation-extendintermediate/`（并发会话 11:23 生成）。同格式 SKILL.md 并入 kais-video 组但 commit 文件数 13≠12，老司机披露了归属——正确行为。
4. **voice_bank 的 .wav 例外**：一般规则「二进制不入库」（mp4/png/wav），但 voice_bank/ref_audio.wav 已有 42 个跟踪先例 = 声音库资产是设计内入库。判据 = `git ls-files` 同路径模式有无先例。
5. 老司机对「超范围文件」的正确处置 = 保持原样 + 报告（本次：ep-demo-pixar/assets/S07/run_vision_verify.py 未提交）。

## 结果

- 10 个新 commit（老司机），20 个 commit 上推（含并发 10 个）
- 本地/远程 0/0 同步，仓库积压清零
- 剩余工作区 = 运行态数据（按设计不入库）

## 复用的派工 prompt 骨架

见 /tmp/prompt-khs-commits.md（会话产物，结构：背景 → A/B/C/D 分组表+每组处理指令 → 硬性约束 4 条 → 完成输出格式）。核心约束措辞：
- 「只动上面分类的文件。任何之外的未跟踪文件 → 报告，不提交」
- 「B组抽查发现二进制或 secrets → 该目录排除并报告」
- 「逐 commit 提交（不要一个巨型 commit）」
- 「完成后输出：commit 列表 + 每组文件数 + push 结果 + 任何排除项及原因」
