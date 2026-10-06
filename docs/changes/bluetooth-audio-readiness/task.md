# 蓝牙无音频输入修复任务

状态：实现、自动验证、打包安装完成；真实硬件与界面未完成。用户已授权排查修复；真实硬件测试条件待确认。

## 共享工作

- [x] SHARED-01 / REQ-01..05：读取规则、同步 main，从 main 新建独立 codex/fix-airpods-audio-startup，再快进到既有安装基线 6413835；保留原主工作区所有修改。安装版同期升级为 0.1.51 (51)，已核对 dist/安装哈希并在独立提交 997ab76 导入其对应源码基线，保留紧凑状态动效。验证：git状态、Bundle与源包hash。
- [x] SHARED-02 / REQ-01..04：创建 prd/tech/interaction/test 文档；依据真实零PCM计数将重点从性能改为采集恢复。验证：20:48失败会话的脱敏事件。

## 后端实现

- [x] BE-01 / REQ-01..03，依赖SHARED-02：修改AudioRecorder与SerialAudioRecorderLifecycle，首PCM就绪、有界恢复、配置变更失败、保留取消/排空；参照tech.md，验证UT-01、INT-01/03。
- [x] BE-02 / REQ-04，依赖SHARED-02：修改SpeechPipelineClients，加首append/send/transcript元数据与终止计数；验证UT-02、INT-02。

## 前端实现

- [x] FE-01 / REQ-01、03，依赖BE-01：ApplicationModel接录音期失败并清理；保留当前UI基线，不改波形样式；验证UI-01。

## 测试实现

- [x] TEST-01 / REQ-01..04：创建/扩充生命周期与ASR诊断测试；执行UT-01/02/03，记录输入、结果、时间、退出状态。
- [ ] TEST-02 / REQ-01..05：用户确认真实录音条件后执行INT-01/02/03与UI-01/02；后台不可完成的项目写入test-report.md，截图仅留无敏感证据。

## 集成

- [x] INT-04 / REQ-05，依赖实现与自动测试：保留最新已安装UI基线、递增版本，执行REL-01，后台安装同包；新增test-report.md与证据。所有必需真实验收通过前不推送、不创建PR、不宣称完全修复。

勾选的 BE/FE 项表示代码接线及自动验证完成，INT-04 表示候选包 0.1.52 (52) 已安装与校验；不表示真实音频或 UI 通过。TEST-02 仍阻塞，未推送或创建 PR。
