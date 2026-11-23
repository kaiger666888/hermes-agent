# ZCode 老司机实战案例：P10 indextts25 ref 断链修复 (2026-08-14)

首个 ZCode 老司机生产任务完整链路。修复目标：`KAIS_TTS_ENGINE=indextts25` 模式下新角色（voice_bank 无命中）ref_audio 断链 → clone 全部 degrade。

## 任务背景（为什么派 ZCode 而非 GLM老司机）

按 Kai 迭代原则（08-12）：KAP/管线代码修改必须走老司机。ZCode（GLM-5.3, 智谱原生）适合快速单文件/少文件修复任务——本任务只改 `p10_voice.py` + 新测试文件，正好匹配 ZCode 的轻量场景定位。

## 完整工作流（实测验证）

### 1. 写任务 prompt（含硬性约束 + 验收标准）

Prompt 结构模板（生产级修复任务必备五段）：
1. **背景**：repo 路径 + 分支 + 缺口的技术根因（P10 指令让 LLM 只 emit voice_clips → Phase 1 design_voice 循环空转 → 新角色 ref 空 → degrade）
2. **修复要求**：精确到函数位置（`_run_synthesis()` Phase 1/2 之间）+ 分步骤逻辑 + resume 语义细节
3. **硬性约束**：只改哪些文件、不碰哪些文件（runner/routing_bridge/tts_engine.py）、不改变默认路径行为
4. **测试要求**：新测试文件名 + 至少 N 个用例（枚举每个用例场景）
5. **交付**：pytest 命令全绿 + commit message 规定 + 最后输出 diff stat

实际文件：`/tmp/zcode-task-p10-indextts-ref.md`

### 2. 启动 tmux session

```bash
SESSION="zc-<task-slug>-$(date +%s)"
tmux new-session -d -s "$SESSION" -x 200 -y 50
tmux send-keys -t "$SESSION" "zcode -p \"\$(cat /tmp/zcode-task-p10-indextts-ref.md)\" --cwd /data/workspace/kais-hermes-skills --mode yolo --locale zh-CN" Enter
```

### 3. 验证启动

```bash
tmux list-panes -t "$SESSION" -F '#{pane_current_command}'
# zcode-cli = 运行中
sleep 8 && tmux capture-pane ...   # 确认命令已发出
```

### 4. Cron 监控

```python
# cronjob create: schedule='3m', 必须显式 repeat=-1（默认 once！）
# 监控逻辑：
#   - pane_current_command == 'zcode-cli' → 运行中，capture-pane 看输出
#   - == 'bash' → 已结束，验收（git log + pytest + diff stat）
#   - 验收通过 → 通知 + 30min 延迟 kill session + remove 本监控 job
```

## ⚠️ 实战坑（本次新增确认）

1. **cronjob create 的 repeat=-1 不生效**：create 返回仍显示 `"repeat": "once"`。必须紧跟一次 `action=update, repeat=-1` 才变成 forever。（与 memory 中已有记录一致，本次再次确认——修复模式：create 后必看返回值，不对立即 update。）

2. **tmux buffer 看不到 ZCode 输出**：`capture-pane -S -40` 只能看到启动命令行，ZCode 的实际工作输出（读文件/改代码/跑测试）不进 tmux 可滚动缓冲。**进度判断改用文件系统变化**：`git status --short | grep <目标文件>`、`ls -la <预期新文件>`、`wc -l <测试文件>`。（与 GLM老司机 CC -p 的 pipe-pane 坑同源。）

3. **启动确认**：`pane_current_command` 返回 `zcode-cli`（不是 node）——SKILL.md Pitfall 7 已有记录，本次实操再次验证。

## 验收 checklist（监控 cron 的通知模板）

- [ ] `git log --oneline -3` 出现约定 commit message
- [ ] `python -m pytest tests/ -q -k "p10"` 全绿（新 5 用例 + 原 12 用例）
- [ ] `git diff HEAD~1 --stat` 只有约定文件（无超范围改动）
- [ ] 超范围改动 → revert → 重派（与 GLM老司机 review 流程一致）

## Merge 前测试失败归因（review 老司机分支通用模式）

Review 分支时测试失败 ≠ 新代码引入。归因三步（本 session HG 分支 review 实战）：

1. **在 master / base commit 复现**：`git stash && git checkout master && pytest <失败测试>`。master 同样失败 → 预存在问题，与新改动无关（本案 `test_e2e_degraded` 的 P12b VALIDATE-02 失败即此类，CC 自己也用 throwaway worktree 在 base commit 复现确认过）。
2. **收集阶段 INTERNALERROR**：测试文件模块级 `sys.exit()` 会让 pytest 收集崩溃（`mainloop: caught unexpected SystemExit`）——用 `--ignore=tests/<文件>` 跳过，不是被测代码的问题。
3. **只跑新增测试确认**：`pytest tests/test_<新功能>*.py -q` 独立全绿 + 全目录非 -x 跑一遍统计失败集，失败集与 master 基线一致 → 无回归。

## 模型信息

- ZCode CLI 0.16.3 / App 3.7.7 → **GLM-5.3**（`bigmodel/GLM-5.3`，2026-08-14 上线，1M context / 128K output）
- 查看当前模型：`python3 -c "import json; c=json.load(open('.../.zcode/cli/config.json')); print(c['model'])"` 或 `cat ~/.zcode/cli/config.json | grep model`

## 与 GLM老司机的选型对照

| 任务特征 | 选 ZCode | 选 GLM老司机 (CC+GLM) |
|---|---|---|
| 单文件修复 + 新测试 | ✅ 本案例 | 过重 |
| 多文件复杂重构 | — | ✅ GSD batch |
| 需要 GSD 工作流 | — | ✅ |
| 中文原生理解优先 | ✅ | 可 |
