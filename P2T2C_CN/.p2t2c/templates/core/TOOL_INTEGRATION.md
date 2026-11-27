# 工具接入与 Harness Hooks 指南

项目入口由项目拥有，安装器不覆盖。保留项目特有的权限、构建和必要验收要求，用简短路由引用 `P2T2C_AGENTS.md`；不要复制整份治理或每种模型的操作步骤。

## 1. 入口路由片段（Codex / Claude Code / Cursor / Antigravity 共用）

> 当前工作流见 `P2T2C_AGENTS.md`，当前行为规则只在 `docs/sot/**`（冷历史与派生索引除外）。修改代码前可运行 `.p2t2c/bin/p2t2c sot impacted <路径> --with-clauses` 确定性获取受影响 `INV-*`/`RULE-*` 与推荐验证命令；小型 SOT（单文件 < 15KB）可直接整读，大型 SOT 结合派生索引与 `p2t2c sot search|outline|read --compact --with-deps`。改 SOT 后运行 `.p2t2c/bin/p2t2c sot sync`，冷迁旧条款用 `p2t2c sot retire`。单会话明确可逆的简单 R1（R1-Direct）无需建 SP；跨会话 R1 或轻 R2 优先 compact v2（`p2t2c bind-truth` 自动绑定单/多文件摘要），重大架构用 standard v1。未决 R2 输出 Decision Brief 停线；高风险 R1 与全部 R2 建议按 `.p2t2c/skills/spec-verify/SKILL.md` 做独立上下文 Diff × SOT 核验；有记录工作收口归档一次。

## 2. Harness Hooks 与 Git / CI 确定性接入（推荐）

用确定性 Hook 接管机械同步与漂移提醒，不再依赖 Prompt 反复叮嘱：

### Claude Code / 支持 PostToolUse 的 Harness（`.claude/settings.json` 示例）

```json
{
  "hooks": {
    "PostToolUse": [
      {
        "matcher": "Edit|Write",
        "hooks": [
          {
            "type": "command",
            "command": "bash -lc 'if git status --porcelain docs/sot | grep -q .; then ./.p2t2c/bin/p2t2c sot sync --json >/dev/null; fi'"
          }
        ]
      }
    ]
  }
}
```

### Git `pre-commit` / `pre-push` Hook 示例

```bash
#!/usr/bin/env bash
set -euo pipefail
./.p2t2c/bin/p2t2c sot sync --check
./.p2t2c/bin/p2t2c sot drift --staged
```

### 项目 CI 门禁示例

```bash
./.p2t2c/bin/p2t2c sot lint --profile strict
./.p2t2c/bin/p2t2c sot drift --base origin/main
```

## 3. 按需核心 Skills

- `.p2t2c/skills/core/SKILL.md`：日常核心工作流总览。
- `.p2t2c/skills/sot-authoring/SKILL.md`：四层 SOT 编写、`applies_to` 绑定与无损冷迁。
- `.p2t2c/skills/r2-decision/SKILL.md`：R2 Decision Brief 与 `bind-truth` 闭环。
- `.p2t2c/skills/spec-verify/SKILL.md`：高风险 R1 / R2 独立上下文 Diff × SOT 核验。
- `.p2t2c/skills/handoff/SKILL.md`：跨会话 / 多 Agent 最小接续协议。

新会话验证应观察真实任务路径，而不是只让模型复述规则。
