// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Chinese (`zh`).
class AppLocalizationsZh extends AppLocalizations {
  AppLocalizationsZh([String locale = 'zh']) : super(locale);

  @override
  String get relayCopyDeviceCode => '复制设备码';

  @override
  String get relayPairingUpdates => '批准设备后，此窗口会自动更新。';

  @override
  String get relayLoadingComputers => '正在加载电脑…';

  @override
  String get accountConnection => '当前连接';

  @override
  String get accountAndConnection => '账号与连接';

  @override
  String get accountSignIn => '登录';

  @override
  String get accountSignedIn => '已登录';

  @override
  String get accountSignedOut => '未登录';

  @override
  String get accountThisComputer => '这台电脑';

  @override
  String get accountCurrentComputer => '当前电脑';

  @override
  String get accountNoComputer => '未连接电脑';

  @override
  String get accountConnectionOptions => '查看连接选项';

  @override
  String get accountConnected => '已连接';

  @override
  String get accountConnectionPrompt => '登录后可选择已授权的电脑。';

  @override
  String get accountConnectionMethod => '连接方式';

  @override
  String get accountLocalConnection => '本机连接';

  @override
  String get accountDirectConnection => '直连';

  @override
  String get accountRelayConnection => '账号连接';

  @override
  String get accountNoConnection => '未建立连接';

  @override
  String get accountLabel => '账号';

  @override
  String get accountComputerAddress => '电脑地址';

  @override
  String get accountSwitchComputer => '切换电脑';

  @override
  String get accountUseAddress => '使用电脑地址';

  @override
  String get mobileAdbChoose => '选择 ADB 手机';

  @override
  String get mobileAdbNone => '不附带手机';

  @override
  String get mobileAdbThisPhone => '本机';

  @override
  String get mobileAdbEmpty => '暂无可选手机。请在另一台手机的远程调试页连接此 Bridge，并开启共享。';

  @override
  String get mobileAdbShare => '共享给此 Bridge 已授权的客户端';

  @override
  String get mobileAdbChat => '与 Agent 聊这台手机';

  @override
  String get mobileAdbPromptToggle => '附带 ADB 手机信息';

  @override
  String get mobileAdbChatTask => '请查看并描述这台手机当前的屏幕。';

  @override
  String get mobileAdbHttpTitle => '通过 HTTP 直连？';

  @override
  String mobileAdbHttpNotice(String origin) {
    return '$origin 使用明文连接。网络上的其他人可能读取或篡改 Bridge 凭据、配对码和截图。仅在可信网络或加密 VPN 中继续。';
  }

  @override
  String get mobileAdbHttpAllow => '本次使用 HTTP';

  @override
  String get mobileAdbOpenSettings => '打开开发者选项';

  @override
  String get mobileAdbPairSteps =>
      '1. 点「打开开发者选项」。如果没有自动分屏，先打开最近任务，点系统设置卡片上方的图标，选「分屏」，再选 Omni Code。\n2. 在「无线调试」详情中点「使用配对码配对设备」，保持弹窗打开。\n3. 在下方填入弹窗中地址冒号后的端口和六位配对码，点「配对」。配对成功后，继续填写连接端口。';

  @override
  String get mobileAdbConnectSteps =>
      '首次使用这台 Bridge，请先打开上方「首次配对」。\n已配对时，从「无线调试」主页的「IP 地址和端口」读取冒号后的数字，填在下方，再点「开始远程调试」。Bridge 随后可操作本机，离开本页即结束。';

  @override
  String get mobileAdbSettingsFallback =>
      '请在系统设置中搜索「开发者选项」。若尚未启用，可在「关于手机」中连续点击「版本号」七次。';

  @override
  String get mobileAdbAuthDenied =>
      'Bridge 拒绝了连接。直连时，请先在首页点「授权当前设备」，由 Bridge 主机批准后再试。使用 Relay 时，请检查此设备的 Relay 授权。';

  @override
  String get mobileAdbTitle => 'Android 远程调试';

  @override
  String get mobileAdbInstructions =>
      '请连接 Wi‑Fi。点下方按钮，在开发者选项中找到「无线调试」，打开开关，再点「无线调试」文字进入详情。';

  @override
  String get mobileAdbPairNew => '首次配对';

  @override
  String get mobileAdbPairPort => '配对弹窗中的端口';

  @override
  String get mobileAdbConnectPort => '无线调试主页上的连接端口';

  @override
  String get mobileAdbCode => '六位配对码';

  @override
  String get mobileAdbStop => '停止';

  @override
  String get mobileAdbPair => '配对';

  @override
  String get mobileAdbStart => '开始远程调试';

  @override
  String get mobileAdbCapture => '截取设备屏幕';

  @override
  String get mobileAdbInvalid => '请检查端口和配对码';

  @override
  String get mobileAdbOpening => '正在连接…';

  @override
  String get mobileAdbPaired => '配对成功。请输入无线调试主页上的连接端口。';

  @override
  String get mobileAdbClosed => '连接已关闭';

  @override
  String get mobileAdbStopped => '已停止';

  @override
  String mobileAdbConnected(String device) {
    return 'Bridge 已连接设备 $device';
  }

  @override
  String mobileAdbFailed(String error) {
    return '连接失败：$error';
  }

  @override
  String get deviceAccessBackgroundRelayRequest =>
      '有待处理的 Relay 访问申请。打开 Omni Code 查看。';

  @override
  String get deviceAccessBackgroundRequest => '有一条待处理的直连申请。打开 Omni Code 核对详情。';

  @override
  String get directScanAmbiguous => '检测到多个 Bridge 地址。请只对准要连接的设备二维码。';

  @override
  String get deviceAccessAllowDirect => '允许直连';

  @override
  String get deviceAccessAllowRelay => '允许 Relay 访问';

  @override
  String get deviceAccessRejectRequest => '拒绝申请';

  @override
  String get deviceAccessNotProvided => '未提供';

  @override
  String deviceAccessNewRelayRequest(String device, String service) {
    return '$device 申请通过 Relay 访问 $service。';
  }

  @override
  String deviceAccessNewRequest(String device) {
    return '$device 申请直连访问这台设备。';
  }

  @override
  String get deviceAccessRequestMissing => '这台设备已没有该申请的记录。';

  @override
  String get directCodeNetworkError => '未能读取本机网络地址。可以重试，或在申请设备上手填 Bridge 地址。';

  @override
  String get directReapply => '再次申请访问';

  @override
  String get deviceAccessRemoved => '已移除授权';

  @override
  String get deviceAccessLocalSection => '本机访问';

  @override
  String get deviceAccessOsUser => '使用当前系统用户的权限，无需设备配对。';

  @override
  String get deviceAccessLegacyDirect => '此客户端的旧版直连授权';

  @override
  String get deviceAccessOtherSection => '远程授权';

  @override
  String get deviceAccessRevokeAll => '撤销全部远程授权';

  @override
  String deviceAccessBulkWarning(int count) {
    return '撤销 $count 条远程直连和 Relay 授权？本机访问不受影响。待处理申请和设备封禁不受影响。';
  }

  @override
  String deviceAccessBulkResult(int confirmed, int remaining) {
    return '已确认撤销 $confirmed 条，尚未确认 $remaining 条。';
  }

  @override
  String deviceAccessApprovedResult(String device, String target) {
    return '已允许 $device 的访问申请（$target）。';
  }

  @override
  String deviceAccessRejectedResult(String device, String target) {
    return '已拒绝 $device 的访问申请（$target）。';
  }

  @override
  String get deviceAccessIdentifier => '设备标识';

  @override
  String get deviceAccessTargetLabel => '访问目标';

  @override
  String get deviceAccessThisDevice => '这台设备';

  @override
  String get deviceAccessScopeTitle => '允许后的访问范围';

  @override
  String deviceAccessQueueDeadline(String time) {
    return '$time 到期';
  }

  @override
  String deviceAccessRelayAllow(String device, String service) {
    return '允许『$device』通过 Relay 访问『$service』吗？';
  }

  @override
  String get directSubmitRequest => '向这台 Bridge 申请访问';

  @override
  String get directSwitchSeparate => '请先保存或放弃审批设置，再切换 Bridge。';

  @override
  String get directScanTitle => '扫描连接二维码';

  @override
  String get directScanGuide => '扫描目标电脑显示的连接码。扫码只回填 Bridge 地址，不会提交访问申请。';

  @override
  String get directScanInvalid => '这不是 Bridge 连接地址。请扫描连接二维码或手填地址。';

  @override
  String get directScanManual => '手动输入地址';

  @override
  String get directScanDenied => '未获得相机权限，仍可手动输入 Bridge 地址。';

  @override
  String get directScanUnavailable => '相机不可用，请手动输入 Bridge 地址。';

  @override
  String get directCodePortError => '请输入 1 至 65535 之间的端口。';

  @override
  String get directConnectionCode => '显示连接二维码';

  @override
  String get directConnectHere => '连接这台设备';

  @override
  String get directCodeGuide =>
      '选择申请设备可达的地址，并核对 Bridge 端口。在另一台设备扫码或手填下方地址；扫码不会授予权限，也不会提交申请。';

  @override
  String get directCodeNetwork => '网络地址';

  @override
  String get directCodePort => 'Bridge 端口';

  @override
  String get directCodeNoNetwork =>
      '没有可用的本机 IPv4 地址。请连接网络后重试，也可在申请设备上手填 Bridge 地址。';

  @override
  String get deviceAccessRequestedAt => '申请时间';

  @override
  String get deviceAccessEnable => '启用直连';

  @override
  String get deviceAccessDisable => '禁用直连';

  @override
  String get deviceAccessRemove => '移除授权';

  @override
  String get deviceAccessDisabled => '已禁用';

  @override
  String get deviceAccessEnabled => '已启用';

  @override
  String deviceAccessGrantTarget(String device) {
    return '$device · 直连 → 这台电脑';
  }

  @override
  String get deviceAccessRemoveHint => '移除后需要重新申请。其他连接方式、项目和已受理的任务不受影响。';

  @override
  String get deviceAccessTitle => '设备访问';

  @override
  String get deviceAccessLocal => '管理这台电脑及其 Relay 服务的访问权限';

  @override
  String get deviceAccessRelayUnavailable => '未能更新 Relay 记录，请刷新核对服务状态。';

  @override
  String get deviceAccessRelayScope =>
      '允许后，这台设备可以查看该服务下当前及以后对该身份开放的项目、阅读会话并发起任务。不授予直连访问或设备授权管理权。';

  @override
  String get deviceAccessPending => '待处理';

  @override
  String get deviceAccessRecords => '授权记录';

  @override
  String get deviceAccessNoPending => '没有待处理申请';

  @override
  String get deviceAccessNoPendingHint => '新的设备访问申请会显示在这里。';

  @override
  String get deviceAccessNoGrants => '暂无已授权设备';

  @override
  String get deviceAccessDirect => '直连';

  @override
  String get deviceAccessUnknownDevice => '未知设备';

  @override
  String get deviceAccessScope =>
      '允许后，这台设备可以查看这台电脑上当前及以后对该身份开放的项目、阅读会话并发起任务。不授予设备授权管理权。';

  @override
  String deviceAccessAllowPrompt(String device) {
    return '允许『$device』直连访问这台设备吗？';
  }

  @override
  String get directRequestTitle => '直连访问申请';

  @override
  String get directRequestPending => '待批准';

  @override
  String get directRequestApproved => '已允许';

  @override
  String get directRequestRejected => '已拒绝';

  @override
  String get directRequestExpired => '已过期';

  @override
  String get directRequestWithdrawn => '已撤回';

  @override
  String get directRequestWithdraw => '撤回申请';

  @override
  String get directRequestUnknown => '状态尚未确认，请刷新核对。';

  @override
  String get directRequestDeadline => '到期时间';

  @override
  String get approvalMode => '审批模式';

  @override
  String get approvalModeManual => '手动审批';

  @override
  String get approvalModeSmart => '智能审批';

  @override
  String get approvalModeAuto => '自动批准';

  @override
  String get approvalModeManualDescription => '工具请求授权时由你确认。';

  @override
  String get approvalModeSmartDescription => '规则和已配置的 AI 辅助审批，拿不准时交给你。';

  @override
  String get approvalModeAutoDescription => '自动放行所有可处理的工具审批，包括高风险操作。';

  @override
  String get approvalModeSaveFailed => '审批模式保存失败，请重试。';

  @override
  String get recentSessionsScope => '最近会话范围';

  @override
  String get recentSessionsCurrentProject => '当前项目';

  @override
  String get recentSessionsAllProjects => '所有项目';

  @override
  String get acceptanceRequestTimedOutTitle => '等待验收服务超时';

  @override
  String get acceptanceRequestTimedOutHint =>
      '等待已超过 10 分钟。任务可能仍在后台运行，请先刷新状态，确认后再决定是否重新开始。';

  @override
  String get acceptanceRequestFailedTitle => '暂时无法完成验收操作';

  @override
  String get acceptanceRequestFailedHint =>
      '请检查与 Bridge 的连接，然后刷新状态重试。已有验收记录会保留。';

  @override
  String get acceptanceRefreshStatus => '刷新状态';

  @override
  String get acceptanceRetryRun => '重试验收';

  @override
  String get acceptanceErrorDetails => '查看错误详情';

  @override
  String get appTitle => 'Omni Code';

  @override
  String get settingsConnectionCategory => '连接与设备';

  @override
  String get settingsConnectionCategoryDescription => '直连、Relay、设备授权';

  @override
  String get settingsPreferencesCategory => '客户端偏好';

  @override
  String get settingsPreferencesCategoryDescription => '语言、外观、通知和回复';

  @override
  String get settingsToolsCategory => 'Agent 与工具';

  @override
  String get settingsToolsCategoryDescription => '模型、扩展、审批和任务分析';

  @override
  String get settingsSpeechCategory => '语音与验收';

  @override
  String get settingsSpeechCategoryDescription => '语音服务与应用验收';

  @override
  String get settingsDiagnosticsCategory => '版本与诊断';

  @override
  String get settingsDiagnosticsCategoryDescription => '应用更新、诊断和隐私';

  @override
  String get settingsPreferencesScope => '仅在此客户端生效，偏好更改后自动保存。';

  @override
  String get settingsBridgeConnected => '已连接';

  @override
  String get settingsBridgeUnverified => '连接未确认';

  @override
  String get settingsApprovalPending => 'Bridge 未确认写入。重试前先向原 Bridge 核对实际生效值。';

  @override
  String get settingsApprovalCheck => '核对保存结果';

  @override
  String get settingsApprovalRetry => '重试审批设置';

  @override
  String get settingsApprovalDraftTargetChanged =>
      '草稿属于之前的 Bridge 连接。请重新加载审批设置后再编辑。';

  @override
  String get settingsApprovalReload => '重新加载审批设置';

  @override
  String get settingsApprovalPolicyUnavailable =>
      '无法核对当前 Bridge 的审批策略，请重新加载后再编辑。';

  @override
  String get settingsApprovalLocalCopyFailed => 'Bridge 已保存审批设置，客户端副本保存失败。';

  @override
  String get settingsApprovalRetryLocal => '重试保存本机副本';

  @override
  String get settingsDiagnosticDetails => '诊断与错误详情';

  @override
  String get settingsDiagnosticRecheck => '重新检查 Bridge 连接';

  @override
  String get settingsLastError => '最近的设置错误时间（UTC）';

  @override
  String get settingsDiagnosticCopy => '复制诊断摘要';

  @override
  String get settingsDiagnosticConnectionMode => '连接方式';

  @override
  String get settingsDiagnosticReachable => '可读取状态';

  @override
  String get settingsDiagnosticUnavailable => '无法读取状态';

  @override
  String get settingsDiagnosticUnchecked => '尚未检查';

  @override
  String get settingsDiagnosticDirect => '直连';

  @override
  String get settingsDiagnosticBridgeVersion => 'Bridge 版本';

  @override
  String get settingsDiagnosticConnectionError =>
      '连接 Bridge 失败。请确认 Bridge 在线，并检查地址和访问状态。';

  @override
  String get settingsDiagnosticUpdateError => '未能完成更新。请检查发布渠道后重试。';

  @override
  String get settingsDiagnosticSaveError => '设置操作失败。请检查对应设置后重试。';

  @override
  String get settingsRecoveryTitle => '恢复客户端设置';

  @override
  String get settingsRecoveryDescription =>
      '无法读取本机保存的设置。可以恢复上一份备份，或将此客户端的设置恢复为默认值。';

  @override
  String get settingsRecoveryRestore => '恢复备份';

  @override
  String get settingsRecoveryReset => '恢复本机默认值';

  @override
  String get settingsRecoveryUnavailable => '没有可读取的备份。';

  @override
  String get settingsRecoveryFailed => '无法恢复客户端设置，请重试。';

  @override
  String get settingsCompatibilityTitle => 'Bridge 版本不兼容';

  @override
  String get settingsCompatibilityDetails =>
      '可继续查看诊断。更新前暂停对当前 Bridge 的配置、设备授权变更和任务操作。';

  @override
  String get settingsCompatibilityUpdate => '查看更新选项';

  @override
  String get settingsDirectAddress => '直连地址';

  @override
  String get settingsRegenerateClientId => '重新生成客户端 ID';

  @override
  String get settingsRegenerateClientIdWarning => '此客户端将获得新标识。远程直连可能需要重新授权。';

  @override
  String get settingsNotifications => '通知';

  @override
  String get settingsNotificationsSummary => '选择要接收的会话和设备提醒。';

  @override
  String get settingsNotificationInput => '需要输入';

  @override
  String get settingsNotificationReplies => '回复和完成';

  @override
  String get settingsNotificationFailures => '任务失败';

  @override
  String get settingsNotificationDeviceAccess => '设备访问申请';

  @override
  String get settingsNotificationSyncPending => '已在此客户端保存，推送设置仍需同步到当前 Bridge。';

  @override
  String get settingsNotificationTargetUnavailable =>
      '当前 Bridge 无法打开此会话，请检查连接与访问权限。';

  @override
  String get settingsDefaultSessionOptions => '默认 Agent 与模型';

  @override
  String get settingsUseSessionOptions => '使用此组合';

  @override
  String get settingsConfirmSessionOptions => '请确认本次会话使用的推荐 Agent 和模型。';

  @override
  String get settingsSessionOptionsUnavailable =>
      '已保存的 Agent 或模型不可用。请选择替代组合，草稿会保留。';

  @override
  String get settingsNoAvailableAgent => '请先为此 Bridge 配置可用 Agent。';

  @override
  String get settingsDefaultSessionOptionsScope => '仅对当前 Bridge 上的新会话生效。';

  @override
  String get settingsDefaultSessionOptionsUnset => '选择 Agent 与模型';

  @override
  String get settingsDefaultSessionOptionsTargetChanged =>
      'Bridge 已切换。请重新打开设置，为当前 Bridge 选择默认组合。';

  @override
  String get settingsTitle => '设置';

  @override
  String get assistantSection => '助手';

  @override
  String get automaticTaskAnalysis => '自动分析任务';

  @override
  String get automaticTaskAnalysisHelp =>
      '回复完成后，Bridge 在后台识别任务，关闭客户端后仍会运行。关闭此设置也会隐藏任务列表。';

  @override
  String get taskAnalysisPrompt => '任务分析提示词';

  @override
  String get taskAnalysisPromptHelp => '默认只识别开发任务，可自定义识别范围和规则。';

  @override
  String get taskAnalysisPromptEditorHelp =>
      '提示词保存在当前 Bridge，所有客户端共用。下次分析会按新规则重新检查已有任务。清空并保存可恢复默认规则。';

  @override
  String get taskAnalysisPromptReset => '恢复默认';

  @override
  String get taskAnalysisPromptLoading => '正在读取任务分析提示词…';

  @override
  String get save => '保存';

  @override
  String get saving => '保存中...';

  @override
  String get systemSection => '系统';

  @override
  String get languageSection => '语言与外观';

  @override
  String get languageLabel => '应用语言';

  @override
  String get languageSystem => '跟随系统';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageChinese => '中文';

  @override
  String get bridgeSection => 'Bridge';

  @override
  String get bridgeUrlLabel => 'Bridge 地址';

  @override
  String get bridgeHelp =>
      '真机通过 adb reverse 时可直接用 127.0.0.1:8787；局域网访问时填电脑 IP。服务端可按 token 和 client id 放行。';

  @override
  String get appUpdateSection => 'App 更新';

  @override
  String get updateManifestUrlLabel => '更新清单 URL';

  @override
  String get updateTargetVersionLabel => '目标版本号';

  @override
  String get updateTargetVersionHelp =>
      '可选。填写如 0.2.1 这样的版本号后，会下载对应 GitHub Release，而不是最新版本。';

  @override
  String get checkingUpdate => '检查中...';

  @override
  String get checkAppUpdate => '检查 App 更新';

  @override
  String get updateHelp =>
      '默认从官方 GitHub Release 的更新清单检查新版本。你也可以手动填写自定义清单 URL，包括自托管 Bridge 的 manifest。发现新版本后会打开下载链接，由系统完成安装。';

  @override
  String get speechSection => '语音服务';

  @override
  String get ttsProviderLabel => 'TTS Provider';

  @override
  String get asrProviderLabel => 'ASR Provider';

  @override
  String get bridgeCloudProxy => 'Bridge / 云端中转';

  @override
  String get apiKey => 'API Key';

  @override
  String get appId => 'App ID';

  @override
  String get secretId => 'Secret ID';

  @override
  String get secretKey => 'Secret Key';

  @override
  String get baseUrl => 'Base URL';

  @override
  String get aiApprovalSection => 'AI 审批';

  @override
  String get enableAiApproval => '启用 AI 辅助审批';

  @override
  String get enableAiApprovalSubtitle => '使用已配置的模型判断低风险命令';

  @override
  String get aiApprovalModel => '审批模型';

  @override
  String get aiApprovalProvider => '审批模型服务';

  @override
  String get loadingApprovalModels => '正在加载模型...';

  @override
  String get approvalModelsLoadFailed => '无法获取模型，已显示配置中的默认值';

  @override
  String get noApprovalModels => '该模型服务没有返回可用模型';

  @override
  String get loadingModelProviders => '正在加载已配置模型...';

  @override
  String get noConfiguredModels => '请先配置并启用一个模型服务';

  @override
  String get modelProvidersLoadFailed => '无法加载已配置模型';

  @override
  String get selectAiApprovalModel => '请选择审批模型';

  @override
  String get aiApprovalMaxRisk => '自动放行最高风险';

  @override
  String get aiApprovalHelp =>
      '保存后会同步到当前 Bridge。建议保持 Low；高风险、调用失败或命中硬阻断规则仍会回退到手机人工审批。';

  @override
  String get aiApprovalPrompt => '全局审批 Prompt';

  @override
  String get aiApprovalPromptHint => '添加适用于所有项目的审批判断规则';

  @override
  String get aiApprovalPromptEntrySubtitle => '修改自动审批判断使用的指令';

  @override
  String get projectAiApprovalPrompt => '项目级审批 Prompt';

  @override
  String get projectAiApprovalPromptHint => '添加仅适用于当前项目的审批判断规则';

  @override
  String get alwaysAllowedCommands => '始终允许的命令';

  @override
  String get alwaysAllow => '总是允许';

  @override
  String get autoApprovalAiReviewTitle => 'AI 建议由你确认';

  @override
  String get autoApprovalRiskThresholdTitle => '风险超过自动审批范围';

  @override
  String get autoApprovalHardBlockTitle => '命中安全阻断规则';

  @override
  String get autoApprovalReviewFailedTitle => '自动审批暂时不可用';

  @override
  String get autoApprovalHardBlockReason => '该命令会影响受保护或项目范围外的资源，需要由你确认。';

  @override
  String get autoApprovalReviewFailedReason => '审批模型未能完成判断，因此这次交由你确认。';

  @override
  String get projectApprovalSettingsSaved => '项目审批设置已保存';

  @override
  String get riskLow => 'Low';

  @override
  String get riskMedium => 'Medium';

  @override
  String get riskHigh => 'High';

  @override
  String get autoSpeakReplies => '自动播报 Agent 回复';

  @override
  String get autoSpeakRepliesSubtitle => 'AI 回复完成后自动开始播报';

  @override
  String get speechPlaybackPrompt => '为语音播报优化回复';

  @override
  String get trimAsrSilence => '上传前裁剪静音';

  @override
  String get trimAsrSilenceHelp => '实时识别和录音转写会先在本地检测人声。短停顿照常保留，长停顿只上传约 1 秒静音。';

  @override
  String get speechPlaybackPromptSubtitle =>
      '当回复会被朗读时，提醒 Agent 避免返回不适合朗读的内容；如果你明确要求，仍会返回。';

  @override
  String get compressReplies => '压缩 AI 回复';

  @override
  String get compressRepliesSubtitle => '开启后，新建会话会要求 AI 简短说明做了什么';

  @override
  String get compressReplyMaxChars => '压缩回复最大字数';

  @override
  String settingsReplyLimitValue(int count) {
    return '$count 字符';
  }

  @override
  String get settingsReplyLimitInvalid => '请输入正整数。';

  @override
  String get settingsSaved => '设置已保存';

  @override
  String get connectingBridge => '连接中...';

  @override
  String get settingsReconnectBridge => '重新连接 Bridge';

  @override
  String get settingsSavedBridgeConnected => '设置已保存，已连接 Bridge。';

  @override
  String get settingsSavedBridgeAuthorizationRequired =>
      'Bridge 地址已保存，请在首页授权此设备。';

  @override
  String settingsSavedBridgeConnectionFailed(Object error) {
    return 'Bridge 地址已保存，但连接失败：$error';
  }

  @override
  String get bridgeConnectionTimedOut => '连接超时，请检查 Bridge 地址和网络，再点击保存重试。';

  @override
  String settingsSaveFailed(Object error) {
    return '保存设置失败：$error';
  }

  @override
  String alreadyLatestVersion(Object version) {
    return '已是最新版本：$version';
  }

  @override
  String newVersionFound(Object versionName) {
    return '发现新版本 $versionName';
  }

  @override
  String targetVersionReady(Object versionName) {
    return '版本 $versionName 已可下载';
  }

  @override
  String targetVersionNotFound(Object version) {
    return '未找到或无法下载版本 $version';
  }

  @override
  String get targetVersionDowngradeWarning =>
      '如果这是比当前已安装版本更旧的包，Android 可能会拦截降级安装。';

  @override
  String currentVersion(Object version) {
    return '当前版本：$version';
  }

  @override
  String get later => '稍后';

  @override
  String get updateNow => '立即更新';

  @override
  String get downloadingUpdate => '正在下载更新';

  @override
  String downloadedBytes(Object received) {
    return '已下载 $received';
  }

  @override
  String downloadProgress(Object received, Object total) {
    return '$received / $total';
  }

  @override
  String get homeManageByProject => '按项目管理 Codex';

  @override
  String homeBridgeAddress(Object address) {
    return '当前 bridge 地址：$address';
  }

  @override
  String get homeIntro => '先进入项目，再选择已有会话或在该项目下新开 Codex 会话。';

  @override
  String get projectsTitle => '项目';

  @override
  String get selectProject => '选择项目';

  @override
  String get createProject => '创建项目';

  @override
  String get createNewProject => '创建新项目';

  @override
  String get newProject => '新建项目';

  @override
  String get retry => '重试';

  @override
  String get changeBridge => '更换 Bridge';

  @override
  String get editMessage => '编辑';

  @override
  String get withdrawMessage => '撤回';

  @override
  String get removeMessage => '移除消息';

  @override
  String projectCount(int count) {
    return '$count 个会话';
  }

  @override
  String sessionCount(int count) {
    return '$count 个会话';
  }

  @override
  String projectsCount(int count) {
    return '$count 个项目';
  }

  @override
  String projectUpdatedAt(Object time) {
    return '最近更新 $time';
  }

  @override
  String loadProjectsFailed(Object error) {
    return '加载项目失败：$error';
  }

  @override
  String get noProjectsYet => '当前没有项目';

  @override
  String get noProjectsHelp => '先创建一个项目，填写本机代码目录，然后在项目内新开或恢复 Codex 会话。';

  @override
  String get projectName => '项目名';

  @override
  String get localPath => '本机目录路径';

  @override
  String get cancel => '取消';

  @override
  String get projectIntro => '进入任一会话即可继续历史上下文，也可以在当前项目下创建一个新的 Codex 会话。';

  @override
  String get homePrompt => '远程代理控制台';

  @override
  String get homeCreateProjectHint => '添加本地代码目录';

  @override
  String get homeBrowseProjects => '浏览全部';

  @override
  String get searchSessions => '搜索会话标题或摘要';

  @override
  String get searchProjects => '搜索项目名或路径';

  @override
  String get noSearchResultsTitle => '没有匹配结果';

  @override
  String get noSearchResultsBody => '换一个项目名、路径、会话标题或摘要再试试。';

  @override
  String get themeSection => '主题';

  @override
  String get themeFollowSystem => '跟随系统';

  @override
  String get themeLight => '浅色';

  @override
  String get themeDark => '深色';

  @override
  String get sessionsTitle => '最近';

  @override
  String get recentSessionsTitle => '最近会话';

  @override
  String loadSessionsFailed(Object error) {
    return '加载会话失败：$error';
  }

  @override
  String sessionUpdatedAtWithAgent(Object agent, Object time) {
    return '$agent · 最近更新 $time';
  }

  @override
  String forkedFromSession(Object source) {
    return 'Fork 来源：$source';
  }

  @override
  String loadMoreSessions(int count) {
    return '加载更多 ($count 条)';
  }

  @override
  String get loadMoreSessionsLabel => '加载更多';

  @override
  String get newSession => '新会话';

  @override
  String get sessionStatusIdle => '空闲';

  @override
  String get sessionStatusRunning => '回复中';

  @override
  String get sessionStatusAwaitingApproval => '待审批';

  @override
  String get sessionStatusInterrupted => '已中断';

  @override
  String get sessionStatusWaiting => '等待中';

  @override
  String get sessionStatusFailed => '失败';

  @override
  String get noSessionsYet => '当前项目还没有会话';

  @override
  String get noSessionsHelp => '新开一个 Codex 会话后，后续可以回到这个项目继续进入同一条历史会话。';

  @override
  String get noSessionsMatched => '没有匹配的会话，换个关键词试试。';

  @override
  String get sessionTitleOptional => '会话标题（可选）';

  @override
  String get agentLabel => 'Agent';

  @override
  String get agentInstalledStatus => '已安装';

  @override
  String get agentNotInstalledStatus => '未安装';

  @override
  String get installAgent => '安装 Agent';

  @override
  String get installingAgent => '安装中...';

  @override
  String get create => '创建';

  @override
  String get creatingSession => '正在创建会话...';

  @override
  String get waitingApprovalProcessing => '正在等待审批处理...';

  @override
  String get waitingApprovalListening => '正在等待批准...';

  @override
  String get connectHeader => '连接 Bridge';

  @override
  String get connectPrompt => '先连接 Bridge 再开始。';

  @override
  String get connectWelcomeTitle => '欢迎使用 Omni Code';

  @override
  String get connectWelcomeBody => '先在电脑上运行 Bridge 服务，然后授权此设备，以便打开项目并继续会话。';

  @override
  String get connectDesktopWelcomeBody => '选择在这台电脑上安装 Bridge，或连接已经运行的 Bridge。';

  @override
  String get connectExistingBridgeTitle => '连接已有 Bridge';

  @override
  String get connectExistingBridgeBody =>
      '输入这台电脑或其他电脑上已运行的 Bridge 地址，然后授权当前设备。';

  @override
  String get localBridgeTitle => '在这台电脑上运行 Bridge';

  @override
  String get localBridgeBody =>
      '一键下载安装、启动并连接 Bridge，同时设置登录电脑后自动启动。关闭客户端后，Bridge 仍会在后台运行。';

  @override
  String get localBridgeInstallAction => '一键安装并启用自启动';

  @override
  String get localBridgeChecking => '正在检查本机环境…';

  @override
  String get localBridgeDownloading => '正在下载 Bridge…';

  @override
  String get localBridgeInstalling => '正在校验并安装…';

  @override
  String get localBridgeConfiguring => '正在配置自动启动…';

  @override
  String get localBridgeStarting => '正在启动 Bridge…';

  @override
  String get localBridgeAuthorizing => '正在授权并连接…';

  @override
  String get localBridgeExistingError =>
      '本机 8787 端口已有服务运行。请使用下方“连接已有 Bridge”，避免重复安装和启动。';

  @override
  String get localBridgeIncompatibleError =>
      '当前 Bridge 版本与客户端不兼容。请升级到兼容版本，或通过 Agent 继续处理。';

  @override
  String localBridgeNoCompatibleRelease(String version) {
    return 'GitHub 上没有找到满足最低版本要求（$version）的 Bridge 发行版。';
  }

  @override
  String get localBridgeVersionCheckFailed => '无法通过 --version 读取本机 Bridge 的版本。';

  @override
  String localBridgeVersionTooOld(String version) {
    return '本机 Bridge 版本低于 $version。请升级 Bridge 后重试。';
  }

  @override
  String get localBridgeWorkspaceAgentUnavailable =>
      '正在运行的 Bridge 不支持 /workspace-agent 接口。如果已经升级，请重启 Bridge 服务。';

  @override
  String get localBridgeDownloadError =>
      '未能下载适合此电脑的 Bridge 安装包。请检查 GitHub 网络连接后重试。';

  @override
  String get localBridgeVerifyError => '安装包校验未通过或缺少校验信息，尚未运行。请重试下载。';

  @override
  String get localBridgeInstallError =>
      '安装未完成。请检查用户目录的写入权限，以及安装包是否兼容当前系统，然后重试。';

  @override
  String get localBridgeStartupError =>
      'Bridge 尚未成功启动。请检查用户目录下 .omni-code-bridge 中的日志及系统启动项权限，然后重试。';

  @override
  String get localBridgeAuthError =>
      'Bridge 已安装，但本机授权未完成。请重试，或使用“连接已有 Bridge”完成授权。';

  @override
  String get localBridgeUnsupportedError =>
      '暂不支持在此系统或处理器上自动安装 Bridge。请连接已有 Bridge。';

  @override
  String get localBridgeBusyError => '另一个窗口正在安装 Bridge，请等待安装完成后重试。';

  @override
  String get bridgeAgentContinue => '通过 Agent 继续';

  @override
  String get bridgeAgentTitle => 'Agent 辅助安装 Bridge';

  @override
  String get bridgeAgentIntro =>
      '使用你配置的模型分析失败信息和本机诊断，并继续协助安装。修复命令会先展示给你，点击执行后才会运行。';

  @override
  String get bridgeAgentConfigureModel => '配置辅助模型';

  @override
  String get bridgeAgentSaveAndContinue => '保存并继续';

  @override
  String get bridgeAgentInvalidUrl => '请输入有效的 HTTP 或 HTTPS 接口地址，不含账号、查询参数或片段。';

  @override
  String get bridgeAgentChooseModel => '选择辅助模型';

  @override
  String get bridgeAgentInitialRequest =>
      '请分析刚才的安装失败，帮助我安装并启动本机 Bridge、设置登录后自启动，然后连接当前客户端。';

  @override
  String get bridgeAgentModelRequired =>
      '还没有可用的模型配置。请先填写接口地址、凭证和具体模型，保存后会自动继续。';

  @override
  String get bridgeAgentSaveError => '模型配置未能保存，请检查本地设置存储权限后重试。';

  @override
  String get bridgeAgentAuthError => '模型接口拒绝了请求。请检查 API Key、账号权限和接口格式。';

  @override
  String get bridgeAgentRateLimit => '模型接口暂时限流，请稍后重试或选择其他模型。';

  @override
  String get bridgeAgentTurnLimit => '本轮已达到自动分析步数上限。你可以补充信息，让 Agent 继续。';

  @override
  String get bridgeAgentRequestError => '未能完成模型请求。请检查网络、接口地址、模型名称和接口格式后重试。';

  @override
  String get bridgeAgentRunCommand => '执行此命令';

  @override
  String get bridgeAgentDeclineCommand => '不执行';

  @override
  String get bridgeAgentMessageHint => '补充环境信息，或告诉 Agent 下一步…';

  @override
  String get bridgeAgentActionDone => '本机操作已完成。';

  @override
  String get bridgeAgentCommandSkipped => '已跳过此命令，Agent 将继续分析其他办法。';

  @override
  String get bridgeAgentActionFailed => '本机操作未完成，Agent 将根据失败信息继续分析。';

  @override
  String get connectBridgeHint => '如果手机和电脑在同一个局域网，请使用电脑 IP。';

  @override
  String get connectDownloadTitle => '下载 Bridge 服务';

  @override
  String get connectDownloadBody => '请在托管本地项目的电脑上，从 GitHub 获取该服务。';

  @override
  String get connectDownloadRepo =>
      'github.com/omni-stream-ai/omni-code-bridge';

  @override
  String get authorizeThisDevice => '授权当前设备';

  @override
  String get connectNextStep => '下一步：审批页';

  @override
  String get backToWelcome => '返回欢迎页';

  @override
  String get waitingApprovalHeader => '授权';

  @override
  String get waitingApprovalHeaderSubtitle => '在 Bridge 主机上批准此设备。';

  @override
  String get turnPausedWaiting => '本轮已暂停，正在等待后续结果...';

  @override
  String get speechReadyStatus => '录音转写已就绪';

  @override
  String get waitingProcessApproval => '等待处理审批...';

  @override
  String get stopReply => '停止回答';

  @override
  String get sessionStopPending => '正在确认是否已停止';

  @override
  String get sessionStopRejected => '未能停止这一轮';

  @override
  String get sessionReplyRecordIncomplete => '执行记录可能不完整';

  @override
  String get openVisualization => '打开可视化';

  @override
  String get sessionCompletedWithoutFinalReply => '已完成，本轮没有最终答复';

  @override
  String get sessionAnswerPending => '正在确认是否已收到答复';

  @override
  String get sessionAnswerRejected => '答复尚未被接收';

  @override
  String get sessionTerminalBusy => '终端正在使用此会话';

  @override
  String get sessionTerminalBusyDetail => '终端退出此会话后，输入框会自动恢复。';

  @override
  String get sessionFork => 'Fork';

  @override
  String sessionForkFailed(String error) {
    return '无法 Fork 此会话：$error';
  }

  @override
  String get messageInputHint => '输入任务，例如：帮我检查最近一次构建失败原因';

  @override
  String get stopVoice => '停止语音';

  @override
  String get voiceInput => '语音输入';

  @override
  String get keyboardInput => '键盘输入';

  @override
  String get voiceHoldToTalk => '按住说话';

  @override
  String get voiceHoldRecording => '正在聆听...';

  @override
  String get voiceHoldSlideUpHint => '上滑可转文字或取消';

  @override
  String get voiceHoldReleaseHint => '左侧松手转文字，右侧松手取消';

  @override
  String get voiceHoldReleaseToText => '转文字';

  @override
  String get voiceHoldReleaseCancel => '取消';

  @override
  String get voiceChatTitle => '通话模式';

  @override
  String get callModeListening => '可以开始说了，我正在听';

  @override
  String get callModePreparingListening => '正在准备麦克风';

  @override
  String get callModeSpeaking => '正在语音回复';

  @override
  String get callModeWorking => '正在思考你的请求';

  @override
  String get callModeIdleSubtitle => '直接说就行，我会自动听、自动发、再把回复念给你。';

  @override
  String get callModePreparingListeningLabel => '正在准备监听';

  @override
  String get callModePreparingListeningDetail => '麦克风和语音识别正在启动，这时说话可能还不会被捕获。';

  @override
  String get callModeListeningReadyLabel => '正在监听';

  @override
  String get callModeListeningReadyDetail => '可以直接开始说，识别内容会实时显示在这里。';

  @override
  String get callModeWaitingWakeWordLabel => '等待唤醒词';

  @override
  String get callModeWaitingWakeWordDetail => '请把设置里的唤醒词放在这句话的开头或结尾，中间命中会被忽略。';

  @override
  String get callModeWakeWordDetectedLabel => '已检测到唤醒词';

  @override
  String get callModeWakeWordDetectedDetail => '在呢。下一句话会被识别并发送。';

  @override
  String get callModeWakeWordAck => '在呢';

  @override
  String get callModeCommandAccepted => '让我思考一下';

  @override
  String callModeRejectedSpeakerTranscript(String transcript) {
    return '$transcript（非指定说话人）';
  }

  @override
  String callModeRejectedWakeWordTranscript(String transcript) {
    return '$transcript（未匹配唤醒词）';
  }

  @override
  String get callModeSpeechDetectedLabel => '检测到你在说话';

  @override
  String get callModeSpeechDetectedDetail => '继续自然说下去，系统会持续补全这句内容。';

  @override
  String get callModeWaitingForPauseLabel => '等待你这句话结束';

  @override
  String get callModeWaitingForPauseDetail => '你停顿一会儿后，这句会自动发送，无需手动点按钮。';

  @override
  String get callModeOpenChatHistory => '查看对话记录';

  @override
  String get showCallModeSubtitles => '显示字幕';

  @override
  String get hideCallModeSubtitles => '隐藏字幕';

  @override
  String get startCallMode => '开启通话模式';

  @override
  String get stopCallMode => '停止通话模式';

  @override
  String get callModeUnavailable => '语音服务尚未初始化完成，暂时无法使用通话模式。';

  @override
  String get callModeRequiresStreamingAsr =>
      '通话模式需要 Omni Bridge Local 或实时 ASR 插件。';

  @override
  String get callModeSection => '通话设置';

  @override
  String get callModeAllowInterruptionsLabel => '允许说话打断回复';

  @override
  String get callModeAllowInterruptionsHelp =>
      '开启后，通话模式下如果你在回复播报过程中再次开口，会停止当前语音回复并接管这一轮。';

  @override
  String get callModeSpeechPauseLabel => '停顿判定时长';

  @override
  String get callModeSpeechPauseHelp =>
      '检测到静音后，等待多少毫秒自动发送当前这句。建议范围：600-2400 ms。';

  @override
  String callModeSpeechPauseRangeError(int min, int max) {
    return '请输入 $min-$max ms 之间的数值。';
  }

  @override
  String get callModeSpeechPauseBridgeOnlyHint =>
      '这个停顿时长目前会精确作用在 Omni Bridge Local 的实时通话模式上。其他 ASR 提供方可能仍使用各自内置的停顿策略。';

  @override
  String get callModeWakeWordLabel => '需要唤醒词';

  @override
  String get callModeWakeWordHelp =>
      '开启后，Omni Bridge Local 会先用本地关键词检测器识别唤醒词，再处理实时语音。不支持的短语会返回配置错误。';

  @override
  String get callModeWakeWordsLabel => '唤醒词';

  @override
  String get callModeWakeWordsHelp =>
      '多个短语用逗号分隔。支持英文短语和数字声调拼音，例如 ou1 mi3，会自动转换为模型 token；不支持直接输入汉字。';

  @override
  String get callModeWakeWordsEmptyError => '请至少输入一个唤醒词。';

  @override
  String callModeWakeWordsUnsupportedError(String wakeWord, String example) {
    return '本地唤醒词模型不支持“$wakeWord”。请使用英文短语、数字声调拼音或模型 token 序列，例如“$example”。';
  }

  @override
  String get callModeWakeWordModelUnsupported => '当前语音模型不支持唤醒词，已自动关闭唤醒词功能。';

  @override
  String get send => '发送';

  @override
  String get imageAttachment => '上传文件或图片';

  @override
  String get previewImage => '预览';

  @override
  String get imagePreviewTitle => '图片预览';

  @override
  String get imagePreviewLoadFailed => '加载图片预览失败';

  @override
  String get imagePreviewBgDark => '深色';

  @override
  String get imagePreviewBgLight => '浅色';

  @override
  String get imagePreviewBgChecker => '棋盘格';

  @override
  String agentAwaitingPermission(Object agent) {
    return '$agent 等待权限确认';
  }

  @override
  String get desktopOnlyApproval => '这个请求当前只能在桌面端处理。';

  @override
  String get approve => '允许';

  @override
  String get approveForSession => '本会话允许';

  @override
  String get reject => '拒绝';

  @override
  String get processing => '处理中...';

  @override
  String get toolActivity => '工具过程';

  @override
  String get working => '工作中...';

  @override
  String get stopPlayback => '停止播报';

  @override
  String get playback => '播报';

  @override
  String createSessionFailed(Object error) {
    return '创建会话失败：$error';
  }

  @override
  String loadMessagesFailed(Object error) {
    return '加载消息失败：$error';
  }

  @override
  String restoreSessionFailed(Object error) {
    return '恢复会话失败：$error';
  }

  @override
  String approvalSubmitFailed(Object error) {
    return '审批提交失败：$error';
  }

  @override
  String get approvalAccepted => '审批已允许';

  @override
  String get approvalAcceptedForSession => '当前会话已允许后续同类请求';

  @override
  String get approvalAlwaysAllow => '已永久允许此类请求';

  @override
  String get approvalRejected => '审批已拒绝';

  @override
  String get approvalCancelled => '审批已取消';

  @override
  String get microphonePermissionMissing => '当前设备没有录音权限';

  @override
  String recordingInitFailed(Object error) {
    return '录音初始化超时或失败：$error';
  }

  @override
  String ttsFailed(Object error) {
    return 'TTS 失败：$error';
  }

  @override
  String get ttsAudioLinkUnavailable => '语音服务没有返回可用的音频链接，请重新生成。';

  @override
  String get ttsAudioDataMissing => '语音服务没有返回音频，请重新合成。';

  @override
  String get doubaoTtsVoiceResourceMismatch =>
      '音色 ID 与所选播报模型不匹配。请在豆包语音设置中填写该模型支持的音色 ID。';

  @override
  String ttsAudioDownloadFailed(int statusCode) {
    return '下载生成的音频失败（HTTP $statusCode），请重新生成。';
  }

  @override
  String ttsInitFailed(Object error) {
    return 'TTS 初始化超时或失败：$error';
  }

  @override
  String get reinitializingRecording => '正在重新初始化录音...';

  @override
  String get recordingInProgress => '正在录音，点击一次停止并转写...';

  @override
  String startRecordingFailed(Object error) {
    return '启动录音失败：$error';
  }

  @override
  String stopRecordingFailed(Object error) {
    return '停止录音失败：$error';
  }

  @override
  String get uploadingAudio => '正在上传音频并转写...';

  @override
  String get recordingFileMissing => '没有拿到录音文件';

  @override
  String get voiceTranscriptionComplete => '语音转写完成';

  @override
  String voiceTranscriptionFailed(Object error) {
    return '语音转写失败：$error';
  }

  @override
  String get voiceTokenPlanStreamingUnsupported =>
      'Token 套餐暂不支持流式语音识别，请在千问语音设置中改用非实时转写。';

  @override
  String get voiceHarnessMcpStreamingUnsupported =>
      'Harness MCP 赠送额度仅支持语音合成，实时识别请改用 Token 套餐或业务空间 API。';

  @override
  String get voiceHarnessMcpAsrUnsupported =>
      'Harness MCP 赠送额度仅支持语音合成，录音转写请改用 Token 套餐或业务空间 API。';

  @override
  String get voiceHarnessMcpKeyRequired =>
      'Harness MCP 需要使用 sk- 开头的 API Key，不能使用 sk-sp- Key。';

  @override
  String get voiceMcpApiKeyRequired => '请先在千问语音插件中填写 sk- 开头的百炼 API Key。';

  @override
  String voiceMcpFailed(Object error) {
    return 'MCP 语音请求失败：$error';
  }

  @override
  String get reinitializingTts => '正在重新初始化 TTS...';

  @override
  String get requestingTts => '正在请求 TTS 播报...';

  @override
  String ttsPlaybackFailed(Object error) {
    return 'TTS 播报失败：$error';
  }

  @override
  String get sessionStillCreating => '会话还在创建中，请稍候';

  @override
  String get sessionStillRunning => '当前会话还在处理中，请等这一轮结束后再发送';

  @override
  String get messageInputRequired => '请先输入内容或使用语音识别';

  @override
  String sendFailed(Object error) {
    return '发送失败：$error';
  }

  @override
  String get replyStopped => '已停止本次回答';

  @override
  String get allToolActivity => '全部工具过程';

  @override
  String get close => '关闭';

  @override
  String get minimizeWindow => '最小化窗口';

  @override
  String get maximizeWindow => '最大化窗口';

  @override
  String get restoreWindow => '还原窗口';

  @override
  String get toolActivityDetail => '工具过程详情';

  @override
  String get detailType => '类型';

  @override
  String get detailPhase => '阶段';

  @override
  String get detailContent => '内容';

  @override
  String get detailItems => '条目';

  @override
  String get detailExtra => '补充';

  @override
  String get detailRawContent => '原始内容';

  @override
  String get toolKindCommand => '命令';

  @override
  String get toolKindFile => '文件变更';

  @override
  String get toolKindTodo => 'Todo';

  @override
  String get toolKindPlan => '计划';

  @override
  String get toolKindSearch => '搜索';

  @override
  String get toolKindFetch => '抓取';

  @override
  String get toolKindReasoning => '推理';

  @override
  String get toolKindThread => '线程状态';

  @override
  String get toolKindTurn => '轮次状态';

  @override
  String get toolKindApproval => '审批';

  @override
  String get toolKindDebug => '调试事件';

  @override
  String get toolPrimaryCommand => '命令';

  @override
  String get toolSecondaryResult => '结果';

  @override
  String toolExitCode(Object code) {
    return '退出码 $code';
  }

  @override
  String get toolPrimaryFile => '文件';

  @override
  String get toolSecondaryOtherFiles => '其他文件';

  @override
  String toolMoreFiles(Object count) {
    return '还有 $count 个文件未展开';
  }

  @override
  String get toolPrimaryTodoItems => '条目';

  @override
  String get toolSecondaryOtherItems => '其他条目';

  @override
  String get toolPrimarySteps => '步骤';

  @override
  String get toolSecondaryOtherSteps => '其他步骤';

  @override
  String get toolPrimaryIdentifier => '标识';

  @override
  String get toolSecondaryDetail => '详情';

  @override
  String get phaseRunning => '进行中';

  @override
  String get phaseCompleted => '已完成';

  @override
  String get phaseStarted => '已开始';

  @override
  String get draftPending => '待同步';

  @override
  String get draftQueued => '队列中';

  @override
  String get sendToCurrentTurn => '补充当前轮';

  @override
  String get steeringAwaitingConfirmation => '正在核对补充内容';

  @override
  String get steeringNotAccepted => '补充内容尚未送达';

  @override
  String get steeringQueueInstead => '作为下一轮';

  @override
  String get draftQueuedDescription => '等待 agent 接收这条消息';

  @override
  String get draftFailed => '发送失败，点击重发';

  @override
  String get whisperApiKeyRequired => '请先在设置中填写 Whisper/OpenAI API Key';

  @override
  String whisperAsrRequestFailed(Object statusCode, Object body) {
    return 'Whisper ASR 请求失败 ($statusCode): $body';
  }

  @override
  String get whisperAsrMissingText => 'Whisper ASR 响应缺少 text';

  @override
  String get updateManifestUrlRequired => '请先填写更新清单 URL';

  @override
  String get updateManifestUrlInvalid => '更新清单 URL 无效';

  @override
  String updateCheckHttpFailed(Object statusCode) {
    return '更新检查失败：HTTP $statusCode';
  }

  @override
  String get updateManifestMustBeJson => '更新清单必须是 JSON 对象';

  @override
  String updateCheckFailed(Object error) {
    return '更新检查失败：$error';
  }

  @override
  String get apkUrlInvalid => 'APK 下载地址无效';

  @override
  String get apkDownloadIncomplete => '更新包下载不完整，请重新下载。';

  @override
  String get apkInstallerOpened => '下载完成，请在 Android 系统安装器中完成安装。';

  @override
  String apkDownloadHttpFailed(Object statusCode) {
    return 'APK 下载失败：HTTP $statusCode';
  }

  @override
  String get cannotOpenInstaller => '无法打开系统安装器';

  @override
  String get apkInstallPermissionRequired =>
      '请在 Android 设置中允许 Omni Code 安装应用，再用已下载的更新包重试。';

  @override
  String get apkInvalidPackage => '下载的安装包无法读取，或属于其他应用。';

  @override
  String get updateManifestMissingVersionName => '更新清单缺少 version_name';

  @override
  String get updateManifestInvalidVersionCode => '更新清单 version_code 无效';

  @override
  String get updateManifestMissingApkUrl => '更新清单缺少 apk_url 或 apk_urls';

  @override
  String get copy => '复制';

  @override
  String get copied => '已复制';

  @override
  String get waitingApprovalTitle => '等待批准';

  @override
  String get waitingApprovalBody => '请在 Bridge 主机上批准这次请求。批准后应用会自动继续。';

  @override
  String get waitingApprovalInstallHint => '如果 Bridge 服务尚未运行，请先从 GitHub 下载并启动。';

  @override
  String get waitingApprovalDownloadBridge => '在 GitHub 下载 Bridge 服务';

  @override
  String get waitingApprovalRunCommand => '在 Bridge 主机上运行此命令：';

  @override
  String get waitingApprovalRequestAgain => '重新请求';

  @override
  String voiceInputInitFailed(Object error) {
    return '语音输入初始化超时或失败：$error';
  }

  @override
  String startVoiceInputFailed(Object error) {
    return '启动语音输入失败：$error';
  }

  @override
  String stopVoiceInputFailed(Object error) {
    return '停止语音输入失败：$error';
  }

  @override
  String get voiceInputInProgress => '正在聆听。点击一次停止并转写...';

  @override
  String get reinitializingVoiceInput => '正在重新初始化语音输入...';

  @override
  String get voiceTranscriptionNoResult => '未识别到语音';

  @override
  String get speechSystem => '系统';

  @override
  String get omniBridgeLocal => 'Omni Bridge Local';

  @override
  String get refresh => '刷新';

  @override
  String get refreshing => '刷新中...';

  @override
  String get clear => '清除';

  @override
  String get speechSystemPreferredHelp => '系统可用时默认使用。如需备份可切换到云服务商。';

  @override
  String get systemTtsUnavailableOnLinux =>
      'Linux 系统 TTS 需要 speech-dispatcher（spd-say）或 espeak-ng。请安装后重试，或切换到云端服务商。';

  @override
  String get systemAsrUnavailableOnLinux =>
      'Linux 当前还不支持系统 ASR。请切换到云端服务商后再启用语音输入。';

  @override
  String get systemAsrMacosPermissionHint => 'macOS 的系统 ASR 需要麦克风和语音识别权限。';

  @override
  String get systemSpeechUnavailable => '当前设备不支持系统语音。请到设置中切换服务商后再使用云端语音。';

  @override
  String get localBridgeSpeechSection => '本地 Bridge 语音';

  @override
  String get localBridgeModelsSection => '本地 Bridge 模型';

  @override
  String get localBridgeSpeechIntro =>
      '通过本地 Bridge 在自己的机器上运行离线 ASR、TTS、VAD，并下载所需模型。';

  @override
  String get localBridgeModelsUnavailable => '本地 Bridge 模型状态尚未加载。';

  @override
  String get bridgeDetails => 'Bridge 详情';

  @override
  String get localBridgeModelRoot => '模型目录';

  @override
  String get localBridgeDownloadTasksSection => '下载任务';

  @override
  String get localBridgeTtsVoiceLabel => 'TTS 音色';

  @override
  String get localBridgeTtsVoiceField => '音色';

  @override
  String get localBridgeTtsVoiceHelp => '会用于本地 Bridge 的普通播报、自动播报和通话模式语音回复。';

  @override
  String get localBridgeTtsStreamingLabel => '流式播报本地 Bridge TTS';

  @override
  String get localBridgeTtsStreamingHelp =>
      '开启后，本地 Bridge 还在生成语音时就会开始播放。若你更希望先完整生成再播放，可以关闭它。';

  @override
  String localBridgeTtsVoiceOption(Object voice) {
    return '音色 $voice';
  }

  @override
  String localBridgeTtsVoiceDefault(Object voice) {
    return '音色 $voice（默认）';
  }

  @override
  String localBridgeTtsNamedVoiceDefault(Object voice) {
    return '$voice（默认）';
  }

  @override
  String localBridgeTtsVoiceId(Object voice) {
    return 'ID $voice';
  }

  @override
  String get speechVoiceLanguageChinese => '中文';

  @override
  String get speechVoiceLanguageEnglish => '英文';

  @override
  String get speechVoiceLanguageChineseEnglish => '中文 + 英文';

  @override
  String get speechVoiceLanguageJapanese => '日文';

  @override
  String get speechVoiceLanguageSpanish => '西班牙文';

  @override
  String get speechVoiceLanguageFrench => '法文';

  @override
  String get speechVoiceLanguageHindi => '印地文';

  @override
  String get speechVoiceLanguageItalian => '意大利文';

  @override
  String get speechVoiceLanguagePortugueseBr => '巴西葡萄牙文';

  @override
  String get speechVoiceLanguageUnknown => '未知语言';

  @override
  String get speechVoiceAccentAmericanEnglish => '美式英文';

  @override
  String get speechVoiceAccentBritishEnglish => '英式英文';

  @override
  String get speechVoiceAccentBrazilianPortuguese => '巴西葡萄牙文';

  @override
  String get speechVoiceGenderFemale => '女声';

  @override
  String get speechVoiceGenderMale => '男声';

  @override
  String get bridgeLocalTtsHelp =>
      '通过 bridge-local 的 /v1/audio/speech 接口和下方选中的 TTS 模型进行本地播报。';

  @override
  String get bridgeLocalAsrHelp =>
      '通过 bridge-local 的 /v1/audio/transcriptions 接口处理录音后的语音转写。';

  @override
  String get speechNotSelected => '未选择';

  @override
  String get speechInstalled => '已安装';

  @override
  String get speechNotInstalled => '未安装';

  @override
  String get speechDownload => '下载';

  @override
  String get speechDownloading => '下载中...';

  @override
  String get speechDelete => '删除';

  @override
  String get speechInstalledModels => '已安装模型';

  @override
  String get speechNoInstalledModels => '还没有已安装模型。';

  @override
  String get speechModelKindAsr => 'ASR';

  @override
  String get speechModelKindTts => 'TTS';

  @override
  String get speechModelKindVad => 'VAD';

  @override
  String get speechRuntimeStreaming => '流式';

  @override
  String get speechRuntimeOffline => '离线';

  @override
  String get speechProfileBatchAsrTitle => '批量 ASR';

  @override
  String get speechProfileRealtimeAsrTitle => '实时 ASR';

  @override
  String get speechProfileTtsTitle => 'TTS';

  @override
  String get speechDownloadStatusQueued => '排队中';

  @override
  String get speechDownloadStatusDownloading => '下载中';

  @override
  String get speechDownloadStatusExtracting => '解压中';

  @override
  String get speechDownloadStatusVerifying => '校验中';

  @override
  String get speechDownloadStatusCompleted => '已完成';

  @override
  String get speechDownloadStatusFailed => '失败';

  @override
  String speechActiveDownloadsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count 个下载任务进行中',
      one: '1 个下载任务进行中',
    );
    return '$_temp0';
  }

  @override
  String speechDownloadProgressPercent(int percent) {
    return '已完成 $percent%';
  }

  @override
  String speechLocalModelsLoadFailed(Object error) {
    return '加载本地语音模型失败：$error';
  }

  @override
  String speechModelDownloadFailed(Object modelId, Object error) {
    return '下载模型 $modelId 失败：$error';
  }

  @override
  String get appDownloadSection => '应用下载';

  @override
  String get appDownloadHelp => '从 GitHub 下载最新版本。';

  @override
  String get openGithubReleases => '打开 GitHub Releases';

  @override
  String get signOut => '退出';

  @override
  String get signOutConfirmTitle => '退出并重新授权？';

  @override
  String get signOutConfirmBody =>
      '退出后会清除当前设备授权并返回欢迎页。你需要重新连接 Bridge 并再次授权此设备。';

  @override
  String get sessionFailedGeneric => '会话已失败';

  @override
  String get modelProvidersSection => '模型供应商';

  @override
  String get modelProvidersHelp => '配置代理使用的模型供应商';

  @override
  String get addProvider => '添加供应商';

  @override
  String get editProvider => '编辑供应商';

  @override
  String get deleteProvider => '删除供应商';

  @override
  String get providerName => '名称';

  @override
  String get providerNameHint => '例如 My OpenAI';

  @override
  String get providerBaseUrl => '基础 URL';

  @override
  String get providerBaseUrlHint => '例如 https://api.openai.com/v1';

  @override
  String get providerApiKey => 'API 密钥';

  @override
  String get providerModel => '模型（必填）';

  @override
  String get providerModelHint => '输入模型 ID';

  @override
  String get providerSelectModel => '从接口选择模型';

  @override
  String get providerSearchModels => '搜索模型 ID';

  @override
  String get providerModelsEmpty => '供应商未返回模型，可手动填写模型 ID。';

  @override
  String get providerModelsLoadFailed => '读取模型失败。请检查供应商配置，或手动填写模型 ID。';

  @override
  String get providerModelsNoMatches => '没有匹配的模型';

  @override
  String get providerFormat => 'API 格式';

  @override
  String get providerEnabled => '启用';

  @override
  String get providerPriority => '优先级';

  @override
  String get providerPriorityHelp => '数字越小优先级越高';

  @override
  String get providerAuto => '自动';

  @override
  String get providerDefault => '默认';

  @override
  String get providerOverride => '供应商覆盖';

  @override
  String get noProvidersYet => '尚未配置供应商';

  @override
  String get noProvidersHelp => '添加供应商以使用自定义 LLM 端点';

  @override
  String get providerSaved => '供应商已保存';

  @override
  String get providerDeleted => '供应商已删除';

  @override
  String get providerSessionLabel => '供应商';

  @override
  String get providerOverrideFailed => '供应商选择保存失败';

  @override
  String get reasoningEffortDefault => '默认';

  @override
  String get reasoningEffortLow => '低';

  @override
  String get reasoningEffortMedium => '中';

  @override
  String get reasoningEffortHigh => '高';

  @override
  String get reasoningEffortXhigh => '超高';

  @override
  String get reasoningEffortMax => '最高';

  @override
  String get reasoningEffortOverride => '思考强度';

  @override
  String get reasoningEffortSessionLabel => '思考强度';

  @override
  String get reasoningEffortOverrideFailed => '思考强度保存失败';

  @override
  String get modelDefault => '默认';

  @override
  String get modelSessionLabel => '模型';

  @override
  String get modelOverrideFailed => '模型选择保存失败';

  @override
  String copySessionId(Object agent) {
    return '复制 $agent ID';
  }

  @override
  String get copyResumeCommand => '复制 Resume 命令';

  @override
  String get desktopSessionOverview => '会话概览';

  @override
  String get desktopSessionOverviewSubtitle => '保持状态、上下文和操作可见，无需离开对话。';

  @override
  String get desktopSessionUpdated => '更新';

  @override
  String get desktopSessionStatus => '状态';

  @override
  String get confirm => '确认';

  @override
  String get fieldRequired => '此项为必填';

  @override
  String unknownRoute(Object route) {
    return '未知路由：$route';
  }

  @override
  String get recentProjectsTitle => '最近项目';

  @override
  String get more => '更多';

  @override
  String get subtitles => '字幕';

  @override
  String get stop => '停止';

  @override
  String get hold => '按住';

  @override
  String get microphone => '麦克风';

  @override
  String get end => '结束';

  @override
  String get openNavigation => '打开导航';

  @override
  String get providerOrder => '供应商顺序';

  @override
  String get configured => '已配置';

  @override
  String get enabled => '已启用';

  @override
  String get defaultLabel => '默认';

  @override
  String get none => '无';

  @override
  String get projectDesk => '项目工作台';

  @override
  String get allSessions => '全部会话';

  @override
  String get inMotion => '进行中';

  @override
  String get clearSearch => '清空搜索';

  @override
  String get projectContext => '项目上下文';

  @override
  String get rootPath => '根路径';

  @override
  String get branch => '分支';

  @override
  String get gitState => 'Git 状态';

  @override
  String get statusMix => '状态分布';

  @override
  String get approvals => '审批';

  @override
  String get notes => '备注';

  @override
  String get projectNotesNoActiveSessions => '当前还没有活跃会话。新建一个会话后，这个项目就会成为工作台。';

  @override
  String get projectNotesWaitingApproval => '有会话正在等待审批。建议先处理它们，再开始并行工作。';

  @override
  String get projectNotesActiveWork => '这个项目有正在进行的工作。保持最近会话简洁，方便快速浏览。';

  @override
  String get projectNotesQuiet => '当前会话状态较安静。可以在这里重启停滞的线程，或开始一次聚焦执行。';

  @override
  String get sessionOptions => '会话选项';

  @override
  String get collapseSessionDetails => '收起会话详情';

  @override
  String get customModel => '自定义模型';

  @override
  String get files => '文件';

  @override
  String get scrollToLatest => '滚动到最新';

  @override
  String get project => '项目';

  @override
  String get path => '路径';

  @override
  String get gitSnapshot => 'Git 快照';

  @override
  String get summary => '摘要';

  @override
  String get projectContextUnavailable => '项目上下文不可用。';

  @override
  String get clientId => '客户端 ID';

  @override
  String get replyBehaviorSection => '通知与回复';

  @override
  String get currentVersionLabel => '当前版本';

  @override
  String get updateManifest => '更新清单';

  @override
  String get atAGlance => '概览';

  @override
  String get workspaceNote => '工作区备注';

  @override
  String get threads => '线程';

  @override
  String get active => '活跃';

  @override
  String get review => '待审';

  @override
  String get newLabel => '新建';

  @override
  String get inFocus => '焦点';

  @override
  String get upNext => '下一步';

  @override
  String threadsCount(int count) {
    return '$count 个线程';
  }

  @override
  String get nothingUrgentWaiting => '当前没有紧急等待项。';

  @override
  String visibleProjectsCount(int count) {
    return '$count 个可见';
  }

  @override
  String get authorizationNeeded => '需要授权';

  @override
  String connectedBridge(Object address) {
    return '已连接 • $address';
  }

  @override
  String get status => '状态';

  @override
  String get collapseStatus => '收起状态';

  @override
  String get pendingApprovals => '待审批';

  @override
  String waitingActionsNeedReview(int count) {
    return '$count 个等待操作需要审批';
  }

  @override
  String get noApprovalsWaiting => '当前没有等待审批的操作';

  @override
  String get bridgeStatus => 'Bridge 状态';

  @override
  String get voiceDevice => '语音 / 设备';

  @override
  String activeSessionsMicrophoneReady(int count) {
    return '$count 个活跃会话 • 麦克风就绪';
  }

  @override
  String get microphoneReadySystemSpeechAvailable => '麦克风就绪 • 系统语音可用';

  @override
  String get projectsOverview => '项目概览';

  @override
  String activeProjectsCount(int count) {
    return '$count 个活跃项目';
  }

  @override
  String get quickActions => '快捷操作';

  @override
  String get quickActionsBody => '打开项目或调整设置';

  @override
  String get pluginManifest => '插件清单';

  @override
  String get importLabel => '导入';

  @override
  String get systemDefault => '系统默认';

  @override
  String get systemDefaultCapabilitySubtitle => '使用此能力的内置行为。';

  @override
  String get chooseSpeechCapabilityProvider => '选择系统默认，或为这个能力选择一个插件。';

  @override
  String get savingPluginSettings => '正在保存插件设置...';

  @override
  String get savedToSettings => '已保存到设置。';

  @override
  String pluginSettingsSaveFailed(Object error) {
    return '保存插件设置失败。\n\n原始错误：\n$error';
  }

  @override
  String get fillRequiredPluginSettings => '使用此插件前，请先填写下方必填设置。';

  @override
  String get defaultTtsTestText => 'Hello from Omni Code speech settings.';

  @override
  String get systemTtsTestUnavailable => '当前平台无法测试系统 TTS。请选择一个 TTS 插件后在这里测试播放。';

  @override
  String get startingPlaybackTest => '正在开始播放测试...';

  @override
  String get playbackStartedSuccessfully => '播放已成功开始。';

  @override
  String get testTts => '测试语音播报';

  @override
  String get systemDefaultTtsCannotBeTested => '当前平台无法测试系统默认 TTS。';

  @override
  String get ttsTestUsesCurrentConfiguration => 'TTS 测试会使用当前已保存的语音配置。';

  @override
  String get testText => '测试文本';

  @override
  String get playing => '播放中...';

  @override
  String get play => '播放';

  @override
  String batchAsrAuthOrParameterError(Object error) {
    return '认证或参数错误。请确认 APPID 和 API Key（Access Token）正确。\n\n原始错误：\n$error';
  }

  @override
  String batchAsrAuthenticationFailed(Object error) {
    return '认证失败。请确认 API Key 正确，并且已为该服务启用。\n\n原始错误：\n$error';
  }

  @override
  String batchAsrAccessDenied(Object error) {
    return '访问被拒绝。请确认 API Key 拥有所选 Resource ID 的权限。\n\n原始错误：\n$error';
  }

  @override
  String get microphonePermissionRequired => '需要麦克风权限。';

  @override
  String linuxRecordingToolsMissing(String tools, String installCommand) {
    return 'Linux 录音环境缺少可用的工具（$tools）。\nDebian 或 Ubuntu 可运行 $installCommand。NixOS 请使用 Nix 安装包，或通过 nix develop 启动。准备好后重启应用再试。';
  }

  @override
  String get recordingStartedSpeakThenStop => '录音已开始。说一句短句后停止。';

  @override
  String get transcribingRecordedAudio => '正在转写录音...';

  @override
  String get transcriptionSucceeded => '转写成功。';

  @override
  String transcriptionSucceededWithText(Object text) {
    return '转写成功：$text';
  }

  @override
  String get testBatchAsr => '测试录音转写';

  @override
  String get batchAsrTestDescription => '批量 ASR 测试会录制一小段音频，再用当前已保存的语音配置进行转写。';

  @override
  String get record => '录音';

  @override
  String get transcribing => '转写中...';

  @override
  String get stopAndTranscribe => '停止并转写';

  @override
  String get recordingSpeakThenStop => '录音中...说一句短句后停止。';

  @override
  String realtimeAsrAuthenticationRejected(Object error) {
    return '当前服务拒绝了实时语音认证。请检查所选插件凭据，尤其是 API Key 和 Resource ID。\n\n原始错误：\n$error';
  }

  @override
  String realtimeAsrAccessRefused(Object error) {
    return '当前服务拒绝实时语音访问。请确认 API Key 已为所选火山引擎语音资源启用，并且 Resource ID 与购买的时长版或并发版完全一致。\n\n原始错误：\n$error';
  }

  @override
  String realtimeAsrStartFailed(Object error) {
    return '当前服务无法启动实时语音。这通常表示所选插件没有提供有效的实时 websocket 端点。\n\n原始错误：\n$error';
  }

  @override
  String get startingRealtimeSpeechTest => '正在开始实时语音测试...';

  @override
  String get realtimeTranscriptReceived => '已收到实时转写。';

  @override
  String get realtimeSpeechComingThrough => '实时语音已接入。';

  @override
  String realtimeSpeechComingThroughWithText(Object text) {
    return '实时语音已接入：$text';
  }

  @override
  String get listeningSpeakShortSentence => '正在聆听。请说一句短句。';

  @override
  String get testRealtimeAsr => '测试实时 ASR';

  @override
  String get realtimeAsrSystemTestDescription => '实时 ASR 测试会使用当前已保存的系统语音输入。';

  @override
  String get realtimeAsrPluginTestDescription => '实时 ASR 测试会使用当前已保存的插件配置。';

  @override
  String get starting => '启动中...';

  @override
  String get start => '开始';

  @override
  String get use => '使用';

  @override
  String get test => '测试';

  @override
  String get uninstall => '卸载';

  @override
  String get install => '安装';

  @override
  String get getApiKey => '获取 API Key';

  @override
  String get startService => '启动服务';

  @override
  String get stopService => '停止服务';

  @override
  String get sentAsXApiKey => '会按插件的认证配置发送。';

  @override
  String get targetSpeakerOnly => '仅识别目标说话人';

  @override
  String get speakerName => '说话人名称';

  @override
  String get myVoice => '我的声音';

  @override
  String get speaker => '说话人';

  @override
  String get enrollSpeakerBeforeFiltering => '启用过滤前，请先在 Bridge 上录入一个说话人。';

  @override
  String get batchAsrIgnoresUnmatchedSpeaker => '批量 ASR 会忽略与所选声纹不匹配的语音。';

  @override
  String get voiceprintModelInstalled => '声纹模型已安装';

  @override
  String get voiceprintModelRequired => '需要声纹模型';

  @override
  String get savingSpeaker => '正在保存说话人';

  @override
  String get finishEnrollment => '完成录入';

  @override
  String get recordEnrollmentSample => '录制录入样本';

  @override
  String get speechRoutingSystemDefaultIntro =>
      '语音默认使用系统能力。只有需要自定义服务的能力才需要安装插件。';

  @override
  String get realtimeAsrRouteSubtitle => '麦克风流式输入、实时转写和打断检测。';

  @override
  String get realtimeAsrRouteFooter => '适合设备本地听写和打断处理的默认选择。';

  @override
  String get batchAsrRouteSubtitle => '录音片段、上传和非实时识别。';

  @override
  String get batchAsrRouteFooter => '适合云端转写供应商或更高准确率的离线任务。';

  @override
  String get ttsRouteSubtitle => '回复播放、语音输出和通话模式朗读。';

  @override
  String get ttsRouteFooter => '需要云端音色或本地 TTS 服务时使用插件。';

  @override
  String get systemRealtimeAsrTestUnavailable =>
      '当前平台无法测试系统实时 ASR。请选择一个实时 ASR 插件后测试。';

  @override
  String get systemBatchAsrTestUnavailable =>
      '系统默认不提供批量 ASR 测试。请选择一个批量 ASR 插件后测试转写。';

  @override
  String get selectedPluginNotInstalled => '所选插件尚未安装，无法测试。';

  @override
  String selectedPluginMissingCapabilityConfig(Object capability) {
    return '所选插件没有提供 $capability 配置，无法测试。';
  }

  @override
  String get expectedTtsEndpoint => 'OpenAI 兼容 TTS 端点';

  @override
  String get expectedTranscriptionEndpoint => 'OpenAI 兼容转写端点';

  @override
  String get expectedRealtimeWebsocketEndpoint => '实时 websocket 端点';

  @override
  String currentSelectionMissingExpectedEndpoint(Object expected) {
    return '当前选择没有提供 $expected，因此无法测试。';
  }

  @override
  String currentSelectionMissingRequiredSetting(Object setting) {
    return '当前选择缺少 $setting，因此无法测试。';
  }

  @override
  String get currentSelectionMissingRealtimeWebsocketUrl =>
      '当前选择缺少实时 websocket URL，因此无法测试。';

  @override
  String get currentSelectionInvalidRealtimeWebsocketUrl =>
      '当前选择的实时 websocket URL 无效，因此无法测试。';

  @override
  String get currentSelectionNonStreamingEndpoint =>
      '当前选择指向非流式端点，因此无法测试。请先配置实时 websocket URL。';

  @override
  String get installedAndReady => '已安装，可直接使用。';

  @override
  String get installBeforeSelectingPlugin => '请先安装，再选择此插件。';

  @override
  String get fillRequiredPluginSettingsBeforeTesting => '测试前请先填写必填设置。';

  @override
  String commandSucceeded(Object command) {
    return '命令执行成功：$command';
  }

  @override
  String commandFailed(int exitCode, Object stderr) {
    return '命令执行失败（$exitCode）：$stderr';
  }

  @override
  String get missingKey => '缺少密钥';

  @override
  String get keySaved => '密钥已保存';

  @override
  String pluginApiKeyTitle(Object pluginName) {
    return '$pluginName · API Key';
  }

  @override
  String get savePluginSettings => '保存插件设置';

  @override
  String get saveAndUse => '保存并使用';

  @override
  String get additionalPluginSettings => '附加插件设置';

  @override
  String bridgeErrorWithStatus(Object status, Object error) {
    return 'Bridge 错误（$status）：$error';
  }

  @override
  String get noEnrollmentAudioRecorded => '没有录到用于录入的音频。';

  @override
  String defaultSpeakerName(int index) {
    return '说话人 $index';
  }

  @override
  String get gitClean => '干净';

  @override
  String get gitDirty => '有改动';

  @override
  String get gitStaged => '已暂存';

  @override
  String get gitChanged => '已修改';

  @override
  String get gitUntracked => '未跟踪';

  @override
  String gitAhead(int count) {
    return '领先 $count 个提交';
  }

  @override
  String gitBehind(int count) {
    return '落后 $count 个提交';
  }

  @override
  String gitChangedCount(int count) {
    return '$count 项变更';
  }

  @override
  String gitStagedCount(int count) {
    return '$count 个暂存';
  }

  @override
  String gitUnstagedCount(int count) {
    return '$count 个修改';
  }

  @override
  String get notificationSound => '通知声音';

  @override
  String get notificationSoundAll => '全部通知';

  @override
  String get notificationSoundImportantOnly => '仅重要消息';

  @override
  String get notificationSoundMuted => '静音';

  @override
  String get errorReportingTitle => '错误诊断上报';

  @override
  String get errorReportingDescription =>
      '在程序发生错误时上传匿名诊断信息，帮助我们定位问题并改进稳定性。不会上传对话内容、输入文本或凭据。';

  @override
  String agentPluginsTitle(String agent) {
    return '$agent 插件市场';
  }

  @override
  String get agentPluginsEmpty => '暂无已安装插件。';

  @override
  String get agentPluginsEmptyBody => '可从插件市场选择并安装插件。';

  @override
  String get agentPluginsUnsupported => '更新 Bridge 后可管理这组插件。';

  @override
  String get agentPluginsPartial => '部分插件市场暂时无法读取。';

  @override
  String get agentPluginsBrowse => '插件市场';

  @override
  String get agentPluginsSearch => '搜索插件';

  @override
  String get agentPluginsMarketSearch => '搜索名称或来源';

  @override
  String get agentPluginsNoAvailable => '没有匹配的市场插件。';

  @override
  String get agentPluginsMarketEmpty => '暂无可安装的插件';

  @override
  String agentPluginConfirm(String plugin, String agent) {
    return '将在当前连接电脑的 $agent 用户配置中操作 $plugin。';
  }

  @override
  String agentPluginNeedsAuth(String agent) {
    return '请在 $agent 中完成此插件的授权。';
  }

  @override
  String agentPluginNativeManagement(String agent) {
    return '由 $agent 管理';
  }

  @override
  String agentPluginRequestFailed(String detail) {
    return '插件操作失败。$detail';
  }

  @override
  String get agentPluginEnable => '启用';

  @override
  String get agentPluginDisable => '停用';

  @override
  String get agentPluginUpdate => '更新';

  @override
  String get agentPluginUserScope => '用户级';

  @override
  String get agentPluginProjectScope => '项目级';

  @override
  String get agentPluginLocalScope => '项目本地';

  @override
  String get agentPluginManagedScope => '托管';

  @override
  String get pluginCenterTitle => '插件';

  @override
  String get pluginCenterAll => '全部';

  @override
  String get pluginCenterVoice => '语音';

  @override
  String get pluginCenterDirectory => '插件目录';

  @override
  String get pluginCenterBack => '返回插件';

  @override
  String pluginCenterViewAll(int count) {
    return '查看全部 $count 个';
  }

  @override
  String pluginCenterInstalledCount(int count) {
    return '已安装 $count';
  }

  @override
  String pluginCenterResultCount(int count) {
    return '$count 个结果';
  }

  @override
  String get pluginCenterSearchEmptyBody => '试试更短的关键词，或按插件名称、来源搜索。';

  @override
  String pluginCenterSearchIncomplete(String sources) {
    return '部分插件暂时无法搜索（$sources）。';
  }

  @override
  String get speechPluginsTitle => '语音插件';

  @override
  String get speechPluginConfigurationTitle => '语音插件配置';

  @override
  String get speechPluginUseFor => '用于哪项语音功能';

  @override
  String get speechPluginCatalogFailed => '无法读取语音插件目录。';

  @override
  String get speechPluginInstallFailed => '无法安装语音插件。';

  @override
  String get pluginUnavailable => '此插件已不可用。';

  @override
  String get pluginDisabled => '已停用';

  @override
  String get piPluginsTitle => 'Pi 插件';

  @override
  String get piPluginsSubtitle => '安装和管理 Pi 会话加载的扩展';

  @override
  String get piPluginEmpty => '尚未安装 Pi 插件';

  @override
  String get piPluginEmptyBody => '可从软件包、链接或文件安装扩展。';

  @override
  String get piPluginAdd => '安装插件';

  @override
  String get piPluginSource => '来源';

  @override
  String get piPluginSourceNpm => 'npm 包';

  @override
  String get piPluginSourceUrl => '直接 URL';

  @override
  String get piPluginSourceGit => 'Git 仓库';

  @override
  String get piPluginSourceUpload => '上传文件';

  @override
  String get piPluginSourceLocal => 'Bridge 本地路径';

  @override
  String get piPluginId => '插件 ID（可选）';

  @override
  String get piPluginChecksum => 'SHA-256（建议填写）';

  @override
  String get piPluginScope => '作用范围';

  @override
  String get piPluginGlobal => '所有项目';

  @override
  String get piPluginSelectProject => '请至少选择一个项目。';

  @override
  String get piPluginInvalidConfig => '配置须为有效的 JSON 对象。';

  @override
  String get piPluginMissingSource => '请输入来源或上传文件。';

  @override
  String get piPluginTargetChanged => 'Bridge 已切换。请核对当前 Bridge 的插件后重试。';

  @override
  String get piPluginAlreadyInstalled => '原安装已成功。请关闭此表单，再编辑已安装的插件以应用修改。';

  @override
  String get piPluginSelectedProjects => '指定项目';

  @override
  String get piPluginConfig => '配置（JSON）';

  @override
  String get piPluginValidate => '重新校验';

  @override
  String get piPluginValidationFailed => '校验失败';

  @override
  String piPluginLoadFailed(Object error) {
    return '无法加载 Pi 插件：$error';
  }

  @override
  String piPluginOperationFailed(Object error) {
    return '插件操作失败：$error';
  }

  @override
  String get piPluginPermissionWarning => '扩展会以 Pi 的权限在 Bridge 主机运行。请只安装可信代码。';

  @override
  String piPluginRemoveConfirm(Object name) {
    return '卸载 $name？';
  }

  @override
  String get piPluginNextTurnHint => '更改会从下一轮 Pi 会话起生效。';

  @override
  String gitUntrackedCount(int count) {
    return '$count 个未跟踪';
  }

  @override
  String get acceptanceTitle => '应用验收';

  @override
  String get acceptancePlugin => 'x11box 验收插件';

  @override
  String get acceptancePluginDescription => '在 Bridge 服务器安装隔离桌面，用于验收应用和远程操作。';

  @override
  String get acceptanceInstall => '安装验收环境';

  @override
  String get acceptanceStart => '开始验收';

  @override
  String get acceptancePlanTitle => '测试用例';

  @override
  String get acceptancePlanHint => '先确认要测什么。可以手动编辑，或与 Agent 沟通调整；确认后才会准备环境并执行。';

  @override
  String get acceptancePlanApproved => '已确认，将按这份用例执行验收。';

  @override
  String get acceptancePlanWaiting => '等待确认测试用例';

  @override
  String get acceptancePlanGenerating => '正在生成测试用例';

  @override
  String get acceptancePlanRetry => '重新生成测试用例';

  @override
  String get acceptancePlanRevising => 'Agent 正在调整测试用例…';

  @override
  String get acceptancePlanConfirm => '确认用例并开始执行';

  @override
  String get acceptancePlanEdit => '编辑用例';

  @override
  String get acceptancePlanDelete => '删除用例';

  @override
  String get acceptancePlanAdd => '添加用例';

  @override
  String get acceptancePlanCaseTitle => '用例标题';

  @override
  String get acceptancePlanSteps => '操作步骤';

  @override
  String get acceptancePlanStepsHint => '每行一个步骤';

  @override
  String get acceptancePlanStepsLimit => '请填写 1 到 12 个步骤，每个步骤不超过 1000 字';

  @override
  String get acceptancePlanExpected => '预期结果';

  @override
  String get acceptancePlanRequired => '请填写此项';

  @override
  String get acceptancePlanChat => '与 Agent 调整用例';

  @override
  String get acceptancePlanMessageHint => '例如：增加登录失败场景，暂时不测支付…';

  @override
  String get acceptanceCreating => '正在准备验收';

  @override
  String get acceptanceCreatingHint => '正在读取需求并准备项目，请稍候…';

  @override
  String get acceptanceRequirementsInput => '本次验收重点（可选）';

  @override
  String get acceptanceRequirementsHint => '补充要检查的行为，或限定本次范围。留空时按会话需求验收。';

  @override
  String get acceptanceSessionScopeHint => 'Agent 会整理本会话的用户需求，并按后续纠正生成验收清单。';

  @override
  String get acceptanceRequirementsTitle => '本次验收需求';

  @override
  String acceptanceRequirementSources(int count) {
    return '依据 $count 条用户消息整理';
  }

  @override
  String get acceptanceRemoteDesktop => '打开远程桌面';

  @override
  String get acceptanceEmpty => '暂无验收记录';

  @override
  String get acceptanceProject => '项目';

  @override
  String get acceptanceCommand => '应用启动命令';

  @override
  String get acceptanceCommitHint => '验收环境使用项目最新提交版本。请先提交需要验收的改动。';

  @override
  String get acceptanceSize => '窗口尺寸';

  @override
  String get acceptanceTakeControl => '打开远程桌面';

  @override
  String get acceptanceSwitchLandscape => '切换横屏';

  @override
  String get acceptanceSwitchPortrait => '切换竖屏';

  @override
  String get acceptanceOrientationFailed => '无法切换屏幕方向';

  @override
  String get acceptanceReleaseControl => '交还自动化控制权';

  @override
  String get acceptanceCapture => '保存截图';

  @override
  String get acceptanceStop => '停止验收';

  @override
  String get acceptancePass => '验收通过';

  @override
  String get acceptanceFail => '报告问题';

  @override
  String get acceptanceNotes => '验收说明';

  @override
  String get acceptanceEvidence => '验收证据';

  @override
  String get acceptanceNotInstalled => '未安装';

  @override
  String get acceptanceChecking => '正在检查环境';

  @override
  String get acceptancePreparing => '正在准备环境';

  @override
  String get acceptanceVerifying => '正在验证桌面';

  @override
  String get acceptanceReady => '已就绪';

  @override
  String get acceptanceFailed => '失败';

  @override
  String get acceptanceStarting => '正在启动';

  @override
  String get acceptanceRunning => '验收中';

  @override
  String get acceptanceStopping => '正在停止';

  @override
  String get acceptanceCompleted => '已结束';

  @override
  String get acceptanceOpenFailed => '无法连接远程桌面，请检查 Bridge 地址和设备代理设置。';

  @override
  String get acceptanceUninstallHint => '停止正在运行的验收并卸载插件，保留已保存的证据和报告。';

  @override
  String get acceptanceDownload => '下载证据';

  @override
  String get acceptanceHistory => '最近验收';

  @override
  String get acceptanceChecks => '检查清单';

  @override
  String get acceptanceDetails => '运行详情';

  @override
  String get acceptanceReview => '确认验收结果';

  @override
  String get acceptanceReviewHint => '查看检查结果和验收材料后，确认最终结论。';

  @override
  String get acceptanceSuggestedPass => 'Agent 建议通过';

  @override
  String get acceptanceSuggestedFail => 'Agent 建议不通过';

  @override
  String get acceptanceAutomationFailed => 'Agent 自动验收失败，远程桌面仍可操作';

  @override
  String get acceptanceAutomationFailedHint =>
      '自动判断已停止，但验收容器和远程桌面仍在运行；你可以继续查看、操作或停止本次验收。';

  @override
  String get acceptanceAwaitingReview => '等待人工确认';

  @override
  String get acceptanceNoEvidence => '截图和报告会展示在这里';

  @override
  String get acceptanceScreenshot => '截图';

  @override
  String get acceptanceRecording => '录像';

  @override
  String get acceptanceReport => '报告';

  @override
  String get acceptanceDesktopPreview => '远程桌面';

  @override
  String get acceptancePreviewHint => '进入桌面，查看并操作应用';

  @override
  String get acceptanceCheckPassed => '已通过';

  @override
  String get acceptanceCheckFailed => '未通过';

  @override
  String get acceptanceCheckPending => '待执行';

  @override
  String get acceptanceCheckRunning => '执行中';

  @override
  String get acceptanceCheckBlocked => '受阻';

  @override
  String get acceptanceCommandAuto => '留空时由 Agent 判断网页或原生应用的启动方式。';

  @override
  String get acceptanceReplay => '回放操作录像';

  @override
  String get acceptanceRecordingPending => '自动检查结束后会生成操作录像，截图仅作为补充证据。';

  @override
  String get acceptanceExportEvidence => '生成录像与报告';

  @override
  String get acceptanceInitialFrame => '初始画面';

  @override
  String get acceptanceCheckFrame => '检查截图';

  @override
  String get acceptanceVideoError => '录像播放失败';

  @override
  String get acceptanceVideoPlay => '播放';

  @override
  String get acceptanceVideoPause => '暂停';

  @override
  String get acceptanceVideoReplay => '重新播放';

  @override
  String get acceptanceEnvironmentTitle => '项目运行环境';

  @override
  String get acceptanceEnvironmentHint => '下次进入项目时准备环境，已验证的镜像和启动方式会自动复用。';

  @override
  String get acceptanceEnvironmentAuto => '由 Agent 自动准备';

  @override
  String get acceptanceEnvironmentAutoHint =>
      'Agent 根据项目实际内容选择 SDK 版本、系统依赖和启动方式。';

  @override
  String get acceptanceEnvironmentBase => '使用基础环境';

  @override
  String get acceptanceEnvironmentBaseHint => '直接使用已安装的 x11box 镜像，不额外准备项目 SDK。';

  @override
  String get acceptanceEnvironmentDockerfile => '自定义 Dockerfile';

  @override
  String get acceptanceEnvironmentDockerfileHint =>
      '使用下方模板继承 x11box，构建上下文为项目已提交源码。保留 x11box 用户和桌面服务。';

  @override
  String get acceptanceEnvironmentImage => '使用已有兼容镜像';

  @override
  String get acceptanceEnvironmentImageHint =>
      '选择已准备的镜像，或填写本地、镜像仓库中的名称。镜像必须包含可用的 x11box 桌面和控制服务。';

  @override
  String get acceptanceEnvironmentImageLabel => '镜像名称或摘要';

  @override
  String get acceptanceEnvironmentAvailable => '已准备的镜像';

  @override
  String get acceptanceEnvironmentSave => '保存环境配置';

  @override
  String get acceptanceEnvironmentSaved => '已保存，下次进入项目时使用此配置。';

  @override
  String get acceptanceEnvironmentRebuild => '下次重新识别并准备环境';

  @override
  String get acceptanceEnvironmentRebuildHint =>
      '下次运行会重新准备并验证环境，已运行的桌面继续使用原有镜像。';

  @override
  String get acceptanceEnvironmentIdentifying => 'Agent 正在识别依赖';

  @override
  String get acceptanceEnvironmentBuilding => '正在准备项目镜像';

  @override
  String get acceptanceEnvironmentLogs => '环境构建日志';

  @override
  String get acceptanceEnvironmentRecipe => '环境 Dockerfile';

  @override
  String get acceptanceEnvironmentReused => '已复用验证通过的环境';

  @override
  String get acceptanceEnvironmentPending => '等待准备项目环境';

  @override
  String get acceptanceEnvironmentRequired => '请填写镜像名称或 Dockerfile。';

  @override
  String get acceptanceEnvironmentTargetChanged =>
      'Bridge 已切换。请在当前 Bridge 上重新打开项目环境后继续。';

  @override
  String get acceptanceFullscreen => '全屏桌面';

  @override
  String get acceptanceExitFullscreen => '退出全屏';

  @override
  String get acceptanceIntro => '验收流程';

  @override
  String get acceptanceIntroHint => '确认测试用例，查看应用运行过程，再决定是否通过。';

  @override
  String get acceptanceEntryHint => '测试用例 · 远程操作 · 结果回放';

  @override
  String get acceptanceStagePlan => '确认方案';

  @override
  String get acceptanceStageEnvironment => '准备环境';

  @override
  String get acceptanceStageRun => '执行检查';

  @override
  String get acceptanceStageReview => '查看结果';

  @override
  String get acceptanceAdvanced => '启动选项';

  @override
  String get acceptanceAdvancedHint => '自动识别启动方式，可按需调整';

  @override
  String get acceptanceEmptyHint => '开始第一次验收，测试方案和结果都会保存在这里。';

  @override
  String get acceptanceEnvironmentOverview => '为应用准备合适的运行空间';

  @override
  String get acceptanceDeviceMobile => '手机';

  @override
  String get acceptanceDeviceTablet => '平板';

  @override
  String get acceptanceDeviceLaptop => '笔记本';

  @override
  String get acceptanceDeviceDesktop => '桌面';

  @override
  String get executionStarting => '等待任务启动';

  @override
  String get executionThinking => '正在处理';

  @override
  String get executionRunningCommand => '命令执行中';

  @override
  String get executionAwaitingApproval => '等待审批';

  @override
  String get executionRetrying => '网络重试中';

  @override
  String get executionWaitingForTool => '等待工具结果';

  @override
  String get executionBackground => '等待后台任务';

  @override
  String get executionUnconfirmed => '执行状态待确认';

  @override
  String executionNoProgressMinutes(int minutes) {
    return '已 $minutes 分钟没有新进展';
  }

  @override
  String executionNoProgressSeconds(int seconds) {
    return '已 $seconds 秒没有新进展';
  }

  @override
  String get executionRecentProgress => '最近收到新进展';

  @override
  String get executionLongWait => '长时间没有新进展';

  @override
  String get executionStatusTitle => '执行状态';

  @override
  String get executionCheck => '检查状态';

  @override
  String get executionChecking => '正在检查状态';

  @override
  String get executionCheckUnavailable => '暂时无法主动核实执行状态，已刷新现有会话状态。';

  @override
  String get executionCheckFailed => '暂时无法确认执行状态，可以重新检查或继续等待。';

  @override
  String get executionProviderApproval => '执行端正在等待审批，请检查审批请求。';

  @override
  String get executionProviderInput => '执行端正在等待你补充信息，请检查待回答的问题。';

  @override
  String get executionProviderIdle => '执行端已空闲，但本轮完成结果未返回，可以停止并继续。';

  @override
  String get executionProviderError => '执行端发生异常，可以停止并继续。';

  @override
  String get executionCheckTimeout => '状态检查未及时返回，可以重新检查。';

  @override
  String get executionKeepWaiting => '继续等待';

  @override
  String get executionStopContinue => '停止本轮后继续';

  @override
  String get executionRecovering => '正在继续任务';

  @override
  String get executionRecoveryFailed => '未能继续任务，请检查当前状态后重试。';

  @override
  String get executionContinueMessage =>
      '继续未完成的任务。先核对已有执行结果和当前进程，从尚未完成的步骤继续，避免重复执行已完成的操作。';

  @override
  String get relayTitle => 'Relay 远程连接';

  @override
  String get relayConnectionTitle => '远程连接';

  @override
  String get relayConnectionOptions => '连接选项';

  @override
  String get relayConnectComputer => '连接远程电脑';

  @override
  String get relayUseDirect => '切回直连';

  @override
  String get relayUse => '使用 Relay 连接';

  @override
  String get relayUrl => 'Relay 地址';

  @override
  String get relayDeviceName => '客户端名称';

  @override
  String get relayLogin => '登录 Relay';

  @override
  String get relayRefresh => '刷新服务';

  @override
  String get relayLogout => '退出 Relay 登录';

  @override
  String get relayVerify => '打开 Relay 网页，用同一账号登录并批准下方设备码。';

  @override
  String get relayOpenLogin => '打开登录网页';

  @override
  String get relayNoServices => '暂无 Omni Code 服务，请先在电脑端开启远程访问。';

  @override
  String get relayOnline => '在线';

  @override
  String get relayOffline => '离线';

  @override
  String get relayConnect => '连接';

  @override
  String get relayRequestAccess => '申请访问';

  @override
  String get relayHost => '让其他设备访问这台电脑';

  @override
  String get relayHostHint =>
      '通过直连管理 Bridge；启用后随 Bridge 自动连接 Relay，无需单独运行 Connector。';

  @override
  String get relayServiceName => '服务名称';

  @override
  String get relayConnecting => '正在连接';

  @override
  String get relayDisabled => '远程访问已关闭';

  @override
  String get relayLoginEnable => '登录并开启远程访问';

  @override
  String get relayEnable => '开启本机远程访问';

  @override
  String get relayDisable => '关闭远程访问';

  @override
  String get relayDevices => '管理远程设备';

  @override
  String get relayPolicy => '新设备访问策略';

  @override
  String get relayPolicyAuto => '同账号自动允许';

  @override
  String get relayPolicyApproval => '逐个批准';

  @override
  String get relayApprove => '批准';

  @override
  String get relayRevoke => '撤销';

  @override
  String get relayKick => '踢出并要求重新登录';

  @override
  String get relayBan => '封禁';

  @override
  String get relayUnban => '解除封禁';

  @override
  String get relayLoginRequired => 'Relay 登录已失效，请重新登录。';

  @override
  String relayFailure(String error) {
    return 'Relay 操作失败：$error';
  }

  @override
  String get acceptanceBuildTitle => '打包与依赖';

  @override
  String get acceptanceBuildHint =>
      '按本次需求识别相关项目，可同时包含多个项目。各项目配置可分别修改，未确定的留空。命令和产物路径相对项目根目录。';

  @override
  String get acceptanceBuildRequirements => '当前验收需求';

  @override
  String get acceptanceBuildContextHint =>
      'Agent 会结合本次会话和验收需求判断相关项目；也可手动勾选多个项目。';

  @override
  String get acceptanceBuildRelatedProjects => '相关项目（可多选）';

  @override
  String get acceptanceBuildTargetDetails => '当前编辑的项目配置';

  @override
  String get acceptanceBuildTarget => '验收目标';

  @override
  String get acceptanceBuildTargetHint => '选择项目以填入对应配置';

  @override
  String get acceptanceBuildLanguage => '技术栈';

  @override
  String get acceptanceBuildManager => '包管理器';

  @override
  String get acceptanceBuildInstall => '依赖安装命令';

  @override
  String get acceptanceBuildCommand => '打包命令';

  @override
  String get acceptanceBuildStart => '启动命令';

  @override
  String get acceptanceBuildOutput => '产物目录';

  @override
  String get acceptanceBuildEmpty => '未识别，可手动填写';

  @override
  String get acceptanceBuildAgent => '让 Agent 再次识别';

  @override
  String get acceptanceBuildDetecting => 'Agent 正在结合需求分析相关项目和打包配置…';

  @override
  String get acceptanceBuildProposal => '检查识别结果';

  @override
  String get acceptanceBuildApply => '应用到表单';

  @override
  String get acceptanceBuildEvidence => '识别依据';

  @override
  String get acceptanceBuildReview => '检查并保存配置后继续验收';

  @override
  String get desktopShortcutsTitle => '键盘快捷键';

  @override
  String get desktopShortcutsHelp => '自定义桌面端快捷键，修改后立即生效并自动保存。';

  @override
  String get shortcutSearch => '打开搜索';

  @override
  String get shortcutNewWindow => '新建窗口';

  @override
  String get shortcutNewSession => '新建会话';

  @override
  String get shortcutPreviousSession => '上一个最近会话';

  @override
  String get shortcutNextSession => '下一个最近会话';

  @override
  String get shortcutSettings => '打开设置';

  @override
  String get shortcutHome => '返回首页';

  @override
  String get shortcutProjects => '打开项目列表';

  @override
  String get shortcutToggleNavigation => '展开或收起导航栏';

  @override
  String get shortcutEnterZenMode => '进入禅模式';

  @override
  String get shortcutExitZenMode => '退出禅模式';

  @override
  String get shortcutGoBack => '返回上一页';

  @override
  String get shortcutChange => '修改快捷键';

  @override
  String get shortcutDisabled => '已禁用';

  @override
  String get shortcutDisable => '禁用快捷键';

  @override
  String get shortcutReset => '恢复默认';

  @override
  String get shortcutResetAll => '恢复全部默认值';

  @override
  String get shortcutRecordHelp =>
      '请按下组合键：Ctrl、Alt 或 Cmd/Meta 加其他按键，或 F1–F24 功能键。按 Esc 取消。';

  @override
  String get shortcutInvalid => '请使用带修饰键的组合键，或 F1–F24 功能键。';

  @override
  String shortcutConflict(String action) {
    return '此快捷键已分配给“$action”。';
  }

  @override
  String desktopWindowFailed(String error) {
    return '无法打开新窗口：$error';
  }

  @override
  String get shortcutSearchHint => '搜索任务、项目和会话…';

  @override
  String get shortcutConversationSearchHint => '搜索项目和会话…';

  @override
  String get acceptanceVideoLoading => '正在加载验收录像…';

  @override
  String get acceptanceVideoBack => '后退 10 秒';

  @override
  String get acceptanceVideoForward => '前进 10 秒';

  @override
  String get acceptanceBuildNext => '下一步：检查配置';

  @override
  String get acceptanceBuildContinue => '保存并继续';

  @override
  String get acceptanceDesktopConnecting => '正在连接验收桌面…';

  @override
  String get shortcutsHeroTitle => '用熟悉的按键，专注手头的工作';

  @override
  String get shortcutsAutoSaved => '自动保存';

  @override
  String get shortcutsEditHint => '点击按键组合即可修改，重启后仍会保留你的设置。';

  @override
  String get shortcutsGroupCreate => '搜索与创建';

  @override
  String get shortcutsGroupNavigate => '工作区导航';

  @override
  String get shortcutCustomized => '已自定义';

  @override
  String get shortcutPressKeys => '请按下新的快捷键';

  @override
  String get shortcutGuide => '快捷键指南';

  @override
  String get shortcutSelect => '选择';

  @override
  String get shortcutOpen => '打开';

  @override
  String get shortcutSearchEntry => '搜索';

  @override
  String get relayAccessAllowed => '允许访问';

  @override
  String get relayAccessApprovalRequired => '需要批准';

  @override
  String get relayAccessPending => '等待批准';

  @override
  String get relayAccessRevoked => '访问已撤销';

  @override
  String get relayAccessBanned => '设备已封禁';

  @override
  String get relayAccessLoginRequired => '需要重新登录';

  @override
  String get relayCheckConnection => '请在设置中检查 Relay 登录、服务状态和访问权限。';

  @override
  String get projectRuntimeTitle => '项目运行环境';

  @override
  String get projectRuntimeEntryHint => '手动启动子项目，选择服务端或 Docker，并查看运行和占用状态';

  @override
  String get projectRuntimeHint =>
      '每个子项目会记住运行位置，默认在 Bridge 服务端启动。Docker 使用冻结源码和已配置的验收镜像。运行中表示进程或容器存活，应用是否就绪需另行检查。Agent 可查询状态并申请独占使用，完成后释放。';

  @override
  String get projectRuntimeConfigure => '配置项目环境';

  @override
  String get projectRuntimeAddTarget => '添加子项目';

  @override
  String get projectRuntimeEditTarget => '编辑配置';

  @override
  String get projectRuntimeRenameTarget => '重命名';

  @override
  String get projectRuntimeDeleteTarget => '删除子项目';

  @override
  String get projectRuntimeDeleteAfterStop => '停止后可删除';

  @override
  String get projectRuntimeTargetActions => '子项目操作';

  @override
  String get projectRuntimeTargetName => '显示名称';

  @override
  String get projectRuntimeTargetDirectory => '子项目目录';

  @override
  String get projectRuntimeTargetDirectoryHint =>
      '相对项目根目录的已有目录，例如 backend；根目录填写 .。';

  @override
  String get projectRuntimeTargetCommandsHint =>
      '命令相对项目根目录执行。运行中服务将在下次启动时使用新配置。';

  @override
  String get projectRuntimeTargetRequired => '请填写此项。';

  @override
  String get projectRuntimeTargetRestoreDefaults => '恢复项目识别值';

  @override
  String get projectRuntimeTargetDefaultsRestored => '已填入程序识别值，保存后生效。';

  @override
  String get projectRuntimeTargetNoDefaults => '程序未识别到此子项目的默认配置，当前表单内容已保留。';

  @override
  String projectRuntimeDeleteTargetConfirm(String name) {
    return '删除“$name”？';
  }

  @override
  String get projectRuntimeDeleteTargetHint =>
      '将移除运行配置并从自动识别中排除，源码文件会保留。可通过手动添加重新加入。';

  @override
  String get projectRuntimeAutoConfigure => '识别启动命令';

  @override
  String projectRuntimeCommandSummary(int ready, int total) {
    return '$total 个子项目中有 $ready 个已配置启动命令';
  }

  @override
  String get projectRuntimeAgentDetect => 'Agent 识别';

  @override
  String get projectRuntimeAgentDiscuss => '与 Agent 讨论命令';

  @override
  String get projectRuntimeAgentTitle => '运行命令';

  @override
  String get projectRuntimeAgentGuide => '告诉 Agent 要检查哪个子项目或命令。确认建议后即可应用。';

  @override
  String get projectRuntimeAgentPrompt => '例如：用 make dev 启动 API';

  @override
  String get projectRuntimeAgentSend => '发送给 Agent';

  @override
  String get projectRuntimeAgentApply => '应用修改';

  @override
  String get projectRuntimeAgentNoChanges => 'Agent 没有建议修改命令。';

  @override
  String get projectRuntimeAgentReconnect => 'Bridge 连接已切换，请重新打开讨论。';

  @override
  String get projectRuntimeDetectOrStart => '识别或启动';

  @override
  String get projectRuntimeStatusStale => '运行状态更新失败';

  @override
  String get projectRuntimeAutoConfiguring =>
      '正在从项目文件识别各子项目的环境配置，必要时由 Agent 补全…';

  @override
  String projectRuntimeAutoConfigured(int total, int ready) {
    return '已保存 $total 个子项目的配置，其中 $ready 个已配置启动命令。';
  }

  @override
  String get projectRuntimeStartRequired => '尚未配置启动命令，可识别或手动填写。';

  @override
  String get projectRuntimeConfigHint =>
      '子项目配置供手动运行与验收共用。命令相对项目根目录执行。本机启动只执行启动命令；下方镜像设置用于 Docker 运行。';

  @override
  String get projectRuntimeBuildTitle => '子项目构建与启动配置';

  @override
  String get projectRuntimeBuildHint => '分别选择子项目并编辑安装、构建和启动命令。保存后可手动运行，也可用于验收。';

  @override
  String get projectRuntimeLocation => '下次启动位置（自动保存）';

  @override
  String get projectRuntimeHost => 'Bridge 服务端';

  @override
  String get projectRuntimeDocker => '验收 Docker 环境';

  @override
  String get projectRuntimeStarting => '启动中';

  @override
  String get projectRuntimeRunning => '运行中';

  @override
  String get projectRuntimeStopping => '停止中';

  @override
  String get projectRuntimeStopped => '未运行';

  @override
  String get projectRuntimeFailed => '启动失败';

  @override
  String get projectRuntimeUnknown => '状态未知';

  @override
  String get projectRuntimeStart => '启动';

  @override
  String get projectRuntimeStop => '停止';

  @override
  String get projectRuntimeLogs => '运行日志';

  @override
  String get projectRuntimeNoLogs => '暂无日志';

  @override
  String get projectRuntimeDesktop => '查看 Docker 桌面';

  @override
  String get projectRuntimeEmpty => '尚无子项目，可识别或手动添加。';

  @override
  String get projectRuntimeAvailable => '空闲，Agent 可申请使用';

  @override
  String projectRuntimeOccupied(String session) {
    return 'Agent 占用中：$session';
  }

  @override
  String projectRuntimeCurrentLocation(String location) {
    return '当前运行位置：$location';
  }

  @override
  String projectRuntimeSnapshot(String revision) {
    return '冻结源码版本：$revision';
  }

  @override
  String get acceptanceRepairTitle => '修复过程';

  @override
  String get acceptanceRepairHint => '自动修复已暂停。你可以继续与 Agent 沟通或手动调整，再使用原测试用例重试。';

  @override
  String get acceptanceRepairActive => 'Agent 正在根据以下错误修复环境；自动修复停止后，可以继续对话。';

  @override
  String get acceptanceRepairChat => '继续与 Agent 修复';

  @override
  String get acceptanceRepairStartup => '调整启动方案';

  @override
  String get acceptanceRepairEnvironment => '调整环境后重试';

  @override
  String get acceptanceRepairRetry => '修复后重试';

  @override
  String get acceptanceRepairStartupJson => '启动配置（JSON）';

  @override
  String get acceptanceRepairInvalidStartup => '请填写有效的启动配置 JSON 对象。';

  @override
  String get acceptanceAnalysisTitle => '分析验收结果';

  @override
  String get acceptanceAnalysisHint => '将验收结论、检查项、错误和证据引用交给 Agent 分析。';

  @override
  String get acceptanceAnalyzeCurrent => '交给当前会话分析';

  @override
  String get acceptanceAnalyzeNew => '新建会话分析';

  @override
  String get acceptanceAnalysisNoSession => '此验收未关联来源会话，可以新建会话分析。';

  @override
  String get sessionReplyUnavailable => '暂时无法获取回复';

  @override
  String get sessionFetchingReply => '正在重新获取…';

  @override
  String sessionReplyRetryCountdown(int seconds) {
    return '自动重试中 · $seconds 秒后再试';
  }

  @override
  String get sessionRetryFetchNow => '立即重试';

  @override
  String get sessionRemoveAttachment => '移除附件';

  @override
  String get sessionReplyFailed => '回复失败';

  @override
  String get sessionRetryReply => '重试回复';

  @override
  String get sessionOutboxDeliveryUnconfirmed => '无法确认送达，请先核对原任务。';

  @override
  String sessionOutboxAttachmentFailures(int count) {
    return '$count 个附件失败';
  }

  @override
  String get callMute => '静音麦克风';

  @override
  String get callUnmute => '取消静音';

  @override
  String get callMuted => '麦克风已静音';

  @override
  String get callReceived => '收到。';

  @override
  String get callDetailsInChat => '详细信息已经发到对话里。';

  @override
  String get callConnectionFailed => '通话已结束。请检查麦克风和语音设置，也可以继续输入文字。';

  @override
  String get callReplyFrequency => '播报频率';

  @override
  String get callReplyAll => '播报所有回复';

  @override
  String get callReplyResults => '仅播报收到和结果';

  @override
  String get callReplyFrequencyHelp => '中间进展仍可在对话中查看。';

  @override
  String get callRealtimeModel => '实时语音模型';

  @override
  String get callRealtimeModelHelp => '麦克风音频和简短播报内容将发送给配置的服务商。支持桌面端和移动端。';

  @override
  String get callRealtimeEndpoint => '实时 WebSocket 地址';

  @override
  String get callRealtimeModelName => '模型';

  @override
  String get callRealtimeVoiceName => '音色';

  @override
  String get callRealtimeApiKey => 'API 密钥';

  @override
  String get callRealtimeInvalid => '请填写安全的 WebSocket 地址、模型、音色和 API 密钥。';

  @override
  String get callRealtimeTest => '测试连接';

  @override
  String get callRealtimeTestSucceeded => '已连接实时语音模型。';

  @override
  String get callRealtimeTestFailed => '连接实时语音模型失败，请核对地址和凭据。';
}
