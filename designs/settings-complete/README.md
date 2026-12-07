# Omni Code 设置设计

[OpenPencil 源文件](settings.op)按桌面／移动、浅色／深色和五个设置分类分页。桌面画板引用文件内的共用工作区导航和窗口栏。浅色组件来自[设计总稿](../main.op)，深色组件基于同一结构适配。

## 预览

| 桌面 | 移动 |
| --- | --- |
| [客户端偏好](desktop-light-preferences.png) | [分类首页](mobile-light-categories.png) · [深色首页](mobile-dark-categories.png) |
| [连接与设备](desktop-light-connection.png) · [Bridge 离线](desktop-light-offline.png) | [客户端偏好](mobile-light-preferences.png) · [直连错误与键盘](mobile-light-direct-error.png) |
| [模型连接编辑](desktop-light-provider-editor.png) · [MCP 编辑](desktop-light-mcp-editor.png) · [Pi 插件安装](desktop-light-plugin-install.png) | [设备授权审批](mobile-light-device-review.png) · [Android 无线调试](mobile-light-adb.png) |
| [审批策略](desktop-light-approval.png) · [桌面快捷键](desktop-light-shortcuts.png) | [审批部分保存失败](mobile-dark-approval-failed.png) · [Bridge 语音模型](mobile-light-speech-models.png) |
| [实时语音识别 · 深色](desktop-dark-speech-realtime.png) · [版本不兼容](desktop-light-incompatible.png) | [版本与诊断](mobile-dark-diagnostics.png) · [Android 安装更新](mobile-light-update-android.png) |

## 画板范围

| 分类 | 页面与状态 |
| --- | --- |
| 连接与设备 | Bridge 状态和切换、直连地址和二维码、扫码回填、连接错误、申请待批和结果、Relay 登录和服务策略、客户端 ID 重置、设备申请与授权记录、单项管理和批量撤销、Android 无线调试。 |
| 客户端偏好 | 语言、主题、通知类型和音效、自动播报、回复压缩及长度、桌面快捷键列表、录制冲突、禁用与恢复默认。 |
| Agent 与工具 | 模型连接的列表和增删编辑、默认 Agent／模型及未配置或失效、MCP Profile、HTTP／stdio、启停、测试、OAuth、工具与资源、Pi 插件来源与配置、全局与项目范围、卸载、自动审批与风险、全局提示词和任务分析。 |
| 语音与验收 | 批量／实时识别、合成、系统语音、插件与凭据、测试、Bridge 模型下载、音色、流式、说话人、通话和停顿。应用验收覆盖设置入口、项目选择、启动参数、环境配置和卸载。 |
| 版本与诊断 | 当前版本、指定版本、更新结果、Android 下载与安装、版本兼容、脱敏错误、上报开关、备份和恢复。 |

桌面快捷键仅出现在适用桌面画板。无线调试和 Android 安装流程使用单独的 Android 画板。进入应用验收后的运行、接管、证据和结论可以在[现有验收图册](../index.html#acceptance)查阅。

## 行对齐

- 普通行 52 px，带说明行 62 px。标签和值共用首行基线，说明另起一行，输入字段在标签下方独占宽度。
- 移动页面内容左右留 20 px，桌面详情右边距 40 px。箭头、编辑图标、开关及纯状态值共用右边线。有尾随图标的值右对齐，值框结束于图标左侧 9 px。
- 本机单项设置显示即时保存范围。远端表单显示提交目标，失败与待确认画板分别提供重试和向原目标核对的入口。

连接地址、版本、模型、账户状态与二维码图形为设计示例。画板依据[设置产品规格](../../docs/product-spec/04-speech-settings.md)及[现有设置入口](../../lib/src/screens/settings_screen.dart)整理。
