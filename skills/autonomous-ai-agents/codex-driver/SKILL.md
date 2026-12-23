---
name: codex-driver
description: "Codex 老司机：codex CLI+glm-5.3-flash 守卫派工，听召唤发车。"
version: 1.7.0
author: Hermes Agent
license: MIT
platforms: [linux]
metadata:
  hermes:
    tags: [Coding-Agent, Delegation, Codex, GLM, BigModel]
    related_skills: [glm-driver-dispatch, autonomous-ai-agents/zcode-driver, openclaw-core/gsd-claude-code, chatgpt-codex-client-ops, orchestration/kais-cto]
---

# Codex 老司机

**触发词：codex老司机, codex驱动, codex跑**

**调度判别律（1222 Kai 纠正）**：调度只看触发词，不任务文本里的模型字样——Kai 说「codex老司机」一律走本 skill 默认通道（codex_driver.sh + glm-5.3-flash），即使工单正文出现「gpt-6.3-astra」等模型字样（那通常是调研主题/引用对象，不是调度指令）；只有 Kai 明说「codexastra」/「astra发车」才切 codexastra_driver.sh（gpt-6.3-astra）。首犯实录：1222 调研批把原话「调研一下 gpt 6.3 astra有哪些风格」误读成用 astra 棒执行，三棒白烧后被 Kai 叫停纠正。

**When to Use**：**前端任务默认派 codex 老司机（1212 Kai 令）**——凡前端/页面/HTML/CSS/JS 交互类开发与排障，无需 Kai 点名即派本司机（operator 做工单+验收），实证：tweb 深链 RCA 两连捷（行号链完整+主动纠工单绝对化说法+修复方案 APPROVE 评审）。其余触发：Kai 点名「codex老司机」跑开发任务；或需要 Responses 协议生态工具链、轻量单文件改动、与 glm/zcode 老司机并行分兵时。复杂 GSD 工作流归 glm老司机，智谱原生生态归 zcode老司机。

OpenAI Codex CLI（本机 0.177.4，nvm node v24.13.0）由 glm-5.3-flash 驱动，走智谱 **原生 Responses 协议**端点 `open.bigmodel.cn/api/v1`——无需 Responses→Chat 转换代理。2026-12-02 端到端定谳（探针 200 + codex exec agent 循环 + 守卫启动器 E2E DRIVER_EXIT_0）。

**研究型工单增补（视觉材料判读材料化前置律）**：codex 棒纯文本读不了图——涉及视频/图像材料的分析工单，operator 先用 vision_analyze 把关键媒体判读成 md 材料落盘进 workdir（构成占比/色彩签名/叙事弧/包装形态逐项），工单引用 md 相对路径并写明「VL 判读直接采信、分歧要写明理由」；禁把图片路径丢给司机或要求司机自行「看视频」。判读先行还省一轮司机重复勘察配额。死结签名与处置：工单若要求司机自行抽帧看图，司机调 view_image 即报 `view_image is not allowed because you do not support image inputs`，工单死锁无法继续——发现该签名立即砍掉该腿（守卫 86 退场属预期收车，勿重派勿换工单重试），视觉判读改由 operator 自跑（ffmpeg select+tile 拼 contact sheet → vision_analyze 逐件判读），源码考古类腿照常派司机，双证交叉对拍后合并汇报。另：codex exec 在非 git 仓目录直接拒跑（Not inside a trusted directory），非仓 workdir 工单必须带 `--skip-git-repo-check`（守卫器已内置）。

## 三老司机对比

| | glm老司机 | zcode老司机 | codex老司机 |
|---|---|---|---|
| Agent | Claude Code | ZCode CLI | Codex CLI 0.177 |
| 模型 | glm-5.3-flash | glm-5.3-flash（glm-5.4 ⛔1220 禁用） | glm-5.3-flash |
| 协议 | Anthropic messages | anthropic kind | **OpenAI Responses**（`/api/v1`） |
| 启动 | `claude -p` | `zcode -p` | `codex --profile glm exec` |
| 权限 | `--dangerously-skip-permissions` | `--mode yolo` | profile 内 `approval_policy="never"` |
| 驱动器 | `~/.hermes/scripts/glm_driver.sh` | zcode_429_guard.sh | `~/.hermes/scripts/codex_driver.sh` |
| 适用 | GSD 工作流/复杂重构 | 智谱原生生态/多模态 | Responses 生态工具链/轻量派工 |

## 配置真源（三件套）

1. `~/.codex/glm.config.toml` — profile 真源。0.139 语义：`--profile glm` 读独立文件 `glm.config.toml`；主 config 里的 legacy `[profiles.glm]` 表会**硬报错拒绝启动**（12-02 实踩，已迁出）。
2. `~/.codex/models.json` — 模型目录。**glm-5.3-flash slug 必须在此声明**，官方默认目录只有 glm-5.4/glm-5-turbo。`model_catalog_json` 字段指路。
3. `~/.hermes/scripts/codex_driver.sh` — 守卫启动器，用法对称 glm_driver.sh：`codex_driver.sh <prompt_file> <log_file> [workdir]`，退出码 0=成功 / 86=上游拒绝(日志特征 grep 改判) / 91=codex 非零 / 90=环境错。内置 PATH 守卫（codex 不在默认 PATH）。版本化拷贝在本地 `scripts/codex_driver.sh`，改动须双向同步。守卫不解析任何 flag——额外参数（如 `--classify-only`）一律被当成 prompt_file 路径吃掉 → PROMPT_FILE_MISSING 假红；模式预判冒烟只有 codexastra_driver.sh 支持，glm 守卫工单直接在正文首行写 `# [工单] 模式: X` 作模式信号。
4. `~/.hermes/scripts/codex_astra_driver.sh` — astra 终审档正式守卫（`--profile final` + 沙箱/审批双覆写已固化在脚本内），签名与 codex_driver.sh 同（`<prompt> <log> [workdir]`）。守卫生命周期律：临时 sed 派生件经真批次验证后即升正式脚本（禁长期依赖 /tmp 派生件——重建会话即蒸发且无版本化拷贝）。
5. `~/.codex/AGENTS.md` 全模型共享——所有 codex profile（glm/final/cto/expert/light/kimi）共读，禁放任何模型专属条款。模型专属层=`AGENTS.<model>.md`（AGENTS.glm.md / AGENTS.astra.md / AGENTS.kimi.md 已建）；全局文件只放通用硬规则+分层指针，冲突以模型专属层为准。坑：全局文件曾全篇为 glm 视觉规则且引用死路径（~/.Codex/skills/… 实际在 ~/.claude/skills/vision/vision.py）——指令文件对 astra 档同样生效，读着别家规则照样注入上下文；指令文件里的工具路径每次编辑前核存活（目录迁移/退役后旧引用必失败）。改全局 AGENTS.md 是受保护写入（write_file 需用户当场批准，审批超时=未同意，禁绕 terminal/脚本改）；编辑前先 cp 备份。新模型入队时同步建其专属文件（内容=官方行为指导+本机能力实测+权限边界/指令优先级链）。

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

# 3. 完成通知后：tail log 看 DRIVER_EXIT_N + 最终回复 + tokens used；git diff / 工件断言验收
```

长 prompt 写文件（驱动器固定发 `Read <prompt_file> and execute`，flash 自己会 cat）。**外部需求源（Notion 页/网页/长文档）先物化进目标仓**（如 `docs/<topic>-spec-v1.md`），工单只写仓内相对路径——勿引用 /tmp 绝对路径：司机上下文里 /tmp 附件态存在且迁移后不可达，且仓内 SPEC 自带版本归属（1216 orchestrator P0 批实证）。多棒链式接力用**工件存在性**闸门（对称 zcode-driver：判工件在位不判 EXIT，rc=0 零工件=空转棒）；闸门每轮**顶置**——发车前先验，rc≠0 后也复验（429 断流棒可能已落盘工件，盲发下一轮会覆写好稿）。**上游编排→制作接力棒的棒间验收**：制作棒工单把上游编排件声明为唯一视觉真源+禁改上游目录；operator 棒间放行前抽验机读件（JSON 可解析 + token 引用零孤儿 + 关键算术如对比度比值独立复算）——编排棒自报全绿不作数，设计不可实现缺陷在棒间拦住比制作棒返工便宜一个量级。断流/中断棒后**续作工单只含缺口交付物**：先盘点上一棒已落地并验收的工件，工单写明「续作，X 已完成验收，只做 Y」——整单重发会把已完成交付物的成本再烧一遍。

**只读调查/RCA 工单适配**：根因鉴定类派工在工单里写死「只读禁改码 + 引用必须 文件:行号 且出自 workdir 内快照 + 核不到写未验证」，并**把源码快照预置进 workdir**（上轮抓好的 tar/clone 解包放 workdir，司机零网络往返直接引证）；工单必须前置两块 operator 侧真值：①**已排除清单**（反代/缓存/日志/契约等已实测健康的层，逐条附实测值——防司机烧轮次重复调查已排除面）；②**症状实况边界**（真机能复现什么/headless 能复现什么各写明，headless 复现不了登录态行为时直接写「不能复现真机失败」防司机拿 headless 绿当修复证据）。交付物固定单文件 REPORT.md，收车=工件闸。**研究型工单骨架**（调研/审查/配置研究类，不改码）：工单=五问逐条作答+方法要求（每结论挂证据引用/判定给判据/推断项显式标 UNVERIFIED）+输入材料清单+交付唯一件 REPORT.md 尾行 `RESULT: RESEARCH DONE/FAIL`；workdir 给非仓目录（如 /tmp/<topic>_research），禁改仓内文件条款写死；persistent 模式下单棒可达 300-500K tokens，收车验收=分节审读（先 grep 标题骨架再读核心节，禁全文直灌上下文）+证据索引抽查。

**实施类工单适配**：改码工单交付物=git diff + IMPLEMENT.md（改动摘要+验收门逐条实测输出，尾行 RESULT: IMPLEMENT DONE/FAIL）；验收门写进工单（py_compile + node --check + 冒烟断言 + 禁改区清单）。**司机自报 DONE 必 operator 独立复测**：①冒烟真值自跑（司机输出会挑好话说）；②**前端工单必复核司机写的 DOM 选择器**——grep 进预置源码快照验证，复合类名 `.a.b` 要求两类名在同元素**共存**（classList.add('a','b') 实证），单类名各自存在≠复合选择器命中，司机凭空编选择器是前端工单最常见翻车点；③禁改区 diff 审（工单点名的 sort/核心状态机等禁碰）；④复测断言自身先自检——线上 DOM 门必须在 cp+restart 之后跑（先测后部署=测旧版出假缺项），grep 禁词/残留类断言先看命中行语境再定回炉（文档「引用旧样本作示例」的行会被误捕）；⑤**配置/策略类交付必做护栏实弹对照**——除绿路外造越权/坏参工单真打守卫取 REJECT transcript（fail-close 拦截面要用坏输入证明，绿路 PASS 证明不了拦截面存在）；⑥**同仓在飞司机棒期间 operator 审计只挂单不动手**——发现的问题记入挂起账，等棒收车再修，禁与司机并行编辑同一仓文件（双向覆写竞态）。⑦**persistent 长棒会自改 runtime skill/脚本**——持续模式指令驱动司机把当批经验直接写进它能读到的 SKILL.md（实测：persistent 配方与两条 pitfall 均为司机棒自落），收车 operator 必 diff 盘点司机触碰过的 skill 在 runtime 与真源仓两份拷贝的漂移，按双拷贝义务同步（仓侧 commit 等审核过审再 push）。工单涉外部仓边界时在工单写明禁改仓的当前 sha256，收车重测对拍作零改动证据。⑧**bug 修复棒禁重新设计**：operator 审查定谳并经 Kai 拍板的缺陷（缺陷清单可来自研究棒 REPORT——先派只读考古棒、operator 从报告挑多余/重叠设计交拍板、拍板单附报告路径，再派修复棒），修复棒工单写死「按已拍板方案机械修复，禁重新设计」并附逐态回归清单（每态=输入变体→期望 exit/status/reason 文案）；判据冻结后司机只实现不改判据，收车 operator 按同一清单独立重打全谱 transcript（绿路/越权/欠档/互斥各态都要真打），禁只验绿路——修梃语义的正确性靠坏态 REJECT 证明，不是靠 PASS。⑨**persistent 长棒 commit 盘点**：持续模式棒可能自导向产生工单外交付（自拟 commit 消息/额外文件）——收车除工件闸外必 `git log <发车基线>..HEAD` 逐条归因（工单内交付 vs 计划外自导向），计划外 commit 审实质与文件边界后再决定纳入汇报或提示 Kai 回退，禁静默混进交付清单。⑩**决策页授权律（1216 v3 批首例）**：Kai 决策页票串含授权语义（如 CC=pass=授权实施批）时，实施棒工单引用票串原文作授权链出处，司机可 commit 真源仓（含 fleet 类机读路由仓），边界写「允许 commit 禁 push（push 由 operator 收车后按 1206 令执行）」；收车 operator 必须亲自验证票串原文与工单引用一致（防司机凭空造授权），再 push。⑬**多段创作/产线扩跑用串行队列 runner**：同管线多段（逐段独立交付物）扩跑时写一个 bash runner 落盘（段列表 for 循环：每段调 persistent 守卫→取 rc→grep 工单尾行 `RESULT: SEG-<名> DONE`），挂 terminal(background)+notify 一次托管全程；**放行闸=上一段工件在位才发下一段**（RESULT DONE 仅作咨询确认），任一段 FAIL/工件缺位立即 break 保留现场（**闸门/进度禁裸 grep RESULT**：codex 会把工单全文 echo 进日志，工单尾行 `RESULT: SEG-x DONE/FAIL` 是 `RESULT: SEG-x DONE` 的超串，substring grep 必假阳性——前段仍在飞时闸门已放行下一段=双 persistent 棒并行烧配额+风格连续链断裂，MG01 批实录；runner 判定一律工件闸 `<seg>_final.mp4` 在位+ffprobe 帧数对时间轴真源，或 grep 锚定行尾 `DONE$` 排除 `DONE/FAIL` 回显（司机落盘常在锚行后再补空行——人工抽验禁 `tail -n1` 判 DONE：空尾行会把已收车误读成未收车差点触发误重发；闸门/人工统一用 `tail -n 3 | grep 'DONE[[:space:]]*$'`），RESULT 只作咨询信号；进度汇报同禁裸 grep：按段读三态——工件在位→ffprobe 帧数｜pgrep order_<seg>.md 取 wrapper etime→在飞｜皆无→未发车；在飞段活性=log 字节 20-30s delta 增长+work 迭代目录演进（t2/t3/t4、素材子目录落盘），慢≠卡死）（禁继续烧后段——后段依赖前段风格连续性与 operator 验收）；段间风格连续约束写进工单（「可参考已交段 plan 的视觉语言，禁整段复用其页面码，画面按本段 brief 原创」）；冻结包逐段预组装（story/词戳/旁白 stem 按段名从真源抽数落 /tmp），工单模板 format 生成、帧数从时间轴真源注入禁司机自算；组装前先 python 打印各真源顶层键确认嵌套层与段名——story/词戳/时间轴三源键结构各异（段落可能嵌套一层、键表可能带 _meta 项），按记忆键路径直取必 KeyError。工单可含路线条件分支：预判主因证据充分时 operator 先行实施修复+并行派独立复核工单（只读定谳+修复评审），双路收敛=实施不空等定谳。⑪**operator 复测遇假象先撤自己的探针**：司机交付被 operator 探针判 BAD 时，逐层排查「期望值编码对不对 → 工料残窗字段是否只改了 task_type → 参照对象字段拼错/杜撰」——逐字段改齐体内约束或按真实拓扑重造再打，真缺陷必附 reason 文本证据定锤；禁拿带己方工件错误的 BAD 标记去否决司机交付。⑫**对比双棒急停处置**：Kai 中途砍一臂（如「先走A，B等X」）时，停的是整个 wrapper 进程（process_manage kill session_id），再 pgrep 复核 codex 子进程残留逐 PID 清（kill 壳不带子进程，残留 codex 会继续烧配额写产物）+ 检查输出目录零残留；被砍臂工单保留不废（后续恢复形态可能变，恢复前按新形态改写工单）；**在飞臂必须核验未被误杀**（pgrep 对比 argv 里的工单路径/输出目录）；同型号双棒（两条 persistent 并飞）时 pgrep 只数到「进程在」不够，认臂靠 argv 中的工单文件名区分。盲评双棒工单标准：两臂同料（冻结包 brief/词戳/旁白同源）+ 工单写死互相禁读对方产物与 GT 场景码 + 渲染器/工具接口真值发车前现场 grep argv 复验（冻结包内接口摘要会过时，CLI 参数名与冻结时记录不符时以现场实测为准，实测修正后回写冻结包）。臂名用中性代号（alpha/beta）进工单与页面词面，真实臂身份（guard/model/profile）记 operator 侧 dispatch ledger（json 落 orders 目录，与 driver.log 同性质的对账真源，页面禁引）；跨配额池双臂（GLM 池 vs Kimi 池类）可真并行发车——并发帽只约束同池。**收车产物核验电池（视频类通用）**：ffprobe 五门（分辨率/帧数/帧率/编码/时长，帧数对时间轴）+抽帧 vision 判读+响度 volumedetect；单段渲染臂（PK/复刻/重出批）另跑三探针，全绿才算 operator 复测过：①**血统门**——vo 版与裸片版视频流 packet MD5 对拍（`ffmpeg -i X -map 0:v -f md5 -`），相同=`-c:v copy` 未重编码实证；②**挂点门**——silencedetect 实测旁白起点（`-af silencedetect=n=-40dB:d=0.1` 读首个 silence_end），对拍合同 nar_attach_s；③**拍点公式独立复算**——从 words 真值自算 `beat_frame = base + round((attach+(w.start+w.end)/2)*fps)` 抽查对拍臂的拍点表（禁信司机自报表），再复核 maxΔ 报数的口径（覆盖全词数、OK/no_event 分账）。抽帧目检三帧取样（1.5s/中段/尾段）用 vision 判：分级入场动画的中间态帧（占位框/灰胶囊/空面板）≠渲染缺陷，后段终态帧全彩入场即排除。验收页携成片必内嵌播放器（⛶全屏+原声直出，抽帧缩略图≠交付，1216 Kai 两问实证）；ffmpeg 缩略图/海报必带 `-frames:v 1 -update 1` 否则序列 pattern 错。**提速/性能优化类工单模板**：性能修复叠在正确性修复面上时工单写死三段式——①先建量化器（分段计时工具+基线分段数落盘，先量化再动手）②按最大延迟段逐项优化，每项改后必跑正确性回归门（红=立即回滚该项，禁带伤推进）③优化后终值固化为量化器断言（rc=0 收车）；优化项与验收器真值冲突时（改产品破坏正确性断言、改验收器被禁）弃改并记 CONFLICT+原因（宁慢勿假），禁改验收器硬凑绿、禁静默弱化断言。

## 切换模型流程（每次换模型照走）

1. **端点探针先行**：`curl -sS https://open.bigmodel.cn/api/v1/responses -H "Authorization: Bearer $KEY" -d '{"model":"<名>","input":"回复ok","stream":false}'` — 200 才动手
2. `models.json` 加 slug 条目（context_window 按实测，勿抄声明值）
3. `glm.config.toml` 改 `model`
4. E2E 冒烟：`codex --profile glm exec --skip-git-repo-check "只回复CX_OK"`，EXIT=0 且回复正常
5. 同步本 SKILL.md（对比表 + 模型行 + 切换历史）
6. 模型专属指令文件随动：入队/切换模型时建或核 `~/.codex/AGENTS.<model>.md`（官方指导+能力实测+权限边界），并确认全局 AGENTS.md 保持零模型专属条款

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

## 非默认 profile 派生守卫标准配方

**final/astra 档免派生**：已有正式守卫 `~/.hermes/scripts/codex_astra_driver.sh`（`--profile final` + 沙箱/审批双覆写固化；**1223v2 起第 4 参直接接 effort**：`codex_astra_driver.sh <prompt> <log> [workdir] [high|xhigh|max|persistent]` → `-c model_reasoning_effort` 显式覆写，缺省=profile 静态档 xhigh，非法档名 exit 90）——**persistent/high/max 等档位不再需要 sed 派生，直接传参**；下方 sed 配方仅适用于全新 profile/特殊覆写场景。**persistent 传参口径（1223 定谳：强度与模式正交共存）**：持久模式可指定强度——fleet.yaml persistent 档同时带 `effort`（思考强度）与 `mode: persistent`（24h 长挂），派单第 4 参按 mode 优先派生（persistent 槽值），收车核会话头 effort 行。v2 病灶史：v1 不接 effort，fleet.yaml 声明的 astra_high/max/persistent 三档实际全跑 profile 静态 xhigh、persistent 从未接线（Kai 1223 质询引出）；派发真档确认仍以会话头 `reasoning effort:` 行为准。

任何非默认 profile（light/未来档位）发车前过两道前置门，profile 文件一律不改（改档位走拷贝新 profile 文件）：

1. **通道冒烟**（rc=0 且回复正常才继续；profile 不动，沙箱/审批覆写全在命令行显式给）：
   `codex --profile <p> exec --skip-git-repo-check -c 'sandbox_mode="danger-full-access"' -c 'approval_policy="never"' "只回复 OK" </dev/null`
   非默认 profile 自带的 read-only/workspace-write 沙箱在 headless 下必触发 bubblewrap userns 初始化失败（Pitfall 6/13）——签名=日志报 bubblewrap 警告 + 司机回「Could you paste or attach」类求助，发现即按 PID 杀重发。
2. **sed 派生守卫**（两条 -e 按序生效，第二条匹配的是第一条替换后的形态，禁倒序）：
   `sed -e 's/--profile glm/--profile <p>/' -e 's|codex --profile <p> exec|codex --profile <p> exec -c "sandbox_mode=\\"danger-full-access\\"" -c "approval_policy=\\"never\\""|' ~/.hermes/scripts/codex_driver.sh > /tmp/<batch>_driver.sh`
   产出必 `grep -n 'codex --profile'` 核对双覆写落在 exec 与 --skip-git-repo-check 之间；readiness 用 `pgrep -af 'codex --profile <p>'` 看 argv 双覆写在位；收车核会话头四字段（model/provider/approval/sandbox）。

**astra 行为画像（官方 2026-09-11 指导，已固化 ~/.codex/AGENTS.astra.md 随档自动生效）**：指令遵循强、对上下文指令敏感、偏谨慎——第一版做完即停等审。astra 档工单必带完成定义（验收标准逐条）+显式授权「推进到全部达标为止」；skill/守卫条款挡路时令其引用原文后按用户意图继续（用户指令>skill 指南）。

**astra persistent 档实测配方（1216 定谳；1223v2 起 sed 派生已废——直接传第 4 参 persistent 即可，下述留档）**：在 codex_astra_driver.sh 上一条 sed 再派生档位覆写——`sed -e 's|codex --profile final exec|codex --profile final exec -c "model_reasoning_effort=\\"persistent\\""|' … > /tmp/<batch>_persist_driver.sh`；persistent（持续模式，24h 预算，档位枚举含 low/medium/high/xhigh/max/ultra/persistent）与 max 均**不落 profile 文件**，一律 -c 覆写。发车前通道冒烟必带同款 `-c 'model_reasoning_effort="persistent"'` 才验得到真档位（不带覆写的冒烟验的是 profile 里写的 xhigh）。该派生件经真批次验证已升正式脚本：本 skill `scripts/codex_astra_persist_driver.sh`（三拷贝纪律同 codex_driver.sh；安装=cp 至 `~/.hermes/scripts/` + chmod +x）。新 persistent 批直接调用正式守卫，禁从 /tmp 派生件起步。

**守卫本体/派生改判逻辑改动必须离线自测（PATH 前置伪造 codex 桩，零配额）三态**：rc=0+日志含 429 文本→断言 0；rc=0 干净→0；rc=1+429→86。假 86 回归只有这组桩测试能抓，改完 grep 逻辑必跑。

## Kimi 档接入（k3.2-flash）：第三方 Responses 端点 + 轮换凭据 shim

codex 可直接驱动 Kimi 系模型——`api.kimi.com/coding/v1` 原生说 OpenAI Responses 协议（chat/completions 与 /responses 双口探针 200），无需协议转换代理。四件套现役：

1. **oauth shim** `~/.hermes/scripts/kimi_codex_shim.py`（systemd user 单元 `kimi-codex-shim`，监听 127.0.0.1:8787；版本化拷贝=本 skill `scripts/kimi_codex_shim.py`，改动双向同步）。为什么必须 shim：kimi-code oauth access_token 15 分钟过期且 refresh_token 一次性轮换，codex provider 只能配静态 token——shim 每请求注入新鲜凭据（401/403 时强制重刷重试一次），并把轮换出的新凭据原子写回 `~/.kimi-code/credentials/kimi-code.json`（flock + tmp+rename，与 kimi CLI 共享真源；轮换语义详见 kimi-driver-dispatch「凭据真源与轮换」节）。
2. **provider**：主 `config.toml` 追加 `[model_providers.KIMI]`，`base_url="http://127.0.0.1:8787"` + `wire_api="responses"` + 占位 bearer（真凭据由 shim 注入）。
3. **profile** `~/.codex/kimi.config.toml`：`model_provider="KIMI"` + `model="k3.2-flash"` + effort/沙箱/审批显式钉死（对称 glm profile，缺 effort 即继承顶层挂死）。
4. **守卫** `~/.hermes/scripts/codex_kimi_driver.sh`：codex_driver.sh 标准 sed 派生（仅换 `--profile kimi`；沙箱/审批已在 profile 内无需 -c 覆写），签名不变。E2E 门=守卫 DRIVER_EXIT_0 + 会话头 `model: k3.2-flash / provider: KIMI`（身份双确认律照用，自报名仅弱信号）。

配套纪律：①新模型可用性真值=服务端 `GET https://api.kimi.com/coding/v1/models`（Bearer）——CLI 本地模型池是缓存面，新品常先在服务端可调、CLI 池滞后；②接入 fleet 按命名律登记变体（`codex+KIMI:k3.2-flash@max` 形态），真源=orchestrator/fleet/fleet.yaml，改后 cp 字节镜像；③凭据手术（手动刷新/写回）前置门=`pgrep -af 'kimi.*-p'` 确认无在飞派工棒——rotation 是家族事件，开着的 kimi 交互 TUI 会持旧 refresh_token 下次使用需重登；④新端点刷新端点定位法：access_token 是 JWT，payload 内 `client_id` 明文可读，二进制 `strings` 扫 `/api/oauth/token` 类路径再向 auth 域名 POST form（grant_type=refresh_token）试探；刷新响应必含**新** refresh_token——落盘前先读全响应再覆盖，禁盲覆盖；⑤**shim 存活判定以端口探针为准，systemd unit 状态不可信**：`systemctl --user is-active kimi-codex-shim` 可能报 inactive 而 shim 进程实际在监听（单元态与进程态脱节），发车前判定 = `ss -tlnp | grep 8787` 端口在监听即可发车；unit inactive + 端口死才是真死，须重启 shim 再发车。⑥**AGENTS.kimi.md 适用面边界随档自动生效**：司机读模型专属指令后对越界工单会自申边界/长考盘算是否先读文件——派工前确认工单类属其适用面（讲解编排文本类），跨类工单换通道，禁硬塞让司机带病自裁。⑦**冒烟成本入账**：k3.2-flash 一句「只回复KX_OK」冒烟实测 ~200K tokens/约半分钟——通道冒烟必跑，但预算按此量级估；冒烟贵是通道特性非故障签名，禁因冒烟 token 大判定通道异常。

**默认档令**：本通道默认模型=k3.2-flash（`kimi.config.toml` 顶层即默认，发车无需 -m；fleet variant `kimi_k32f_max`，别名「kimi」，配额走 Kimi 独立池、与 BigModel 四队错峰纪律无关可并行）。**Kai 拍板本通道为 kmm 批主编排 agent 现役通道**（k3.2-flash@max 跑全链编排棒；段渲染棒换道另按确认批条款）。首战战绩（同壳同工单双盲 PK，MG01 单段 461f 渲染）：k3.2-flash vs glm-5.3-flash 盲选 k3.2 胜；token 401K vs 700K、墙钟 17.7 vs 26.5min（零重试 vs 一次退避）、拍点 maxΔ 更紧。**跨厂商 token 账面对比只作量级结论**——分词器与系统提示注入量不同，精确数不可比；对比时报 token + 墙钟 + 重试数三元组。

## Pitfalls（12-02 定谳）

1. **⭐ reasoning_effort 继承挂死**：profile 不写 `model_reasoning_effort` 会继承主 config 顶层的 `xhigh`（gpt-5.5 的设定）→ flash 被迫超高推理档，简单任务也长考到 timeout（12-02 实录：RC=124，10 分钟零产出零报错）。profile 必须显式写 effort 档（现役 max）——省略才致命，写哪档是选型问题。**挂死特征：会话头打印 `reasoning effort: xhigh`**。
2. **Responses-only**：codex ≥0.134 删除 wire_api="chat"，配置直接报错；智谱 chat 口（`/api/v1/chat/completions`）对 flash 返 403 model_access_denied——**只有 `/api/v1/responses` 原生吃 flash**（200 实测）。网上旧教程的代理转换方案（codex-glm-proxy 等）对本代际已无必要。
3. **profile 语义**：0.139 要求独立 `<profile>.config.toml`；主 config 内 `[profiles.x]` legacy 表 = 启动即报错。
4. **PATH**：codex 只在 `~/.nvm/versions/node/v24.13.0/bin/`，默认 PATH 无——驱动器已内置导出。
5. **CODEX_HOME 覆盖**：`~/.codex/config.toml` 顶层 model=gpt-5.5/qch1 中转。**不带 `--profile glm` 会静默用 gpt-5.5**（12-02 首跑实录）。检查 session 头的 model/provider 行即知有没有走对。
6. **bubblewrap 沙箱**：headless 环境 Linux 沙箱要 userns，报 `needs access to create user namespaces` + 重连循环 → profile 用 `sandbox_mode = "danger-full-access"`（配 approval never；派工前确认 workdir 可信）。
7. **stdin**：`codex exec` 在无 tty 时读 stdin 挂起——驱动器/后台调用必须 `</dev/null`。
8. **上游拒绝特征**（86 改判 grep 串）：`Request rejected / 429 / usage limit / rate limit / quota / ERROR: Reconnecting / stream disconnected / unexpected status`。**0916 根修已落守卫本体**（对齐 glm_driver.sh 0915 同款）：仅 rc≠0 才做日志特征定罪——rc=0 时日志内的合法提及（工单内容/报告引用 429 文本）不再误判 86；离线三例自测（rc=0+429文本→0 / rc=0干净→0 / rc=1+429→86）全过。退出码仍只作初筛，收车判定一律以工件闸为准（历史 rc=86+工件完整=正常收车条款对存量日志继续有效，勿自动续作覆写好稿）。
9. **flash 无 reasoning 档**：models.json 里 `supported_reasoning_levels: []` 生效时 TUI 显示 effort: none；minimal 档仅是防继承保险，不影响。
10. **⭐ 退避接力器工件闸顶置**：429 退避接力器每轮发车**前**先验工件（目标文件在+结构断言过=立即收车退出），rc=0/86 收车后**也**要复验——flash 会在 429 断流前已完成落盘（断流棒 rc=86 若不查工件，接力器会对已有好稿继续发车，下一轮把好稿覆写）。
11. **429 配额窗昼夜节律**：晚高峰（~19-21 点）可持续 1h+ 全拒；日切/深夜窗（~0 点前后）常破。退避接力 180~240s×40 轮 ≈2~2.5h 覆盖，挂 terminal background+notify（禁手等禁降级）。中途 429 断流可发生在大量工作后（单棒 44K tokens 实录）——断流≠没干活，先验工件再定重发。**⭐ 429 先查同配额在飞棒再判节律**：冒烟绿、真工单即秒拒、日志会话头已建即打 429、仓库零工件——这套签名多是另一条 codex/老司机棒在烧同一 GLM 配额（配额是账号级非会话级），非昼夜低谷。发车前必 `pgrep -af 'codex --profile'` 普查在飞棒（断流判读时**重跑**——配额账号级跨 profile 共享，他会话的棒可在本批中途上车，发车前的空普查≠此刻仍空）：有→退避接力器（200s×40 轮级）自然避让，对方收车配额空出即续上，零浪费；无→才按昼夜节律解读。接力求省直接整轮 sleep 后重发守卫，禁在接力轮里做复杂状态管理。**GLM 池禁多棒并发排批**：astra/openai 池的「多棒并发错峰」配方对 GLM 配额不成立——配额账号级共享且紧，同账号 3 棒并发=互餓 429（两棒各烧 240-276K 后断流实证）；GLM 池调研/长任务批默认串行或 ≤2 路，发车前按上行普查在飞棒，确需多路改拆单棒接力。
12. **杀接力器按 PID 精确清**：停车先 `ps aux` 全清单认出接力壳/守卫/codex 三层各自 PID 逐个 kill（kill 壳不带子进程，残留 codex 会继续写工件），杀完 ps 复查清零。**pkill -f 自匹配三形态全防**：①模式自身命中自己（`[e]` 括号法）②同一命令行里其他参数含目标名——rm/cp 路径、备份 echo 串同样被 -f 扫中自杀，kill 与含目标名的其他操作拆成两次调用③目标其实已死（如模块缺失早退、绑定失败静默退出）时先 pgrep 确认，已死即免 kill。
13. **⭐ headless 发车必须显式钉死沙箱+审批**：裸默认通道（无 `--profile`）不带 glm profile 那两个覆写——Linux 沙箱初始化失败 + exec 模式无审批通道 → 读写全拒、零工件、EXIT_0 假成功。任何通道发车一律显式 `-c sandbox_mode="danger-full-access" -c approval_policy="never"`（或用已含覆写的 profile）。假成功识别三联：EXIT=0 + 回复是「could not read/attach/paste」类求助 + 工件零落盘。
14. **模型枚举真值**：`codex debug models`（或 app-server `model/list`）——逐模型可见性/强度档/窗口以实时输出为准，目录残留≠可用（退役模型仍可能留在 `review_model` 位且不报错、不升档）。**⚠️ 输出巨量（~921K chars，含全部 base_instructions/policy 全文），terminal 直跑必超捕获窗**——只查档位/窗口时用 `… | head -N` 限定，或落盘后 grep 目标字段（supported_reasoning_levels / context_window），禁裸跑后靠截断输出判档。
15. **守卫派生的档位覆写要防 sed 双重转义**：档位值含引号（`-c "model_reasoning_effort=\"persistent\""`）时 sed 里要 `\\"` 转义（sh 层剥一层、sed 层剥一层）；派生后必 `bash -n` 语法门 + `grep -n 'codex --profile' -A3` 目检覆写落位，再发车。
16. **exec resume 子命令不支持 --profile 与 -C**（0.177 实测 exit=2 usage 报错）——续会话一律裸 `codex exec resume <session_id>` + `-m <模型>` 显式钉模型（补 profile 缺位，模型钉死律不断）+ `-c` 覆写档位/沙箱/审批照常生效 + workdir 靠守卫前置 cd。守卫改判逻辑的离线桩测试必须 **HOME 前置**伪造 codex——PATH 前置桩会被守卫内部 `export PATH` 绕过打到真 codex（烧真配额且三态全假绿，1216 kais-cto 批实录）。
17. **⭐ resume 必须显式钉 provider**：`codex exec resume <sid>` 不带 provider 覆写时按主 config 顶层默认（openai）装配 → 报 `Cannot change this thread's model provider from \`ZAI\` to \`openai\` on resume`（code -32600）秒退 rc=1（1217 看板调研批实录，退避三轮全同因，秒退≠429）。处方=resume 命令加 `-c 'model_provider="ZAI"'`（provider id 以 profile `[model_providers.X]` 键名为准，glm profile=ZAI）；`-m` 钉模型 + `-c` 沙箱/审批/档位照常。
19. **⭐ openai-provider 档位通道必代理前置**：`final`/astra 系 profile 走 api.openai.com，国内直连死（curl 000/10s 超时即证）；症状签名=发车即 `Reconnecting... 5/5` 两轮 + `workspace routing discovery timed out` + 守卫改判 86——不是配额也不是模型退役。处方=守卫本体 PATH 导出后内置 `export https_proxy="${https_proxy:-http://127.0.0.1:7890}" http_proxy="${http_proxy:-http://127.0.0.1:7890}"`（mihomo 常驻口；`${VAR:-}` 形态外部 env 可覆盖；经代理 curl 返 401=网络通仅缺凭据，可发车）。ZAI/bigmodel 系 profile 国内直连，勿全局挂代理。通道健康冒烟用**迷你真工单**（一行「Reply with exactly: OK」落盘成 .md 再跑守卫 + timeout 90，rc=0 且回复 OK 才发真批）——拿 /dev/null 当工单会吃 PROMPT_FILE_MISSING 假红，探针自身要先验工单在位。
18b. （占位防重编号，无内容）
18. **⭐ 429 断流长任务优先 resume 接力而非 fresh 重发**：fresh 棒每轮从零烧配额——烧 235K tokens 收尾期被 429 打断后，后续 fresh 棒全被秒拒（断流棒进度全损）；改 resume 同一 session 接力（工件闸照旧盯交付物尾行）后 252K 累进直至 rc=0 收车；中断后余量续作型 resume 实测成本 ≈ fresh 全量重跑的 1/8（1222 二次实证：B 棒 240K 断流后 resume 一轮即收车只补落盘；C 棒同窗 200s 退避两轮破窗）。判别式：续作工单只写缺口交付物，resume 轮 rc=1 秒退先查 provider 报错再当 429。**秒拒零工作的棒也留可续 sid**——codex exec 先建会话再打 API，429 秒拒首棒的日志头部已有 session id，直接 resume 它勿 fresh 重发（首棒 4 秒被拒、resume 轮即正常干活的实证）；守卫驱动器无 resume 模式，resume 接力=独立 bash 脚本直调 codex exec resume + 全套 -c 覆写 + cd 前置 workdir。**GLM 会话 resume 变体配方**：专用守卫 codex_astra_resume_driver.sh 是 astra 硬编码（`-m gpt-6.3-astra`+persistent 档+7890 代理前置三处对 glm 会话全错），glm 棒续作禁复用它——独立接力脚本直调 `codex exec resume <sid> -m glm-5.3-flash -c 'model_provider="ZAI"' -c 'model_reasoning_effort="max"' -c 'sandbox_mode="danger-full-access"' -c 'approval_policy="never"'`，并 **unset https_proxy/http_proxy**（ZAI 国内直连，挂代理反而绕路）；外层 while 循环工件闸顶置（每轮发车前先验交付物在位，断流棒常已在死前落盘好稿）+ 200s 退避重试。实证：断流棒 resume 一轮即补落盘收车。脚本载体=本 skill `scripts/glm_resume_relay.sh`（参数：sid / 续作工单 / workdir / 工件路径 [轮数]）。**glm 会话 resume 接力器配方载体**：`/data/workspace/kmm-engine-demo/intake1221/relay_resume.sh`（`-m glm-5.3-flash` + `-c model_provider="ZAI"` + 沙箱/审批覆写 + **无代理**（ZAI 国内直连，astra 系才挂 7890）+ 工件闸顶置每轮先验 + 200s 退避×15 轮；对称 codex_astra_resume_driver.sh 但模型/provider/代理三处不同——禁拿 astra 专用守卫直接续 glm 会话）。

20. **⭐ 守卫脚本热编辑=在飞棒自杀**：wrapper 是 bash 逐句解析执行——发车后编辑/重写守卫脚本（补 grep 串/改判逻辑）会在 codex 长跑期间被 bash 重读解析，半写入瞬间=语法错退出（1218 实录：行41「未预期的记号 429」+ 无 DRIVER_EXIT 尾标；codex 子进程被 init 收养成孤儿继续干活，工件不损但守卫改判/退出码链断）。处方：①改守卫必离线改（bash -n 过+桩测试三态）再原子替换（cp 到新名+mv 覆写，mv 原子语义对 bash 重读安全）；②发车后禁碰守卫脚本本体；③孤儿 codex 处置=ps -o pid,ppid 确认 ppid=1 后按 argv 工单名认臂，产物闸照常盯（工件侧判定），守卫侧尾标缺失属预期非故障。
   ④codex 会话中断续作用 `codex exec resume <session_id> -m <会话原模型> <覆写…>`（专用守卫 `scripts/codex_astra_resume_driver.sh`）：resume 子命令不吃 --profile/-C，模型必须显式 -m（否则回落主 config 顶层默认档）；会话原档与 -m 不一致仅警告不拒；ZAI 系会话另加 `-c model_provider="ZAI"`（Pitfall 17 同因）。死因先读 log 尾分类：`turn interrupted` = codex 进程收外部信号被杀（非 429 非守卫死，会话文件完好可 resume）；无 DRIVER_EXIT 且止于半截工具输出 = 守卫侧死（codex 另看孤儿）。交互式 `codex resume <sid>` headless 必报 `Error: stdin is not a terminal`——无头续作一律 exec resume 形态。续作工单按 operator 实测盘点写（各阶段目录文件计数 + 中断时所在阶段读数），标注「现场实测，直接采信」防司机重勘察烧轮次。
   ⑤发车通道侧同型坑：长棒唯一正道=terminal(background=true)+notify——execute_code 同步 subprocess 带 timeout 跑守卫，超时只杀 wrapper 壳（Python 对直接子进程发 kill），codex 孙进程被 init 收养成孤儿续跑，同落「守卫链断+尾标缺失」形态；已在飞孤儿按 ③ 处置（kill -0 盯活+工件闸收车），后继工单用工件闸接力脚本串行（防双 persistent 并飞烧配额）。
   ⑥**operator 等待哨兵四律（假 NOT-DONE 连环误报）**：①发车与等待分离——接力哨兵内嵌 `setsid nohup` 发车已实测静默失败一次（log 未建+零进程，失败原因被 `>/dev/null 2>&1` 吞掉无法定谳），同工单 operator 直发立起——发车动作放哨兵外，直发并确认 log 头部已落盘后再挂等待哨兵。②哨兵内路径变量先展开实测——`$RUNS/../R1-A` 这类相对算术会解析到错误层（真目录在 `$RUNS/R1-A`），挂哨兵前先手动 echo 展开后的路径并 ls 一次。③退出信号≠产物落盘——pgrep 探到 codex 退出瞬间 mp4/work.log 可能仍在写，退出后固定 sleep ≥20s 再验；判定必须双条件（产物文件在位 + work.log 尾行 `RESULT: …DONE`），单条件必假报（rc=0 真完成被报成 NOT-DONE 的实录）。④pgrep 匹配用守卫脚本路径名（`pgrep -f "codex_astra_persist_driver.sh.*order_X"`）——裸工单短名会被 shell 参数重排漏配；pgrep 对刚 kill 的进程仍回 stale 缓存行，判死前 sleep 2s 复查。
21. **⭐ models.json 的 reasoning 档位字段必须是对象结构**：`supported_reasoning_levels` 放字符串（"low"/"max" 类）→ profile 解析即崩 `invalid type: string, expected struct ReasoningEffortPreset`，codex 拒绝启动——照 glm 条目抄 `[]` + `default_reasoning_level: "default"` 最稳；请求级 effort 由 profile/`-c` 直发服务端，不经目录枚举。

## 切换历史

- 1223v2：**codex_astra_driver.sh effort 接线**（Kai 质询「persistent 是不是没设配置项」引出）——v1 守卫不接 effort，fleet.yaml astra_high/max/persistent 三档实际全跑 profile 静态 xhigh；v2 第 4 参 → `-c model_reasoning_effort` 覆写（HOME 桩五态全绿：非法档 90/max/persistent/旧3参零覆写/high），三拷贝同步。派发链 `guard_override` 语义不变（人读指令）。
- 1223：Kai 拍板本通道为 kmm 批主编排 agent 现役通道（kimi_k32f_max 首次全链编排棒役，发车配方与继承批定式 → orchestration/astra-solo-arm 增补⑱）；冒烟成本实测入册（一句 KX_OK ~200K tok）；AGENTS.kimi.md 适用面边界实测生效。
- kimi 档接入：KIMI provider + 本地 oauth shim 驱 k3.2-flash（四件套与纪律见「Kimi 档接入」节，Pitfall 21=models.json 档位结构坑）；盲评双棒补跨池并行与中性臂名/对账账本律。
- 1222b：Pitfall 18 补 glm 会话 resume 接力器配方（relay_resume.sh：钉模+ZAI+无代理+工件闸顶置，对称 astra 守卫但模型/provider/代理三处不同）；调度判别律已前置（触发词决定通道，工单正文模型字样≠调度依据）。
- 1222：Pitfall 11 扩「同配额在飞棒普查」——冒烟绿真单秒拒 + 零工件=先 pgrep 在飞 codex 棒再判昼夜节律，配额账号级共享，接力器避让即可。
- 1222b：Pitfall 11 补 GLM 池禁多棒并发排批（账号级配额互餓 429）；Pitfall 18 补 GLM 会话 resume 变体配方（astra resume 守卫对 glm 棒三处硬编码全错禁复用；ZAI 直连须 unset 代理）。
- 1218e：提速类工单模板（量化先行/逐项回归门/宁慢勿假 CONFLICT）入实施工单适配；pkill 自匹配第三形态入 Pitfall 12。
- 1218d：operator 等待哨兵四律（Pitfall 20⑥）——嵌套发车静默失败/路径算术错层/退出-落盘窗口期/pgrep stale 缓存，假 NOT-DONE 连环根因链；Pitfall 18 补 resume 余量续作成本实测（≈fresh 的 1/8）。
- 1218c：中断棒 resume 救援链定谳（Pitfall 20 ④）——`turn interrupted` 死因判读 + `codex exec resume` 钉模/provider/无头形态三坑 + 实测盘点续作工单；resume 守卫 `codex_astra_resume_driver.sh` 入 scripts（三拷贝纪律同主守卫）。
- 1218b：守卫热编辑竞态定谳（Pitfall 20）——发车后编辑 codex_astra_persist_driver.sh 撞在飞 bash 重解析，半写入语法错杀 wrapper；codex 孤儿续跑工件不损。改守卫=离线改+原子 mv，发车后脚本冻结；发车通道同步 subprocess 超时同型孤儿（补 ③）。
- 1218：astra 通道代理前置定谳（Pitfall 19）——openai 直连死致首发 86，冒烟实证 7890 可达后守卫内置代理前置，迷你真工单冒烟法入册；两守卫脚本（codex_astra_persist_driver.sh / codex_astra_driver.sh）已带前置。
- 1217：看板 TG 点击调研批（研究型工单）——429 窗内 resume 接力定谳（Pitfall 17/18）：resume 带 `-c model_provider` 覆写可跨 429 窗续用已烧 235K tokens 的会话；fresh 重发在断流后全秒拒。
- 1216晚：**astra persistent 持续档首战**（Notion 多智能体调度架构 P0 批）——`codex debug models` 实证 astra 档位枚举含 persistent（24h 预算持续模式），在 codex_astra_driver.sh 上 sed 派生 `-c model_reasoning_effort="persistent"` 覆写守卫；通道冒烟+发车会话头双确认 `reasoning effort: persistent`，早期判活三重确认（进程活+转录增长+环境勘察起步）75s 完成。配方已固化进「非默认 profile 派生守卫标准配方」节。
- 1216：kais-fleet 批（astra profile 终审档首战）假 86 根修——codex_driver.sh 落 glm 同款（rc=0 不再按日志特征改判 86），三例离线自测过；runtime/skill/scripts 与仓侧三拷贝同步。astra 派生守卫配方（sed --profile final + 显式沙箱/审批双覆写）实战验证：92K tokens 单棒完役 34/34。随后 v2 批守卫转正：`codex_astra_driver.sh` 升正式脚本（双覆写固化），增量批 E2E DRIVER_EXIT_0 首秀验证。

- 2026-12-02晚：升级 0.139.0 → **0.177.4**（npm -g）。profile 六字段（model/provider/approval/sandbox/effort/summaries）全兼容，守卫驱动器 E2E DRIVER_EXIT_0。新版对主 config 的 legacy 键（disable_response_storage/network_access/windows_wsl_setup_acknowledged）报 ignored 告警，已清除。
- 2026-12-02：建链定谳。glm-5.3-flash via `/api/v1` Responses，E2E（文件创建 agent 循环）+ 守卫驱动器双绿。context_window 实配 262144（探针未压上限，长任务按 ~200K 预算）。
- 2026-12-03：EP 产线首战（kais-mind-model EP06 story→视觉两批）实录：①**429 退避接力是常态**——晚间高峰（19-24点）flash 持续拒，接力器 240s 退避×40 轮覆盖至日切后破窗（轮 9 完成交付）；接力器工件闸的产物名**必须先对齐司机实际命名**（工单写 ah_v1_H0.mp4 司机交 ah_v1_H0_hook.mp4 → 闸门假 0 误停，rc=0 零「工件」≠空转）。②**flash 自报模型名是噪声**——「只回复模型名」探针 flash 自报 GPT-5，以 session 头 `model: glm-5.3-flash / provider: ZAI` 为准（身份双确认律的判据修正）。③EP 产线工单适配：纪律真源按集拷贝进 `episodes/<ep>/orders/ref_*.md` 用仓内路径引用（司机读不到 skill 目录）；voice 四律前置进 story 工单首轮（EP05 返工教训）；窗长合同=TTS 实测 timeline 真值禁照抄 story dur。④司机诚实申报形态：工单约束自相矛盾时 codex 按「只改列出点」正确停车申报 RESULT=FAIL（合规非故障，operator 补列漏项后收口）。
- 2026-12-02 实战批（EP06 story/视觉）：429 晚高峰长窗 + 日切破窗节律定谳；接力器工件闸顶置律；自报模型名不可信（会话头为准）。
- 1212 前端实施首战（看板工单3/4）：单棒完役（改码+验收门实测+IMPLEMENT.md）；工单含路线条件分支（预判先行实施+并行独立复核）跑通；operator 复测逮出的全是 operator 侧流程坑（先测后部署/grep 语境误捕），司机实现零缺陷——复测断言自身也要自检。
- 2026-12-15：桌面端安装 + systemd 常驻托管落地（流程与坑已升格至「Linux 桌面端」节；glm profile 桌面可用性待登录实测）。
- 2026-12-15：astra/max 深调批——多模型路由重大修正（子代理继承父 provider，跨端点须独立进程）+ 四档质量保持调度表落地 model-routing.md；headless 沙箱覆写坑升格 Pitfall 13、模型枚举真值法升格 Pitfall 14。
- 模型池拍板（1215 Kai 令）：GLM 位默认 `glm-5.3-flash + max`（glm.config.toml 已改 max，智谱 Responses 口实跑 FLASHMAX_OK 验证过）；**glm-5.3/glm-5.4 出池不用**；**gpt luna 系（gpt-6-luna/gpt-5.6-luna）出池**。账号通道主力=gpt-6.2-sol（日常）/gpt-6.3-astra（架构+终审，review_model 已从退役 gpt-5.5 换 astra）。GLM 档位律：任务提到「能用到glm的地方」即 flash+max，禁再落回 minimal。
- 1215晚：codex 内部角色表落地（roles/ 三角色 + light/final profile + [agents] 注册块追加，read-only 探针双绿；禁改条款 diff 审过）——部署形态与现役池已固化进 `references/model-routing.md`。多交付物工单撞 429 断流时按续作棒模式拆单续派（见快速启动节）。

## 研发 loop 接力器与角色表（1215 落地）

- **接力器** `~/.hermes/scripts/codex_loop.sh <loop.md> [--dry-run]`：五相串行（调研=light/max/只读 → 设计=final/astra-xhigh/可写 → 实现=默认/low → 测试修复=默认/medium → 终审=final/只读失败停机）。loop.md 契约=恰好 5 条 `EXPECTED:<文件名>`（冒号后紧贴文件名，带空格不识别）；工件闸=EXIT=0 且 ls 判在位；升档链重试限 2；429/limit/rejected 日志特征=停机保留现场非零退出，禁降档。
- **角色表** `~/.codex/roles/{glm-scan,oai-scan,oai-check}.toml` + `[agents]` 注册块（config.toml 末尾追加）+ `light.config.toml`（ZAI/flash/max/只读）+ `final.config.toml`（openai/astra/xhigh/只读）。角色文件切不了 provider（继承律）——glm-scan 仅限 ZAI 池父会话 fan-out。
- **假 86 裁语（重要）**：守卫已根修（仅 rc≠0 才按日志特征定罪，rc=0 时日志内合法提及不再改判）——存量日志仍按「rc=86+工件完整=正常收车，勿自动续作覆写好稿」验收；改判逻辑改动后必跑离线三态桩自测（见上方配方节）。验收裁语=工件断言（交付物全在位+自检输出真）；零工件才立 429 接力。与 zcode-driver「rc=0 且工件断言」同律。
