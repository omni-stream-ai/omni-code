# 工作区助手：真实服务验收

## 文档类型与范围

这是一次真实服务、独立 MCP 进程、Android 实机和桌面渲染的验收记录。结果只适用于文中写明的版本、设备、连接方式和合成数据，未覆盖组合不能推定通过。

## 验收结论

本次记录包含通过、失败、待提供授权和未覆盖边界。Relay 及文中明确列出的系统能力仍不计为通过。

日期：2026-12-01。使用最新工作区代码、隔离 Bridge 状态目录及合成项目／历史；模型凭据仅从已有配置读取，没有提交到仓库。

| 项目 | 实际结果 | 验证边界 |
| --- | --- | --- |
| 真实模型调用 | `gpt-6-astra` 通过基础提取和设置提案测试 | 另一个已配置 Anthropic 服务的消息调用返回认证错误；未修改其凭据 |
| 真实 HTTP 主流程 | 8 项通过：关联历史、MCP／版本查询、上下文追问、取消不写入、确认后重查、重命名、归档、恢复 | 合成历史；未对用户现有会话执行操作 |
| 真实 HTTP 边界 | 3 项通过：无匹配仍回答并保留新建入口、同名目标选择、精确选择后取消 | 发现并修复了模型猜测会话顺序可能与按钮精确 ID 不同的问题；服务端现在绑定用户实际所选 ID |
| 独立外部 MCP 进程 | Codex 0.172.0 与独立 stdio Python 服务的握手、工具、资源和表单交互通过 | 本地外部进程，不代表第三方互联网 MCP 服务已验收 |
| Android 实机 | 通过：空输入麦克风／文字发送切换、真实历史关联及新建入口、讨论不执行、取消不改值、确认后深色主题持久化 | M2007J17C／Android 12 API 32；独立验收包 `com.omnistreamai.code.acceptance`；直接挂载助手页面，不等同于整应用首次连接及所有系统语音能力验收 |
| PC | 既有 1280 宽度页面渲染与组件回归通过 | 本轮未新增桌面整机窗口验收 |
| Relay | 待提供已授权服务 | 本机配置未启用 Relay，没有登录令牌或授权服务记录；已询问目标服务，不能计为通过 |

## 本轮修复

- 普通后端构建发现会话状态直接比较依赖仅测试环境的实现；改用模式匹配后，非测试构建成功。
- 真实同名选择请求曾返回 400：模型猜测的列表顺序与精确按钮 ID 不一致。服务端先校验按钮 ID 的项目权限，再用该 ID 绑定操作；模型提示同步明确以精确选择为准。
- 修复后助手回归：63 项通过、2 项忽略；忽略项是显式启用的真实模型测试和长期运行的隔离 HTTP fixture。

## 实机隔离事故

首次尝试只隔离 applicationId，构建失败后 Flutter 测试工具仍按原命名空间清理了原应用。随后已用测试前存在的 APK 恢复原应用安装，并验证原包名仍存在。原应用数据目录未见恢复，没有验收前备份，因此不能声称原本机数据已恢复；服务端会话未在这些合成测试中被修改。

后续副本同时隔离 namespace、applicationId 和 Kotlin 包名；先执行 `flutter build apk` 并通过 aapt 核实 `com.omnistreamai.code.acceptance`，再连接实机。原生依赖使用独立副本，避免修改其他任务的插件构建缓存。Android MDK 的校验值已与上游 release 资产 digest 核对，没有跳过校验。

## 证据与复跑

- Bridge：`src/workspace_agent/live_acceptance.rs`，显式启用 `live_workspace_assistant_http_fixture`。要求在 `/tmp` 的专用目录放入复制的设置文件，用 `OMNI_WA_SERVE_DIR` 指定该目录。只生成合成项目和四条历史；客户端凭据写入权限为 0600 的临时 `client.json`，不应复制到仓库。完成后写入该目录的 `stop` 文件停止服务。
- 启动 fixture 时同时设置 `OMNI_CODE_HOME=<专用目录>/data`、`CODEX_HOME=<专用目录>/codex`；后者由 fixture 强制校验。HTTP MCP 场景需要在该 Codex 目录的 `config.toml` 中配置初始启用的 `mcp_servers.acceptance_echo`，命令为 Python，参数为 Bridge 仓库的 `tests/fixtures/mcp_server.py`；不要指向日常 Codex 配置。
- HTTP：`tests/workspace_assistant_live.mjs` 和 `tests/workspace_assistant_live_edges.mjs`，参数为上述临时目录，只允许固定的 localhost 验收地址。
- Android：[实机脚本](../../integration_test/workspace_assistant_live_test.dart)。使用独立包名副本、`adb reverse tcp:19847 tcp:19847` 及 `--dart-define-from-file=<临时 client.json>`。不要直接对生产包名运行该集成测试。
- 有效实机截图及结果收集在工作区 `.cache/workspace-agent-live/native/`；采集器校验 PNG 签名及 JSON 成功标记，不把 adb 错误文本计为证据。Flutter 渲染截图不包含系统键盘。
- Flutter 会在测试结束时卸载验收包。为避免证据随包清理，`tests/workspace_assistant_artifacts.mjs` 可启动只绑定 localhost、校验验收令牌且限制文件名的接收端；配合 `adb reverse tcp:19848 tcp:19848` 及 `--dart-define=WA_ARTIFACT_URL=http://127.0.0.1:19848`，在用例退出前归档并校验截图与带时间戳的结果。
- 最终实机脚本在 2026-12-01T04:49:47Z 生成通过记录；最后截图核对另修正了手机成功行的「修改前／修改后」标签，卡片回归 5 项通过。实机截图对应该文案修正之前的功能通过版本。

已归档的机器可读结果：[真实 HTTP 检查](evidence/workspace-assistant-real-http.json)、[实机结果](evidence/workspace-assistant-native.json)、[原 APK 恢复记录](evidence/workspace-assistant-device-restore.json)。
