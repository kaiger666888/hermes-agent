# Partial-Exclusion Merge 半合并事故与修复 (2026-08-14)

Session: Hell Grind expert-upgrade branch review (HG-1~HG-14 + IndexTTS 2.5 adapter)。

## 事故经过

分支 `feature/hell-grind-expert-upgrade` 含 15 个 commit。其中 `af3b7ac` (IndexTTS 2.5 engine adapter) 触及 **2 个文件**：
- `plugins/kais_aigc/tts_engine.py` (+430行 IndexTTS25Engine)
- `skills/kais-movie-pipeline/pipeline/phases/p10_voice.py` (+15行 indextts25 LLM 指令)

第一次 merge (c8d33eb) 时，只 merge HG-1~HG-14，用以下方式排除 IndexTTS：

```bash
git merge --no-ff feature/hell-grind-expert-upgrade --no-commit
git reset HEAD -- plugins/kais_aigc/tts_engine.py
git checkout -- plugins/kais_aigc/tts_engine.py
git commit -m "merge: Hell Grind expert upgrade..."
```

**错误**：只排除了 `tts_engine.py`，但 `af3b7ac` 还改了 `p10_voice.py`。p10_voice.py 的 indextts25 指令随 merge 进了 master，而 engine 本身没进——**半合并状态**：P10 LLM 指令引用一个不存在的 engine。

## 为什么第二次 merge 说 "Already up to date"

`--no-ff` merge 会把整个分支历史（含 `af3b7ac`）带进 master ancestry。第二次 `git merge feature/hell-grind-expert-upgrade` 时分支 tip 已是 master 祖先 → git 认为无事可做。**但内容层面 tts_engine.py 仍是排除状态**（工作树里没有 IndexTTS25Engine）。

## 检测方法

```bash
# 1. 实际代码差异 ≠ 预期（含从未打算 merge 的文件）
git diff origin/master..master --stat

# 2. 分支已无未合并 commit，但关键代码 grep 不到
git log --oneline master..<branch>   # 空
grep -c "class IndexTTS25Engine" plugins/kais_aigc/tts_engine.py  # 0 ← 半合并铁证

# 3. 意外混入的文件来自哪个 commit
git log --oneline <branch> -- <混入文件路径>
```

## 修复

```bash
git checkout af3b7ac -- plugins/kais_aigc/tts_engine.py
git commit -m "merge: IndexTTS 2.5 engine adapter — completes half-merged state
...
KNOWN GAP (follow-up): ..."
```

修复 commit 必须①说明修复的是半合并状态 ②记录 KNOWN GAP（让下游知道限制）。

## 预防规则

1. **排除一个 commit 的部分文件前，先列全它的文件清单**：`git show <commit> --stat`。若 commit 触及 N 文件而你只想排除其中 1 个——停下来，剩余 N-1 个文件同样不该进（或都该进）。
2. **部分排除后必须验证**：`git diff --cached --stat` vs `git show <commit> --stat` 逐文件比对。
3. **优先 cherry-pick 或让作者拆分 commit**，而不是 partial-exclusion merge。
4. **merge 后跑一次 "commit 文件级归因"**：对每个预期外文件，`git log --oneline master..-- <path>` 找到它的来源 commit，确认是否故意放行。

## 本案时间线

| 时间 | 事件 |
|---|---|
| 23:01 | CC session 启动，15 commits（HG-1~14 + IndexTTS adapter）|
| ~01:00 | 第一次 merge c8d33eb：排除 tts_engine.py，p10_voice.py 混入（未察觉）|
| ~06:26 | af3b7ac 原始 commit 时间 |
| 二审 | review IndexTTS 时发现 master 无 IndexTTS25Engine 但 merge 报 "Already up to date" → 定位半合并 → 修复 cf5516c |

## 关联

- 完整的 IndexTTS 2.5 KNOWN GAP 与 smoke test 记录：`software-development/indextts25-kmc-engine-adaptation`
- git push 流程：本 skill 主文件 §Git Push Workflow
