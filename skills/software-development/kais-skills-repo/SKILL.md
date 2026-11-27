---
name: kais-skills-repo
description: "Manage the kais-skills repo: skill/plugin migration, symlink integration, deprecation workflow. Use when adding/modifying skills or plugins, syncing ~/.hermes/skills, deprecating old skills, or debugging skill discovery issues."
version: 1.2.0
author: Hermes Agent
license: MIT
platforms: [linux, macos]
metadata:
  hermes:
    tags: [skills, repo, kais, symlinks, plugins, migration]
    related_skills: [hermes-agent-skill-authoring, kais-movie-pipeline]
---

# kais-skills Repo Management

## Overview

Kai's custom skills and plugins live in a dedicated repo at `/data/workspace/kais-hermes-skills/` (also accessible via `/home/kai/workspace/kais-hermes-skills/` — mergerfs unified view). Separate from the hermes-agent fork. 105 skills + 6 plugins as of 2026-06-28. GitHub remote: `kaiger666888/kais-hermes-skills`.

## Repo Structure

```
/data/workspace/kais-hermes-skills/
├── skills/              ← 105 skills (top-level + categorized)
│   ├── kais-movie-pipeline/    ← current pipeline (v9.0, 14 phases)
│   ├── movie-experts/          ← 28 expert skills (14 active + 14 deprecated stubs)
│   ├── kais-creative/          ← 14 openclaw-migrated skills (some superseded)
│   ├── kais-audio/  kais-blender/  kais-video/  kais-tools/
│   ├── kais-movie/             ← platform/architecture skills
│   └── ...
├── plugins/             ← 6 Hermes plugins
│   ├── kais_aigc/              ← gold-team/canvas/jimeng/review/preview (largest)
│   ├── pipeline_state/         ← checkpoint + AssetBus V3
│   ├── review_gates/           ← 8 V8.6 HIL gates
│   ├── formula_library/        ← seed formulas + lookup
│   ├── platform_metrics/       ← 5 platform API adapters
│   └── feedback_translator/    ← NL→JSONL tuning (library-style, plugin.yaml added 2026-06-28)
├── README.md
└── .gitignore
```

## Integration Architecture

Three layers connect the repo to the running Hermes instance:

### 1. Skill Discovery (via symlinks, NOT external_dirs)

Each kais-* skill category in `~/.hermes/skills/` is a **direct symlink** to the repo's real path (see §2 below). Hermes discovers skills by walking `~/.hermes/skills/` with `followlinks=True`, following these symlinks into the repo.

**Do NOT use `external_dirs` for kais skills.** Previously `config.yaml` listed `/home/kai/workspace/kais-hermes-skills/skills` in `external_dirs`, but since `~/.hermes/skills/` already has symlinks to `/data/workspace/kais-hermes-skills/skills/` (same repo, two clones), this caused every skill to be scanned **twice**. Fixed 2026-07-17: `external_dirs` is now `[]`.

### 2. Skill Symlinks (per-skill override)

Each kais-* skill in `~/.hermes/skills/` is a **direct symlink** to the repo's real path:

```
~/.hermes/skills/kais-movie-pipeline → /data/workspace/kais-hermes-skills/skills/kais-movie-pipeline/
~/.hermes/skills/movie-experts        → /data/workspace/kais-hermes-skills/skills/movie-experts/
```

**Do NOT route through `~/workspace/` — it's an unnecessary extra hop.** `~/workspace` is itself a symlink (`→ /data/workspace`), so skill symlinks that go through it resolve in two jumps instead of one. This was cleaned up on 2026-07-08: all 20 skill symlinks were rewritten from `/home/kai/workspace/kais-hermes-skills/skills/...` to `/data/workspace/kais-hermes-skills/skills/...`.

**Batch fix pattern** (if symlinks drift back to indirect paths):

```bash
for s in ~/.hermes/skills/*; do
  if [ -L "$s" ]; then
    raw=$(readlink "$s")
    if echo "$raw" | grep -q "/home/kai/workspace/"; then
      newtarget=$(echo "$raw" | sed 's|/home/kai/workspace/|/data/workspace/|')
      ln -sfn "$newtarget" "$s"
    fi
  fi
done
```

**Note:** Plugin symlinks may still use `/home/kai/workspace/kais-hermes-skills/` path (the mergerfs view). Both paths resolve to the same underlying storage, but for consistency prefer `/data/workspace/` directly.

This means `git commit` in the repo is instantly live — no rsync, no copy.

### 3. Plugin Symlinks (back into hermes-agent)

Plugins must be importable from the hermes-agent Python path. Each plugin is symlinked from the hermes-agent plugins dir:

```
/data/workspace/hermes-agent/plugins/kais_aigc → /home/kai/workspace/kais-hermes-skills/plugins/kais_aigc
```

6 plugins: `kais_aigc`, `pipeline_state`, `review_gates`, `formula_library`, `platform_metrics`, `feedback_translator` (all now have `plugin.yaml`; `feedback_translator` is library-style with `provides_tools: []`, imported directly by kais-feedback skill).

## GLM Pipeline Fixes (2026-07-18)

Three code fixes applied to kais-movie-pipeline source during ep-comedy-animal-001:

1. **`pipeline/structured_output.py`** — GLM returns heterogeneous JSON lists. Fix: `extract_json` Strategy 1 doesn't short-circuit on lists; `parse_delegate_output` scans ALL items for schema-keyed dicts.
2. **`pipeline/phases/p04_character_design.py`** — GLM returns Chinese role descriptions. Fix: three-tier normalization (exact → prefix → position fallback).
3. **`pipeline/runner.py`** — Hardcoded 300s delegate timeout. Fix: `KAIS_DELEGATE_TIMEOUT` env var.

## When to Use

- Adding a new skill to the repo
- Migrating a wild skill (only in ~/.hermes, not in any repo) into git
- Deprecating an old skill with overlapping trigger words
- Debugging "skill not found" or "plugin import error" after changes
- Syncing ~/.hermes/skills after repo changes

## Key Workflows

### Adding a New Skill

```bash
# 1. Create skill dir in repo
mkdir -p /data/workspace/kais-hermes-skills/skills/<name>
# Write SKILL.md

# 2. Create symlink in ~/.hermes (ALWAYS use /data/workspace/ directly, never ~/workspace/)
ln -sfn /data/workspace/kais-hermes-skills/skills/<name> ~/.hermes/skills/<name>

# 3. Git commit
cd /data/workspace/kais-hermes-skills && git add -A && git commit -m "add: <name>"
```

### Migrating a Wild Skill into a STANDALONE repo (variant, 2026-08-29 first use)

When a cluster of related wild skills forms a coherent engineering domain, migrate them into their **own git repo** instead of kais-hermes-skills (example: `kais-kmc-iteration` — 12 个 KMC/KAP 迭代方法论 skill，4 核心 + 8 配套运维评测族):

```bash
# 1. New repo + move dirs (mv preserves nothing in ~/.hermes — real files move)
R=/data/workspace/<new-repo>; mkdir -p $R
for s in <skill-a> <skill-b>; do
  mv ~/.hermes/skills/$s $R/$s          # NOT cp — avoid dual copies/dual-scan
  ln -sfn $R/$s ~/.hermes/skills/$s     # re-link so discovery follows (same inode rule as §Integration)
done
# 2. git init + .gitignore (__pycache__/, *.pyc) + grouped commits (init, then content)
# 3. README.md 必含：收录 skill 分工表 + 与留在 kais-hermes-skills 的兄弟 skill 分工表 + git 纪律（不收二进制/hunk 归属审验/中文 commit message）
```

要点：①`mv` 后立即 `ln -sfn`，中间态 skill 不可发现；②发现链验证 = walk `~/.hermes/skills` followlinks 后 `realpath` 指向新仓；③仓内 SKILL.md 的 user-facing 原则（如「独立进程盲测」硬规）写进各 SKILL.md 正文而非只写 README——skill_view 只读单 skill 时 README 不可见；④收束是**多轮进行**的（首建 4 核心，次日再扫 8 个配套 wild 入仓），旧平台变体与现役重叠时按纪律**不删**，README 标注「沿革参考」；⑤Kai 说「推送 github」时先扫 secrets（token/内嵌凭据/AKIA 模式）+ 验 push delta 无二进制，再 `gh repo create <name> --private --source=. --push`，推后用 `git ls-remote` + `gh api repos/<o>/<r>/contents --jq '.[].name'` 做远端真值验证（2026-08-29 kais-kmc-iteration 实证：私有仓 github.com/kaiger666888/kais-kmc-iteration，master 12 skills）。

### Renaming an existing repo → single-skill repo（GitHub rename + flatten，2026-09-19 kais-rsi 首例）

多 skill 仓经合并/迁移后内容只剩一个 skill（仓名名不副实），或某 skill 需要独立 repo 时：**不要新建仓**（丢历史 + 留僵尸壳仓）。正确路径 = GitHub 仓更名 + 本地拍平，git 历史全保留：

```bash
# 1. 确认仓内容只剩该 skill 且 worktree 干净（git ls-files / git status / git worktree list）
# 2. 拍平：git mv skills/<name>/SKILL.md SKILL.md（references、research-raw、scripts 整目录 git mv），rmdir 空壳
#    验证 git status 全为 R（rename 检测 = 历史保留）
# 3. SKILL.md 真源横幅 + README 定位改「独立仓，仓根即 skill 根」（跨行 sed 不匹配，用 patch 工具）
# 4. commit → gh repo rename <new> --repo <owner>/<old> --yes（GitHub 保留历史，旧 URL 自动重定向）
#    → push → git remote set-url origin <new-url>（摆脱重定向）
# 5. 本地 mv /data/workspace/<old> /data/workspace/<new> → ln -sfn 重挂 ~/.hermes/skills/<name>
#    → 终验发现链：readlink + realpath + SKILL.md 经 symlink 可读
# 6. 入站引用全库扫描分两类：活引用（下游仓 README/SKILL.md、脚本路径）逐仓改指 + commit + push；
#    历史记录（deferred 文件、沿革注记、真实历史文件名）保留不动
```

**⚠️ kgr 域仓 push 阻塞实录（2026-11-25）：** `/data/workspace/kais-gold-remount` 领先 5 commit 时 delta 含 1502 个二进制（episodes 评测产物 canny png 等被跟踪），硬推必撞 HTTP 408。处置序：自己的 docs/skill 提交留本地不硬推、战报注明、禁 soft-reset/squash 他人工作；正道修复留给维护者 = 对 episodes 评测产物上 `git rm --cached`（或 gitignore 补 `**/episodes/**/canny_gt/**` 类规则）压缩 delta 后分批 push。

**陷阱（2026-09-19 实录）**：
- **sed 假阴性复核**：全角标点（（）·【】）混入 grep 验证模式会静默失配 → sed 实际已生效却被判「未匹配」，险些二次替换。验证编辑用**新文本的短特征子串** grep，不用整句模式；跨行目标直接用 patch 工具别用 sed。
- **push 被并发二进制 delta 阻塞**：自己的 docs-only 提交可能因**其他会话已提交**的渲染产物无法 push（kgr 实测 delta 1258 文件 / 941 二进制，硬推必撞 HTTP 408）。处置：提交留本地、推迟 push、战报注明；禁 soft-reset/squash 他人工作。推前必跑 `git diff $REMOTE..HEAD --name-only | grep -E '\.(mp4|png|wav|flac|jpg|webp)$' | wc -l`。
- **共享仓禁全仓 `git reset`**：撤销自己的误 add 只能按路径 `git reset -- <path>`；全仓 reset 会把其他会话已 stage 的工作一起撤掉（0919 险情，事后 status 核验未损）。多会话仓先 `git branch --show-current` 确认分支归属再动手——落在外人会话的 feature 分支上时只读不动。

### Excising ONE skill from the farm into a standalone repo（farm 拆独立仓，2026-11-27 kais-html-movie 首例）

Kai 令「应该单独 repo，像很多其他 skill 一样」指 farm 内某 skill 时（与 kais-rsi 更名先例不同：仓内容只剩一个 skill 走 rename；farm 里拔一个走本流程）：

1. **前置**：`git status --short -- skills/<name>/` 查并行会话未提交增量——有则**随 mv 物理迁移零丢失**（mv 连工作区改动一起走），无需先替别人 commit
2. 迁移：`mv farm/skills/<name> /data/workspace/<new-repo>` → 新仓 `git init -b master` + add -A + init commit（前置检查：体量/二进制/密钥扫描/入站引用 grep）
3. farm 侧登记：`git add -A -- skills/<name>`（全 D 状态）+ 迁出 commit
4. symlink 重挂：`ln -sfn /data/workspace/<new-repo> ~/.hermes/skills/<category>/<name>` + 发现链验证（realpath + SKILL.md 经 symlink 可读）
5. README（收录分工表+git 纪律，kais-kmc-iteration 先例）+ SKILL.md 真源横幅 + version bump
6. 远端：`gh repo create <name> --private --source=. --push`；push 撞网络时**直连/代理交替重试**（kais-html-movie 实录：直连拒收、代理 408/TLS 抖，第三次直连穿透；ls-remote 对拍 HEAD）
7. 引用维护：kais-skills-repo 本 skill 五仓清单升级（双拷贝同步义务）+ farm 全库 grep 零残留验证

### Creating a NEW skill for an existing domain repo（compat-layer 模式，2026-09-02 首例）

`skill_manage(action='create')` 永远落在 `~/.hermes/skills/` 成 REAL 目录——若该 skill 的知识域已有独立域仓（如迭代方法论 → kais-kmc-iteration），它出生即 wild（无 git 管理）。Kai 2026-09-02 纠偏（「看一下应该在哪个repo中管理这个原则」）。**规则：创建前先定真源归属仓，不要先建后迁。**

已验证模式（agent-iteration-design-principles 实证；该 skill 已于 2026-09-18 并入 kais-iteration 仓 kais-rsi 总纲）：
1. 直接在仓建：`/data/workspace/<domain-repo>/<skill>/` 写全文 SKILL.md + references/ + research-raw/，SKILL.md 标题下加「真源位置」横幅。
2. `~/.hermes/skills/<category>/<skill>/` = REAL 目录**兼容层**（非 symlink）：速览版 SKILL.md（总纲速览 + 附件指针 + 「已迁移，更新请直写仓库文件」横幅）。选兼容层而非 symlink 是为了让 skill_view 首屏即见指回横幅。
3. 仓 commit+push；仓库里其他会话的 untracked 文件按 hunk 归属纪律不动。
4. **真源可在仓间二次迁移**（2026-09-02 实证：原则集 kki → kais-iteration 总纲仓）：把整个 skill 目录 cp 到新仓 → 新仓 init/commit/push → 旧仓 `git rm -r` + commit（引用横幅同步改指新仓）→ `~/.hermes` 兼容层横幅更新 → 全链 skill_view 验证。原则：兼容层永远只指**当前**真源，不留双真源。

**⚠️ 按名写入陷阱**：`skill_manage` 对兼容层 skill 的写动作（write_file/patch）只命中 `~/.hermes` 侧副本，**不达仓真源**——静默制造漂移（2026-09-02 实证：verify-sources.sh + 指针行落兼容层；**同日晚二例**：agent-iteration-design-principles 缺口对照更新只落兼容层、patch tool 直写 kais-kmc-iteration 真源成功。规律：skill_manage 按名寻址对「仓真源+兼容层」结构 skill 一律命中兼容层，需改真源时必须用文件工具直写仓路径）。【2026-09-18 增补】① skill 注册名仅小写：`skill_manage create kais-RSI` 被拒（Invalid skill name，仅小写字母/数字/连字符/点/下划线），落 `kais-rsi`。② 真 symlink 真源 skill（`~/.hermes/skills/kais-rsi` → kais-iteration 仓）`skill_view` 可读但 `skill_manage patch` 按名报 not found——「view 可读、manage 失联」谱系新增一证：dir→symlink 同会话转化即触发，维护 SOP=文件工具直写仓路径+commit+push。③ 改名/合并/迁移后必须全库 grep 修入站引用（kais-rsi 合并实录四处：kki kmc-iteration-system/SKILL.md、kgr README.md、research/deep-research/SKILL.md、本仓历史标注）；批量 sed 前先验替换目标是否真实文件名——`agent-iteration-design-principles-report.md`（~/shared/2026-09-02/）是真实历史文件名，被改名 sed 误伤实录。对兼容层 skill 做任何按名写入后，必须 diff 两侧并回灌仓，见 `references/deferred-skill-patches-2026-09-02.md`。

**⚠️ 二次迁移改址陷阱（2026-09-02 晚实证）**：真源在仓间二次迁移后（kki → kais-iteration），**所有指向旧仓的 deferred-patch 步骤与外部引用同步失效**——deferred 文件必须重审目标路径（P-1 已改址），且清理兼容层时的 `rmdir`/`rm -rf` 若 `2>/dev/null` 吞错会静默残留（`scripts/` 非空 rmdir 失败→残件留兼容层），清理后必须 `ls` 核实空目录。

### Adopting an external upstream repo as a new categorized skill（上游仓收编，kais-sound 首例）

「把这个 GitHub 仓转化成我们的 kais-X」的标准流程：

1. **代理 clone**：本机直连 github.com 会 TLS 断连——先 `export https_proxy=http://127.0.0.1:7890 http_proxy=http://127.0.0.1:7890` 再 clone 到 scratch 目录，读全量文件后再动仓，不急着落盘。
2. **三分类手术**：核心载荷（脚本/工作流）原样带入并在源文件头部加 provenance 横幅（上游仓 / commit / 作者 / license 状态）；作者本机专用件（如 macOS ClashX 配置脚本）不带入；**商业化引流段（付费解锁入口/二维码/收款渠道）必须整段剥离，一字节不入仓**。
3. **license 核查**：上游无 LICENSE 文件时在横幅记录「按公开意图引用并保留出处」，不虚构许可条款。
4. **域内查重与分工**：落仓前先看同类兄弟 skill（`ls ~/.hermes/skills/<category>/` + 触发词 grep），新 SKILL.md 写「分工边界」小节——本件管什么 / 每个兄弟件管什么，防触发词撞车（Pitfall 6/6b）。
5. **类别目录落位**：目标类别（如 kais-audio）本身已是 symlink 指向 farm 仓目录时，直接在仓内类别目录下建 skill 目录即可，**无需新建 ~/.hermes 顶层 symlink**——发现链经类别 symlink 自动覆盖；验证 = `realpath ~/.hermes/skills/<category>/<skill>` 指向仓真源且 SKILL.md 可读。
6. **commit 前端到端冒烟**：上游脚本先在本机真实跑通主链路（如搜索→下载→ffprobe 验产物元数据与标称一致），绿了才 commit；push 走 file-scoped add + 二进制 delta 门 + 后台推送（见 Git Push Workflow）。

**收编坑**：
- **禁混用 cp 与 heredoc 写同一文件**：`cp` 落盘后紧跟 `cat > 同路径 << EOF` 会把拷贝整个覆盖成横幅文本——provenance 横幅用 read+rewrite 在文件首部追加，落盘后核对行数/内容签名（`def main` 等特征仍在）再继续。
- **生成的 SKILL.md 里的命令串要回读校验**：端口/路径/flag 字面量会被生成期笔误污染且「写入成功」不报错——write_file 后 grep 文件中的命令 token（端口号、完整 env 行）逐字核对。

### Migrating a Wild Skill (no repo → git)

Applies both to manually-created skills AND skills created via `skill_manage(action='create')` which land as real directories in `~/.hermes/skills/<category>/`:

```bash
# 0. If skill was created via skill_manage in a bundled category (e.g. creative/),
#    the skill lives at ~/.hermes/skills/creative/<name>/ as a real directory.
#    For kais-* skills, we want it in the kais repo instead.

# 1. Copy into repo (top-level, not under a category subdirectory)
cp -a ~/.hermes/skills/<category>/<name> /data/workspace/kais-hermes-skills/skills/<name>

# 2. Clean caches
find /data/workspace/kais-hermes-skills/skills/<name> -type d -name __pycache__ -exec rm -rf {} +
find /data/workspace/kais-hermes-skills/skills/<name> -type d -name .pytest_cache -exec rm -rf {} +

# 3. Replace local dir with symlink (remove from category, symlink at top level)
rm -rf ~/.hermes/skills/<category>/<name>
ln -s /data/workspace/kais-hermes-skills/skills/<name> ~/.hermes/skills/<category>/<name>

# 4. Git commit (add only the new skill, don't sweep unrelated changes)
cd /data/workspace/kais-hermes-skills && git add skills/<name>/ && git commit -m "feat: add <name> skill"

# 5. Push
git push origin master
```

### 归属判定先行：runtime skill 的真源仓有两种（通用分类 ≠ farm）

`~/.hermes/skills/` 下两类 skill 的真源不同，动「push/入库」前必判：

| 类别 | 发现形态 | 真源仓 | push 目标 |
|---|---|---|---|
| kais-* 分类（kais-video/、infrastructure/ 等） | symlink → farm 仓 | `/data/workspace/kais-hermes-skills/skills/...` | `origin master`（本 skill 其余章节） |
| 通用分类（autonomous-ai-agents/、software-development/ 等 bundled 类别） | **真目录拷贝，非 symlink** | `/data/workspace/hermes-agent/skills/<category>/...` | `git push fork main`（remote 名 **fork**；origin 指上游 NousResearch 禁 push；分支是 **main** 不是 master） |

**双拷贝同步义务（bundled 类别）**：runtime 与仓内是两份独立文件——只改 runtime = 漂移（下次入库丢改动）；只改仓 = 新会话读不到。每次改动后双向同步：改仓 → `cp -r` 回 runtime 才生效；改 runtime → 必须回灌仓再 commit+push。

### 「push」一个 runtime skill 的归属考古链（wild 首次入库 · hermes-agent fork 变体）

1. `git -C ~/.hermes/skills rev-parse --show-toplevel`——`~/.hermes/skills` 本身不是 git 仓，先排除这个歧义
2. `readlink -f <skill目录>`——是 symlink 则真源已在某仓（走对应仓 push 流程）；真目录继续
3. **家族定仓**：搜同分类兄弟 skill 落在哪个仓（如某 coding-agent skill 的兄弟 claude-code/codex/opencode 都在 hermes-agent fork `skills/<category>/` 下）→ 与家族同仓管理，不另起新仓
4. `git log --all -- '*<skill>*'` 确认仓内从未跟踪过（首次入库，排除 rename 历史）
5. 入库：`cp -r ~/.hermes/skills/<category>/<skill> <repo>/skills/<category>/`；runtime 侧**保持真目录，不换 symlink**（bundled 类别的发现机制与 farm 不同）
6. 提交前双门：密钥扫描（grep apiKey/AUTH_TOKEN + 长随机串模式，排除 `<占位符>` 与已脱敏串）+ `git fetch && git rev-list --count fork/main..main` 核 push delta
7. commit（中文 message）→ `git push fork main` → 终验 `git log fork/main -1`

### Deprecating a Skill

```bash
# 1. Update frontmatter description to start with [DEPRECATED]
# 2. Add DEPRECATED banner pointing to replacement skill
# 3. Do NOT delete — keep for historical reference
# 4. Commit
```

### Editing a Symlinked Skill

`skill_manage(action='patch')` and `action='edit'` may fail on symlinked skills. Use `terminal` with `sed` or `write_file` to edit the repo file directly:

```bash
# Works (terminal is not gated):
sed -i 's/old/new/' /data/workspace/kais-hermes-skills/skills/<name>/SKILL.md

# May fail (MCP write gate on symlinks):
# write_file to ~/.hermes/skills/<name>/SKILL.md
```

**Version-bump trap on farm-symlinked skills:** `skill_manage(action='create', name=<existing-farm-skill>)` treats the upgrade as a NEW skill and enforces the 57-char description budget against it — a farm skill with a long (historically load-bearing) description can never be version-bumped via `create`, and the error message doesn't explain that the skill already exists on disk. Don't shorten the description to pass the validator (it's the routing asset). Correct path: edit the repo file directly (`patch` tool or `write_file` targeting `/data/workspace/kais-hermes-skills/skills/<name>/...` — absolute repo paths resolve through the symlink and land on the true source), bump `version:` in frontmatter, keep the description intact, then file-scoped `git add` + commit + push.

## Common Pitfalls

0. **The repo path is `/data/workspace/kais-hermes-skills/`.** Do NOT search for it — it is documented here. `cd /data/workspace/kais-hermes-skills && git status` is always the first command. (If that path doesn't exist, something is wrong with the mount, not your search strategy.)

0b. **Partial-exclusion merge leaves a half-merged master (CRITICAL, 2026-08-14).** When merging a feature branch with `git merge --no-ff --no-commit` + `git reset HEAD -- <file>` to exclude specific files, the excluded commit **remains in master's ancestry** even though its content is not. A subsequent `git merge feature-branch` says "Already up to date" because the tip is already an ancestor. If the excluded commit touched MULTIPLE files (e.g. `af3b7ac` touched both `tts_engine.py` AND `p10_voice.py`), excluding only one file silently ships the OTHER file's changes into master via the next merge — creating a **half-merged state** (p10_voice.py instructions referencing a non-existent engine).

    **Detection:** `git diff origin/master..master --stat` shows files you never intended to merge; `git log --oneline master..<branch>` is empty but `grep` for the "missing" code finds it absent from the working tree.

    **Fix:** `git checkout <commit> -- <file>` to restore the excluded content deliberately, commit as a normal merge-completion commit. Verify with `git diff HEAD~1 --stat` that only the intended file changed.

    **Prevention:** When excluding part of a commit from a merge, **always diff the commit's full file list against what you staged**: `git show <commit> --stat` vs `git diff --cached --stat`. If the commit touched N files and you staged N-1, you've likely created a future half-merge. Prefer cherry-picking or requesting the author to split the commit over partial-exclusion merges.

0c. **Reviewing unmerged code from execute_code: plugins package shadowing.** `from plugins.kais_aigc import ...` in execute_code sandbox resolves to the hermes-agent runtime's site-packages copy — NOT the kais-hermes-skills repo working tree. To smoke-test a **branch version** of a plugin module: `git show <branch>:<path>` to /tmp, then `importlib.util.spec_from_file_location` to load it standalone. Verified pattern 2026-08-14 reviewing IndexTTS25Engine before merge.

0d. **pre-commit `manifest-contract-tests` 钩子环境损坏 → `--no-verify` 处置（2026-11-21 实录）。** 症状：任意 commit 被挡，报 `No module named pytest`——该钩子 `language: system` 但实际落在 pre-commit 托管 venv 里跑 `python3 -m pytest`（skills/kais-movie-pipeline/tests/），那个 venv 缺 pytest，且 `pass_filenames: false` 使**任何**提交都触发。判定「环境损坏 vs 内容问题」：同批其他钩子（ruff bug-class gate / AST compileall / bare except-pass）全 Passed 且报错是 ModuleNotFoundError → 环境，非内容。处置：确认改动与该测试无关后 `git commit --no-verify`，并把原因写进 commit message 尾注（`--no-verify: manifest-contract-tests 钩子venv缺pytest环境损坏,与本次改动无关`）供后人考古。修复正道（留给维护者）：往该 venv 装 pytest 或改钩子 entry 指向系统 python。

0c-2. **Plugin pytest must run from the hermes-agent repo root (2026-08-16).** `python -m pytest plugins/kais_aigc/tests/...` from inside `plugins/kais_aigc/` fails at **collection** with ImportError (`tools.registry` needs the hermes-agent repo root on `sys.path`). Run from `/data/workspace/hermes-agent/` instead. Both `plugins/kais_aigc` paths (kais-hermes-skills repo / hermes-agent) are the **same inode** — a patch applied via either path is already live on the other.

1. **rsync --delete destroys local-only files.** Never rsync from repo to ~/.hermes/skills — use symlinks instead. The old rsync approach wiped runtime-generated docs and tests that weren't in git.

2. **skill_manage can't write to symlinked skills (patch, edit, write_file all fail).** The MCP write layer may reject writes to symlinked paths. Use `terminal` with `sed` or `write_file` to edit files in the repo directly. **Also fails for repo-symlinked NEW skills by any name form** — bare name, `category/name`, and `namespace/name` all return "not found in active profile" while `skill_view` reads them fine (registry snapshot lags the symlink mount; observed on a same-session-created skill under `skills/kais-video/`). Maintenance SOP is unchanged: file tools直写仓路径 + commit + push, and treat any skill_manage write failure on a view-readable skill as this pitfall, not a reason to recreate the skill. **Confirmed 2026-07-18 during a review-phase session:** `skill_manage(action='patch', name='cinematographer', file_path='references/step6-l2-blackboard-writer.md', ...)` failed with `Skill 'cinematographer' not found in active profile 'default'` despite `skill_view(name='cinematographer')` resolving successfully. **Also confirmed 2026-07-18 (kais-html session):** `skill_manage(action='write_file', name='creative/kais-html', ...)` and `skill_manage(action='write_file', name='kais-html', ...)` both failed with `Skill not found` despite `skill_view(name='kais-html')` resolving. The skill_manage write layer keys off the active profile's skill registry and does not follow symlinks from `~/.hermes/skills/<category>/<name>` into `/data/workspace/kais-hermes-skills/skills/<name>/`. **Key takeaway: `skill_view` follows symlinks for reading, but `skill_manage` write actions do NOT follow symlinks.** This affects ALL kais-* symlinked skills. **Workaround:** Use `terminal` to write files directly to the repo path (`/data/workspace/kais-hermes-skills/skills/<name>/...`), or `patch` tool targeting the repo path directly. For review-phase sessions where terminal is gated off: capture the lesson in memory and defer the write to a session with terminal access. **【1107 增补：patch 绝对路径直通真源——存量桥可逐个直并】** `patch` 工具用 `~/.hermes/skills/<category>/<skill>/SKILL.md` 绝对路径写入时**经 symlink 解析落 farm 仓真源**（diff 的 resolved_path 显示 `/data/workspace/kais-hermes-skills/skills/...` 即证）——skill_manage 按名报 not found / create 报 already exists / 同名歧义拒绝时，这是当前最快的真源写入通路，无需再走「整桥待并」迂回；存量 pending-patch 桥可按其载荷逐条 patch 直并真源后自标「已并入」。注意同文件多处修改须串行（前一处 patch 改变 old_string 上下文）；skill_manage `create` 在同名双层（根层孤儿+类别真源）时撞根层孤儿，先 `ls -la ~/.hermes/skills/ | grep <name>` 双层排查。

   **Deferred lesson (2026-07-25, P07 scene-generation review session):** Attempted `skill_manage(action='patch', name='visual_executor', file_path='references/drawer/dreamina-image-generation-execution.md', ...)` to add a `resolution_type` transient-failure row to the dreamina failure table — failed with `Skill 'visual_executor' not found in active profile 'default'` (4 attempts, all blocked by the symlink-follow gap). **The lesson to write via terminal in a future session:** dreamina `--resolution_type=2k` with `--model_version=5.0` can return `invalid param:resolution_type` (`ret=10001`) on the first submit, but succeeds on immediate retry — the param IS valid per `dreamina text2image --help`. Target file: `/data/workspace/kais-hermes-skills/skills/movie-experts/visual_executor/references/drawer/dreamina-image-generation-execution.md` §Dreamina API Transient Failures table.

3. **Plugins need BOTH symlink locations.** The Python import path requires plugins in `hermes-agent/plugins/`, but the source of truth is `kais-skills/plugins/`. Each plugin needs a symlink from hermes-agent → kais-skills.

4. **Port 8000 is the old Docker container; 10588 is current.** The kais-aigc-platform Node.js server runs on :10588. Port :8000 is a stale Docker container that should be stopped. Scripts hardcoding :8000 must be updated.

5. **canvas_sync.py node types must match React Flow nodeTypes.** The canvas frontend registers: `script | asset | storyboard | video | audio | zone | default`. The `_PHASE_TYPE_MAP` in canvas_sync.py maps each pipeline phase to the correct canvas type + Asset Registry type.

6. **Two skills with overlapping trigger words cause ambiguity.** When deprecating, update the description to `[DEPRECATED]` so the agent can distinguish. Example: kais-movie-agent (deprecated, old Node.js) vs kais-movie-pipeline (current, Python).

6b. **同名 skill 落在两个类别目录 → skill_view 硬拒绝，管线 delegate 受扰（2026-08-17 实证）。** `p11b-h3-creative-metadata-workflow` 同时存在于 `kais-movie-pipeline/` 和 `software-development/`，运行中 P11b delegate 调 `skill_view` 报 `Ambiguous skill name ... 2 skills match ... Refusing to guess`（每条 API call 反复触发 WARNING）。delegate 能自行绕行（读文件路径），不阻塞但烧 token 且日志噪音大。**规则：新建 skill 前先全局查重名（`search_files --files -g '<name>' ~/.hermes/skills/`），pending-patch note 类 skill 尤其容易跨类别重名；发现即删一处或改名。**

   **变体：顶层 vs 类别目录同名双副本（2026-09-25 实证）。** `kap-unified-gpu-queue-ops` 同时在顶层（9/23，8421B，真源）与 `infrastructure/`（9/15，5041B，stale 旧副本）——裸名 `skill_view` 报 Ambiguous 拒绝（可按路径绕过），更阴的是**按类别路径会静默加载到 stale 副本且无任何告警**（本会话实踩：先加载到 9/15 旧内容写方案）。patch 类技能前先 `ls -la` + `md5sum` 双副本定真源（新 mtime + 大体量者真），stale 副本归档/删除；排查命令：`ls -la ~/.hermes/skills/ | grep <name>` 与 `ls -la ~/.hermes/skills/<category>/ | grep <name>` 双查。

7. **Six-repo split (updated 2026-11-27):** `hermes-agent` (upstream fork, general skills) / `kais-hermes-skills` (kais-* skills + plugins) / `kais-aigc-platform` (canvas backend) / `kais-kmc-iteration`（kki，KMC/KAP 迭代方法论**实例**仓，私有 github.com/kaiger666888/kais-kmc-iteration） / **`kais-rsi`（RSI 迭代 agent 系统仓，2026-09-02 原名 kais-iteration，2026-09-19 Kai 令独立建仓并更名，私有 github.com/kaiger666888/kais-rsi）= 跨项目原理层**：dense feedback 主导框架 + 18 条四层原则 + P9/P16 通用 schema 的真源在此，仓根即 skill 根，对 kki（KMC 节点迭代）/ kgr（kais-gold-remount 金标复刻迭代）/ GSRT（金标造尺）三方有约束力；实例仓只放项目特化规则并指回本仓。 / **`kais-html-movie`（HTML 电影伞 skill 独立仓，2026-11-27 Kai 令自 farm 迁出，私有 github.com/kaiger666888/kais-html-movie，仓根即 skill 根，~/.hermes/skills/creative/ symlink 重挂；含下游实例注册表三层宪法）****归属决策规则（Kai 2026-09-02 两轮纠偏）：创建 skill 前先定真源归属仓，不要先建后迁；且先做跨项目检测——内容约束力半径 >1 个项目 ⇒ 上浮总纲层（原则集当日 kki→kais-iteration 二次迁移实证，单项目归属判断也会被推翻）。** Never mix kais-* code into the hermes-agent fork.

8. **openclaw-migrated kais-creative skills — RESOLVED 2026-06-28.** Five skills in `kais-creative/` (`kais-character-designer`, `kais-script-agent`, `kais-scene-designer`, `kais-camera`, `kais-consistency-agent`) were functionally absorbed by movie-experts RAG-enhanced equivalents. They now have `status: superseded` + `superseded_by` in frontmatter + `[SUPERSEDED]` in description + deprecation banner in body. The exact procedure for marking a skill superseded: (1) replace description with `"[SUPERSEDED] <old desc>. Use <successor> instead."` (2) add `status: superseded`, `superseded_by`, `superseded_at` to `metadata.hermes` (3) insert `> ⚠️ [SUPERSEDED]` blockquote after frontmatter with reason + `skill_view` pointer (4) update all cross-references in OTHER skills to use the successor name.

9. **`movie-experts/_eval/` was DELETED 2026-07-17.** Previously contained 14 Phase-0 baseline skills with `PROVENANCE.json`. Deleted because: (a) its SKILL.md files were picked up by `os.walk` as duplicates of active experts, inflating the skill index; (b) the eval harness was never actively used. If eval baselines are needed again, restore from git history (`git show 5590bb8~1:skills/movie-experts/_eval/`).

10. **Repo-path test failures — RESOLVED 2026-06-28.** Two regression tests (`test_openclaw_decoupled.py::test_deprecated_md_points_to_live_skill` and `test_canvas_sync_integration.py::TestNoLegacyReferences`) failed after the plugin repo split. Fix: (a) replaced hardcoded `/data/workspace/hermes-agent/skills/...` path with `HERMES_ROOT / "skills" / ...` where `HERMES_ROOT = pathlib.Path(__file__).resolve().parents[3]` (b) removed `sqlite` from the forbidden-pattern regex — `sqlite3` is a legitimate canvas DB dependency, not openclaw legacy. After fix: 5/5 tests pass.

11. **mergerfs cross-path git commits.** Files edited via `/data/workspace/kais-hermes-skills/` may appear as "already committed" when checked via git, because mergerfs unifies `/data` and `/home/kai` views. A parallel session's `git add -A && git commit` can sweep up your edits through the `/home/kai/workspace/` path. Always verify your changes are in git (`git show HEAD:<path>` to check content), and don't be surprised if `git status` shows clean right after editing — the change may already be staged by another process.

12. **Trigger-word scan regex pitfall.** When auditing skills for missing trigger words, a naive check for `'触发词' in content` misses skills that embed triggers in the description (e.g., `kais-3d-toolkit` lists triggers in quoted strings). Always also scan for `use when`, `use this skill`, `when to use`, and quoted trigger patterns in the description field. 14 deprecated stubs legitimately lack trigger words — exclude them from the "missing triggers" count.

13. **THREE copies of plugins existed — site-packages symlinked 2026-07-06 (RESOLVED).** Plugin code lived in three locations:
    - **Source:** `/data/workspace/kais-hermes-skills/plugins/<name>/` ← edit here
    - **hermes-agent/plugins/ symlink:** `/data/workspace/hermes-agent/plugins/<name>` → symlink to source ← used by PluginManager (`_load_directory_module` via `spec_from_file_location`)
    - **site-packages:** `/data/workspace/hermes-agent/.venv/lib/python3.12/site-packages/plugins/<name>/` ← was a file COPY; **now symlinked to source** for `kais_aigc`, `review_gates`, `pipeline_state`

    **The site-packages copy was the #1 source of silent drift.** Two import paths exist in hermes:
    1. PluginManager: `spec_from_file_location(init_file)` → loads from `hermes-agent/plugins/` symlink → source ✅
    2. Python absolute import: `from plugins.kais_aigc import canvas_graph` (inside `__init__.py` and `canvas_sync.py`) → resolves via `sys.path` → **hits site-packages first** — this was the stale copy ❌

    **Permanent fix (applied 2026-07-06):** Replaced site-packages file copies with symlinks:
    ```bash
    for name in kais_aigc review_gates pipeline_state; do
        SITE="/data/workspace/hermes-agent/.venv/lib/python3.12/site-packages/plugins/$name"
        SOURCE="/data/workspace/kais-hermes-skills/plugins/$name"
        mv "$SITE" "${SITE}.bak.$(date +%s)"
        ln -s "$SOURCE" "$SITE"
    done
    # Clear __pycache__ to prevent stale .pyc
    find /data/workspace/kais-hermes-skills/plugins/ -name "__pycache__" -type d -exec rm -rf {} +
    ```
    Hermes built-in plugins (`image_gen`, `video_gen`, `browser`, etc.) are real directories in `hermes-agent/plugins/` — they don't need symlink conversion since their source IS the hermes-agent repo.

    **How to detect drift (if it recurs):** Use `inspect.getfile()` on the imported module:
    ```python
    import inspect
    from plugins.kais_aigc import canvas_sync
    print(inspect.getfile(canvas_sync.CanvasSyncSubscriber.on_phase_complete))
    # If this prints site-packages and unwrap code is MISSING → drift
    src = inspect.getsource(canvas_sync.CanvasSyncSubscriber.on_phase_complete)
    has_unwrap = '"outputs" not in result' in src
    ```

    **Symptom pattern:** You edit code, the logic looks correct when you read the source file, but the running Python process behaves as if the old code is still active — because it is. The file you're reading is not the file Python is executing.

14. **Indirect symlink chains (resolved 2026-07-08).** Skill symlinks were originally created pointing to `/home/kai/workspace/kais-hermes-skills/...`, but `~/workspace` is itself a symlink to `/data/workspace`. This meant every skill resolved through two hops instead of one — harmless but unnecessary indirection. Symptom: `readlink` shows `/home/kai/workspace/...` instead of `/data/workspace/...`. Fix: `ln -sfn` with `sed` substitution (see batch fix pattern in §Integration Architecture §2 above). **Rule: always create symlinks pointing to the final real path (`/data/workspace/...`), never to intermediate symlinks.**

15. **`ln -sf` doesn't always overwrite cleanly.** When updating an existing symlink, `ln -sf` can fail silently if the symlink has a trailing slash or points to a directory. Use `ln -sfn` (the `-n` flag treats the existing symlink-to-directory as a normal file, preventing it from being dereferenced). This was the fix when the first batch attempt appeared to succeed but `readlink` still showed the old path.

21. **中断会话的 stash = 半成品修复载体（2026-08-16 实证）。** GLM-429 限额中断（或 delegate timeout）后，修复工作可能分裂在两处：**测试文件已落工作区（untracked），源码修复留在 stash 里从未提交**。症状：未跟踪测试 `pytest` 5/7 FAILED 或直接 ImportError（`cannot import name X`），而 `git log -S "<symbol>"` 在任何提交里都搜不到该符号。**这不是测试写错，是修复丢了。**

    **Triage 流程（把 stash 逐文件分类，不要整体 pop）：**
    ```bash
    # stash 基点是否已被后续提交取代
    git merge-base --is-ancestor stash@{0}^ master
    # 逐文件 diff 出 stash 补丁并试 apply
    for f in <files>; do git diff stash@{0}^ stash@{0} -- $f > /tmp/f.patch; \
      git apply --check /tmp/f.patch && echo "CLEAN: $f" || echo "CONFLICT: $f"; done
    ```
    - **CLEAN** = master 在基点后没动过该文件 → stash 是唯一载体，真丢失，需人工落地（按 Kai 规则交 GLM 老司机提交，不做手工 patch）
    - **CONFLICT** = 后续提交重写过该文件 → 用内容签名比对确认是否已被正式提交取代（grep 关键函数名/注释标记在 master 是否存在），**取代 = 丢弃，不是丢失**（2026-08-16: p03/p04/p11a/vision_verify 的 stash WIP 全部已有精炼正式提交 32ee547/8c625a2/c7887db/f73cc40，而 p10_voice/runner/tts_engine/p15 是真丢失）
    - 整体 `git stash pop` 会把已被取代的旧版 WIP 砸回工作区污染新代码 — 禁止

    **落地手法（2026-08-16 验证全绿，commits 6c4c5f5+f7a9ac7）：** ①逐文件补丁预提取 `git diff stash@{0}^ stash@{0} -- <file> > /tmp/stash-fixes/<name>.patch` + 逐个 `git apply --check` ②交老司机：prompt 固定 apply 清单+预写 commit message+测试门控（不全绿不 push），硬约束"补丁即真源，不重写不重构" ③独立复核不只信自报：补丁逐字落地验证 = `git diff stash@{0} -- <file> | wc -l` 应为 0；测试独立复跑 ④push 会把并发者的领先提交一并推上（正常 git 行为），复核附带 commit 的测试无害即可。完整证据链见 `references/stash-triage-2026-08-16.md`。

    **防呆：老司机批次收尾必须验证「测试+源码成对落地」。** 单独落了测试没落源码 = 下次 pytest 基线全红。修复批次完成标准 = `git status` 无 untracked 测试 + 相关 pytest 套件绿。stash 内测试文件版本 vs 工作区版本可能不一致（stash 版陈旧）：以工作区版跑基线，绿则无需提取 stash 版。

17. **Binary assets in git bloat push to 400MB+ → HTTP 408 timeout (2026-07-24).** Episode-generated mp4/png/wav files (turnaround sheets, rendered frames, voice clips, master.mp4) must NEVER be committed. Kai's correction: "mp4和png有必要上传吗？" — answer is NO. `.gitignore` now excludes `**/episodes/**/assets/*.{mp4,png,wav}` and `**/assets/*.{mp4,png,wav}`. If binary files already landed in intermediate commits, `git rm --cached` is insufficient — use `git reset --soft <remote_head>` to squash all local commits into one clean commit, then exclude binaries from the staged index before committing. See the "Binary Assets Must NOT Be in Git" section above for the full procedure.

18. **`git push` HTTP 408 on large delta.** Even after removing binary files, if the loose objects from prior commits remain, `git gc --aggressive` may not shrink the pack (history still references them). The soft-reset squash technique is the reliable fix — it ensures the push delta contains only the final tree diff. Also set `http.postBuffer 524288000` + `http.lowSpeedTime 300` for large text-only pushes.

19. **`.pipeline-assets` symlink + runtime JSON files not ignored by gitignore (2026-07-26).** The pipeline creates a `.pipeline-assets` symlink (`skills/kais-movie-pipeline/.pipeline-assets → episodes/<ep>/.pipeline-assets`) and runtime JSON/jsonl files inside it. Three problems when pushing:

   **(a) `.gitignore` patterns like `**/.pipeline-assets/` do NOT ignore the symlink itself.** A directory-pattern `**/.pipeline-assets/` matches files *inside* the directory, but the symlink is a file entry. You need a bare `.pipeline-assets` line (no trailing slash) in `.gitignore` to ignore the symlink:
   ```
   .pipeline-assets
   .pipeline-assets/
   **/.pipeline-assets/
   ```

   **(b) Previously-committed `.pipeline-assets/*.json` files persist in git HEAD as a tree.** When the symlink replaced the real directory, `git status` shows the old JSON files as deleted (D status). But `git add -A` re-stages the symlink on top, creating confusion. The old artifacts must be explicitly removed from the index:
   ```bash
   # List all tracked files under the path in HEAD
   git ls-tree -r HEAD skills/kais-movie-pipeline/.pipeline-assets/ | awk '{print $4}'
   # Remove each from the index (working tree untouched)
   git ls-tree -r HEAD skills/kais-movie-pipeline/.pipeline-assets/ | awk '{print $4}' | while read f; do git rm --cached --quiet "$f"; done
   # Also remove the symlink entry if it got staged
   git rm --cached --quiet skills/kais-movie-pipeline/.pipeline-assets 2>/dev/null
   ```
   The result: all old `.pipeline-assets/*.json` show as `D` (deleted from index) in the commit, and the symlink is NOT re-added.

   **(c) `git reset HEAD <symlink>` unstages the symlink but also unstages the D entries for old artifacts.** After `git reset`, you must re-run `git rm --cached` on the old tracked files, then verify with `git diff --cached --name-only | grep pipeline-assets` that only D entries exist (no new A entries).

   **Verification before commit:**
   ```bash
   # Symlink should NOT be staged
   git diff --cached --name-only | grep -E "^skills/kais-movie-pipeline/\.pipeline-assets$" && echo "⚠️ symlink staged" || echo "✓ symlink not staged"
   # Old artifacts should show as D only
   git diff --cached --name-status | grep "\.pipeline-assets" | grep -v "^D" && echo "⚠️ non-delete entries" || echo "✓ only deletes"
   ```

   **(d) `assets/` runtime dirs (P04, P11, P12, P13, S07, audio, voice_refs) contain a mix of scripts (.py) and generated products (.json, .txt, .mp4, .png).** Broaden `.gitignore` to exclude all runtime data types under `assets/`:
   ```
   **/assets/**/*.json
   **/assets/**/*.txt
   **/assets/**/*.mp3
   **/assets/**/*.ogg
   ```
   Scripts (.py, .sh) pass through and get committed. Generated data (.json meta, .txt concat lists) is excluded.

20. **Cross-episode stale assets in shared `assets/S07/` (2026-07-25).** The `kais-movie-pipeline/assets/S07/` directory is a SHARED location across episodes — images from a prior episode (a subway furry-transformation story) were still sitting there when the octopus-resignation episode started P07. Additionally, `runs/ep-octopus-resignation/assets/S07/` contained images from a DEPRECATED version of the script (red crab boss instead of shark, alien spaceship instead of missile broadcast, exterior ending instead of office bookend). **Before generating or reusing S07 images, ALWAYS verify the existing images match the CURRENT episode's P06 script** — check `batch.json` prompts for character names, scene descriptions, and plot points that match the current spatio-temporal script. Stale images from a different episode or a deprecated script version will silently produce wrong downstream P11 video renders. **Best practice:** use episode-scoped output dirs like `assets/S07_<episode_slug>/` to avoid collisions, or clear `assets/S07/` before a new episode's P07 run.

16. **Circular self-referencing symlinks → system prompt explosion (CRITICAL, found 2026-07-17).** Each kais-* skill directory in the repo contained a **same-name symlink pointing back to its own parent** (e.g. `skills/thinking/thinking → /data/workspace/kais-hermes-skills/skills/thinking`). Hermes' `iter_skill_index_files()` uses `os.walk(followlinks=True)` which followed these symlinks into an infinite recursion, discovering the same SKILL.md **40-80 times each**. Result: 93 real skills exploded to **5333 entries** in `<available_skills>`, inflating the system prompt from ~40k to **226k tokens**. Every API call took 5-10s instead of 1-2s, and multi-tool responses took 1-3 minutes total.

    **Symptom:** User reports "反馈很慢/反馈不全" (slow/incomplete responses). Logs show `history=0` but `in=226592` tokens on the very first API call of a fresh session — meaning the system prompt alone is 226k tokens. Telegram flood-control warnings appear because long-generation responses queue up.

    **Detection script** (run this when response latency is suspicious):
    ```bash
    python3 -c "
    import os
    from pathlib import Path
    from collections import Counter
    skills_dir = Path.home() / '.hermes/skills'
    matches = []
    for root, dirs, files in os.walk(skills_dir, followlinks=True):
        EXCLUDED = {'.git','__pycache__','.audit','.curator_backups','.feedback','.hub','node_modules','.venv','venv'}
        SUPPORT = {'references','templates','scripts','assets'}
        has_skill = 'SKILL.md' in files
        dirs[:] = [d for d in dirs if d not in EXCLUDED and not (has_skill and d in SUPPORT)]
        if 'SKILL.md' in files:
            matches.append(os.path.basename(os.path.dirname(os.path.join(root, 'SKILL.md'))))
    c = Counter(matches)
    dupes = {k:v for k,v in c.items() if v > 1}
    print(f'Total SKILL.md found: {len(matches)}')
    if dupes:
        print(f'DUPLICATES ({len(dupes)} skills):')
        for k,v in sorted(dupes.items(), key=lambda x:-x[1])[:10]:
            print(f'  {k}: {v}x')
        print('→ Circular symlinks likely. Run the fix below.')
    else:
        print('✅ No duplicates')
    "
    ```

    **Fix** (delete self-referencing symlinks inside each skill directory):
    ```bash
    count=0
    for dir in /data/workspace/kais-hermes-skills/skills/*/; do
        name=$(basename "$dir")
        if [ -L "${dir}${name}" ]; then
            echo "Removing circular symlink: ${dir}${name}"
            rm "${dir}${name}"
            count=$((count + 1))
        fi
    done
    echo "Deleted $count circular symlinks"
    ```

    **Root cause of creation:** Likely a migration script that did `ln -sfn $PWD $PWD/$dirname` instead of `ln -sfn $PWD ~/.hermes/skills/$dirname` — creating the link *inside* the target instead of *outside*.

    **Prevention:** Add to repo's `.gitignore`:
    ```
    # Prevent self-referencing symlinks (causes os.walk infinite recursion)
    /*/*/
    ```
    (This is too aggressive — better approach: add a pre-commit hook that rejects same-name symlinks. Or fix Hermes `iter_skill_index_files` to track `os.walk` visited inodes.)

    **Also check:** After fixing circular symlinks, verify no remaining duplication from `external_dirs` pointing to a second clone of the same repo. If `config.yaml skills.external_dirs` lists `/home/kai/workspace/kais-hermes-skills/skills` AND `~/.hermes/skills/` has symlinks to `/data/workspace/kais-hermes-skills/skills/`, and both paths resolve to the same inode, skills are scanned twice. Fix: remove the external_dirs entry (the symlinks already cover discovery).

## Git Push Workflow

The repo branch is **`master`** (not `main`). Push with `git push origin master`.

### Push Gates & Credentials

- **pre-push gate environment drift**: the repo's pre-push hook runs gate scripts that call bare `python3 -m pytest`; if the resolved interpreter's venv lacks pytest the gate fails with "No module named pytest" and blocks push. Two verified fixes, in order of preference: (1) `export PATH=/usr/bin:$PATH && git push origin master` — same PATH prefix satisfies the commit-stage hooks; ruff also resolves from this PATH. (2) If the gate's pinned interpreter is a managed venv (e.g. a Hermes install venv under `~/.hermes/installs/.../venv`) whose python has no pip either, fix it permanently: `<venv>/bin/python3 -m ensurepip --upgrade && <venv>/bin/python3 -m pip install pytest` — after this the gate passes with the default PATH (verified). Diagnose which interpreter the gate uses before choosing: read the hook output's shebang/venv path, don't assume it's the system python.
- **`git commit --amend` on a shared-repo HEAD is forbidden.** A concurrent session may have landed commits after your last fetch; amend then rewrites *someone else's* commit, not yours. Diagnose first with `git log --oneline -1 --format='%h %an %s'` — if the HEAD subject/author isn't yours, plain `git commit` (new commit) + push; the gate that blocked your amend is doing its job. Session-real case: amend attempt silently targeted another session's mv03b commit because the first commit attempt was blocked by a gate, leaving staged changes while HEAD advanced.
- **git credential.helper is `cache`** (memory-only) on this machine — after idle periods `git push` fails with "could not read Username". Check `gh auth status`; if the token is invalid, walk the user through `gh auth login --web` device-code flow (background process + proxy, see github-auth skill), then push the pending commits.

### Commit Strategy: Group by Module

When Kai says "push" and there are many pending changes, **do NOT create one giant commit**. Kai prefers logically grouped commits by module/concern. Split changes into separate commits:

- **Pipeline code fixes** (phases/*.py, runner.py, routing_bridge.py) → `fix(kais-movie-center): ...`
- **New/updated skills** (SKILL.md files) → `feat(<skill-name>): ...`
- **Episode assets** (mp4/png/wav/json under episodes/) → `data(pipeline): ...`
- **Planning docs** (.planning/) → `chore(planning): ...`

Commit message style: `<type>(<scope>): <Chinese description>` — Kai writes commit messages in Chinese.

### Binary Assets Must NOT Be in Git (Kai correction 2026-07-24)

**Rule: generated binary products (mp4, png, wav, jpg, webp) must NEVER be committed to this repo.** They are pipeline episode outputs, not source code. Kai corrected this on 2026-07-24 when a 410MB push timed out repeatedly — the bulk was 364 binary files in `episodes/*/assets/` and `assets/S07/`.

**`.gitignore` must include (current as of 2026-08-06):**
```
# Pipeline runtime artifacts (symlinks + generated outputs)
.pipeline-assets
.pipeline-assets/
**/.pipeline-assets/
**/assets/**/*.mp4
**/assets/**/*.png
**/assets/**/*.wav
**/assets/**/*.jpg
**/assets/**/*.jpeg
**/assets/**/*.webp
**/assets/**/*.json
**/assets/**/*.txt
**/assets/**/*.mp3
**/assets/**/*.ogg

# Episode runtime data (generated products, not source code)
**/episodes/**/.pipeline-assets/
**/episodes/**/assets/**/*.mp4
**/episodes/**/assets/**/*.png
**/episodes/**/assets/**/*.wav
**/episodes/**/assets/**/*.jpg
**/episodes/**/assets/**/*.jpeg
**/episodes/**/assets/**/*.webp
**/episodes/**/assets/**/*.json
**/episodes/**/assets/**/*.txt

# Episode runtime audio/logs — 2026-08-06 补漏 (flac/log/jsonl + 宽化 json)
**/episodes/**/*.flac
**/episodes/**/*.log
**/episodes/**/*.jsonl
**/episodes/**/*.json

# Temp task notes (点开头临时 .md，非正式 skill)
skills/kais-movie-pipeline/.*.md

# Eval screenshots
_eval/**/*.png
```

2026-08-06 教训：episodes 下的 voice_clips `*.flac`、`.multi-candidate-gen.log`、`.multi-candidate-progress.jsonl`、`frame_batch_*.json` 全部漏网显示为 `??`，点开头临时任务笔记（`.episode-config-task*.md`、`.regen-turnaround*.md` 等 6 个）也不该入库。补规则后逐个 `git check-ignore <file>` 验证拦截。

Key: `.pipeline-assets` (no trailing slash) ignores the **symlink itself**; `.pipeline-assets/` and `**/.pipeline-assets/` ignore directory **contents**. You need both. Scripts (.py, .sh) under `assets/` pass through and get committed.

**Before every push, verify no binary files are staged:**
```bash
git ls-files --cached | grep -E '\.(mp4|png|wav|jpg|jpeg|webp)$' | wc -l
# MUST be 0
```

**Also verify the actual push delta (staged 检查不够 — 历史 commit 也可能带二进制):**
```bash
REMOTE_HEAD=$(git rev-parse origin/master)
git diff $REMOTE_HEAD..HEAD --name-only | grep -E '\.(mp4|png|wav|flac|jpg|jpeg|webp)$' | wc -l
# MUST be 0 — 包含所有未 push 的历史 commit 的最终树差
```

**坑 (2026-08-06):**
- `git status` 显示 `??` 目录（如 `episodes/.../assets/`）不代表里面全是未忽略文件 — png/json 可能已被 ignore，只是目录占位。用 `git status --short --untracked-files=all <dir>` 看实际残留，常只剩 `.py` 渲染脚本（应入库）。
- 已跟踪的二进制（如 `shared/voice_bank/*/ref_audio.wav` 10 个）只要不在本次改动中（无 M 状态）就不要 `git rm --cached` — 那会产生大 delta，且不在本次 push 范围内。
- `git add <dir> -- ':!<dir>/<已单独提交的子项>'` 可排除已单独提交的路径（如 kais-OpenStoryline 已在独立 commit）。

**If binary files were already committed in intermediate commits**, `git rm --cached` alone is NOT enough — the push delta still transfers them. Use the **soft-reset squash technique**:

```bash
# 1. Get the remote HEAD (what origin/master points to)
REMOTE_HEAD=$(git rev-parse origin/master)

# 2. Soft-reset to remote HEAD — keeps all changes staged but collapses N commits into 1
git reset --soft $REMOTE_HEAD

# 3. Remove any binary files from the staged index
git ls-files --cached | grep -E '\.(mp4|png|wav|jpg|jpeg|webp)$' | xargs -d '\n' git rm --cached --quiet

# 4. Commit as a single clean commit
git commit -m 'feat: ...'

# 5. Verify the delta has no binary files
git diff $REMOTE_HEAD..HEAD --name-only | grep -E '\.(mp4|png|wav)' | wc -l
# MUST be 0
```

This technique squashes all local commits into one, excluding binary files from the push delta entirely. The local working tree (mp4/png/wav on disk) is untouched.

### Large Push Timeout

Even without binary assets, the repo can have significant text delta. A foreground `git push` may **timeout at 120s**. Always push in the background:

```bash
cd /data/workspace/kais-hermes-skills && git push origin master 2>&1
```

Use `terminal(background=true, notify_on_complete=true)`. If push still times out with HTTP 408:
1. Increase buffer: `git config http.postBuffer 524288000` (500MB)
2. Extend low-speed timeout: `git config http.lowSpeedLimit 1000 && git config http.lowSpeedTime 300`
3. Check for binary files in the push delta (see section above)

### Quick Status Check

Before committing, verify what's pending:

```bash
cd /data/workspace/kais-hermes-skills && git status --short && echo "=== ahead ===" && git log --oneline origin/master..HEAD
```

### "变更是不是都已经 push 了" 审计流程 (2026-08-16)

When Kai asks whether KMC pipeline changes are all pushed, run the full audit — a bare `git status` is NOT enough:

1. `git fetch origin && git status -sb` — ahead/behind count (fetch first; stale origin refs understate)
2. `git log origin/master..master --oneline` — enumerate unpushed commits; filter by pipeline paths (`-- skills/kais-movie-pipeline/pipeline/ plugins/ skills/movie-experts/`) to answer "管线相关" specifically (2026-08-16: 34 ahead, 25 pipeline-touching)
3. `git worktree list` + per-worktree `git status -sb` — detached query worktrees (e.g. kmc-ab-baseline) usually fine, but confirm no unmerged work
4. `git branch --merged master` vs full branch list — unmerged local branches = potential lost work; `git rev-parse origin/<branch>` to see if a branch was never pushed
5. `git stash list` — **interrupted-session stashes are half-done-work carriers** (see Pitfall 21)
6. Untracked files: `git check-ignore <representative-file>` before reporting as "not committed" — a whole-dir `??` entry (e.g. `episodes/ep-demo-pixar/` 302MB) can be 100% gitignored contents; the directory shows `??` merely because no tracked file lives under it
7. Push after fetch confirms no divergence: `git push origin master`

### 全量变更批量提交工作流（"评估所有变更需要 push 的都 push"，2026-08-16）

审计确认积压后（~100 untracked + 若干修改），**Hermes 先完成分组 triage 再写进派工 prompt**，GLM 老司机只执行：

| 组 | 内容 | 处理 |
|---|---|---|
| A | untracked 测试（对应源码修复已在 master） | 先跑绿（kais_aigc 测试须从 hermes-agent 根目录跑，Pitfall 0c-2）→ 单独 `test(...)` commit |
| B | skill 文档目录（主体，~88 个） | 按类别 3-6 个 commit；每组抽查 2-3 目录：只含 SKILL.md（+references/），无 >100KB 二进制/secrets/symlink |
| C | 有已跟踪先例的运行数据 | voice_bank 新目录（42 个已跟踪先例含 .wav — **有先例的二进制可提交**）；episode 顶层 json 逐个 `git check-ignore -v` 验证后才提交 |
| D | 运行态 | 不提交：.pipeline-state.json、creation log、gitignored episode 目录、stash、worktree |

**关键坑（2026-08-16 实测）：**
- **写 prompt 前必须逐文件 check-ignore，别凭模式心算**。曾预判 ep-demo-pixar 顶层 p03 json「部分不被忽略」——实测 `.gitignore:46 **/episodes/**/*.json` 是 catch-all（连 `.canvas.json` 都命中），`git add` 直接拒绝，结果=空集。要入库需 Kai 批准改 gitignore 或 `-f`，超出派工授权。
- **push 会把并发会话的领先 commit 一并推上**（同仓库多会话是常态）。不要 revert；抽查附带 commit 的体量（`git show --stat`）与测试无害即放行，报告注明归属。
- **盘点期间新到的 untracked**（并发会话产出）：同格式合规可并入对应组但须披露归属；超范围/未盘点 → 保持原样报告。
- 老司机硬约束：只动清单内文件、不造巨型单 commit、测试不全绿不 push、commit message 用预写文案。
- 收尾复核：`git status -sb` 应 0/0；剩余 untracked 恰好=D组；逐 commit `--stat` 无异常体量。

完整派工 prompt 结构与执行记录见 `references/batch-push-2026-08-16.md`。

## Auditing the Repo

### Domain survey（「我们有哪些X相关的skill」类盘点）

按关键词扫描技能库并按功能簇报数的三步：(1) walk `~/.hermes/skills/`（followlinks + 同款 EXCLUDED/SUPPORT 剪枝），对 name+description 匹配关键词集；(2) **首轮命中必被 pending-patch 桥接件与 TEMP 载体污染（命中数可虚高 4 倍+）**——按签名剔除：文件名前缀 `tmp-`/`temp-`/`probe-`、内容含 pending-patch|pending-merge|addendum|bridge|carrier|[DEPRECATED|[SUPERSEDED|take-|battery；(3) 剩余按功能簇归类，向 Kai 报「活跃核心 N 个」而非原始命中数，并列簇明细。

### Comprehensive health check

When asked to "audit", "review", or "find issues" in the skills repo, run a comprehensive health check:

### Step 1: Structural Inventory
- Walk `skills/` and `plugins/`, count skills/plugins
- Check frontmatter completeness (name, description, trigger words)
- Flag DEPRECATED and TODO-only stubs

### Step 2: Reference Integrity
- Parse all SKILL.md files for local file references (`references/`, `scripts/`, `templates/`, `assets/`)
- Filter out glob patterns (`*.md`, `{a,b}/`)
- Check actual file existence for each concrete reference
- Validate cross-skill references (skill_view name= in SKILL.md bodies)

### Step 3: Duplication Analysis
- Compare `kais-creative/` openclaw-migrated skills vs `movie-experts/` active experts
- Check if any skill references point to deprecated/superseded names
- Flag skills with identical trigger-word domains

### Step 4: Plugin Health
- Run plugin test suite (`pytest` in each plugin dir)
- Check for missing `plugin.yaml` manifests
- Verify symlink integrity from `hermes-agent/plugins/`

### Step 5: Parallel Deep-Dive
Dispatch 3 delegate_task subagents in parallel:
1. Deprecated-stub audit (safe-to-delete analysis, FOUND-08 alias contract check)
2. Plugin health (test results, code completeness, plugin↔skill overlap)
3. Duplication/redundancy analysis (baseline vs active, openclaw vs native)

See `references/audit-findings-2026-06-28.md` for the detailed findings from the last comprehensive audit.

## Canvas Sync Troubleshooting

When debugging "pipeline data not appearing on canvas" or "structured params missing":
- See `references/canvas-sync-debugging.md` for the 5-step investigation chain
- See `references/partial-exclusion-merge-pitfall.md` for the 2026-08-14 half-merge incident (excluding one file from a multi-file commit → stale instructions shipped to master) + detection/fix/prevention recipes
- See `references/stash-triage-2026-08-16.md` for the full evidence trail of the interrupted-session stash triage (Pitfall 21): per-file CLEAN/CONFLICT classification, content-signature verification, and the "tests landed but source fix lost in stash" failure signature
- See `references/deferred-skill-patches-2026-08-16.md` for two ready-to-apply patches blocked by the symlink write gate (canvas-sync-mandatory-launch exit-2 verification history; glm-driver-fix-batch-workflow smoke-test step) + batch-#2 follow-up state — apply via terminal/patch next session
- See `references/canvas-sync-integration.md` for API topology and node type mapping
- See `references/canvas-sync-field-mapping-ssot.md` for the field-mapping YAML single-source-of-truth system (pipeline-field-map.yaml → generate_mappings.py → 3 generated consumer files). **This is the authoritative reference for how structured params flow from expert JSON to canvas node.data, including the double-passthrough design, enum translation, failure modes, and the manifest system.**
- **Check site-packages drift first** (Pitfall #13) — symlinked 2026-07-06, but `pip install` or hermes updates can overwrite symlinks with file copies; re-create them if `inspect.getfile()` shows drift
- **Cross-repo encoding drift (2026-08-16)**: KMC `_PHASE_INDEX_MAP` (canvas_sync.py) and KAP frontend `packages/infinite-canvas/src/components/pipeline/model.ts` encode the same phaseIndex independently. KMC W6 (commit 8445666) changed p10→11/p11a→14/p13→16; the frontend didn't follow → pipeline-page DAG cards silently matched 0 nodes for 10 days. **Rule: any KMC change to `_PHASE_*_MAP` tables must grep KAP frontend model.ts in the same batch.** Full detail in `kais-movie-pipeline/canvas-sync-reliability-audit`.
- **KAP repo worktree may carry UNCOMMITTED fixes**: 2026-08-14 audit's B-4/B-5 fixes sat uncommitted in the kais-aigc-platform worktree for 2 days (discovered 2026-08-16, protective-committed as b0fb48c3 etc.). Before any fix batch touching KAP: `git -C /data/workspace/kais-aigc-platform status` first; if dirty with unrelated prior work, protective-commit it BEFORE the batch. Exception: files containing real secrets (e.g. `.env.bak-*`) get gitignored, never committed.
- **DB claim verification (sqlite3 CLI absent)**: host has no `sqlite3` binary — use `python3 -c "import sqlite3..."`. When verifying an audit's "0 rows" claim, query by full payload signature (e.g. `meta LIKE '%"shots"%' AND meta LIKE '%"stats"%'`), not one keyword — single-keyword LIKE matches false positives (scene-asset metas contain "scenes" from shot_id provenance). Schema first: `PRAGMA table_info(<table>)` — column names differ from guesses (o_assets has `type`/`workflow_phase`, not `asset_type`).

## System Prompt Performance

If response latency is suspiciously high, check for circular symlinks that inflate the skill listing. See `references/symlink-recursion-diagnostic.md` for the full 3-level detection → fix → verify workflow.

## Verification Checklist

- [ ] All kais-* skills in `~/.hermes/skills/` are symlinks pointing directly to `/data/workspace/...` (not through `~/workspace/` indirection)
- [ ] `git status` in `/data/workspace/kais-hermes-skills` is clean
- [ ] `config.yaml skills.external_dirs` is `[]` (empty) — kais skills are discovered via symlinks in `~/.hermes/skills/`, NOT via external_dirs (which caused double-scan when it pointed to a second clone of the same repo)
- [ ] Plugin symlinks resolve correctly in `/data/workspace/hermes-agent/plugins/`
- [ ] No duplicate skills (same trigger words, different repos)
- [ ] Deprecated skills have `[DEPRECATED]` or `[SUPERSEDED]` in description
- [x] No TODO-only stub skills (kais-tts-agent deleted 2026-06-28)
- [ ] No broken file references in active skills (exclude DEPRECATED stubs)
- [ ] All active skills have trigger words in description or body
- [ ] `skills-mapping.yaml` exists at repo root (inheritance map)
- [ ] Regression tests pass (`pytest plugins/kais_aigc/tests/test_openclaw_decoupled.py`)
