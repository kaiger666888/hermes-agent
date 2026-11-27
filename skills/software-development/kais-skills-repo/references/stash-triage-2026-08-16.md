# 2026-08-16 push 审计 + stash@{0} 半成品 triage 完整记录

## 审计触发

Kai: "调查kmc管线相关变更是不是都已经push"。

## Push 审计结果

- 仓库：`/data/workspace/kais-hermes-skills`（`/home/kai/workspace/` 是 mergerfs 同一 inode 视图；hermes 侧 plugin symlink 用 `/home/kai/workspace/` 路径，skill symlink 用 `/data/workspace/`）
- 审计时 master 领先 origin/master **34 提交**（最后 push 2026-08-15 19:45:02 21a835b；本地最新 2026-08-16 02:49:53 2ce2484）
- 其中 **25 个**涉及管线路径（`-- skills/kais-movie-pipeline/pipeline/ plugins/kais_aigc/ skills/movie-experts/`）
- 热点文件：p11a_preview_clips.py (5 commits)、p03_form_c/orchestrator.py (3)、p14/p13/p11c/p09c (各2)、asset_bus.py (2)、qwen_eye.py (2)、canvas_sync.py (2)
- fetch 确认无 divergence → `git push origin master` 成功（`21a835b..2ce2484`）
- 10 个本地分支全部 `--merged master` ✅；两个 detached worktree（/data/workspace/kmc-ab-baseline、/tmp/kmc-head）无领先工作 ✅
- 未跟踪目录假阳性验证：`episodes/ep-demo-pixar/`（302MB）整目录 `??`，`git check-ignore p03_blacksmith_script_r2.json` → IGNORED（`.gitignore` 的 `**/episodes/**/*.json` 覆盖），非真实遗漏

## stash@{0} 半成品 triage（核心发现）

背景：GLM-429 限额中断（记忆 08-15/08-16 条目），stash@{0} 基于 ade549a（master 祖先），19 文件 WIP。

### 证据链：3 个 untracked 测试文件落地了、源码修复没落地

| 测试文件 | 运行结果 | 缺失的源码修复 |
|---|---|---|
| `tests/test_p10_engine_unavailable_gate.py` | **5/7 FAILED** | `pipeline/phases/p10_voice.py` +80行 engine_unavailable fail-fast 门控；`plugins/kais_aigc/tts_engine.py` +73行 D-09 kind 分类 |
| `tests/test_runner_fix_hint_error_type.py` | **ImportError**: `cannot import name '_peek_phase_authored_fix_required' from 'pipeline.runner'` | `pipeline/runner.py` +42行 phase 自署 error_type/fix_hint 保留 |
| `tests/test_phase_registry_canvas_map_consistency.py` | 6/6 通过 ✅ | 无缺失，可直接提交 |

`git log --all -S "engine_unavailable" -- p10_voice.py` 零结果 → 修复从未进任何提交。

### 逐文件 triage 结果

**CLEAN（stash 唯一载体 = 真丢失）：**
- `pipeline/phases/p10_voice.py`（+80行，engine_unavailable vs quality 双语义：100% engine-down → fail-fast RuntimeError + error_type:engine_unavailable + 引擎修复 hint；mixed<50% → 历史路径但 fix_instructions 双列；mute → 原语义不变）
- `pipeline/runner.py`（+42行，`_peek_phase_authored_fix_required()`）
- `plugins/kais_aigc/tts_engine.py`（+73行，`DEGRADE_KIND_ENGINE_UNAVAILABLE` + `_degrade_kind(reason)` 分类，envelope 带 kind）
- `pipeline/phases/p15_canvas_sync.py`（+129行，`_resolve_canvas_config`/`_resolve_canvas_db`：`.canvas.json` pinned config 优先 → KAIS_CANVAS_* env 兜底，修 tmux/subagent/fresh shell 的 env 漂移）

**CONFLICT（已被 master 正式提交取代 = 丢弃，非丢失）：**
- `p03_form_c/orchestrator.py` → 已由 32ee547（run2 缺陷#4 身份校验+空场景守门）+ 8c625a2（run3 缺陷#5 episode-scoping）精炼落地
- `p04_character_design.py` → 已由 c7887db（qwen-eye advisory QC，master grep 到 `qwen_eye_report` @1423）
- `p11a_preview_clips.py` → 已由 f73cc40（style_prefix+ltx_prompt join）
- `vision_verify.py` + `tests/test_vision_verify.py` → 已由 5cc8d43（引擎路由 qwen-eye 优先 GLM-4.6V 降级）

## 落地执行记录（2026-08-16 上午，Kai 批准后完成）✅

1. **补丁预提取**：4 个 CLEAN 文件逐个 `git diff stash@{0}^ stash@{0} -- <file> > /tmp/stash-fixes/<name>.patch`，对 HEAD 全部 `git apply --check` 通过。stash 内 6 个测试文件 apply-check 均 CONFLICT，但工作区版本基线 **57 passed** 全绿 → stash 测试版是陈旧版，无需提取（对照差异：test_p10b_degrade_warning 25 diff-lines / test_p10b_unit 5 行）。
2. **老司机 prompt**（`/tmp/prompt-stash-fixes.md`，模式可复用）：Step1 逐个 apply 4 补丁 → Step2 两个 commit（源码/测试分开，commit message 预写好）→ Step3 三组测试 → Step4 push。硬约束：补丁即真源不重写不重构、测试不全绿不 push、只动列出文件、失败停下报告不自行修。
3. **结果**：`6c4c5f5`（4 源码补丁 287 行原样落地）+ `f7a9ac7`（3 测试 484 行）→ push `2ce2484..f7a9ac7`。
4. **独立复核**（不信老司机自报）：三组测试 20+57+34 全绿独立复跑；**补丁逐字落地验证手法：`git diff stash@{0} -- skills/.../p10_voice.py | wc -l` = 0**（stash 与 HEAD 对该文件零差异 = 原样落地）；4 个关键符号（engine_unavailable/_peek_phase_authored_fix_required/_degrade_kind/_resolve_canvas_config）grep 确认。
5. **push 附带**：Kai 并行的 canvas-sync 两个 commit（5f43ead/984f871，clip_path alias 表）被 `git push origin master` 一并推上——正常 git 行为（push 推的是分支全部领先提交，不是指定 commit），复核其测试 2 passed 无害。

### 落地验证手法（可复用）

- **补丁逐字落地验证**：`git diff stash@{N} -- <file> | wc -l` = 0
- **plugins/kais_aigc 测试调用位置**：必须从 hermes-agent 仓库根目录跑 pytest（`tools.registry` 依赖 hermes-agent root 在 sys.path）；从插件目录跑会在 collection 阶段 ImportError。两处 `plugins/kais_aigc`（skills 仓库 / hermes-agent）是同一 inode。
- **stash 保留未删**（考古价值，含 5 个已取代 CONFLICT 旧版）；`~90` 个 untracked skill 文档目录（约 2MB，非管线代码）仍待批量分类提交——这是该仓库唯一遗留待办。

## 方法论沉淀（已写入 SKILL.md Pitfall 21）

- 中断 stash 必须**逐文件** triage，禁止整体 pop（会把已取代的旧版 WIP 砸回工作区）
- CLEAN/CONFLICT 判定：`git diff stash@{N}^ stash@{N} -- <file> > /tmp/f.patch && git apply --check`
- CONFLICT 后还要内容签名比对（grep 关键符号在 master 是否存在）才能判"取代"
- 老司机批次收尾验收标准：测试+源码**成对**落地，`git status` 无 untracked 测试残留
- 落地交给老司机时：补丁预提取 + apply 清单固定 + 预写 commit message + 测试门控 → 消除重写修复逻辑的自由度
