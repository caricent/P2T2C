# {规范主题}

Status: Active
Owner: {维护角色}

## 权威范围

{定义本文件主归属的业务语义、适用对象及相邻领域的具体权威引用（只引用完整 ID，不复制长段规则）。}

## INV-{AREA}：领域全局不变量

{跨条款共享的硬约束（如安全、隐私、fail-closed、数据源权威）；域内规则默认继承，不再逐条复述。无独立不变量则省略。}

## RULE-{AREA}-001：规则名称

范围：{模块、版本或触发条件；标题已明确时可省略}

- {先规则后解释：明确主体在什么条件下必须/禁止/应该产生什么可观察结果，保留必要边界、例外与失败处理。}
- {多版本兼容或状态映射优先使用紧凑表格，原位更新，不叠罗汉追加修订横幅。}

| 版本 / 状态 | 兼容或行为边界 |
|---|---|
| 当前 | {现行权威行为} |
| 历史兼容（如有） | {仍生效的最小兼容边界} |

- **关键反例（Counter-example）**：{明确指出什么输入/状态必须拒绝、回滚或走降级路径，防大模型漏边界。}
- **验收锚点**：{可验证不变量、对应测试文件/命令或契约断言路径。}

## DEC-{AREA}-001：必要的长期决定

Date: YYYY-MM-DD

决定：{当前选择、适用边界、核心理由及必要被拒方案。可执行业务/运维约束必须写入 `RULE-*`，不埋在一次性评测或过程 DEC 中。}

---

架构与写作要点：
- **单域单点**：一项语义只在一个主域定义，其他域引用完整 ID。
- **代码影响面绑定**：在 `docs/sot/manifest.yaml` 对应条目按需维护 `applies_to`（代码路径 glob，全局规则用 `["**"]`）、`aliases`（业务/中文检索别名）与 `verify`（推荐验证命令），供 `p2t2c sot impacted` / `drift` / `search` 使用。
- **原位收敛与无损冷迁**：演进原地更新；失效条款提取有效义务后用 `p2t2c sot retire <ID> --to docs/sot/_history/<domain>/<FILE>_HISTORY.md --apply` 冷迁，活跃正文不留 `Status: Superseded`、`Partially superseded` 或叠罗汉补丁横幅。
- **物理分层**：大体积字典/Token/Prompt 精确资源拆至 `*_RESOURCES.md`（在 `manifest.yaml` 标 `kind: "exact_resource"`）；单个活跃散文正文建议控制在 25,000 字符以内，超限时按子主题拆分。
- **禁入项**：一次性试跑/费用流水、临时工具调用 ID、单次执行日志、完整测试脚本断言清单不进入活跃 SOT。

## 可选 SOT 防熵增策略（`.p2t2c/sot_policy.yaml`）

大型 SOT（如活跃正文 ≥ 15 份或 ≥ 100KB）可创建 `.p2t2c/sot_policy.yaml` 将 `p2t2c sot lint` 切换为 `strict` 并接入 CI（缺失时默认 `advisory`）：

```yaml
schema_version: 1
sot_policy:
  mode: advisory # off | advisory | strict
  active_prose_char_budget: 25000
  budget_exempt_paths: []
  forbid_partially_superseded: true
  forbid_stacked_amendments: true
  forbid_temp_noise_patterns:
    - "call_[0-9a-f]{10,}"
  derived_index_path: "none" # 启用派生索引时设为 "docs/sot/INDEX.md"
  custom_forbidden_terms: []
```
