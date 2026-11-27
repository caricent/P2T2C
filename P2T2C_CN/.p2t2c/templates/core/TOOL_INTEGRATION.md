# 工具接入建议

项目入口由项目拥有，安装器不覆盖。保留项目特有的权限、构建和必要验收要求，用简短路由引用 P2T2C_AGENTS.md；不要复制整份治理或每种模型的操作步骤。

可供项目显式采纳的入口说明：

> 当前工作流见 P2T2C_AGENTS.md，当前行为规则只在 docs/sot/**（冷历史与派生索引除外）。小型 SOT（单文件 < 15KB）可直接整读；大型 SOT 优先通过派生索引与 `.p2t2c/bin/p2t2c sot search|outline|read --compact --with-deps` 精准取条款与不变量。改 SOT 坚持单域归属、原位收敛、失效内容提取有效义务后迁入 `docs/sot/_history/`，改后运行 `.p2t2c/bin/p2t2c sot sync`。模型自主选择实现、诊断与检查方法；单会话明确可逆的简单 R1（R1-Direct）无需建流程文件；跨会话 R1 或轻 R2 优先单文件 compact v2（用 `p2t2c bind-truth` 绑定多文件 SOT），架构级工作用 standard v1。未决 R2 输出 Decision Brief 停线确认；必要验收未满足不能完成；有记录工作收口归档一次，不叠加诊断命令或 `sot lint`。

Codex、Claude Code、Cursor 的项目入口都引用同一权威，不各维护一份规则。当项目 SOT 规模增大时，可启用 `.p2t2c/sot_policy.yaml`（模板见 `.p2t2c/templates/truth/sot_policy.example.yaml`）并将 `p2t2c sot lint` 接入项目 CI。新会话验证应观察真实任务路径，而不是只让模型复述规则。
