# 工具接入建议

项目入口由项目拥有，安装器不覆盖。保留项目特有的权限、构建和必要验收要求，用简短路由引用 P2T2C_AGENTS.md；不要复制整份治理或每种模型的操作步骤。

可供项目显式采纳的入口说明：

> 当前工作流见 P2T2C_AGENTS.md，当前行为规则只在 docs/sot/**（冷历史与派生索引除外）。优先通过项目派生索引（如有）与 `.p2t2c/bin/p2t2c sot search|outline|read --compact` 精准读取适用原文、全局不变量与依赖，不默认整读 `manifest.yaml` 或大文件。改 SOT 坚持单域归属、原位收敛、失效内容提取有效义务后迁入 `docs/sot/_history/` 并运行 `p2t2c sot refresh-manifest`。模型自主选择实现、诊断与检查方法；清晰的已授权范围连续推进，必要项目检查仍有效。新业务语义未决时停止该 change；必要验收未满足不能完成。已有 standard/legacy 保持原身份；项目包装支持时由模型为适用的简单 R1 优先选 compact。检查与影响相称，复用有效结果，正常收口归档一次，不叠加诊断命令或 `sot lint`。

Codex、Claude Code、Cursor 的项目入口都引用同一权威，不各维护一份规则。当项目 SOT 规模增大时，可启用 `.p2t2c/sot_policy.yaml`（模板见 `.p2t2c/templates/truth/sot_policy.example.yaml`）并将 `p2t2c sot lint` 接入项目 CI。新会话验证应观察真实任务路径，而不是只让模型复述规则。
