# P2T2C_AGENTS.md — AI 入口

P2T2C 0.19 服务于一个人与 AI 又快又好地交付：明确目标，确定性定位 SOT，连续推进，独立核验高风险改动，最小记录。当前规则只由 docs/sot/**（冷历史与派生索引除外）定义。

## 开始与继续

- R0 不建流程制品；用户要求的报告或方案仍可交付，不构成实施授权。
- 先定位当前工作。已有 standard、compact 或 legacy 沿用原身份；历史目录里的 CPK 不代表新工作走 legacy。
- 由模型按影响选择记录形态，不让用户选模板：
  - **R1-Direct**：单会话、明确、可逆、严格遵循现行 SOT 且无需跨会话交接或独立设计的 R1，不建流程文件，直接在提交/交付说明中引用适用 `RULE-*` 与检查范围。
  - **compact v2**（单文件 SP）：需要留痕或跨会话的 R1，以及无需独立架构设计的轻量 R2（支持多文件 `truth_refs`）。
  - **standard v1**（SP + design.md + tasks.md）：需要独立架构/迁移设计的复杂 R1 或重大 R2。
- 清晰 R1 和已明确决定的 R2 不重复确认。R2 未决时直接输出精简 Decision Brief（影响面、2–3 互斥选项与推荐、SOT 变更预览）停线确认；决定明确后先原位更新 SOT 并运行 `.p2t2c/bin/p2t2c sot sync`，有记录时用 `.p2t2c/bin/p2t2c bind-truth` 自动绑定单/多文件 SHA-256，再实施。
- 定位并读取 SOT：项目在 `docs/sot/manifest.yaml` 声明 `applies_to` 时，优先用 `.p2t2c/bin/p2t2c sot impacted [<路径>] --with-clauses` 确定性获取受影响 `INV-*`、`RULE-*` 与推荐验证命令；总活跃正文 < 30KB 或命中领域文件 < 15KB 时可直接整读适用文件；大型 SOT 配合派生索引及 `p2t2c sot search|outline|read --compact --with-deps`。改 SOT 坚持单域归属、原位收敛、公共约束归 `INV-*`、精确资源隔离、失效原文提取有效义务后用 `p2t2c sot retire` 无损冷迁至 `docs/sot/_history/`，改后运行 `p2t2c sot sync`。
- 模型选择检索、拆解、实现、调试与检查方法。普通失败在授权内继续修复；检查与改动影响相称并复用有效结果，不为低影响文字修改补造测试。高风险 R1 与全部 R2 建议按 `.p2t2c/skills/spec-verify/SKILL.md` 执行独立上下文 Diff × SOT 核验，并用 `p2t2c sot drift` 检查规范漂移与悬空代码引用。
- 有持久化记录时，compact 在 SP、standard 在 tasks 记录实际结果、检查范围、未验证部分和必要接续；无须为未发生的危险操作填占位字段，无需独立交接文件。

## 停止动作与完成

- 代码违背明确 SOT：按 R1 修复。新业务语义或有效规则冲突：按 R2 解决必要决定。绑定变化：比较影响后处理，不盲刷 digest。
- 停止未授权危险动作、覆盖用户修改或依赖缺失环境的动作；权限拦截由原生工具与项目系统执行。
- 已知失败、未解决 Critical、未完成义务或必要验收失效阻断完成；必要验收缺口写 Known blockers: present。
- 有持久化记录且无阻塞后运行一次 `.p2t2c/bin/p2t2c archive --proposal SP-... --json`（已有 standard 可继续 `archive --spec NNN-name --json`）。项目有包装入口时使用它。无需先依次跑结构、就绪、全仓校验或 `sot lint`；归档复用内部检查，不重跑项目测试。

## 按需入口

- 当前 SP 位于 docs/proposals/；standard 的设计与任务位于 docs/specs/。
- 文档字段、Hooks 接入与按需核心 Skills：P2T2C_README.md、.p2t2c/templates/core/TOOL_INTEGRATION.md、.p2t2c/skills/{sot-authoring,r2-decision,spec-verify,handoff}/SKILL.md。
- 完整治理：docs/sot/governance/P2T2C_GOVERNANCE.md。
- 仅当前工作确有既存 CPK/run 时，使用原 legacy context/status/evidence/verify/close。配置和证据不转换。
- `docs/sot/_history/`、冷归档、原始 legacy 日志和迁移记录只在对应恢复、冲突或审计时读取。
