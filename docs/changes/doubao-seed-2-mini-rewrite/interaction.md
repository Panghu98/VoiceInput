---
change_id: doubao-seed-2-mini-rewrite
requirements:
  - REQ-001
  - REQ-003
status: 已批准
updated_at: 2026-08-15
---

# 豆包 Seed 2.0 Mini 交互设计

## 1. 设置页契约

- “改写模型”选择器新增“豆包 Seed 2.0 Mini”。
- 选择后卡片底部显示“火山方舟”和固定模型 ID，Base URL 自动填入火山方舟默认地址。
- 从另一提供方切换到豆包时清空 API Key 草稿，状态变为“有未保存更改”，旧的连接验证结果失效。
- 如果豆包已是当前保存模型，先切走再切回时恢复已保存的 Base URL 与 API Key 草稿。
- 保存、验证、错误反馈继续复用现有阶段卡，不增加新的页面、弹窗或视觉组件。

## 2. 状态矩阵

| 操作 | Base URL | API Key 草稿 | 保存状态 | 验证状态 |
| --- | --- | --- | --- | --- |
| 跨提供方选择未保存模型 | 使用新模型默认地址 | 清空 | 有未保存更改 | 尚未验证 |
| 同一提供方切换模型 | 保留兼容的已保存地址 | 保留 | 有未保存更改 | 尚未验证 |
| 切回当前已保存模型 | 恢复已保存地址 | 恢复已保存值 | 已保存 | 尚未验证 |
| 编辑地址或密钥 | 保留用户输入 | 保留用户输入 | 有未保存更改 | 尚未验证 |
| 保存成功 | 持久化当前值 | 持久化当前值 | 已保存 | 尚未验证 |

## 3. 交互时序

```mermaid
sequenceDiagram
    actor U as 用户
    participant S as 模型设置
    participant A as ApplicationModel
    participant C as 本地配置
    U->>S: 选择豆包 Seed 2.0 Mini
    S->>A: selectRewriteModel(豆包)
    alt 豆包是当前已保存模型
        A->>C: 读取已保存地址和密钥
        C-->>A: 恢复草稿
    else 跨提供方选择未保存模型
        A->>A: 使用模型默认地址并清空密钥
    end
    A-->>S: 标记未保存并清除旧验证状态
    U->>S: 填写火山方舟 API Key 并保存
    S->>C: 只保存改写阶段
    C-->>S: 保存结果
```

## 4. 本轮验证边界

本轮按用户要求不进行 Computer Use。静态 UI 契约由核心策略测试和 Release 产品编译覆盖；真实安装包交互证据在用户确认打包后补充。
