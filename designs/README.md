# 设计总稿

[打开唯一可编辑的 OpenPencil 总稿](main.op)。默认打开 `00 目录`。在左侧页面列表选择编号，再在图层列表选择产品画板或「页面组件」画板。

| 编号 | 内容 |
| --- | --- |
| 01 | [公共组件](#公共组件) |
| 02 | 工作区首页（桌面、手机） |
| 03–06 | 设备访问：首页与连接、待处理与审批、申请状态、授权管理 |
| 07 | 工作区助手 |
| 08 | 会话收发、恢复、Goal 与后台任务（桌面、手机） |
| 09 | 首页状态入口与状态中心抽屉（桌面、手机） |
| 10 | 账号登录方案与当前连接入口（桌面、手机） |
| 11–15 | [设置](#设置)：连接与设备、客户端偏好、Agent 与工具、语音与验收、版本与诊断 |
| 16–20 | [项目及其他功能页](#项目及其他功能页)：项目与运行环境、定时任务、应用验收、工作区搜索与接入、会话工具与产物 |

新增画板、复用组件及更新目录时，遵循[设计稿维护约定](../DESIGN.md#设计稿维护约定)。

## 公共组件

`01 公共组件` 包含 Material 3 配色和动效、窗口与系统栏、工作区导航、基础控件、通用会话输入、操作图标、弹窗与选择菜单。画板内按用途分组，样本用浅色或深色的 Material 3 表面色衬底。插入实例时选择展示卡片里的母版。

项目会话和普通会话共用「通用会话输入」里的输入框母版与发送按钮。桌面、手机和窄栏使用同一母版的不同尺寸，展开态按场景组合模型、审批、附件、语音和停止操作。[通用会话输入预览](previews/openpencil-conversation-input.png)

布局脚本检查公共组件和页面组件的标题、底色、越界、重叠与同排卡片对齐，也检查可见中文文字的宽度和可能撑高卡片的隐藏文字覆写。检查字形对齐和实际可读性时，同时查看 OpenPencil 导出和应用内预览。[公共组件分区预览](previews/openpencil-common-components.png)

「弹窗、抽屉与选择菜单」收录对话框、底部面板、导航抽屉、锚定浮层和模态遮罩的表面母版，以及选择菜单的触发器、列表表面和选项。桌面首页筛选采用 Flutter 的 `PopupMenuButton` 样式，手机筛选采用 `showModalBottomSheet`。标题、选项、业务按钮和正文由页面组合。按钮按填充、描边、次要和危险操作复用母版，长文案通过实例宽度适配。[Flutter Material 组件目录](https://docs.flutter.dev/ui/widgets/material) · [公共组件预览](previews/material3-final/component-area-material-overlays.png)

### 页面组件

涉及具体流程、业务状态或特定页面组合的母版放在下表对应的「页面组件」画板。同一功能分布在多个页面时，从归属页引用母版。

| 归属页 | 页面组件 |
| --- | --- |
| 02 工作区首页 | 首页与工作区助手共用的输入栏，含桌面、手机和深色样本 |
| 03 设备访问 · 首页与连接 | 目标电脑窗栏、设备访问页头与标签 |
| 07 工作区助手 | 助手输入、设置项、任务与讨论、语音记录与调度反馈 |
| 08 会话收发与恢复 | 会话标题和输入、窗栏和侧栏组合、执行状态与回复恢复 |
| 10 账号登录 · 方案对比 | 当前连接弹窗、首页筛选 |
| 11 设置 · 连接与设备 | 设置页标题、设置分类导航、Bridge 地址输入 |
| 13 设置 · Agent 与工具 | Agent 插件、Skill 与 MCP |
| 18 应用验收 | 验收环境与项目运行环境的启动命令字段 |
| 20 会话工具与产物 | 语音通话、文件预览与回合收尾 |

布局脚本也检查 `08` 会话母版的尺寸、操作行对齐和图片引用，并检查会话及验收画板的底色。附件、二维码、验收录制和图片查看器使用嵌入素材。[会话页面组件预览](previews/openpencil-session-chrome.png)

首页校验覆盖固定底栏的边距、输入与操作的对齐、草稿与空输入的按钮，以及筛选面板的叠放顺序。草稿附件与上方滚动区、下方输入框分别留至少 12 px。带共用窗栏的固定尺寸画板还会检查母版尺寸和实例覆写是否超出窗口边界。[首页输入栏预览](previews/material3-final/component-area-home.png)

新建会话时，首页先检查当前项目。已有项目直接进入会话页，尚无项目时进入「搜索工作区」，默认选中「项目」并只显示可搜索的项目结果。该页复用「19 工作区搜索与接入」的全局搜索页面结构与搜索范围控件，用户可切换到全部、会话或操作。[项目搜索页](previews/material3-final/home-3.png) · [全局搜索页](previews/material3-final/supp-global-search-ml.png)

工作区导航和设置分类沿用 Flutter 应用的 Material 图标。展开侧栏、折叠侧栏和手机抽屉使用相同的六个入口图形，布局脚本检查图形一致性、对齐线和主题覆写。[工作区导航预览](previews/openpencil-navigation.png)

输入、文件、设备和常用动作取自 Flutter Material 的矢量图形。浅色和深色实例沿用母版，按使用位置覆写尺寸和颜色。GitHub、Figma 与系统状态栏使用各自的原样式。布局脚本检查操作图标的母版引用、比例和居中。[操作图标预览](previews/material3-final/component-area-material-icons.png)

图标和单行文字放在同一个控件内，布局脚本会检查图层位置、组件实例的覆写与横向自动布局的居中。独立工具栏可用 `toolbar` 角色标记，子层沿用按钮或公共图标结构。新增画板中的公共菜单、浮层、输入框和系统栏同样按组件及容器关系识别。

像素检查可接受任意画板的 1× PNG，运行 `node scripts/check-openpencil-navigation-preview.mjs <PNG> browser designs/main.op <画板 ID>`。用 OpenPencil CLI 导出时传 `cli`。脚本按图层结构查找可测量的图标与文字，并报告测量行数。导航和设置分类还检查行距和列对齐，工作区导航另外检查品牌标识。[手机首页预览](previews/material3-final/home-1.png)

## 颜色变量

可编辑图层的填充、描边、渐变色标、阴影和组件实例覆写都引用 `main.op` 顶层的 `variables`。在 OpenPencil 打开总稿后，从变量面板或用 `op vars` 查看。`Mode` 提供 `Light` 和 `Dark`，原始固定色板和旧语义色已从总稿移除，所有现行图层都迁移到 Material 3 基础角色和少量产品语义角色。颜色角色位于 `01 公共组件` 的「Material 3 配色」。

## Material 3 基础

总稿采用苔绿种子色 `#586B43`，通过 Material 3 Tonal Spot 生成浅色和深色的主色、次色、第三色和中性表面。桌面正文底板用近白的 `#FEFEFC` 和提亮后的深灰绿 `#262922`。设置分类的选中项使用次色容器。产品状态使用绿色 `success`、琥珀色 `warning` 和 Material 3 的红色 `error`。[界面浅色与深色对照](previews/material3-theme-preview.png)

桌面窗栏和侧栏共用 `surface-container-low`，浅色为 `#F3F5E9`，深色为 `#1C1F18`。侧栏选中项用 `secondary-container`。桌面首页的展开、折叠和短窗口共用左上 14 px 圆角的正文底板。[折叠侧栏首页](previews/material3-final/home-c-rail.png) · [深色设置](previews/material3-final/supp-settings-connection-dd.png)

页面使用中性底板，状态色用在相关的提示卡、标签和图标。苔绿方案的 `tertiary` 是青灰色，用于语音分类、未读提示等辅助强调。保存、安装等主操作使用主色。深色弹窗和浮层用 `surface-container-highest` 与正文拉开层级。[状态提示和深色弹窗预览](previews/material3-status-surfaces.png)

「Material 3 配色」画板并排展示浅色、深色的角色和色值。两种主题都列出产品共用的成功和警告扩展色。布局脚本检查色块、角色名和十六进制标注是否与变量一致，也检查整页底色和深色浮层。形状、间距和 Material 字体层级也以 `m3-shape-*`、`m3-space-*` 和 `m3-type-*` 保存。应用当前的 `ColorScheme` 入口在 `lib/src/theme/app_colors.dart` 和 `lib/src/theme/app_theme.dart`。[Material 3 色板预览](previews/material3-foundation.png) · [Material 3 官方规范](https://m3.material.io/)

用 OpenPencil 0.8.5 CLI 导出主题对照时，在副本上调用 `set_active_axis_value`。该命令会回写 `.op`，实测会覆盖部分深色变量值。

## Material 3 动效

「01 公共组件 → Material 3 动效」记录控件反馈、输入与附件、侧栏、抽屉、底部面板、浮层、确认框、媒体、消息状态和同级页面切换。时长与缓动保存在 `main.op` 的 `m3-motion-*` 变量。控件反馈用短时长，跨层进入和退出分别使用减速与加速曲线。聊天流式文字直接更新，滚动与拖拽跟手。系统开启「减少动态效果」时直接切换状态，并保留输入焦点和关闭后的焦点归位。[Material 3 官方动效规范](https://m3.material.io/styles/motion/easing-and-duration/applying-easing-and-duration)

动效预览用设计稿导出的实际画面播放，可打开或收起场景，也可切换减少动态效果。布局脚本校验变量、画板标注与预览参数是否一致。[播放动效](material3-motion.html) · [规范画板 PNG](previews/material3-final/component-area-material-motion.png)

## 设置

桌面设置内容区显示分类与详情。手机从分类首页进入独立单列页。当前连接统一从桌面侧栏或手机导航抽屉底部打开，直连、Relay 和设备访问配置在「连接与设备」。桌面内容区复用左上 14 px 圆角底板，侧栏和正文以底色区分。标签和当前值共用首行基线，分组靠留白与细分隔线。模型连接、MCP 和 Pi 插件在桌面弹窗中编辑，手机使用整页表单。长画板展开显示可滚动内容。

| 分区 | 页面与状态 |
| --- | --- |
| 11 连接与设备 | Bridge 连接与切换、直连表单与连接错误、Relay 登录与服务权限、客户端 ID、Android 无线调试。扫码、审批与授权记录见 03–06。 |
| 12 客户端偏好 | 语言、主题、通知与音效、自动播报、回复压缩、桌面快捷键、录制冲突与保存失败。 |
| 13 Agent 与工具 | 默认 Agent／模型、模型连接、MCP、Pi 插件、审批策略、任务分析。包含权限不足、配置失效、部分保存失败和提交待确认。[Skill 与 MCP 方案](#skill-与-mcp-方案)在本分区末尾。 |
| 14 语音与验收 | 批量／实时识别、合成、插件、本地语音与模型、诊断测试、应用验收入口和环境配置。验收运行与结果见 18。 |
| 15 版本与诊断 | 更新检查、Android 下载与安装、Web 发布页、版本兼容、错误报告、诊断与设置恢复。 |

同一场景按桌面浅色、桌面深色、手机浅色、手机深色排列。桌面快捷键和 Android 安装更新按平台呈现。设置分类和设置标题引用 `11` 的「设置 · 页面组件」。窗口栏、工作区导航、手机系统状态栏和返回栏引用 `01 公共组件`。连接地址、版本、模型与运行记录为示例数据。[设置预览](previews/settings-refresh.png) · [设置产品规格](../docs/product-spec/04-speech-settings.md)

## 项目及其他功能页

| 分区 | 页面与状态 |
| --- | --- |
| 16 项目与运行环境 | 项目列表、设备切换、目录选择、项目工作台、历史、归档、项目审批提示词、运行位置、命令识别与日志。 |
| 17 定时任务 | 工作区入口、Codex 与 Claude Code 排程与管理提示、读取中、空列表、部分读取失败、Bridge 版本不支持。 |
| 18 应用验收 | 运行列表、验收工具准备、环境核对、计划、运行与审批、结果、恢复、远程桌面接管与录像回看。 |
| 19 工作区搜索与接入 | 最近工作读取与重连、工作历史、全局搜索、Bridge 安装与配置、首次任务准备、失效链接。 |
| 20 会话工具与产物 | 命令与技能建议、会话参数、工具调用、回合收尾与压缩、未知类型降级、附件、文件与差异、Markdown、媒体查看、语音通话与预览内评论。收发与执行恢复见 08。[会话资源方案](#skill-与-mcp-方案)在本分区末尾。 |

[功能页预览](previews/workspace-pages.png) · [应用现状图册](index.html)

### 预览内评论

评论入口由当前项目的预览前端提供，插件负责采集锚点、提交会话回合并在线程里展示 Agent 回复。节点和文字评论显示编号锚点与文件、页面路径；画布空白处显示设计坐标和文件，提交时一并携带，避免把空白位置静默当成文件级评论。

桌面评论面板与预览并排，手机使用底部评论面板。输入 `@` 时在评论面板上方显示 Agent 浮窗，列出当前 Bridge 可用的 Agent；当前会话已绑定的 Agent 默认选中。浮窗保持紧凑，选中后直接回到输入框，不遮挡引用行。

| 场景 | 桌面 | 手机 |
| --- | --- | --- |
| 节点锚点 | [浅色](previews/preview-comments/desktop-node-light.png) |  |
| 空白锚点 | [深色](previews/preview-comments/desktop-blank-dark.png) |  |
| 选择 Agent |  | [浅色](previews/preview-comments/mobile-picker-light.png) |
| Agent 回复 |  | [深色](previews/preview-comments/mobile-reply-dark.png) |

[评论页面组件](previews/preview-comments/component-area-comments.png) · [产品规格](../docs/product-spec/openpencil-plugin.md)

## Skill 与 MCP 方案

从「设置 → Agent 与工具 → Skill 与 MCP」进入清单。「全部来源」同时显示全局、项目、Profile 和插件条目。项目来源显示项目名标签。同一条目来自多个项目时，先显示一个项目，再用 `+N` 表示其余项目。桌面悬停或点击 `+N`、手机点按 `+N` 可展开其余项目。同名项保留各自的来源，并标明被项目覆盖的条目。MCP 详情显示连接状态和配置操作。

「默认配置」按范围和 Agent 保存。项目默认优先于全局默认，会话可从标题旁的「Skill 与 MCP」分别设置两类资源。选择「跟随默认」时显示实际继承的条目，选择「仅选指定」时显示勾选清单。保存后从下一轮开始应用。

| 场景 | 桌面 | 手机 |
| --- | --- | --- |
| 资源清单 | [浅色](previews/agent-resources/agent-inventory-desktop-light.png) · [深色](previews/agent-resources/agent-inventory-desktop-dark.png) | [浅色](previews/agent-resources/agent-inventory-mobile-light.png) · [深色](previews/agent-resources/agent-inventory-mobile-dark.png) |
| 展开其他来源项目 | [浅色](previews/agent-resources/agent-source-projects-desktop-light.png) · [深色](previews/agent-resources/agent-source-projects-desktop-dark.png) | [浅色](previews/agent-resources/agent-source-projects-mobile-light.png) · [深色](previews/agent-resources/agent-source-projects-mobile-dark.png) |
| 默认配置 | [浅色](previews/agent-resources/agent-defaults-desktop-light.png) · [深色](previews/agent-resources/agent-defaults-desktop-dark.png) | [浅色](previews/agent-resources/agent-defaults-mobile-light.png) · [深色](previews/agent-resources/agent-defaults-mobile-dark.png) |
| 会话资源 | [浅色](previews/agent-resources/agent-session-desktop-light.png) · [深色](previews/agent-resources/agent-session-desktop-dark.png) | [浅色](previews/agent-resources/agent-session-mobile-light.png) · [深色](previews/agent-resources/agent-session-mobile-dark.png) |
| 会话仅选指定 MCP |  | [浅色](previews/agent-resources/agent-mcp-mobile-light.png) · [深色](previews/agent-resources/agent-mcp-mobile-dark.png) |

## 当前连接入口

采用 D 方案。桌面展开时显示电脑或账号与电脑，收起时显示图标。短窗口中的最近会话和项目在连接入口上方滚动。手机从导航抽屉底部进入，抽屉收起后显示居中弹窗。未连接时可从弹窗登录或使用电脑地址，已登录时可切换电脑或退出登录。[桌面与手机连接入口预览](previews/account-connection.png) · [工作区侧栏需求](../docs/product-spec/02-sidebar.md)

## 账号登录方案

[三版桌面与手机对照](previews/account-login/comparison.png)。在总稿的「10 账号登录 · 方案对比」可编辑各版画板。

| 方案 | 首页入口 |
| --- | --- |
| [A · 顶栏登录](previews/account-login/A.png) | 首页右上角放「登录」，工作区内容照常显示 |
| [B · 首页登录区](previews/account-login/B.png) | 最近工作上方放一条登录提示，登录后收起 |
| [C · 欢迎页登录](previews/account-login/C.png) | 首次打开显示登录页，同页提供本机或电脑地址入口 |
| [D · 侧栏底部入口](previews/account-login/D.png) | 未登录时显示当前电脑，点开居中弹窗查看连接信息或登录。手机入口在导航抽屉底部 |

所有方案共用[浏览器登录和设备批准](previews/account-login/sign-in.png)及[登录后选择电脑](previews/account-login/computers.png)。已授权的在线电脑可直接连接，需审批的电脑可申请访问。

D 版另提供[四种状态对照](previews/account-login/D-states.png)。登录后，入口显示账号与当前电脑，展开后可切换电脑或退出登录。

## 会话收发与恢复

在 `08 会话收发与恢复` 中按画板名定位：

| 场景 | 画板 |
| --- | --- |
| 本机待发、提交和送达 | 待联网发送、发送中 / 送达待确认、恢复后无法确认送达、发送失败、已送达 |
| 图片与文件 | 图文混排、长按引用、待发引用操作、单张附件上传失败、仅补传失败图片 |
| 排队与撤回 | 队列中、队列中 · 含附件、撤回至输入框、撤回并保留已有草稿、撤回时任务已开始 |
| 补充当前轮 | 手机 · 追加已接收、手机 · 追加待确认、手机 · 追加未接收 |
| 回复异常 | 启动失败、回复失败、等待首条回复时断网、部分回复时断网、正在取回回复、回复缺失、结果未知 |
| 账号与终端 | 身份失效、访问权限已撤销、终端只读、终端占用 · 新消息可排队 |

- 待发消息用浅色气泡，能确定还没提交时显示撤回。提交中和送达待确认使用同一视觉，收起撤回。恢复后仍无法核实时，附一条中性的说明。“队列中”是明确入队后的标签。普通消息送达使用正常气泡。
- 手机和桌面都在输入框正文上方放附件预览，发送后预览在气泡下方。上传中的缩略图加遮罩，失败标记跟着受影响的附件。点预览打开文件，移除从正文引用的菜单进入，重试放在整条消息上。
- 浅红恢复卡放在这轮回复的位置。等待时显示下次自动尝试和立即重试，正在取回时保留已有回复。明确失败时的“重试回复”对应重新执行这一轮。

[状态 PNG](previews/session-interaction-updates.png) · [手机输入框 PNG](previews/session-inline-attachment-draft.png) · [终端占用 PNG](previews/session-terminal-queue.png) · [无法确认送达 PNG](previews/session-delivery-unconfirmed.png) · [产品需求](../docs/product-spec/session-interaction.md) · [技术方案](../docs/session-interaction-protocol.md)

「图文混排」的图片缩略图和「图片查看器 · 全屏」共用同一张截图，校验脚本检查图片引用是否一致。[消息缩略图](previews/material3-final/inline-media-sent.png) · [手机全屏](previews/material3-final/supp-session-image-fullscreen-md.png) · [桌面全屏](previews/material3-final/supp-session-image-fullscreen-dl.png)

### 会话执行状态

- 会话顶部移除执行进度条。正常执行时，可从「更多 → 执行状态」查看当前阶段及最近进展。
- 达到当前阶段的无进展阈值时，直接在输入框上方显示状态详情，可检查状态或继续等待。图中以命令执行 5 分钟没有新进展为例。关闭卡片或点「继续等待」会暂缓提醒 5 分钟。收到新进展或本轮结束时，自动出现的提醒随即消失。
- 待审批、待补充信息和执行失败仍在各自的操作位置提示。停止当前轮可从输入区发起。

[手机 · 正常执行](previews/session-execution-mobile-running.png) · [手机 · 会话菜单](previews/session-execution-mobile-menu.png) · [手机 · 长时间无进展](previews/session-execution-mobile-details.png) · [桌面深色 · 长时间无进展](previews/session-execution-desktop-details.png)

### 会话页的 Goal 与后台任务

会话标题下显示当前 Goal 的原文和状态。Goal 完成、清除或未设置时收起目标卡。输入框上方显示当前会话仍在运行的后台进程数，确认没有运行中的进程时收起这一行。任务展开时，桌面使用浮层，手机使用底部面板。命令和输出取自当前会话的运行记录。[交互规则](../docs/product-spec/02-session-detail.md#ss-06-当前会话的-goal-与后台任务)

[桌面 PNG](previews/session-activity-desktop.png) · [手机 PNG](previews/session-activity-mobile.png)

### 会话信息与文件预览

「08 会话收发与恢复」包含桌面右侧信息栏、手机信息页和会话菜单入口。信息栏顶部只显示本会话最近更新的任务标题和状态。没有任务时直接从下方栏目开始。Git 状态优先显示项目根仓库。项目根目录不是仓库时，按层查找最多 3 层，找到第一个仓库后，显示它和同一父目录下的其他仓库。每个仓库单独展示分支、领先／落后与工作区状态。

本会话实际修改过的 Markdown 自动进入固定区。按路径去重并按最近修改排序，固定区展示最近两项，其余可从「全部文件」查看。点文件直接进入预览。

「20 会话工具与产物」包含桌面并排预览、手机整页预览、原文和独立窗口。桌面从预览工具栏选择「在新窗口打开」，独立窗口沿用当前文件、视图和阅读位置。Markdown 与 HTML 共用文件头和工具栏。

| 画板 | 预览 |
| --- | --- |
| 桌面会话信息与固定文件 | [浅色](previews/session-information/desktop-info-light.png) · [深色](previews/session-information/desktop-info-dark.png) |
| 手机会话信息与固定文件 | [会话菜单](previews/session-information/mobile-info-entry-light.png) · [浅色](previews/session-information/mobile-info-light.png) · [深色](previews/session-information/mobile-info-dark.png) |
| 桌面并排预览 | [浅色](previews/session-information/split-preview-light.png) · [深色](previews/session-information/split-preview-dark.png) · [原文](previews/session-information/source-preview-dark.png) |
| 独立预览窗口 | [浅色](previews/session-information/window-preview-light.png) · [深色](previews/session-information/window-preview-dark.png) · [HTML](previews/session-information/html-window-light.png) |
| 手机 Markdown 预览 | [浅色](previews/session-information/mobile-preview-light.png) · [深色](previews/session-information/mobile-preview-dark.png) |
| Git 根仓库、无仓库与交互规则 | [说明画板](previews/session-information/interaction-notes.png) |

### 回合收尾与未知类型

「20 会话工具与产物」的「回合收尾与压缩」画板展示四终态收尾行、压缩分隔、用量来源和重试入口；「未知类型与降级」画板展示未知 kind 的通用卡片、缺失字段省略、截断输出和空明细。两组均提供桌面与手机的浅色、深色实例。

| 场景 | 桌面 | 手机 |
| --- | --- | --- |
| 回合收尾与压缩 | [浅色](previews/session-turn-end/desktop-light.png) · [深色](previews/session-turn-end/desktop-dark.png) | [浅色](previews/session-turn-end/mobile-light.png) · [深色](previews/session-turn-end/mobile-dark.png) |
| 未知类型与降级 | [浅色](previews/session-unknown-kind/desktop-light.png) · [深色](previews/session-unknown-kind/desktop-dark.png) | [浅色](previews/session-unknown-kind/mobile-light.png) · [深色](previews/session-unknown-kind/mobile-dark.png) |

[产品需求](../docs/product-spec/session-items.md)

## 当前应用界面

查看已实现的界面：见[当前应用界面图册与现状说明](current/README.md)。设计新页面：使用[《界面与交互规范》](../docs/product-spec/interface-guidelines.md)。

设备授权的新设计提案：[桌面与手机画稿](device-access/README.md)，含可编辑源文件和分状态预览，尚非应用现状。

下文是此前改版工作的历史记录，链接中的画稿、变量、状态预览和规范不代表当前应用，也不再作为实施依据。

---

# Omni Code 移动端改版

[设计体系 v1.0](design-system.md) 和[桌面端规范](desktop-design-system.md) 是当时改版提案的设计与验收依据，仅供历史参考。

2026-11-03 视觉精修：石墨底色、暖白表面与青柠主操作；首页增加柔和渐变信息区与独立统计块，统一选中导航、卡片、标题和会话输入区。主界面路由、状态文案与功能节点 ID 保持一致。详见 [视觉调整说明](visual-refinement.md)。

视觉参考为 [mobile-refresh-concept.html](mobile-refresh-concept.html?view=all)，功能依据为当前工作区中的 Flutter 代码。设计通过 OpenPencil `op` CLI 创建、细化和导出。

- [首页改版前后对照](previews/visual-refinement-comparison.png)：深浅主题并排比较。
- [打开历史设计总览](redesign-proposal.html?view=all)：主界面深浅对照、流程分组、单屏与整板预览。
- [会话样张（深浅对照）](redesign-proposal.html?group=26&view=all)：图文回复、变更与验证、图片与视频，共 6 张完整会话画面。
- [独立状态浏览器](states.html)：247 个独立状态，按分类搜索；[完整状态表](states.md)。
- [Logo 与 SVG 图标库](icons.html)：项目真实 Logo、65 个自绘 SVG 及尺寸规范。
- [功能核对表](coverage.md)：413 个功能组的源码依据、条件与设计节点；原始数据见 `coverage.json`。
- [消息内容解析](content.html)：Markdown、链接、图片、视频与 Diff 的输入、展示和交互；[解析核对表](content.md)。
- [颜色变量](tokens.json) 与 [校验结果](validation.json)。

## 设计与状态范围

主界面为 390 × 844，包含工作台、会话、项目列表、项目内会话和设置，提供深浅两套稿。滚动详情按内容展开；独立组件状态按内容高度展示，画外注释不属于应用界面。

- 会话主状态：13 个独立状态。
- 执行阶段：20 个独立状态。
- 审批请求：10 个独立状态。
- 消息与输入：20 个独立状态。
- 消息与内容：15 个独立状态。
- 语音通话：14 个独立状态。
- 连接、首页与项目：17 个独立状态。
- 创建、设置与模型供应商：24 个独立状态。
- 语音服务与 Pi 插件：26 个独立状态。
- Pi 扩展交互：5 个独立状态。
- 验收运行：11 个独立状态。
- 验收计划、桌面与证据：14 个独立状态。
- Markdown 正文：15 个独立状态。
- 链接与文件：7 个独立状态。
- 图片与媒体解析：19 个独立状态。
- 视频播放：10 个独立状态。
- Diff 与文件变更：7 个独立状态。

会话的 6 个 SessionStatus、8 个 ExecutionPhase、本地消息 queued / pending / submitted / failed、录音三种松手动作、通话提示、图片背景、输入设置子面板，以及验收 11 个阶段均已对应独立状态稿。枚举和节点对应关系见 `states.json` 与 `validation.json`。

## 关键功能约束

- 底部导航复用工作台、项目、设置路由；抽屉保留最近项目、最近会话及其上下文操作。首页统计只对应当前已加载数据。
- 空草稿不显示发送；queued 可编辑和撤回，failed 提供重试，pending / submitted 分别等待处理或确认。
- 审批按钮按 resolvable、命令和请求能力显示；提交中、等待执行端确认、失败、已解决分别展示。
- 当前项目页的 _openAcceptance 使用 automatic=false，为手动远程桌面；会话与全局设置保留自动验收。
- 供应商格式为 OpenAI Compatible、Anthropic、Codex。Agent 安装、兼容供应商、模型和推理强度受当前能力限制。
- 语音保留实时 ASR、批量 ASR、TTS 三条独立路由，以及凭据、动态参数、测试、本地模型、说话人与通话设置。Pi 列表、安装、参数与扩展交互分开展示。
- Web 禁用 App 更新检查；Android 下载并安装更新，其他原生平台打开发布页。桌面宽屏侧栏折叠未新增为手机功能。
- 系统 / 浅色 / 深色主题模式保持现有语义。新配色是设计变量，应用中未新增自定义主题色选择器。

## Logo、字体与 SVG

当前 Logo 使用蓝绿圆环和终端提示符 `>_`。[图标库中的 SVG](assets/logo.svg)与[应用源文件](../assets/app-icon.svg)逐字节一致，SHA-256 为 `41355711bf3e70ef240080ac873c4b1d30792693b73ecdd6cc34e368f358b2ab`。OpenPencil 总稿的公共导航与首页共用嵌入的[小尺寸 SVG](../assets/app-icon-small.svg)，静态画板按 PNG 导出。

`assets/icons/*.svg` 保存历史改版提案的 65 个自绘图标。`assets/icons.json` 记录图标名、语义别名、原始路径及光学归一化数据。当前设计稿的操作图标从「01 公共组件 → 操作图标」插入。

`assets/fonts/` 中的 Roboto 与项目使用的 Flutter SDK 同源，许可见 `assets/Roboto_LICENSE.txt`。中文预览使用 Noto Sans CJK SC；项目未固定中文回退字体，跨设备显示需真机比对。

`assets/samples/` 提供返回媒体的示例内容；SVG 保留可维护源，PNG 用于保持预览中文字的显示一致。

代码预览使用系统等宽字体，设计渲染为 DejaVu Sans Mono；正文继续使用 Roboto / Noto Sans CJK SC。新增 quote-bg、link、code、code-keyword、code-string 语义颜色，分别配有深浅变量。

## 使用 OpenPencil CLI 维护

从项目根目录打开现行总稿，在页面列表选择要编辑的分区。

```sh
op start --file designs/main.op
op get --depth 2
op vars
```

修改前通过 `op get` 和 `op read-nodes` 查询节点。

```sh
op update <node-id> '{"content":"更新后的文案"}'
op design:refine --root-id <board-id>
op save designs/main.op
op export --item <node-id> --format png --output designs/previews/<name>.png
```

保存后运行 `node scripts/check-openpencil-layout.mjs`，再检查受影响的代表画板并更新预览。
