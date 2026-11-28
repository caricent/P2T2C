# P2T2C_GOVERNANCE — 权威工作流 Truth

Status: Active
Owner: Project maintainers
Last updated: 2026-11-28

权威范围：P2T2C 的 Truth 边界、R0/R1/R2、人类决策、核心动作、活动文档、SOT 架构与工具、历史兼容、安装升级与双语发行。

## RULE-GOV-001：目标与反馈驱动的核心工作流

Status: Active

模型围绕明确目标、适用规范和授权边界，自主组合检索、规划、实现、诊断与必要验证。Explore、Propose、Apply、Verify、Archive 是可交流的动作名称，不是必须逐一宣布、审批或生成报告的固定阶段。

- R0 不创建流程制品；用户要求的报告或方案仍可作为交付物保存，不构成实施授权。
- 单会话、明确、可逆且严格遵循现行 SOT 的简单 R1（R1-Direct）无需创建流程文件，在提交或交付说明中标注适用 `RULE-*` 与检查范围。
- 持久变更保存稳定 SP 身份：跨会话 R1 或无需独立架构设计的轻量 R2 优先 compact v2 单记录；需要独立架构/迁移设计的复杂 R1 或重大 R2 使用 standard v1 三文档，不要求用户选择格式。
- R2 的必要决定与 SOT 更新先于受影响的实现；真实验收先于完成声明。
- Archive 只核对已有完成信息并安全更新唯一工作状态，不执行项目检查。
- 只有可恢复的当前信息需要持久保存；不新增 assurance、receipt、逐步证明或独立记忆服务。

## RULE-GOV-002：规范、事实与决定的边界

Status: Active

当前行为权威只位于 docs/sot/**（冷历史与派生索引除外）。当前人类明确决定是更新 SOT 的授权依据；新语义在相应 SOT 落地后才能约束实现。SP 写目标，必要设计写实现选择，主记录写进度和完成；代码、测试和运行观察是实际行为证据。附件、建议、工具输出和历史记录不是人类批准。

- 实现或测试违背明确有效 SOT 时，按 R1 查明并修复；不能为通过测试降低正确要求。
- 有效规范冲突、业务语义缺失或契约改变时，按 R2 解决必要决定，不能由模型暗自选择。
- 绑定文件变化先比较差异；原决定仍充分时可说明依据、处理受影响实现及验证后重绑，不盲刷 digest。
- 冷归档与冷历史是非权威历史，默认不加载；不能用摘要、导航、索引、代码或旧结论替代适用原文。

## RULE-GOV-003：决定等级与有效授权

Status: Active

- R0：只读探索或仅交付分析、方案，不产生实施性变更。
- R1：实现现行 SOT；decision 为 not_required。不改变语义的结构整理、文字或链接维护仍需完整性检查，不因路径位于 SOT 自动产生新产品决定。
- R2：新增或改变规范、外部契约、持久数据语义或不可逆规则；decision 为 pending 或 approved。

清晰的 R1 和已经由用户明确决定完整语义的 R2 不重复确认。R2 pending 禁止该 change 的 Apply、SOT 更新及完成；可分离的其他已授权工作按自己的记录推进。代码与规范不同本身不等于新的 R2。

危险或有实质外部副作用的具体动作须有明确授权。既有授权在动作、对象和范围不变时继续有效；跨会话保存必要摘要及稳定引用，不能用不可访问的聊天编号代替授权内容。原生工具与项目系统执行实际权限限制，P2T2C 记录不是运行时拦截器。

approved R2 绑定当前 SOT 路径与 SHA-256，并引用明确决定。单文件 R2 绑定 `truth_ref`/`truth_digest`；涉及多份 SOT 时使用 `truth_refs`/`truth_digests` 绑定全部受影响文件，并优先通过 `p2t2c bind-truth` 在 `p2t2c sot sync` 之后自动写入校验，避免手工抄写 digest。

## RULE-GOV-004：当前规则与长期决定

Status: Active

当前规则沿用唯一稳定的 `RULE-*` 身份；跨条款公共硬约束集中在领域入口或文件顶部的 `INV-*` 全局不变量中；长期决定写在所属 SOT 的 `DEC-*` 中，只保留当前选择、适用条件、核心理由与必要被拒方案。可执行业务或运维约束必须写入 `RULE-*`，不得长期埋藏在一次性评测或过程性 `DEC-*` 中。

当前规则必须原位维护，禁止在条款顶/尾部以补丁横幅叠罗汉或并列多代全文；旧理由和已被取代内容迁入冷历史（`docs/sot/_history/`）或 Git 历史，活跃 SOT 不保留 `Status: Superseded` 块；仍有效的版本兼容与例外必须在当前规范可发现。单次操作授权、试跑进度和实际检查结果写在对应工作记录，不自动升级为永久业务规则。不新建活动 ADR。

Rule/DEC/INV ID、引用与 manifest 保持完整；行文偏好不是独立审批门禁。

## RULE-GOV-006：双单语发行根

Status: Active

规则：

- `P2T2C_EN/` 与 `P2T2C_CN/` 是自包含单语发行根。
- 稳定路径、front matter、状态值、脚本和迁移行为一致。
- 冷归档与冷历史原文可以保留其历史语言，不参与当前单语检查。

验证：

- 根 `make check`、parity 与 release smoke。

停线条件：

- 双语稳定契约分叉。

## RULE-GOV-007：安装后的活动工作面

Status: Active

规则：

活动文档只位于：

- `docs/proposals/`
- `docs/specs/`
- `docs/sot/`

`docs/reference/archive/` 与 `docs/sot/_history/` 是冷历史；`.p2t2c/` 保存纯核心 CLI、库、按需核心 Skills、模板与当前迁移清单。0.14.x legacy 兼容引擎与旧迁移工具独立存放于仓库级 `legacy-compat/`，不随新装发行包下发。新工作不使用根 `docs/reference/archive/specs/`、`docs/reference/archive/change_packs/`、`docs/reference/archive/closure/` 或 `docs/reference/archive/adr/`。

验证：

- fresh-install layout smoke。

停线条件：

- 安装覆盖项目拥有的 SP、design、tasks、manifest 或 SOT。

## RULE-GOV-008：根入口

Status: Active

规则：

- `P2T2C_README.md` 是人类入口。
- `P2T2C_AGENTS.md` 是 AI 入口。
- 新安装不创建项目通用根 README、AGENTS 或 Makefile。

验证：

- install smoke。

停线条件：

- 安装覆盖项目根入口。

## RULE-GOV-009：当前 Truth 完整性

Status: Active

规则：

- 活跃 SOT 中 `RULE-*`、`DEC-*` 与 `INV-*` ID 必须全局唯一，原生支持多段稳定编号（如 `RULE-AREA-NNN`、`RULE-AREA-MMM-NNN`）。
- `docs/sot/_history/**`、`history.md`、`*_HISTORY.md` 及显式标注 `# DERIVED / DO NOT EDIT` 的派生索引文件不参与当前 Truth 唯一性校验，默认不读取。
- 活跃 SOT 不得保留悬空 `RULE-*`/`DEC-*` 裸引用（代码块与显式指向冷历史的链接除外），也不得保留 `Status: Superseded` 块。
- `docs/sot/manifest.yaml` 为项目拥有的当前 Truth 绑定文件（首次安装初始化，不纳入静态受管校验；普通升级仅同步受管治理条目而不覆写项目条目），绑定当前 Truth digest、ID 与可选的 `kind: exact_resource` / `invariant_ids`。

验证：

- checker 与 `p2t2c sot refresh-manifest --check` 扫描当前 SOT。

停线条件：

- 当前 Truth 重复、缺失、存在悬空裸引用、残留 Superseded 块或 digest 漂移。

## RULE-GOV-014：模型自治与正确停止

Status: Active

检索顺序、任务拆解、实现方法、调试策略、检查时机、原生委派与按需复核由模型在项目约束内选择。不存在默认固定问卷、每步审批、TDD 剧本、reviewer 角色链或逐项证明。目标是单人与 AI 又快又好地交付；流程开销应与改动相称，不要求为方法选择另写论证或检查报告。

- 普通编译、测试或工具失败允许在授权内继续诊断、修复及受影响复测；已知失败阻断完成，不自动要求新产品决定。
- 继续尝试应有新证据、新假设或条件变化；目标达成后不无因扩大检查。
- 未决业务语义、危险动作缺少授权、用户改动可能被覆盖、缺少必要环境时停止受影响动作并写清下一步；保留可独立推进的已授权工作。
- 写并行须有清楚的非重叠归属和单一交付负责人；局部通过不替代合并后的必要验证。
- 项目自身必要方法与工程门禁继续有效，模型不能自行豁免；旧 legacy 的固定要求不因新核心改变。

## RULE-GOV-015：0.14.x Legacy 独立归档与安全拦截

Status: Active

规则：

自 0.20.0 起，0.14.x legacy 引擎（CPK v3、event v1、receipt v1/v2、context/status/evidence/verify/close、`defaults.yaml`、旧 prompts/skills/schemas/templates）及历史预 0.20 迁移文档已彻底迁出主发行包，保存在仓库级 `legacy-compat/` 归档与独立升级器 `legacy-compat/bin/p2t2c_legacy_upgrade.sh` 中。

主发行包不包含任何 0.14.x legacy 执行器；新核心工作不得创建 legacy 制品。主升级器 `p2t2c_upgrade.sh` 在检测到目标项目仍含活动或未迁移的 0.13/0.14.x 工件（`.p2t2c/runs/*`、`docs/change_packs/CPK-*.md`、`docs/closure/CR-*.md`、`specs/*/spec.md|work.md`、`docs/adr/ADR-*.md`、`docs/submit_proposals/SP-*.md`）时必须零写入拦截，并指引使用 `legacy-compat/bin/p2t2c_legacy_upgrade.sh` 完成收口与文档归档后再升级。

验证：

- 主升级器对含活动 legacy 工件的 0.14.x 项目返回非零拦截且零写入。
- `legacy-compat/bin/p2t2c_legacy_upgrade.sh` 可独立校验 legacy CPK/CR、执行 `docs-migrate` 往返并将已收口迁移项目安全升级至 0.20.0。

停线条件：

- 主发行包重新混入 0.14.x legacy 执行器或未拦截含活动 legacy 工件的直接升级。
- core Archive 调用任何 legacy 校验或收口流程。

## RULE-GOV-016：最小活动记录与兼容

Status: Active

| 场景 | 活动制品 |
|---|---|
| R0（只读探索 / 分析方案） | 无强制流程制品 |
| R1-Direct（单会话、明确、可逆、严格遵循现行 SOT 且无需跨会话交接或独立设计） | 无强制流程制品（在提交/交付说明引用适用 `RULE-*` 与检查） |
| 需要留痕/跨会话的 R1，或无需独立架构设计的轻量 R2 | 一份 compact proposal v2（支持单/多文件 `truth_refs`） |
| 需要独立架构/迁移设计的复杂 R1 或重大 R2 | standard proposal v1 + design v1 + tasks v1 |

模型按影响与持久化需要自主判断分层，不以行数、文件数或预计耗时评分，也不询问用户是否选择模板。

SP 路径为 `docs/proposals/SP-YYYYMMDD-short-title.md`。standard 的 `docs/specs/<NNN-short-title>/` 恰好含 `design.md` 与 `tasks.md`；既有 standard 不压缩，completed 原地保留。standard 的非核心占位章节（如 `Non-goals`、`Interfaces and data flow`、`Data or migration design`、`Risks and trade-offs`、`Open questions`）可按需省略，无需填 `- None`。compact 不建占位 specs，其 proposal `schema_version` 为 2、`shape` 为 `compact`、`work_status` 保存唯一工作状态、`specs_ref` 为 `none`；R1 compact 初始 `work_status` 为 `in_progress`、R2 compact 未决时为 `planned`；R1 的 `truth_ref`/`truth_digest` 为 `none`，R2 绑定受影响的现行 SOT 文件。

compact 的正文可用段落、清单或现有项目表格；除稳定 front matter 和 Completion 外不设固定章法。受控 Tasks 章节可选；使用时校验 checkbox 与延期引用，不将代码示例中的 checkbox 当任务。

自 0.20.0 起不再提供 `p2t2c expand` 跨格式事务切换：因 compact v2 已同时支持 R1 与轻量 R2，若工作演进为需要独立架构/迁移设计的重大变更，可在原 compact SP 补充设计要点或通过 `p2t2c create --shape standard` 新建 standard SP。不反向压缩、不转换 legacy、不重开 completed。

## RULE-GOV-017：按需上下文与接续

Status: Active

入口提供版本、工作身份、权威位置和必要边界；模型按 SOT 规模与路径映射自适应读取：项目在 `docs/sot/manifest.yaml` 声明 `applies_to` 时，优先通过 `p2t2c sot impacted [<paths...>] --with-clauses` 确定性拉出受影响 `INV-*`、`RULE-*` 与推荐验证命令；总活跃正文 < 30KB 或命中领域文件 < 15KB 时可直接整读适用原文（兼顾缓存复用与完整性）；规模增大后通过派生索引及原生工具 `p2t2c sot search|outline|read --compact --with-deps`（支持别名与中文 2-gram 降级检索及字符预算保护）精准取条款与依赖。无编号的 SOT 仍读取适用章节；边界不清或冲突时扩大阅读。不存在每步全读入口、整份 `manifest.yaml` 或整份超大文件的默认要求。

原生工具 `p2t2c sot` 直接按标准 Markdown 标题解析条款，无需特殊注释标记；修改 SOT 后使用 `p2t2c sot sync` 一次完成 manifest 刷新、可选派生索引刷新与核心完整性校验（可由 Harness/Git Hook 自动触发）。manifest、索引和摘要仅定位，不成为另一份手工维护的业务规则。

有效内容可复用；目标、分支、相关 SOT、依赖或工作区变化时刷新受影响部分。有持久化记录时，compact 在 SP、standard 在 tasks 按需保存下一步、待决/阻塞、分支与代码状态、未同步内容和证据/环境限制；无接续需要不写占位交接段。优先使用原生会话能力，不新增独立状态服务。记录存在不代表代码和本机证据已同步，不隐式提交或推送；必要验证环境不可用时如实阻塞完成。

## RULE-GOV-018：真实验收与工程职责

Status: Active

项目定义必要测试、CI、设备验收和发布要求；模型按改动影响选择充分的检查，不默认每步全量回归。低影响、可逆的文字修改不为流程补造测试。已有结果仍适用时复用，相关变化或新失败才触发受影响复测。可观察结果须清楚，表达可用短段落、清单或项目已有记录，不强制六列验收表。复用结果前核对相关代码、依赖、配置、环境和原件仍有效；不确定则重新验证或明确未验证。零测试匹配不能称为通过。

完成记录说明实际方法、范围、被检查状态和来源；不复制大量日志、不强制制造提交。未运行、不适用和证据失效写正文；不向 v1 的 Tests 枚举强加新值。必要验收未完成或证据失效必须同步 Known blockers: present；standard 还保留相应未完成项，不能临近收尾自行缩小范围。

Verify 与独立复核按影响选择；对高风险 R1（安全、权限、资金、迁移、核心状态机）与全部 R2，推荐按 `.p2t2c/skills/spec-verify/SKILL.md` 启动隔离上下文只读核验（仅输入 `p2t2c sot impacted --with-clauses`、`git diff` 与实际测试输出，配合 `p2t2c sot drift` 检查规范漂移与悬空代码引用）。Verify 未运行不自动阻断，已知 failed test 或未解决 Critical 必须如实记录并阻断完成。字段声明和 Archive 不独立证明产品正确；项目检查及行为评测负责发现缺失或错误声明。

Archive 不运行测试、review、CI 或 release smoke。P2T2C 发行测试只在本框架发布验证中显式运行，不追加到普通消费项目任务。

## RULE-GOV-019：Completion 与安全 Archive

Status: Active

compact 与 standard 共用 `Tests`、`Verify`、`Known blockers`、`Summary` 四个必填完成字段；`Dangerous operations` 与 `Authorization ref` 仅在实际涉及危险操作或已有记录保留时填写（缺省等同 `none`，填报时仍按 v1 枚举与授权引用校验）。Archive 仅在下列声明条件满足时完成：

- SP status approved，decision 非 pending；standard design ready。
- 唯一执行状态为 in_progress；无受控未完成任务，延期有明确决定引用。
- Tests 非 failed，Verify 非 critical，Known blockers 为 none。
- Dangerous operations（若填报）非 pending；approved 时有有效授权引用字段。
- Summary 不再 pending；活动 R2 的所有绑定 SOT（`truth_ref` 及多文件 `truth_refs`）与 manifest 及磁盘字节当前一致。

archive --spec 的旧接口与 JSON 语义保持；archive --proposal 定位真实主记录，compact 不虚构 tasks/design 路径。仅安全更新 compact 的 work_status 或 standard tasks 的 status。已完成记录支持幂等，不因后续 SOT 变化重绑或重开。

完成字段由模型维护，不要求用户填表。正常收口调用一次 Archive 即复用其文档检查，不依次追加结构、就绪、全仓校验或 `sot lint`；这些能力只在诊断、维护或明确项目要求时使用。结构 valid 不等于可归档；定向与全量在相同校验模式下使用相同规则。核心只检查显式声明和引用，不推断所有自然语言义务。归档不生成 receipt、sidecar 或 CR，不执行项目命令；写入前后校验、并发修改保护、中断恢复均必须有效。项目自身清理在核心成功后单独报告。

## RULE-GOV-020：显式文档迁移（`legacy-compat/`）

Status: Active

规则：

普通 upgrade 不移动项目拥有文档。历史 0.13/0.14.x 布局迁移工具已迁入仓库级 `legacy-compat/`，仅通过显式命令触发：

```text
bash legacy-compat/bin/p2t2c_legacy_upgrade.sh --migrate-docs --target <project> --dry-run
bash legacy-compat/bin/p2t2c_legacy_upgrade.sh --migrate-docs --target <project> --apply
bash legacy-compat/bin/p2t2c_legacy_upgrade.sh --migrate-docs --target <project> --rollback <report>
```

迁移逐叶移动 SP、ADR、CPK、CR/evidence 与旧 specs；归档原文保持 byte-exact。ADR 必须先有人类提供 old ADR 到 SOT DEC anchor 的显式映射；迁移器不得自动解释决策。

活动 legacy run、未闭 CPK、路径碰撞、未知引用、symlink/hardlink 或失效 DEC 映射均阻断。事务使用项目级锁、journal、备份和 after-image 校验；rollback 遇并发修改时零写入拒绝。

验证：

- dry-run 零写。
- apply/rollback byte-exact。
- 失败注入与并发 fixture。
- 迁移后冷归档不参与当前 checker。

停线条件：

- upgrade 自动搬迁文档。
- 归档原文被重写。
- 目标运行时不支持当前布局时，未先恢复兼容布局就执行模板 rollback。

## RULE-GOV-024：SOT 架构与内容治理

Status: Active

SOT 保存当前有效、约束未来实现或验收的规则，按四层结构组织：

1. **活跃规则正文（`docs/sot/<domain>/*.md`）**：每项业务语义仅在一个权威主域定义一次，其他域引用完整 ID 并只写自身职责，禁止跨域镜像复述。
2. **全局不变量（`INV-*`）**：跨规则公共硬约束集中在领域入口或文件顶部的 `INV-*` 块，域内规则默认继承，不再逐条复述通用守卫样板。
3. **精确/机器资源（`*_RESOURCES.md` 或 `manifest.yaml` 标记 `kind: exact_resource`）**：大体积字典、Token 表、资产表或冻结 Prompt 与散文正文物理隔离，默认不进入搜索与正文体积预算。
4. **冷历史（`docs/sot/_history/<domain>/*_HISTORY.md`）**：存放已失效规则、旧方案背景与历史迁移记录，与活跃目录物理隔离。

演进规则在现行条款原地收敛，仍有效的历史版本兼容用紧凑表格或单句保留。活跃 SOT 禁止写入：叠罗汉修订横幅（如 `Amendment:`、`> NNN后继`）、`Status: Superseded` / `Partially superseded`、一次性实验/试跑流水账、临时工具调用 ID、单次执行日志或完整测试断言脚本；`manifest.yaml` 的 `topics` 只保留短定位词。

结构整理与冷迁属于 R1，不得暗改业务语义或静默丢失有效例外。冷迁或合并旧 ID 须遵循无损三步闭环：先提取仍生效约束写入目标现行 `RULE-*`，清理外部活跃裸引用，再使用 `p2t2c sot retire <ID> --to docs/sot/_history/<domain>/<FILE>_HISTORY.md --apply`（或等价人工操作）将原文逐字保全至冷历史并同步 `p2t2c sot sync`。`docs/sot/manifest.yaml` 可为每份 SOT 声明可选 `applies_to`、`aliases` 与 `verify` 字段以支持自动影响面定位与漂移检查。

基础结构完整性（`RULE-GOV-009`）始终生效；单文件散文体积预算（默认建议 25,000 字符）、叠罗汉/噪声拦截与派生索引新鲜度校验通过可选 `.p2t2c/sot_policy.yaml` 按项目规模在 `advisory` / `strict` 间配置，由 `p2t2c sot lint` 或项目 CI 按需执行，不绑入日常 `archive`，全库清理不是普通交付的前置条件。

## RULE-GOV-025：文档操作与恢复

Status: Active

`create` 生成所选格式的机械外壳，省略形态参数时保持 standard 兼容行为；模型可为跟踪型 R1 或轻量 R2 显式传入 `--shape compact`，并可传入多个 `--truth-ref`。R2 初始 `pending`；人类决定落盘 SOT 并执行 `p2t2c sot sync` 后，可用 `p2t2c bind-truth` 事务性绑定单/多文件 SHA-256 并推进活动态。`p2t2c expand` 与 legacy 子命令已在 0.20.0 下线并返回明确的退场提示（exit 4）。结构校验只读；可选就绪诊断与 Archive 共用门禁，不形成额外必经步骤。未知声明版本明确报错。

创建、绑定和 compact 归档使用目标身份、路径及前后内容绑定的事务，保留用户并发修改；既有历史 `expand` journal 仍保持只读兼容以支持升级。中断可恢复、重试不重复分配工作或覆盖已有文件。恢复、迁移和降级不能交错破坏共享布局。普通记录问题不扩大为无关工作的全仓前置检查。

## RULE-GOV-026：升级、降级与发布证据

Status: Active

主发行包收敛至 30 个受管纯核心文件（`.p2t2c/bin/p2t2c` 单一零依赖 Perl CLI、`Documents.pm`、`SOT.pm`、4 个按需核心 Skills 与最小模板集）。compact v2 为正式稳定格式，适用于跟踪型 R1 与轻量 R2；简单单会话 R1 适用 R1-Direct 零文档路径。新安装默认初始化纯核心 `.p2t2c/project_config.yaml` 与 `docs/sot/manifest.yaml`。发行验证聚焦本次变更的功能、内容保护、兼容及声明支持的项目接入；已有有效证据可复用。

0.15–0.19 纯核心项目升级至 0.20.0 时，不改项目拥有的配置、SOT、活动记录与已有冷归档，通过 `0.19.0-to-0.20.0.md` 事务性清理未改动的已退役受管文件并支持字节级回滚；对项目拥有的 `docs/sot/manifest.yaml`，仅在事务备份保护下同步受管治理条目与冷历史路径。含活动 0.13/0.14.x legacy 工件的项目经 `legacy-compat/` 完成收口归档后再升级。回退到仍支持当前布局的运行时（如 standard v1 回到 0.15）不要求先撤销同布局迁移；未完成迁移仍必须先恢复。受支持的降级入口在替换运行时前检查目标支持的记录格式及未完成事务；任何目标不支持的记录（包括已完成 compact、compact R2 或多文件 `truth_refs`）均拒绝降级并列出路径，不自动转换。安装失败回滚仅恢复本次安装创建的状态，保留用户新增内容。

## DEC-GOV-013：方法技能不具有 Truth 权威

Status: Active foundation
Date: 2026-07-10

决定：

P2T2C 自身 Truth 保持最高方法治理权威；项目方法技能只能辅助执行，不能覆盖 SOT。完整背景与后果保存在 [P2T2C_GOVERNANCE_HISTORY.md](../_history/governance/P2T2C_GOVERNANCE_HISTORY.md#DEC-013)。

## DEC-GOV-017：采用动作式核心与三域文档治理

Status: Active
Date: 2026-08-31
Supersedes: assurance-based 0.15 preview

决定：

P2T2C 新工作采用 Explore、Propose、Apply、可选 Verify、Archive；活动文档收敛为 proposals、specs、sot。代码质量交回项目工程体系，P2T2C 只治理 Truth、人类决策、已知阻断与文档安全。被取代的 0.14/0.14.1 与撤回候选记录见 [P2T2C_GOVERNANCE_HISTORY.md](../_history/governance/P2T2C_GOVERNANCE_HISTORY.md#DEC-014)。

## DEC-GOV-020：按目标自治与紧凑记录的受控试用

Status: Active
Date: 2026-11-09
Supersedes: DEC-GOV-017 for new core work where stated

决定：按用户启动 0.16 实施及随后明确的“一个人跟 AI 稳定快速推进”“不要因流程降低效率”要求，以目标、真实结果、必要决定和最小接续为核心。方法由模型自主选择，简单 R1 在接入支持时优先单记录；standard v1 与 legacy 兼容保留。正常收口不叠加重复校验，不强制长期对照试点；按影响完成必要检查，保护用户内容，如实限定未验证范围。工具内部保护不转化为日常审批步骤。

## DEC-GOV-021：SOT 四层架构、原生零标记工具链与分级防熵增治理

Status: Active
Date: 2026-11-28

决定：在保持 `DEC-GOV-020` 轻量高效核心的前提下，补齐 SOT 随长期迭代演进的架构与工具能力：
1. 确立活跃正文 / `INV-*` 全局不变量 / 精确资源 / `docs/sot/_history/` 冷历史四层拓扑，以及无损冷迁义务保全协议；清理活跃治理中已取代的旧 DEC。
2. 提供零外部依赖的纯 Perl `p2t2c sot` 工具链（`search/outline/read/refresh-manifest/index/lint`），直接按标准 Markdown 标题解析条款，免除手工 HTML 边界标记维护税，并允许大项目以自动派生索引解耦 `manifest.yaml` 启动开销。
3. 门禁按风险分层：ID 唯一性（含多段编号）、活跃悬空引用与禁止 `Status: Superseded` 默认生效；单文件散文预算、反叠罗汉与临时噪声检测通过可选 `.p2t2c/sot_policy.yaml` 默认 `advisory`、大项目按需切 `strict`，且不捆绑进日常 `archive`。
4. 将 `docs/sot/manifest.yaml` 转为首次安装初始化的项目拥有契约文件，将 `P2T2C_GOVERNANCE_HISTORY.md` 归位 `docs/sot/_history/governance/`，消除消费项目更新业务 SOT 时的受管校验冲突。

## DEC-GOV-022：0.18 减负消冲突、四级记录分层与 SOT 单步同步

Status: Active
Date: 2026-11-28

决定：顺应前沿大模型长上下文、缓存复用与原生会话能力，消除日常流程仪式税与配置分裂：
1. **消除新装配置分裂**：新项目 `.p2t2c/project_config.yaml` 收敛为纯核心配置，不再复制旧版 `p2t2c-adaptive-v2` `methodology` 段；`Checker.pm` 仅在存在实际 legacy 制品时才发出 legacy 提示，同时完整保留 `.p2t2c/defaults.yaml` 对 0.14.x 升级项目的兼容。
2. **确立 R1-Direct 与稳定 compact R1/R2**：明确可逆的单会话 R1 无需建流程文件；将 compact v2 转正并开放支持轻量 R2、默认 `in_progress` 起步与 4 字段精简完成记录（`Dangerous operations` 按需选填）；standard v1 非核心占位章节不再强制写 `- None`。
3. **多文件 R2 绑定与自动化命令**：支持可选多文件 `truth_refs`/`truth_digests` 完整校验，新增 `p2t2c bind-truth` 事务性绑定当前 SOT 摘要，消除手工抄写 SHA-256。
4. **SOT 效率补全**：确立中小 SOT 直读与大型 SOT 切片并行的自适应策略，新增 `p2t2c sot sync` 单步同步校验与 `p2t2c sot read --with-deps` 预算内一跳依赖展开。

## DEC-GOV-023：0.19 代码影响面映射、漂移检测、冷迁助手与独立上下文核验

Status: Active
Date: 2026-11-28

决定：在保持 0.18 极简过程开销的基础上，补强决定大模型交付质量的契约定位与真验收能力：
1. **代码 ↔ SOT 确定性映射**：在 `docs/sot/manifest.yaml` 支持可选 `applies_to`、`aliases` 与 `verify` 字段，提供 `p2t2c sot impacted`（支持路径、`--staged`、`--base`、`--with-clauses`）与 `p2t2c sot drift`（审视未同步 SOT 域并拦截变更代码中的悬空规范引用），消灭因猜词漏读 `INV-*` 与规范漂移。
2. **检索与冷迁实用化**：升级 `p2t2c sot search` 支持 `aliases` 权重与中文 2-gram 模糊降级；提供 `p2t2c sot retire` 半自动化执行 `RULE-GOV-024` 无损冷迁闭环。
3. **独立上下文核验与现代 Skills / Hooks**：新增 `sot-authoring`、`r2-decision`、`spec-verify`、`handoff` 四个按需核心 Skill，并在 `TOOL_INTEGRATION.md` 提供 Harness `PostToolUse`、Git Hook 与 CI 确定性接入模板；升级 SOT 模板与 6 场景行为评测观察表。

## DEC-GOV-024：0.20 彻底拆分 Legacy 0.14.x、主发行包收敛至 30 文件并下线 `expand`

Status: Active
Date: 2026-11-28

决定：彻底剥离历史包袱，将 P2T2C 收敛为面向大模型时代的精简纯净主发行包：
1. **彻底拆分 Legacy 0.14.x 至 `legacy-compat/`**：将 34 个 0.14.x legacy 文件（约 4,400 行引擎、defaults、prompts、skills、schemas、templates）、`docs-migrate`、22 份预 0.20 历史迁移文档及旧归档记录迁出 `P2T2C_{EN,CN}/`，保存在仓库级 `legacy-compat/` 并提供独立 `legacy-compat/bin/p2t2c_legacy_upgrade.sh`（支持 `--check`、`--close`、`--migrate-docs`、`--upgrade-to`）；行为评测迁至仓库级 `evals/`。主升级器自动拦截仍含未收口/未迁移 legacy 工件的老项目，避免误覆写。
2. **主发行包受管文件收敛至 30 个（112 → 30，-73%）**：将 `p2t2c` 统一为单一零依赖可执行 Perl CLI（覆盖 `create`、`bind-truth`、`archive`、`validate-docs`、`recover`、`compatibility`、`sot`、`check`、`runtime-guard`），`P2T2C::Documents` 自包含安全文件系统、事务引擎与纯核心完整性检查，保留 `check_p2t2c.sh` 轻量兼容入口。
3. **正式下线 `p2t2c expand` 事务引擎**：`expand` 最初用于弥补 0.16 试用期 compact 不支持 R2 的限制；自 0.18 起 compact v2 已原生支持 R1 与轻量 R2（含多文件 `truth_refs` 与 `bind-truth`），无需再要求模型准备三文件目录做格式迁移事务。重大架构工作直接使用 `p2t2c create --shape standard`，调用 `expand` 返回明确退场提示（exit 4），历史 `expand` journal 保持只读兼容。
