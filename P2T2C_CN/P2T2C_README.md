# P2T2C 核心工作流

P2T2C 表示 Proposal-to-Truth-to-Code。0.17 面向一个人与 AI 又快又好地交付：明确目标 → 精准读取适用 SOT → AI 连续实现与必要检查 → 简短记录并交付。方法、工具和记录由 AI 选择；已有明确决定不重复确认。

## 日常工作

按目标读取完整适用条款、同文件 `INV-*` 全局不变量、例外和依赖，不默认整读入口、整份 `manifest.yaml` 或整份大文件。普通失败在授权内继续修复；只在缺少关键业务决定或具体操作授权时请用户决定。缺少必要环境则说明缺口，保留接续信息。

检查强度与改动影响相称。已有结果仍有效就复用；相关变化或新失败才复测受影响部分。不每步全量回归，不为低影响文字修改补造测试。必要项目检查仍须完成，已知失败和缺失必要验收不能称为完成。

## 记录由 AI 维护

- 简单明确的 R1，在工具和项目接入支持时优先 compact v2，只保留 docs/proposals/SP-*.md。正文写清目标、实际结果与剩余问题，不要求任务清单或统一验收表。
- 需要独立重要设计的 R1 和所有 R2，继续 standard v1：SP + docs/specs/<NNN-change>/{design.md,tasks.md}。未支持 compact 的项目也沿用 standard。
- R0 不建流程制品。已有 standard 与 legacy 保持身份和格式，活动 compact 可在确有需要时原地扩展。

AI 可用 create 生成机械字段。下面是简单工作的一种用法，不需要用户选模板；省略 --shape 时保留 standard 兼容行为。

```bash
.p2t2c/bin/p2t2c create --id SP-20261128-small-fix --shape compact --risk R1 --json
```

R2 选择 standard 并提供 --truth-ref；初始 pending。已有完整有效决定就记录它，先更新相关 SOT，再实施，不重复申请批准。

## 正常收口只归档一次

AI 如实维护完成记录后，使用项目已有的归档包装入口；没有包装时使用核心命令：

```bash
.p2t2c/bin/p2t2c archive --proposal SP-20261128-small-fix --json
```

已有 standard 也可使用 archive --spec NNN-change --json，二者选一。Archive 自带文档检查，不要求先跑 validate-docs、--ready、全仓校验或 `sot lint`；它不重跑项目测试、review、CI 或发行 smoke，不生成额外证据报告。Verify 未运行不自动阻断，必要验收缺口必须记录为 Known blockers: present。

compact 更新 SP.work_status，standard 更新 tasks.status。已完成记录可幂等重试，不因后续 SOT 变化自动重开。工具检查声明和引用，实际正确性仍由本次结果与必要项目检查确认。

## SOT 架构与原生工具

当前规则只在 `docs/sot/**`（冷历史 `docs/sot/_history/` 与派生索引除外），按四层组织：活跃规则正文（单域定义、原位收敛）、`INV-*` 全局不变量、精确/机器资源（`*_RESOURCES.md` 或 `kind: "exact_resource"`）与冷历史。`docs/sot/manifest.yaml` 为项目拥有的 Truth 绑定文件，首次安装初始化，不纳入静态发行校验。

P2T2C 原生提供零外部依赖的 `p2t2c sot` 工具链，直接按标准 Markdown 标题解析条款，无需手工 HTML 边界标记：

```bash
.p2t2c/bin/p2t2c sot search <关键词>
.p2t2c/bin/p2t2c sot outline docs/sot/...md
.p2t2c/bin/p2t2c sot read RULE-ID [ID2...] --compact
.p2t2c/bin/p2t2c sot refresh-manifest [--check]
.p2t2c/bin/p2t2c sot index [--out docs/sot/INDEX.md] [--check]
.p2t2c/bin/p2t2c sot lint [--profile advisory|strict]
```

基础完整性（多段 ID 唯一性、活跃悬空引用、禁止 `Status: Superseded`）始终校验。单文件散文预算（默认建议 25,000 字符）、反叠罗汉与临时噪声检查可通过可选 `.p2t2c/sot_policy.yaml`（模板见 `.p2t2c/templates/truth/sot_policy.example.yaml`）按规模在 `advisory` 与 `strict` 间选择，在维护或 CI 中按需运行，不绑入日常 `archive`。

## 按需维护与升级

validate-docs --proposal 定位当前记录；--ready 用于排查归档受阻；全量 validate-docs 用于仓库维护或明确项目检查。扩展使用 `expand --proposal SP-... --prepared <目录>`，中断可重试或运行 `recover --proposal`。

普通升级保留项目拥有的配置、SOT、活动记录和 legacy 字节，不移动项目文档；对项目拥有的 `docs/sot/manifest.yaml`，仅在事务备份保护下同步受管治理条目与冷历史路径并支持字节级回滚。布局迁移按需使用 docs-migrate。受支持降级在替换工具前拒绝不兼容记录，包括 completed compact；既有 0.14.x CPK/run 继续原 legacy 流程。
