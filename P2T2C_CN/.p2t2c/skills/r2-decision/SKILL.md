---
name: p2t2c-r2-decision
description: 识别未决 R2 语义边界，向人类输出精简 Decision Brief，确认后原位落盘 SOT 并自动绑定单/多文件摘要。
---

# R2 人类决策协议（Decision-First）

仅当变更引入新业务语义、修改外部契约/持久数据语义、或出现现行 SOT 规则冲突时加载。

## 1. 先区分可发现事实与真正决策

- 先运行 `.p2t2c/bin/p2t2c sot impacted` 或读适用 SOT 原文、代码与测试。
- 实现违背明确 SOT 属于 R1 修复，不发起 R2 决策；用户已经完整明确的语义直接落盘 SOT，不重复确认。

## 2. 输出精简 Decision Brief（未决 R2 停线）

无需先填多份模板文件，直接在对话中给出结构化 Decision Brief：
- **影响面**：涉及的现行 `RULE-*` / `INV-*` 与受影响模块。
- **2–3 个互斥选项**：标明推荐项、核心权衡与对兼容/数据/验收的影响。
- **SOT 变更预览**：选中推荐项后准备原位修改的条款摘要（含必要 `DEC-*`）。

未获人类明确选择前，禁止对受影响部分实施代码变更或更新 SOT；可独立推进的已授权工作继续按原路径推进。

## 3. 决策落地闭环

1. 原位更新受影响的一份或多份 SOT，必要时写入精简 `DEC-*`。
2. 运行 `.p2t2c/bin/p2t2c sot sync`。
3. 轻量 R2 用 compact v2，重大 R2 用 standard v1；用一条命令自动绑定所有受影响 SOT 的 SHA-256（绝不手工抄写 digest）：
   ```bash
   .p2t2c/bin/p2t2c bind-truth --proposal SP-YYYYMMDD-name --decision-ref <决策依据> [--truth-ref docs/sot/...] --json
   ```
4. 连续完成受影响实现与必要验收（建议配合 `p2t2c-spec-verify` 执行独立上下文核验）。
