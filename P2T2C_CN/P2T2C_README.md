# P2T2C 核心工作流

P2T2C 表示 Proposal-to-Truth-to-Code。0.19 面向一个人与 AI 又快又好地交付：明确目标 → 确定性定位受影响 SOT → AI 连续实现与按需独立核验 → 最小记录并交付。方法、工具和记录形态由 AI 自主选择；已有明确决定不重复确认。

## 日常工作

小型 SOT（总活跃正文 < 30KB 或单文件 < 15KB）可直接整读适用领域文件；大型 SOT 优先使用派生索引与 `p2t2c sot search|outline|read --compact --with-deps` 精准读取完整条款、同文件 `INV-*` 全局不变量与核心依赖。普通失败在授权内继续修复；只在缺少关键业务决定或具体操作授权时请用户决定。

检查强度与改动影响相称。已有结果仍有效就复用；相关变化或新失败才复测受影响部分。不每步全量回归，不为低影响文字修改补造测试。必要项目检查仍须完成，已知失败和缺失必要验收不能称为完成。

## 记录按需分层（零文档 → 单文件 → 三文件）

- **R0（只读/方案）**：不建流程制品。
- **R1-Direct（零持久化记录）**：单会话、明确、可逆、严格遵循现行 SOT 且无需跨会话交接或独立设计的 R1，直接实现与验证，在提交/PR 或交付说明中引用适用 `RULE-*` 与检查范围，无需新建 SP。
- **compact v2（单文件 SP，正式稳定）**：需要留痕/跨会话的 R1，以及无需独立架构设计的轻量 R2。只保留 `docs/proposals/SP-*.md`，默认以 `work_status: in_progress`（R1）与精简 4 字段完成记录（`Tests`/`Verify`/`Known blockers`/`Summary`；`Dangerous operations` 按需选填）起步，支持多文件 `truth_refs`。
- **standard v1（SP + design.md + tasks.md）**：需要独立架构/迁移设计的复杂 R1 或重大 R2；非必要占位章节（如 `Non-goals`、`Open questions`）可省略，不再强制写 `- None`。

```bash
# 跨会话 R1（compact v2）
.p2t2c/bin/p2t2c create --id SP-20261128-small-fix --shape compact --risk R1 --json

# 轻量 R2（支持单个或多个 --truth-ref）
.p2t2c/bin/p2t2c create --id SP-20261128-rule-change --shape compact --risk R2 \
  --truth-ref docs/sot/billing/BILLING.md --truth-ref docs/sot/product/CHECKOUT.md --json

# 人类确认并落盘 SOT 后：同步清单 + 自动绑定 SHA-256（无需手工抄写 digest）
.p2t2c/bin/p2t2c sot sync
.p2t2c/bin/p2t2c bind-truth --proposal SP-20261128-rule-change --decision-ref user-20261128 --json
```

省略 `--shape` 时保持 `standard` 兼容行为。

## 正常收口只归档一次

R1-Direct 无需归档。有持久化记录时，AI 如实更新完成信息后调用一次 Archive（项目有包装入口时用包装入口）：

```bash
.p2t2c/bin/p2t2c archive --proposal SP-20261128-small-fix --json
```

已有 standard 也可使用 `archive --spec NNN-change --json`。Archive 自带文档检查，不要求先跑 `validate-docs`、`--ready`、全仓校验或 `sot lint`；不重跑项目测试、review、CI 或发行 smoke，不生成额外证据报告。已完成记录支持幂等重试，不因后续 SOT 变化自动重开。

## SOT 架构与原生工具

当前规则只在 `docs/sot/**`（冷历史 `docs/sot/_history/` 与派生索引除外），按四层组织：活跃规则正文（单域定义、原位收敛）、`INV-*` 全局不变量、精确/机器资源（`*_RESOURCES.md` 或 `kind: "exact_resource"`）与冷历史。`docs/sot/manifest.yaml` 为项目拥有的 Truth 绑定文件，首次安装初始化，不纳入静态发行校验。

```bash
.p2t2c/bin/p2t2c sot impacted [路径...] [--staged|--base main] [--with-clauses]
.p2t2c/bin/p2t2c sot drift [路径...] [--staged|--base main]
.p2t2c/bin/p2t2c sot search <关键词>
.p2t2c/bin/p2t2c sot outline docs/sot/...md
.p2t2c/bin/p2t2c sot read RULE-ID [ID2...] --compact [--with-deps [1|2]] [--max-chars 24000]
.p2t2c/bin/p2t2c sot retire RULE-OLD-001 --to docs/sot/_history/<域>/<文件>_HISTORY.md [--replaced-by ID] [--dry-run|--apply]
.p2t2c/bin/p2t2c sot sync [--check] [--index]
.p2t2c/bin/p2t2c sot refresh-manifest [--check]
.p2t2c/bin/p2t2c sot index [--out docs/sot/INDEX.md] [--check]
.p2t2c/bin/p2t2c sot lint [--profile advisory|strict]
```

在 `docs/sot/manifest.yaml` 为业务 SOT 补充可选 `applies_to`（代码 glob，全局规则用 `["**"]`）、`aliases`（检索别名）与 `verify`（推荐验证命令），即可由 `sot impacted` 与 `sot drift` 确定性定位受影响规则与规范漂移。`sot sync` 一次原子完成清单刷新、可选派生索引刷新与核心完整性校验；Harness `PostToolUse` / Git Hook / CI 配方及 4 个按需核心 Skill 见 `.p2t2c/templates/core/TOOL_INTEGRATION.md`。

## 按需维护与升级

新安装生成的 `.p2t2c/project_config.yaml` 为纯核心配置，不再复制旧版 `methodology` 规则；`validate-docs --proposal` 定位当前记录，`--ready` 排查归档受阻，`expand` 与 `recover` 按需用于扩展与中断恢复。

普通升级保留项目拥有的配置、SOT、活动记录和 legacy 字节，不移动项目文档；对项目拥有的 `docs/sot/manifest.yaml`，仅在事务备份保护下同步受管治理条目与冷历史路径并支持字节级回滚。受支持降级在替换工具前拒绝目标运行时无法读取的记录（含已完成 compact、compact R2 与多文件 `truth_refs`）；既有 0.14.x CPK/run 继续原 legacy 流程。
