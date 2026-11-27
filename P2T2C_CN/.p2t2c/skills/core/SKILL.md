---
name: p2t2c-core
description: 在明确目标、规范和授权内推进当前 core 工作；精准读写 SOT、按需选择记录形态，完成必要检查并安全归档。
---

# P2T2C Core

- 依据 P2T2C_AGENTS.md 与适用 SOT 自主选择工作方法，不强制完整方法链。
- 读 SOT 优先用项目派生索引及 `p2t2c sot search|outline|read --compact`；改 SOT 守单域归属、原位收敛、`INV-*` 承接公共约束、失效原文提取有效义务后迁入 `docs/sot/_history/`，并同步 `p2t2c sot refresh-manifest`。
- 接入支持时由模型优先为简单 R1 选择 compact v2；其他工作沿用 standard，不让用户选模板。
- 保留已有 SP 身份和格式；复杂度增加时只扩展活动 compact。
- 未决 R2 不实施；明确决定先落实 SOT。实现偏差按 R1 修复，普通失败继续授权内诊断。
- 真实检查与必要接续写主记录；缺失必要验收写 Known blockers: present。
- 按影响完成必要检查，复用仍有效结果；无阻塞后归档一次。不要叠加结构、就绪、全仓校验或 `sot lint`，项目有包装入口则使用它；Archive 不重跑项目检查。
- legacy 只按当前具体工作识别；不转换原配置与证据，不默认加载 `docs/sot/_history/` 或冷归档。
