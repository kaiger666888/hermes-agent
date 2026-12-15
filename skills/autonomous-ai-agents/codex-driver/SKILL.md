---
name: codex-driver
description: "Codex 老司机：codex CLI+glm-5.3-flash 守卫派工，听召唤发车。"
version: 1.6.2
author: Hermes Agent
license: MIT
platforms: [linux]
metadata:
  hermes:
    tags: [Coding-Agent, Delegation, Codex, GLM, BigModel]
    related_skills: [glm-driver-dispatch, autonomous-ai-agents/zcode-driver, openclaw-core/gsd-claude-code, chatgpt-codex-client-ops]
---

# Codex 老司机

**触发词：codex老司机, codex驱动, codex跑**

**When to Use**：**前端任务默认派 codex 老司机（1212 Kai 令）**——凡前端/页面/HTML/CSS/JS 交互类开发与排障，无需 Kai 点名即派本司机（operator 做工单+验收），实证：tweb 深链 RCA 两连捷（行号链完整+主动纠工单绝对化说法+修复方案 APPROVE 评审）。其余触发：Kai 点名「codex老司机」跑开发任务；或需要 Responses 协议生态工具链、轻量单文件改动、与 glm/zcode 老司机并行分兵时。复杂 GSD 工作流归 glm老司机，智谱原生生态归 zcode老司机。

OpenAI Codex CLI（本机 0.177.4，nvm node v24.13.0）由 glm-5.3-flash 驱动，走智谱 **原生 Responses 协议**端点 `open.bigmodel.cn/api/v1`——无需 Responses→Chat 转换代理。2026-12-02 端到端定谳（探针 200 + codex exec agent 循环 + 守卫启动器 E2E DRIVER_EXIT_0）。

## 三老司机对比

| | glm老司机 | zcode老司机 | codex老司机 |
|---|---|---|---|
| Agent | Claude Code | ZCode CLI | Codex CLI 0.177 |
| 模型 | glm-5.3-flash | glm-5.4 | glm-5.3-flash |
| 协议 | Anthropic messages | anthropic kind | **OpenAI Responses**（`/api/v1`） |
| 启动 | `claude -p` | `zcode -p` | `codex --profile glm exec` |
| 权限 | `--dangerously-skip-permissions` | `--mode yolo` | profile 内 `approval_policy="never"` |
| 驱动器 | `~/.hermes/scripts/glm_driver.sh` | zcode_429_guard.sh | `~/.hermes/scripts/codex_driver.sh` |
| 适用 | GSD 工作流/复杂重构 | 智谱原生生态/多模态 | Responses 生态工具链/轻量派工/规格链整链实施 |

**大工程单棒容量实证**：自含收敛规则的实施工单（spec 链 §09 Prompt 级，~3K 字）单棒吃下 M0 基线+M1 样片+通用化收尾全链（~884K tokens，多 commit，工件全落盘）。拆棒是配额/评审放行决策，不是默认仪式。

## 配置真源（三件套）

1. `~/.codex/glm.config.toml` — profile 真源。0.139 语义：`--profile glm` 读独立文件 `glm.config.toml`；主 config 里的 legacy `[profiles.glm]` 表会**硬报错拒绝启动**（12-02 实踩，已迁出）。
2. `~/.codex/models.json` — 模型目录。**glm-5.3-flash slug 必须在此声明**，官方默认目录只有 glm-5.4/glm-5-turbo。`model_catalog_json` 字段指路。
3. `~/.hermes/scripts/codex_driver.sh` — 守卫启动器，用法对称 glm_driver.sh：`codex_driver.sh <prompt_file> <log_file> [workdir]`，退出码 0=成功 / 86=上游拒绝(日志特征 grep 改判) / 91=codex 非零 / 90=环境错。内置 PATH 守卫（codex 不在默认 PATH）。版本化拷贝在本地 `scripts/codex_driver.sh`，改动须双向同步。

> **⚠️ 双拷贝同步义务**：本 skill 属 bundled 类别——runtime（`~/.hermes/skills/autonomous-ai-agents/codex-driver/`）与真源仓（`/data/workspace/hermes-agent/skills/autonomous-ai-agents/codex-driver/`）是两份独立文件。改任一侧后必须 cp 回另一侧 + 仓侧 commit+push（remote `fork`，分支 `main`），防漂移（对称 zcode-driver 同款条款）。

config.toml 关键字段：`base_url="https://open.bigmodel.cn/api/v1"` + `wire_api="responses"` + `experimental_bearer_token`；`model_context_window=262144`、`model_reasoning_effort="max"`（现役档；防继承挂死的本质=档位必须显式写进 profile，省略即继承顶层）、`approval_policy="never"`、`sandbox_mode="danger-full-access"`。

API key 单一真源 = `~/.hermes/config.yaml` 的 zhipu key（与其他 GLM 老司机同源）。

多模型任务级路由（不同任务→不同模型/强度）的四层机制、GLM 适配与**四档质量保持调度表**见 `references/model-routing.md`。核心约束：子代理继承父会话 provider——跨端点调度唯一正道=独立进程双通道（按任务档位选 `--profile`）。

## 快速启动（Kai 说「codex老司机 跑X」时）

```bash
# 1. 写工单
PROMPT=/tmp/codex-task-$(date +%s).md
cat > $PROMPT <<'EOF'
<任务内容 + 验收标准>
EOF

# 2. Hermes terminal(background=true, notify_on_complete=true) 执行：
/home/kai/.hermes/scripts/codex_driver.sh $PROMPT /tmp/codex-run.log <PROJECT_DIR>

# 3. 长批（>1h）加挂 no_agent 零 token 看门狗 cron（脚本: 日志含 DRIVER_EXIT_ 即静默 exit 0；仅「司机进程消失且无终态行」或「日志长期静默且零 commit/工件」时输出告警）——notify 与看门狗双保险覆盖 429 断流挂死
# 4. 完成通知后：tail log 看 DRIVER_EXIT_N + 最终回复 + tokens used；git diff / 工件断言验收
```

长 prompt 写文件（驱动器固定发 `Read <prompt_file> and execute`，flash 自己会 cat）。多棒链式接力用**工件存在性**闸门（对称 zcode-driver：判工件在位不判 EXIT，rc=0 零工件=空转棒）；闸门每轮**顶置**——发车前先验，rc≠0 后也复验（429 断流棒可能已落盘工件，盲发下一轮会覆写好稿）。**闸门条件必须与工单交付物清单逐条 1:1**：工单把某子交付定义为证据型（cache 日志/SHA 证物/矩阵 JSON）的，闸门就查那些证据文件在位，禁给闸门擅自加码工单没定义的 REPORT 类要求——闸门比工单严，司机每轮都实质完役而闸永不闭合，接力空烧整夜且全程零告警（32 轮实录）；闸门比工单松=半成品过闸。改工单交付物定义时同步改闸门，两处禁各自演化。**tripwire**：连续 ≥3 轮每轮 REPORT 都报同里程碑 RESULT DONE 而闸仍不过，优先怀疑闸-工单错配而非司机能力——立即停发比对闸条件与工单交付物清单，禁继续盲发空烧（每轮都是全价工单费）。接力器本体被外力掐死（SIGTERM/-15）零损失：工件在盘上，直接重启，顶置闸开机复验即收车，禁重做工件。断流/中断棒后**续作工单只含缺口交付物**：先盘点上一棒已落地并验收的工件，工单写明「续作，X 已完成验收，只做 Y」——整单重发会把已完成交付物的成本再烧一遍。

**边探测边落盘律（长任务/多探测工单必写）**：工单必须令司机开工先建输出目录落盘报告骨架（mkdir runs/<run_id>/ + REPORT 骨架先行），每完成一项探测立即 append 进交付文件，禁攒到收尾一次写——探测结果只存在司机上下文里，429 断流或进程被掐即全部蒸发，续棒从零重烧（单棒数十万 tokens 零落盘实录）。日志尾 `turn interrupted` = 司机被外部 SIGTERM 掐断（前台 terminal 600s 超时类），与 429 同按工件闸定夺，勿按日志情绪重发。

**只读调查/RCA 工单适配**：根因鉴定类派工在工单里写死「只读禁改码 + 引用必须 文件:行号 且出自 workdir 内快照 + 核不到写未验证」，并**把源码快照预置进 workdir**（上轮抓好的 tar/clone 解包放 workdir，司机零网络往返直接引证）；交付物固定单文件 REPORT.md，收车=工件闸。

**里程碑链审计工单适配**（总控宪法分里程碑推进类任务）：每里程碑=独立一棒接力，输出隔离 `runs/<里程碑>_<UTC时间戳>/`，交付=REPORT.md + 机读 manifest（+帧图/音轨等证据文件），尾行 `RESULT: <里程碑> DONE/PARTIAL/BLOCKED`；接力器工件闸=ls 交付件 + grep RESULT 行，重工件里程碑加数量断言（如帧数 ls|wc -l ==N）防半成品过闸。人审类判定项（听辨/观影/审美）工单写死「标 REVIEW 留人工，禁模拟禁编造」——司机只落证据（帧图/包络图/待审清单）不填结论；仪器可测项才允许 DONE。operator 复测序：哈希类独立重算、规格类独立重跑命令对拍、禁词扫描命中先读语境再定回炉（对称信息不破盲：双臂展示同一哈希=音轨同源的对称事实，非臂身份泄露，放行）。抽样复跑负例前先读 harness 头注的真实接口（mode 名/参数序/fixture 约定），按记录内命令形态执行——凭文件名猜参数会得到假 exit=0 误判成泄漏，先查自身传参再定司机责任。资产定位遇同名近邻（版本后缀变体 _v2/_v4/_video 类）时，工单写死精确目标文件名、其余近邻降级「邻接清单仅旁证」——防司机抓错登记对象。视听核验类：仪器测不了的关键词在帧/听辨项=帧图与包络落证 + 场景源码交叉引用佐证（明标「间接」）；人审清单独立成节逐条列 REVIEW，不影响仪器项 RESULT。门禁健壮性负例里程碑：变异只改 runs/ 内测试副本，判定制式 PASS-REJECTED / FAIL-LEAKED；泄漏项只登记补门建议禁当场改码——补门属下一迭代轮，防审计棒与修复棒混 role。负例 harness 写法：对真门禁代码零改动 import 调用，fixture（跳过重步骤如编码）头注公开声明以隔离单变量；键类探针先断言 parity（同输入产出同键逐字一致）再探变异，键值对照登记。对拍/收口里程碑（宪法 M6 类）：五轴对拍矩阵（段序/边界/关键词帧/音轨/画面结构）逐项登记，位级一致直接登 SHA 同值作最强证据；新入口关闭演练=无启用旗标跑一遍必须零写动作（日志+退出码+文件系统零变化三证）；旧路径复演前先读旧入口输出路径约定，禁覆写任何现存文件，旧入口跑不动如实 BLOCKED 禁硬修旧代码；「工具回退演练」与「发行版本选择」报告分节禁混写——发行决定权留 Kai。跨分集复用里程碑（M7 类）：三闸=分集分支 grep 门（适配器内禁出现源分集名，命中=接口债先修接口禁复制分支）+ 开工/收工 `git status --porcelain` 双快照落 runs/ 文件对拍 + 会话内禁一切 git 状态/变更命令——多会话并发同一仓时逐棒计数对拍不可靠，快照文件才稳；复用纯度证据=全链对拍（抽帧 MAD 表）+ 台账三栏（复用模块/新增代码/修改原因）。冻结证据里程碑（M8 类）：`git archive HEAD | tar -x` 干净检出到仓外 + 拷入未跟踪新入口件（登记 SHA）+ 全新缓存空跑全链 + **成品 SHA 位级一致断言**作核心冻结门；证据包逐件登记 SHA；审片页未完成项标 PENDING-KAI，APPROVED 禁自标（终审权在 Kai）。

**写入口里程碑工单适配**（审计链延伸到写侧：新入口适配器/改码类里程碑）：①禁改区点名到文件级，git 工作区已有用户改动时写死「git status M 行仍=基线数」作收车对拍门——防司机顺手「修复」用户区；②允许新增=白名单（新入口独立目录+输出隔离 runs/<run_id>/），新入口默认关闭=README 声明+入口守卫双落（无显式启用旗标不执行任何写动作）；③缓存/渲染键类交付=键文件（sha256+组成字段全登记）+ 关键行为证明各一条（同键 cache hit / 受控失效触发重渲 / 帧级续跑跳过），失效试验只改 runs/ 内测试副本，禁动真源；④旧链参考实现写明「可读可抄骨架，禁改其文件」，防司机直接改现役件图省事。⑤等价性验收双门：帧级抽帧 MAD=0（首/25%/75%/尾）是基线门；全链（同 kernel/模板/场景/Chrome/编码参数）复现时直接上 SHA 位级一致门——同旗标 x264+同 Chrome 位级可复现，达成即登记为最强等价证据，后续新旧入口对拍免跑。⑥扩量棒复用同一适配器只换 --segments 范围（单段试跑→全量），先行段走缓存跳过=cache hit 顺带二次验证；组装门禁=总帧 |Δ|==0（count_packets 权威）+ 规格逐项。

**实施类工单适配**：改码工单交付物=git diff + IMPLEMENT.md（改动摘要+验收门逐条实测输出，尾行 RESULT: IMPLEMENT DONE/FAIL）；验收门写进工单（py_compile + node --check + 冒烟断言 + 禁改区清单）。**司机自报 DONE 必 operator 独立复测**：①冒烟真值自跑（司机输出会挑好话说）；②**前端工单必复核司机写的 DOM 选择器**——grep 进预置源码快照验证，复合类名 `.a.b` 要求两类名在同元素**共存**（classList.add('a','b') 实证），单类名各自存在≠复合选择器命中，司机凭空编选择器是前端工单最常见翻车点；③禁改区 diff 审（工单点名的 sort/核心状态机等禁碰）；④复测断言自身先自检——线上 DOM 门必须在 cp+restart 之后跑（先测后部署=测旧版出假缺项），grep 禁词/残留类断言先看命中行语境再定回炉（文档「引用旧样本作示例」的行会被误捕）。工单可含路线条件分支：预判主因证据充分时 operator 先行实施修复+并行派独立复核工单（只读定谳+修复评审），双路收敛=实施不空等定谳。

## 切换模型流程（每次换模型照走）

1. **端点探针先行**：`curl -sS https://open.bigmodel.cn/api/v1/responses -H "Authorization: Bearer $KEY" -d '{"model":"<名>","input":"回复ok","stream":false}'` — 200 才动手
2. `models.json` 加 slug 条目（context_window 按实测，勿抄声明值）
3. `glm.config.toml` 改 `model`
4. E2E 冒烟：`codex --profile glm exec --skip-git-repo-check "只回复CX_OK"`，EXIT=0 且回复正常
5. 同步本 SKILL.md（对比表 + 模型行 + 切换历史）

> 模型身份双确认律（对称 zcode-driver Pitfall 14）：`只回复CX_OK` 只证通道不证身份——**flash 自报模型名不可信**（会答 GPT-5，自我认知噪声）；身份判定以 codex 会话头 `model:` 行为准（`model: glm-5.3-flash` = 走对），自报仅作弱信号。

## 版本升级（CLI 本体）

1. 对版本：`codex --version` vs `npm view @openai/codex version`（PATH 须含 nvm node bin）
2. 升级：`npm install -g @openai/codex@latest`
3. **升级后验证序**（跨大版本必走全链——profile/config 语义可能变化）：
   - profile 冒烟：`codex --profile glm exec --skip-git-repo-check "只回复CX_OK"`，EXIT=0
   - 会话头六字段逐项核验：model / provider / approval / sandbox / reasoning effort / summaries 对齐 profile 预期
   - 守卫驱动器 E2E：真任务跑 `codex_driver.sh`，DRIVER_EXIT_0 + 工件断言
4. 新版会对主 config 里的 legacy 键报 ignored 告警——不阻断运行，按告警清单清键消噪音
5. 同步本 SKILL.md 切换历史；驱动器若因 CLI 面变化需改，三拷贝同步（`~/.hermes/scripts/` + skill `scripts/` + 仓）

## Linux 桌面端（ChatGPT desktop app，Codex 视图）

形态：Codex 桌面体验已并入 ChatGPT desktop app（无独立 Codex 桌面客户端）；Linux 为 preview，仅支持 Ubuntu 24.04/26.04 LTS、Debian 13、Fedora 43/44、Arch（x64/ARM64）。已知缺位：Computer Use 未上线；原生 Wayland 实验性（默认走 XWayland，显式 `chatgpt --ozone-platform=wayland` 才启用）。

安装（Ubuntu/Debian x64）：

```bash
aria2c -x8 -s8 https://persistent.oaistatic.com/codex-app-prod/linux/deb/latest/chatgpt_amd64.deb  # ~530MB
sudo apt install -y ./chatgpt_amd64.deb   # 包名 chatgpt；命令 /usr/bin/chatgpt；菜单项 chatgpt.desktop
```

常驻托管（走 systemd user 单元，禁用 Hermes terminal background 盯日志）：

```bash
systemd-run --user --unit=app-chatgpt /usr/bin/chatgpt   # DISPLAY/XAUTHORITY 由 user manager 环境自带
systemctl --user is-active app-chatgpt                    # 查活；xdotool search --name '^ChatGPT$' 验窗口
```

- **配置面与 CLI 共享**：桌面端 user-data-dir=`~/.config/Codex`，内嵌 app-server 以 `~/.codex` 为配置根——CLI 侧 `glm.config.toml`/`models.json` 原则上同面；**桌面 UI 内 glm profile 可用性待 ChatGPT 账号登录后实测**（模型选择器找 ZAI/glm 条目）。
- **登录墙**：未登录期间 remote-control 等后台功能循环报 `Sign in to ChatGPT to check remote control authorization` 属预期噪音，登录即消。
- **登录/切账号/供应商审计**归 `chatgpt-codex-client-ops` skill（登录态判定、设备码流程、App 重启与 splash 排障配方在其正文）；本 skill 只管 CLI 派工与桌面进程托管。
- **单实例锁**：第二个实例把启动转交现实例后自退——`systemd-run` 显 `inactive` ≠ 失败；迁移到 systemd 托管的正确序 = 先杀现有实例，再 systemd-run。
- **日志判读**：`errorCode=null`/`connectionError=null` 是字段名带空值 ≠ 错误，grep 哨兵按字段名误报时先读值再定性；`on_device_model ... Error loading backend` 是 Electron-on-Linux 通病，与 Codex 功能无关。Electron 应用常规日志含大量含 error 字样的结构化行——长驻进程禁用 Hermes terminal(background) 的 error 哨兵跟踪，改 systemd 单元托管。

## Pitfalls（12-02 定谳）

1. **⭐ reasoning_effort 继承挂死**：profile 不写 `model_reasoning_effort` 会继承主 config 顶层的 `xhigh`（gpt-5.5 的设定）→ flash 被迫超高推理档，简单任务也长考到 timeout（12-02 实录：RC=124，10 分钟零产出零报错）。profile 必须显式写 effort 档（现役 max）——省略才致命，写哪档是选型问题。**挂死特征：会话头打印 `reasoning effort: xhigh`**。
2. **Responses-only**：codex ≥0.134 删除 wire_api="chat"，配置直接报错；智谱 chat 口（`/api/v1/chat/completions`）对 flash 返 403 model_access_denied——**只有 `/api/v1/responses` 原生吃 flash**（200 实测）。网上旧教程的代理转换方案（codex-glm-proxy 等）对本代际已无必要。
3. **profile 语义**：0.139 要求独立 `<profile>.config.toml`；主 config 内 `[profiles.x]` legacy 表 = 启动即报错。
4. **PATH**：codex 只在 `~/.nvm/versions/node/v24.13.0/bin/`，默认 PATH 无——驱动器已内置导出。
5. **CODEX_HOME 覆盖**：`~/.codex/config.toml` 顶层 model=gpt-5.5/qch1 中转。**不带 `--profile glm` 会静默用 gpt-5.5**（12-02 首跑实录）。检查 session 头的 model/provider 行即知有没有走对。
6. **bubblewrap 沙箱**：headless 环境 Linux 沙箱要 userns，报 `needs access to create user namespaces` + 重连循环 → profile 用 `sandbox_mode = "danger-full-access"`（配 approval never；派工前确认 workdir 可信）。
7. **stdin**：`codex exec` 在无 tty 时读 stdin 挂起——驱动器/后台调用必须 `</dev/null`。日志头的 `Reading additional input from stdin...` 在 `</dev/null` 下是 EOF 即返的无害横幅，非挂起特征；判活看 pgrep 真身+日志推进，勿据此行杀车。
8. **上游拒绝特征**（86 改判 grep 串）：`Request rejected / 429 / usage limit / rate limit / quota / ERROR: Reconnecting / stream disconnected / unexpected status`。**86 改判对 codex_rc=0 也生效**——守卫 grep 的是整个日志，报告/工单内容里出现 429 等字样即命中（RCA 报告讨论 429 特征即实录）；退出码只作初筛，收车判定一律以工件闸为准（rc=86+工件完整=正常收车，勿自动续作覆写好稿）。
9. **flash 无 reasoning 档**：models.json 里 `supported_reasoning_levels: []` 生效时 TUI 显示 effort: none；minimal 档仅是防继承保险，不影响。
10. **⭐ 退避接力器工件闸顶置**：429 退避接力器每轮发车**前**先验工件（目标文件在+结构断言过=立即收车退出），rc=0/86 收车后**也**要复验——flash 会在 429 断流前已完成落盘（断流棒 rc=86 若不查工件，接力器会对已有好稿继续发车，下一轮把好稿覆写）。
11. **429 配额窗昼夜节律**：晚高峰（~19-21 点）可持续 1h+ 全拒；日切/深夜窗（~0 点前后）常破。退避接力 180~240s×40 轮 ≈2~2.5h 覆盖，挂 terminal background+notify（禁手等禁降级）。中途 429 断流可发生在大量工作后（单棒 44K tokens 实录）——断流≠没干活，先验工件再定重发。**换臂律（非接力场景）**：任务属性允许时（只读盘点/调查/摘要类），GLM 配额打穿可直接换账号通道（gpt-6.2-sol + 显式沙箱/审批覆写）不等窗——通道降级≠质量降级，时间窗等待只留给必须 GLM 池的任务。
12. **杀接力器按 PID 精确清**：停车先 `ps aux` 全清单认出接力壳/守卫/codex 三层各自 PID 逐个 kill（kill 壳不带子进程，残留 codex 会继续写工件），杀完 ps 复查清零。
13. **⭐ headless 发车必须显式钉死沙箱+审批**：裸默认通道（无 `--profile`）不带 glm profile 那两个覆写——Linux 沙箱初始化失败 + exec 模式无审批通道 → 读写全拒、零工件、EXIT_0 假成功。任何通道发车一律显式 `-c sandbox_mode="danger-full-access" -c approval_policy="never"`（或用已含覆写的 profile）。假成功识别三联：EXIT=0 + 回复是「could not read/attach/paste」类求助 + 工件零落盘。
14. **模型枚举真值**：`codex debug models`（或 app-server `model/list`）——逐模型可见性/强度档/窗口以实时输出为准，目录残留≠可用（退役模型仍可能留在 `review_model` 位且不报错、不升档）。

## 非默认 profile 派生守卫（1216 终审棒实录）

- **sed 派生守卫发 final/light 等非默认 profile 时，profile 自带的 sandbox_mode 会与 headless 冲突**：final.config.toml 写 `read-only`/改写成 `workspace-write` 都会触发 bubblewrap userns 初始化失败（headless 无 userns）→ shell 起不来、司机读不到工单、向不存在的用户索要粘贴（日志签名：`warning: Codex's Linux sandbox uses bubblewrap` + 司机回「Could you paste or attach …」）。正确覆写=`-c sandbox_mode="danger-full-access" -c approval_policy="never"`（与 glm profile 同款，坑 6 的派生守卫形态）。**发车后必须核会话头四字段**（model/provider/approval/sandbox）+ 首个动作流，发现「等粘贴」签名立即按 PID 杀重发。
- **清场按 PID 精确清（二犯即改）**：宽 pattern kill（如 `pgrep -af 'codex|codex_driver'` 管道 awk kill）会连坐其他会话的 codex 批（1216 实录误杀 kais-mind-model 批跑了 8 小时的司机）。杀前 `ps` 全清单逐 PID 认属主（-C workdir/工单名区分），逐个 kill；杀完 pgrep 复查。
- **终审/复核棒配方**：operator 完成机械验收后，用 sed 派生守卫（`--profile final`）派只读终审棒独立复核（宪法逐条合规+证据抽验+风险终审，产出 FINAL_REVIEW.md）；driver 工单写死「只读除报告外禁写+引用必须 文件:行号+核不到写未验证」。astra 会挑刺到行号级（1216 首战 ISSUES:12 含 P0×3+报告措辞错多处），是机械验收之外的有效第三层。

## 切换历史

- 2026-12-02晚：升级 0.139.0 → **0.177.4**（npm -g）。profile 六字段（model/provider/approval/sandbox/effort/summaries）全兼容，守卫驱动器 E2E DRIVER_EXIT_0。新版对主 config 的 legacy 键（disable_response_storage/network_access/windows_wsl_setup_acknowledged）报 ignored 告警，已清除。
- 2026-12-02：建链定谳。glm-5.3-flash via `/api/v1` Responses，E2E（文件创建 agent 循环）+ 守卫驱动器双绿。context_window 实配 262144（探针未压上限，长任务按 ~200K 预算）。
- 2026-12-03：EP 产线首战（kais-mind-model EP06 story→视觉两批）实录：①**429 退避接力是常态**——晚间高峰（19-24点）flash 持续拒，接力器 240s 退避×40 轮覆盖至日切后破窗（轮 9 完成交付）；接力器工件闸的产物名**必须先对齐司机实际命名**（工单写 ah_v1_H0.mp4 司机交 ah_v1_H0_hook.mp4 → 闸门假 0 误停，rc=0 零「工件」≠空转）。②**flash 自报模型名是噪声**——「只回复模型名」探针 flash 自报 GPT-5，以 session 头 `model: glm-5.3-flash / provider: ZAI` 为准（身份双确认律的判据修正）。③EP 产线工单适配：纪律真源按集拷贝进 `episodes/<ep>/orders/ref_*.md` 用仓内路径引用（司机读不到 skill 目录）；voice 四律前置进 story 工单首轮（EP05 返工教训）；窗长合同=TTS 实测 timeline 真值禁照抄 story dur。④司机诚实申报形态：工单约束自相矛盾时 codex 按「只改列出点」正确停车申报 RESULT=FAIL（合规非故障，operator 补列漏项后收口）。
- 2026-12-02 实战批（EP06 story/视觉）：429 晚高峰长窗 + 日切破窗节律定谳；接力器工件闸顶置律；自报模型名不可信（会话头为准）。
- 1212 前端实施首战（看板工单3/4）：单棒完役（改码+验收门实测+IMPLEMENT.md）；工单含路线条件分支（预判先行实施+并行独立复核）跑通；operator 复测逮出的全是 operator 侧流程坑（先测后部署/grep 语境误捕），司机实现零缺陷——复测断言自身也要自检。
- 2026-12-15：桌面端安装 + systemd 常驻托管落地（流程与坑已升格至「Linux 桌面端」节；glm profile 桌面可用性待登录实测）。
- 2026-12-15：astra/max 深调批——多模型路由重大修正（子代理继承父 provider，跨端点须独立进程）+ 四档质量保持调度表落地 model-routing.md；headless 沙箱覆写坑升格 Pitfall 13、模型枚举真值法升格 Pitfall 14。
- 模型池拍板（1215 Kai 令）：GLM 位默认 `glm-5.3-flash + max`（glm.config.toml 已改 max，智谱 Responses 口实跑 FLASHMAX_OK 验证过）；**glm-5.3/glm-5.4 出池不用**；**gpt luna 系（gpt-6-luna/gpt-5.6-luna）出池**。账号通道主力=gpt-6.2-sol（日常）/gpt-6.3-astra（架构+终审，review_model 已从退役 gpt-5.5 换 astra）。GLM 档位律：任务提到「能用到glm的地方」即 flash+max，禁再落回 minimal。
- 1216晚：UML M0M1 批实录——①astra 终审棒首战 ISSUES:12（P0×3：activity DeInit 分支语义错/M1 独立播放器违 §二.1/缺 22ms 变体），并对报告措辞纠错多处（B版「逐像素相同」不成立、1452→1460 归属错、回滚语义错）。②**盲测页带变体身份标=结构性破盲**：render 落盘的 mp4 页头烙「变体 A/B/C」，评审页建得再合规也白搭——媒体制备阶段必须 vision 抽首帧验盲，不能信 spec。
- 1216：非默认 profile 派生守卫三坑落档（bubblewrap 沙箱覆写/PID 精确清场/终审棒配方），见上文专节。
- 1215晚：codex 内部角色表落地（roles/ 三角色 + light/final profile + [agents] 注册块追加，read-only 探针双绿；禁改条款 diff 审过）——部署形态与现役池已固化进 `references/model-routing.md`。多交付物工单撞 429 断流时按续作棒模式拆单续派（见快速启动节）。
- 里程碑链审计批（M0→M1→M2 三棒接力，全程工件闸放行）：边探测边落盘律 + REVIEW 诚实条款入工单适配节；接力器工件闸=交付件 ls + RESULT 行 grep；rc=86 假 86 连续多棒按工件闸放行实证。
- 里程碑链审计批续（M0→M4b 五棒全过）：写入口适配器单段试跑→七段全量，candidate 与候选母版位级一致（SHA 同值）——等价性验收可上位级门；M5 负例矩阵 PASS-REJECTED/FAIL-LEAKED 制式，补门建议禁当场改码。
- 里程碑链审计批终（M5 17/17 全拒 + M6 对拍守卫演练收口，M0→M6 全链 PASS）：负例 harness=真门禁零改动 import+parity 自证+fixture 公开声明；复跑负例先读 harness 接口防假泄漏误判（operator 侧传参坑实录）。
- 里程碑链 M7 批（MG02 复用验证）：跨分集移植工单三闸=分集分支 grep 门（适配器内禁出现源分集名，命中=接口债先修）+ 开工/收工 `git status --porcelain` 双快照对拍 + **会话内禁一切 git 状态/变更命令**（快照经重定向落 runs/ 文件）。起因：M6 期间共享仓 git 基线瞬态漂移（M 行 4→0 又回稳，HEAD/reflog 未动）——多会话并发操作同一仓时，逐棒 `git status | wc -l` 计数对拍不可靠，快照文件对拍才稳。

## 研发 loop 接力器与角色表（1215 落地）

- **接力器** `~/.hermes/scripts/codex_loop.sh <loop.md> [--dry-run]`：五相串行（调研=light/max/只读 → 设计=final/astra-xhigh/可写 → 实现=默认/low → 测试修复=默认/medium → 终审=final/只读失败停机）。loop.md 契约=恰好 5 条 `EXPECTED:<文件名>`（冒号后紧贴文件名，带空格不识别）；工件闸=EXIT=0 且 ls 判在位；升档链重试限 2；429/limit/rejected 日志特征=停机保留现场非零退出，禁降档。
- **角色表** `~/.codex/roles/{glm-scan,oai-scan,oai-check}.toml` + `[agents]` 注册块（config.toml 末尾追加）+ `light.config.toml`（ZAI/flash/max/只读）+ `final.config.toml`（openai/astra/xhigh/只读）。角色文件切不了 provider（继承律）——glm-scan 仅限 ZAI 池父会话 fan-out。
- **假 86 裁语（重要）**：codex 日志含 429 重试穿透成功时，codex_driver.sh 会把 rc=0 改判 86——**EXIT_86 ≠ 失败**，验收裁语=工件断言（交付物全在位+自检输出真）即真完成，按工件闸放行；零工件才立 429 接力。与 zcode-driver「rc=0 且工件断言」同律。
