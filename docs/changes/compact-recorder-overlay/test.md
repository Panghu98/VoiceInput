# 验证设计

## 已确认的真实边界与隔离数据

| 依赖 | 用途/环境 | 账号与数据 | 权限与变量 | 敏感性 | 清理 | 用例 |
|---|---|---|---|---|---|---|
| AppKit/SwiftUI/WindowServer | 本机正式安装UI | 固定非敏感短文/长文，尾标记最新尾部9876 | 既有Computer Use权限；不新增系统授权 | 不截真实历史/密钥 | 退出QA并正常启动正式应用 | UI-1…3 |
| 本机稳定签名/安装 | VoiceInput Local Code Signing，/Applications/VoiceInput.app | 无新账号 | 现有钥匙串 | 不读私钥 | 保留可恢复旧签名包 | REL-1 |
| 偏好、配置、历史、统计 | VoiceInputQA.CompactOverlay.*，本轮独立临时文件 | 空模型凭据、固定展示数据 | 既有--qa-defaults-suite/--qa-model-config/--qa-history-file/--qa-statistics-file | 不写正式数据 | 退出进程，保留.noindex临时证据；前轮删除被Hook拒绝，不重试 | UI-1…3 |

本次不改云API、录音和插入业务，不请求云端服务；fixture仅证明真实窗口渲染，不证明真实ASR或麦克风重连。所需本机依赖、路径、权限已确认，不需新账号、密钥或环境变量。

## 用例

- UT-1：核心回归335项及既有设置文案/签名检查，记录命令、耗时、退出码。
- UI-1：最终安装短文本、长文本和准备态。单行、不纵向增长，末尾9876可见；横向滚动回看开头再回到尾部。既有启动fixture只赋值一次，不作为真实持续追加验收。
- UI-2：最终安装processing/completed/cancelled，与旧136×44小胶囊一致，图标文字对齐，Esc能收起。
- UI-3：blocked/microphoneUnavailable警告288×44，重试入口与完整help保留；普通启动系统页版本0.1.44(45)可见。
- REL-1：Release构建、稳定签名、verify-release-app、ZIP完整性/独立解包、dist/ZIP/installed主二进制hash一致。

真实截图保存evidence并嵌入test-report.md。锁屏或不能操作时如实标阻塞，不替换成静态通过。
