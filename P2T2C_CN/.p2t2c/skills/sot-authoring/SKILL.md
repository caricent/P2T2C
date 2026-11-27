---
name: p2t2c-sot-authoring
description: 按四层架构原位维护 SOT、提炼 INV-* 全局不变量、配置 applies_to/aliases/verify 绑定、执行无损冷迁并同步清单。
---

# SOT 编写与防熵增维护

仅在新增、修订或重构 `docs/sot/**` 时按需加载。

## 原则

1. **单域单点**：每项业务规则只在权威主域定义一次，其他域引用完整 ID 并只写自身职责，禁止复制长段规范。
2. **公共守卫上提 `INV-*`**：跨条款硬约束（安全、隐私、fail-closed、数据权威）集中到文件顶部 `INV-*`，子规则默认继承。
3. **可执行验收锚点**：每条 `RULE-*` 尽量写清 **不变量 + 关键反例（Counter-example）+ 验证锚点**（测试路径或契约命令），替代模糊散文。
4. **原位收敛与物理分层**：演进原地更新，禁叠补丁横幅与 `Status: Superseded`；大体积字典/Token/Prompt 拆入 `*_RESOURCES.md`（`kind: "exact_resource"`）。
5. **代码影响面绑定**：在 `docs/sot/manifest.yaml` 为业务域补充可选 `applies_to`（glob 路径，全局规则可用 `["**"]`）、`aliases`（中文/业务同义词）与 `verify`（关联验收命令），支撑 `p2t2c sot impacted` 与 `drift`。

## 变更闭环

- 无损冷迁旧条款：先将仍有效约束提取至目标现行 `RULE-*`，确认活跃区裸引用已清理后，先预览再执行：
  ```bash
  .p2t2c/bin/p2t2c sot retire RULE-OLD-001 --to docs/sot/_history/<domain>/<FILE>_HISTORY.md --replaced-by RULE-NEW-001 --dry-run
  .p2t2c/bin/p2t2c sot retire RULE-OLD-001 --to docs/sot/_history/<domain>/<FILE>_HISTORY.md --replaced-by RULE-NEW-001 --apply
  ```
- 普通 SOT 编辑后运行一次 `.p2t2c/bin/p2t2c sot sync`，一次性刷新 manifest、派生索引（如启用）并完成核心完整性校验。
