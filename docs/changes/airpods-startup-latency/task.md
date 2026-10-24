# AirPods 延迟任务记录

状态：实施中。需求与授权见 prd.md，技术约束见 tech.md。

## 共享工作

- [x] SHARED-001：REQ-001、003，独立分支和已安装源码快照；证据 installed-source-baseline.json；原工作区保持不变。
- [x] SHARED-002：REQ-001、002，按 tech.md 在 AudioRecorder、RecorderSinkBridge 补充最小只读诊断；依赖 SHARED-001；验证 UT-001、UT-002。
- [ ] SHARED-003：REQ-001，依据 API-001 结果确认原因并实施最小行为修复；依赖 TEST-002；修改文件以证据决定，先更新 tech.md。

## 测试实现

- [x] TEST-001：REQ-001、002，为真实 24 kHz/480 帧增加信号时序回归，先执行基线，新增行为红绿验证；入口 test-recorder-sink.sh。
- [ ] TEST-002：REQ-001、002，用户触发 API-001，助手后台白名单数值观察；生成脱敏证据与 test-report.md。

## 集成

- [x] INT-001：REQ-003，0.1.58 诊断版核心测试、Release、稳定签名、ZIP、安装与 hash；依赖 TEST-001；API-002。
- [x] INT-002：REQ-003，实际安装包设置页版本；依赖 INT-001；UI-001。
- [ ] INT-003：REQ-001、003，行为修复后的同设备验证与再次发布；依赖 SHARED-003。未通过前不推送、不建 PR、不称修复完成。

- [x] SHARED-004：0.1.59 增加静态停止来源诊断，定位检测提前终止；不据此猜测 AirPods 原始延迟根因。

- [x] SHARED-005：0.1.60 限定所属窗口关闭监听；31项设置/窗口回归通过，真实10秒超时及页面离开停止通过。
- [x] INT-004：0.1.60 正式构建、350项核心、发布验证、ZIP、安装hash和实际版本页均通过。
- [ ] TEST-003：用户持续发声在先的实际启动时序对照；当前等待开始发声信号。
