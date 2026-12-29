# 版本号展示测试报告

日期：2026-11-15，Asia/Shanghai。代码和0.1.82安装包已更新；真实运行窗口尚为0.1.81，UI-01待重开验收。没有重启应用或操作前台，不推送分支或创建PR。

## 改动与依据

用户要求“保留一个即可，版本号即可。也不需要括号”。关于页从三行改为一行“版本号”；值仅显示短版本。系统页、主页入口和菜单共用显示逻辑，因此同样不再附加构建号和括号。无障碍描述与可见文字一致。内部CFBundleVersion保留并递增。

当前指令覆盖旧AGENTS中的括号格式要求，项目规则已同步。改动基于已安装0.1.81的15c70a4；从已同步origin/main创建codex/fix-version-label后快进到该基线。原工作区未改动。

## 环境与外部依赖

macOS 27.0.1，arm64。本次源码：/Users/panghu/work/voice-input-version-label。外部依赖、输入、权限、变量与清理约定见[test.md](test.md)。使用本机Bundle、文件系统、SwiftUI/AppKit和既有签名；无需新增账号、变量或权限。所有离屏内容为合成数据，未采音、未请求模型服务，未读取或改写生产历史/统计/模型配置。

## 结果

| 用例 | 输入与预期 | 实际结果 | 状态 |
| --- | --- | --- | --- |
| UT-033 | 短版本0.1.5、构建6；只展示0.1.5，无障碍描述一致 | 修复前592通过/2失败；修复后594通过/0失败，打包后重复检查594通过 | 通过 |
| RENDER-01 | 生产关于视图，浅/深色；仅一行版本号0.1.82 | 两张图均为一行，没有构建号与括号 | 离屏渲染通过 |
| RENDER-02 | 生产系统视图，浅/深色；版本显示0.1.82 | 渲染成功；共用短版本格式。图片有效 | 离屏渲染通过 |
| BUNDLE-01 | 读取真实/Applications/VoiceInput.app的Bundle，通过生产ApplicationVersion逻辑 | display=0.1.82，accessibility=应用版本0.1.82，内部build=82 | 真实Bundle读取通过，非窗口验收 |
| RELEASE-01 | Release构建、稳定签名、发布验证、ZIP完整性、解包与安装摘要 | 全部通过，三份主二进制相同 | 通过 |
| UI-01 | 当前正式关于窗口应显示新单行 | 后台读取仍显示0.1.81与旧三行；应用未重启。没有点击、退出或重启，以免干扰前台 | 阻塞，待重开 |

UI-01首次读取时上一轮工具引用失效，重新选取运行中的应用后可后台读取；这不是产品错误。该次只读检查未做交互，也未保存用户内容截图。当前窗口状态见[evidence/native-window-observation.json](evidence/native-window-observation.json)。不能用离屏图替代正式窗口验收。

## 图片

以下图片均由既有生产视图离屏入口生成，不是当前运行窗口截图。4张图均存在、可解码且使用合成数据。

![RENDER-01 - 浅色关于页只显示版本号](evidence/light-settings-about.png)

![RENDER-01 - 深色关于页只显示版本号](evidence/dark-settings-about.png)

![RENDER-02 - 浅色系统页短版本](evidence/light-settings-system.png)

![RENDER-02 - 深色系统页短版本](evidence/dark-settings-system.png)

## 耗时与退出状态

先改现有UT-033预期，再修改实现：红灯检查32.540秒、退出1，恰好2项预期失败。下表为本轮修复后的全部脚本，累计61.902秒，含两次核心检查。单条断言未单独计时，不补造耗时。所有命令工作目录为本工作区。

| 检查 | 秒 | 退出 | 证据 |
| --- | ---: | ---: | --- |
| core-green | 16.044 | 0 | [日志](evidence/core-green.log) |
| build-release | 26.487 | 0 | [日志](evidence/build-release.log) |
| verify-dist | 0.117 | 0 | [日志](evidence/verify-dist.log) |
| core-after-package | 0.651 | 0 | [日志](evidence/core-after-package.log) |
| render | 16.247 | 0 | [日志](evidence/render.log) |
| settings-contract | 0.022 | 0 | [日志](evidence/settings-contract.log) |
| signing-policy | 0.050 | 0 | [日志](evidence/signing-policy.log) |
| zip-create | 0.132 | 0 | [日志](evidence/zip-create.log) |
| zip-integrity | 0.032 | 0 | [日志](evidence/zip-integrity.log) |
| zip-extract | 0.011 | 0 | [日志](evidence/zip-extract.log) |
| verify-unpacked | 0.104 | 0 | [日志](evidence/verify-unpacked.log) |
| verify-installed | 0.102 | 0 | [日志](evidence/verify-installed.log) |
| register-installed | 0.014 | 0 | [日志](evidence/register-installed.log) |
| bundle-probe-compile | 0.356 | 0 | [日志](evidence/bundle-probe-compile.log) |
| bundle-probe | 1.533 | 0 | [日志](evidence/bundle-probe.log) |

## 发布与清理

磁盘安装为0.1.82，内部构建82；ZIP为`VoiceInput-0.1.82-82-macOS.zip`。发布验证期望来自本轮Info.plist。三份主二进制SHA-256为`4449a0c44a5c0a4857eff4ee640ae1484afc330df7ed1bccac8f8ebcd2ef0dc7`。

旧包恢复副本：`/Applications/.VoiceInput-backups.noindex/VoiceInput-0.1.81-81-20261115-164054.app`。空暂存目录保留：`/Applications/.VoiceInput-install-0.1.82-9f_cq4b3.noindex`。未重启常驻应用。离屏入口的随机偏好与临时数据由既有defer清理；编译和探针产物留在忽略的.build；未删除其它工作区或用户数据。

未覆盖：新版本正式窗口的关于页及系统页显示。用户自行重开应用后，再以后台读取完成该项。此显示改动不涉及模型、录音和输入行为，未重复执行云端或硬件测试。

## 可复核命令

core-green

```sh
swift run --package-path mac-app -c release VoiceInputCoreTests
```

build-release

```sh
zsh mac-app/scripts/build-app.sh
```

verify-dist

```sh
zsh mac-app/scripts/verify-release-app.sh mac-app/dist/VoiceInput.app
```

core-after-package

```sh
swift run --package-path mac-app -c release VoiceInputCoreTests
```

render

```sh
zsh mac-app/scripts/render-compact-workbench.sh mac-app/.build/version-label-rendered
```

settings-contract

```sh
zsh mac-app/scripts/test-concise-settings.sh
```

signing-policy

```sh
zsh mac-app/scripts/test-signing-policy.sh
```

zip-create

```sh
ditto -c -k --sequesterRsrc --keepParent /Users/panghu/work/voice-input-version-label/mac-app/dist/VoiceInput.app /Users/panghu/work/voice-input-version-label/mac-app/dist/VoiceInput-0.1.82-82-macOS.zip
```

zip-integrity

```sh
unzip -t /Users/panghu/work/voice-input-version-label/mac-app/dist/VoiceInput-0.1.82-82-macOS.zip
```

zip-extract

```sh
ditto -x -k /Users/panghu/work/voice-input-version-label/mac-app/dist/VoiceInput-0.1.82-82-macOS.zip /Applications/.VoiceInput-install-0.1.82-9f_cq4b3.noindex
```

verify-unpacked

```sh
zsh mac-app/scripts/verify-release-app.sh /Applications/.VoiceInput-install-0.1.82-9f_cq4b3.noindex/VoiceInput.app
```

verify-installed

```sh
zsh mac-app/scripts/verify-release-app.sh /Applications/VoiceInput.app
```

register-installed

```sh
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f /Applications/VoiceInput.app
```

bundle-probe-compile

```sh
swiftc -parse-as-library mac-app/Sources/VoiceInputCore/ApplicationVersion.swift mac-app/.build/version-label-bundle-probe.swift -o mac-app/.build/version-label-bundle-probe
```

bundle-probe

```sh
mac-app/.build/version-label-bundle-probe /Applications/VoiceInput.app
```

Bundle探针源文件另存于[evidence/bundle-probe.swift](evidence/bundle-probe.swift)，编译时与生产ApplicationVersion.swift一同使用。

仓库提交门禁首次因新工作区尚无prototype/node_modules目录而失败：目录型忽略规则对不存在且无尾斜杠的路径未匹配。创建空的node_modules与dist输出目录后复验，不安装依赖、不修改忽略规则。该工具准备问题不影响应用检查结果。
