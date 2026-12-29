# 声流项目级 Skills

用户于 2026-10-25 授权仅在 `/Users/panghu/work/voice-input` 安装两套 Skills。

| 来源 | 固定提交 | 安装内容 |
|---|---|---|
| [Impeccable](https://github.com/pbakaus/impeccable) | `936867543ac2576920d663cc9803597f6044f3ac` | 上游已生成的 `.agents/skills/impeccable/`，Skill 4.7.1 |
| [Emil Skills](https://github.com/emilkowalski/skills) | `2d228630ba1446365f614a108cb8252f1feda202` | `skills/` 下全部 15 个 Skill 及附属 Markdown |

共 16 个 `SKILL.md`。未安装插件、hooks 或全局软链接，未运行第三方 launcher。目录内容在下一轮可被项目技能发现；本轮已直接读取相关规则用于交互稿。

Impeccable 的 launcher 默认可能下载运行组件到用户目录，因此本项目使用其明确支持的文档流程。相关限制见仓库 `AGENTS.md`。已安装的完整 Skill 源文件保留不改，便于与固定提交比对。

本轮使用 Impeccable 的 `onboard`、`clarify`、`operate` 和 `craft-floor`，以及 Emil 的 `emil-design-eng`、`find-animation-opportunities` 和动画审查原则。其余子 Skill 已安装，不因为安装而自动运行。

原生样式仍以声流现有 SwiftUI/AppKit 和已安装的 macOS Design Guidelines 为准。交互稿位于 `docs/changes/typeless-guidance-refinement/`。
