---
name: p2t2c-core
description: 在明确目标、规范和授权内推进当前 core 工作；按规模精准读写 SOT、按需选择零文档/compact/standard 形态，完成必要检查并安全收口。
---

# P2T2C Core

- 依据 P2T2C_AGENTS.md 与适用 SOT 自主选择工作方法，不强制完整方法链。
- 优先用 `p2t2c sot impacted [<路径>] --with-clauses` 确定性定位受影响 `INV-*`/`RULE-*` 与推荐验证命令；小型 SOT（总活跃正文 < 30KB 或单文件 < 15KB）可直接整读；大型 SOT 用派生索引与 `p2t2c sot search|outline|read --compact --with-deps`。改 SOT 守单域归属、原位收敛、`INV-*` 承接公共约束、失效条款用 `p2t2c sot retire` 无损冷迁，改后运行 `p2t2c sot sync`。
- 单会话、明确、可逆的简单 R1（R1-Direct）无需建 SP，在提交/交付说明中引用适用 `RULE-*` 与检查范围；跨会话 R1 或轻 R2 优先单文件 compact v2；需独立架构/迁移设计的用 standard v1，不让用户选模板。
- 未决 R2 按 `p2t2c-r2-decision` 输出 Decision Brief 停线确认；决定明确后先落盘 SOT、跑 `p2t2c sot sync`，有记录时用 `p2t2c bind-truth` 自动绑定单/多文件 SHA-256，再实施。
- 高风险 R1 与全部 R2 按 `p2t2c-spec-verify` 执行隔离上下文 Diff × SOT 核验并配合 `p2t2c sot drift`；确需跨会话中断时按 `p2t2c-handoff` 在主记录写最小接续。
- 保留已有 SP 身份和格式；真实检查与必要接续写主记录；缺失必要验收写 Known blockers: present。
- 按影响完成必要检查，复用仍有效结果；有持久化记录时无阻塞后归档一次，不叠加结构、就绪、全仓校验或 `sot lint`；Archive 不重跑项目检查。
- legacy 只按当前具体工作识别；不转换原配置与证据，不默认加载 `docs/sot/_history/` 或冷归档。
