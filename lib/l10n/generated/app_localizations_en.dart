// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get relayCopyDeviceCode => 'Copy device code';

  @override
  String get relayPairingUpdates =>
      'This window updates after you approve the device.';

  @override
  String get relayLoadingComputers => 'Loading computers…';

  @override
  String get accountConnection => 'Current connection';

  @override
  String get accountAndConnection => 'Account and connection';

  @override
  String get accountSignIn => 'Sign in';

  @override
  String get accountSignedIn => 'Signed in';

  @override
  String get accountSignedOut => 'Signed out';

  @override
  String get accountThisComputer => 'This computer';

  @override
  String get accountCurrentComputer => 'Current computer';

  @override
  String get accountNoComputer => 'No computer connected';

  @override
  String get accountConnectionOptions => 'View connection options';

  @override
  String get accountConnected => 'Connected';

  @override
  String get accountConnectionPrompt =>
      'Sign in to choose an authorized computer.';

  @override
  String get accountConnectionMethod => 'Connection method';

  @override
  String get accountLocalConnection => 'Local connection';

  @override
  String get accountDirectConnection => 'Direct connection';

  @override
  String get accountRelayConnection => 'Account connection';

  @override
  String get accountNoConnection => 'No connection';

  @override
  String get accountLabel => 'Account';

  @override
  String get accountComputerAddress => 'Computer address';

  @override
  String get accountSwitchComputer => 'Switch computer';

  @override
  String get accountUseAddress => 'Use computer address';

  @override
  String get mobileAdbChoose => 'Select ADB phone';

  @override
  String get mobileAdbNone => 'No phone';

  @override
  String get mobileAdbThisPhone => 'This phone';

  @override
  String get mobileAdbEmpty =>
      'No phones available. Connect another phone to this Bridge and enable sharing on its remote debugging screen.';

  @override
  String get mobileAdbShare => 'Share with authorized clients of this Bridge';

  @override
  String get mobileAdbChat => 'Chat with an agent about this phone';

  @override
  String get mobileAdbPromptToggle => 'Include ADB phone';

  @override
  String get mobileAdbChatTask =>
      'Inspect and describe the current screen on this phone.';

  @override
  String get mobileAdbHttpTitle => 'Connect over HTTP?';

  @override
  String mobileAdbHttpNotice(String origin) {
    return '$origin uses an unencrypted connection. Others on the network could read or tamper with Bridge credentials, pairing codes and screenshots. Continue only on a trusted network or encrypted VPN.';
  }

  @override
  String get mobileAdbHttpAllow => 'Use HTTP for this session';

  @override
  String get mobileAdbOpenSettings => 'Open Developer options';

  @override
  String get mobileAdbPairSteps =>
      '1. Tap Open Developer options. If both apps do not appear side by side, open Recents, tap the icon above the Settings card, choose Split screen, then select Omni Code.\n2. In Wireless debugging, select Pair device with pairing code and keep the dialog open.\n3. Enter the port after the colon and the six-digit code from the dialog, then tap Pair. After pairing, enter the connection port.';

  @override
  String get mobileAdbConnectSteps =>
      'For a new Bridge, enable First-time pairing above.\nIf already paired, enter the number after the colon in IP address & port on the Wireless debugging screen. Tap Start remote debugging to let the Bridge control this phone. Leaving this page ends the session.';

  @override
  String get mobileAdbSettingsFallback =>
      'Search for Developer options in Settings. If it is hidden, tap Build number seven times in About phone.';

  @override
  String get mobileAdbAuthDenied =>
      'Bridge denied the connection. For a direct connection, request device access on the home screen and approve it on the Bridge host. For Relay, check the device’s Relay authorization.';

  @override
  String get mobileAdbTitle => 'Android remote debugging';

  @override
  String get mobileAdbInstructions =>
      'Connect to Wi-Fi. Open Developer options below, turn on Wireless debugging, then tap its name to view its details.';

  @override
  String get mobileAdbPairNew => 'First-time pairing';

  @override
  String get mobileAdbPairPort => 'Port in the pairing dialog';

  @override
  String get mobileAdbConnectPort =>
      'Connection port on the Wireless debugging screen';

  @override
  String get mobileAdbCode => 'Six-digit pairing code';

  @override
  String get mobileAdbStop => 'Stop';

  @override
  String get mobileAdbPair => 'Pair';

  @override
  String get mobileAdbStart => 'Start remote debugging';

  @override
  String get mobileAdbCapture => 'Capture screen';

  @override
  String get mobileAdbInvalid => 'Check the port and pairing code.';

  @override
  String get mobileAdbOpening => 'Connecting…';

  @override
  String get mobileAdbPaired =>
      'Paired. Enter the connection port on the Wireless debugging screen.';

  @override
  String get mobileAdbClosed => 'Connection closed.';

  @override
  String get mobileAdbStopped => 'Stopped.';

  @override
  String mobileAdbConnected(String device) {
    return 'Bridge connected to $device';
  }

  @override
  String mobileAdbFailed(String error) {
    return 'Connection failed: $error';
  }

  @override
  String get deviceAccessBackgroundRelayRequest =>
      'Open Omni Code to review pending Relay access requests.';

  @override
  String get deviceAccessBackgroundRequest =>
      'Open Omni Code to review a pending direct access request.';

  @override
  String get directScanAmbiguous =>
      'More than one Bridge address is visible. Point the camera at just the target device’s code.';

  @override
  String get deviceAccessAllowDirect => 'Allow direct access';

  @override
  String get deviceAccessAllowRelay => 'Allow Relay access';

  @override
  String get deviceAccessRejectRequest => 'Reject request';

  @override
  String get deviceAccessNotProvided => 'Not provided';

  @override
  String deviceAccessNewRelayRequest(String device, String service) {
    return '$device is requesting Relay access to $service.';
  }

  @override
  String deviceAccessNewRequest(String device) {
    return '$device is requesting direct access to this device.';
  }

  @override
  String get deviceAccessRequestMissing =>
      'This request is no longer in this device’s records.';

  @override
  String get directCodeNetworkError =>
      'Could not read this device’s network addresses. Retry, or enter the Bridge address on the requesting device.';

  @override
  String get directReapply => 'Request access again';

  @override
  String get deviceAccessRemoved => 'Authorization removed';

  @override
  String get deviceAccessLocalSection => 'Local access';

  @override
  String get deviceAccessOsUser =>
      'Uses the current operating system user’s permissions. No device pairing required.';

  @override
  String get deviceAccessLegacyDirect =>
      'Legacy direct authorization for this client';

  @override
  String get deviceAccessOtherSection => 'Remote authorizations';

  @override
  String get deviceAccessRevokeAll => 'Revoke all remote authorizations';

  @override
  String deviceAccessBulkWarning(int count) {
    return 'Revoke these $count removable direct and Relay authorizations for remote access? Local access, pending requests and device bans are unchanged.';
  }

  @override
  String deviceAccessBulkResult(int confirmed, int remaining) {
    return 'Revocation confirmed: $confirmed. Not confirmed: $remaining.';
  }

  @override
  String deviceAccessApprovedResult(String device, String target) {
    return 'Approved $device · $target.';
  }

  @override
  String deviceAccessRejectedResult(String device, String target) {
    return 'Rejected the request from $device · $target.';
  }

  @override
  String get deviceAccessIdentifier => 'Device ID';

  @override
  String get deviceAccessTargetLabel => 'Access target';

  @override
  String get deviceAccessThisDevice => 'This device';

  @override
  String get deviceAccessScopeTitle => 'Access after approval';

  @override
  String deviceAccessQueueDeadline(String time) {
    return 'Due $time';
  }

  @override
  String deviceAccessRelayAllow(String device, String service) {
    return 'Allow $device to access $service through Relay?';
  }

  @override
  String get directSubmitRequest => 'Request access to this Bridge';

  @override
  String get directSwitchSeparate =>
      'Save or discard approval settings before changing Bridge.';

  @override
  String get directScanTitle => 'Scan connection QR code';

  @override
  String get directScanGuide =>
      'Scan the code displayed on the target computer. This only fills in its Bridge address.';

  @override
  String get directScanInvalid =>
      'Not a Bridge address. Scan a connection QR code or enter the address manually.';

  @override
  String get directScanManual => 'Enter address manually';

  @override
  String get directScanDenied =>
      'Camera permission was denied. You can still enter the address manually.';

  @override
  String get directScanUnavailable =>
      'Camera unavailable. Enter the Bridge address manually.';

  @override
  String get directCodePortError => 'Enter a port between 1 and 65535.';

  @override
  String get directConnectionCode => 'Show connection QR code';

  @override
  String get directConnectHere => 'Connect to this computer';

  @override
  String get directCodeGuide =>
      'Choose the address reachable from the requesting device and check the Bridge port. Scan the code or enter the address. Scanning does not grant access or submit a request.';

  @override
  String get directCodeNetwork => 'Network address';

  @override
  String get directCodePort => 'Bridge port';

  @override
  String get directCodeNoNetwork =>
      'No local IPv4 address available. Connect to the network and retry, or enter the Bridge address on the requesting device.';

  @override
  String get deviceAccessRequestedAt => 'Requested at';

  @override
  String get deviceAccessEnable => 'Enable direct access';

  @override
  String get deviceAccessDisable => 'Disable direct access';

  @override
  String get deviceAccessRemove => 'Remove authorization';

  @override
  String get deviceAccessDisabled => 'Disabled';

  @override
  String get deviceAccessEnabled => 'Enabled';

  @override
  String deviceAccessGrantTarget(String device) {
    return '$device · Direct → this computer';
  }

  @override
  String get deviceAccessRemoveHint =>
      'A new approval will be required. Other connection methods, projects and accepted tasks are unaffected.';

  @override
  String get deviceAccessTitle => 'Device access';

  @override
  String get deviceAccessLocal =>
      'Manage access to this computer and its Relay service';

  @override
  String get deviceAccessRelayUnavailable =>
      'Relay records could not be refreshed. Refresh to check the service.';

  @override
  String get deviceAccessRelayScope =>
      'This device will be able to view current and future projects available to its identity on this service, read sessions, and start tasks. This does not grant direct access or permission to manage devices.';

  @override
  String get deviceAccessPending => 'Pending';

  @override
  String get deviceAccessRecords => 'Authorizations';

  @override
  String get deviceAccessNoPending => 'No pending requests';

  @override
  String get deviceAccessNoPendingHint =>
      'New device access requests will appear here.';

  @override
  String get deviceAccessNoGrants => 'No authorized devices';

  @override
  String get deviceAccessDirect => 'Direct';

  @override
  String get deviceAccessUnknownDevice => 'Unknown device';

  @override
  String get deviceAccessScope =>
      'This device will be able to view current and future projects available to its identity on this computer, read sessions, and start tasks. It will not be able to manage device access.';

  @override
  String deviceAccessAllowPrompt(String device) {
    return 'Allow $device to access this computer directly?';
  }

  @override
  String get directRequestTitle => 'Direct access request';

  @override
  String get directRequestPending => 'Awaiting approval';

  @override
  String get directRequestApproved => 'Approved';

  @override
  String get directRequestRejected => 'Rejected';

  @override
  String get directRequestExpired => 'Expired';

  @override
  String get directRequestWithdrawn => 'Withdrawn';

  @override
  String get directRequestWithdraw => 'Withdraw request';

  @override
  String get directRequestUnknown => 'Status not confirmed. Refresh to check.';

  @override
  String get directRequestDeadline => 'Expires at';

  @override
  String get approvalMode => 'Approval mode';

  @override
  String get approvalModeManual => 'Manual approval';

  @override
  String get approvalModeSmart => 'Smart approval';

  @override
  String get approvalModeAuto => 'Auto approve';

  @override
  String get approvalModeManualDescription =>
      'Ask you to approve tool requests.';

  @override
  String get approvalModeSmartDescription =>
      'Use rules and configured AI review; ask when uncertain.';

  @override
  String get approvalModeAutoDescription =>
      'Approve all supported tool requests, including high-risk actions.';

  @override
  String get approvalModeSaveFailed =>
      'Could not save approval mode. Please try again.';

  @override
  String get recentSessionsScope => 'Recent session scope';

  @override
  String get recentSessionsCurrentProject => 'Current project';

  @override
  String get recentSessionsAllProjects => 'All projects';

  @override
  String get acceptanceRequestTimedOutTitle => 'Acceptance service timed out';

  @override
  String get acceptanceRequestTimedOutHint =>
      'The service did not respond within 10 minutes. The task may still be running. Refresh its status before starting again.';

  @override
  String get acceptanceRequestFailedTitle =>
      'Could not complete the acceptance request';

  @override
  String get acceptanceRequestFailedHint =>
      'Check your connection to Bridge, then refresh the status and try again. Existing acceptance records are preserved.';

  @override
  String get acceptanceRefreshStatus => 'Refresh status';

  @override
  String get acceptanceRetryRun => 'Retry acceptance';

  @override
  String get acceptanceErrorDetails => 'View error details';

  @override
  String get appTitle => 'Omni Code';

  @override
  String get settingsConnectionCategory => 'Connection & devices';

  @override
  String get settingsConnectionCategoryDescription =>
      'Direct connection, Relay, device access';

  @override
  String get settingsPreferencesCategory => 'Client preferences';

  @override
  String get settingsPreferencesCategoryDescription =>
      'Language, appearance, notifications and replies';

  @override
  String get settingsToolsCategory => 'Agents & tools';

  @override
  String get settingsToolsCategoryDescription =>
      'Models, extensions, approvals and task analysis';

  @override
  String get settingsSpeechCategory => 'Speech & acceptance';

  @override
  String get settingsSpeechCategoryDescription =>
      'Speech services and application acceptance';

  @override
  String get settingsDiagnosticsCategory => 'Updates & diagnostics';

  @override
  String get settingsDiagnosticsCategoryDescription =>
      'App updates, diagnostics and privacy';

  @override
  String get settingsPreferencesScope =>
      'Applies to this client. Preferences save automatically.';

  @override
  String get settingsBridgeConnected => 'Connected';

  @override
  String get settingsBridgeUnverified => 'Connection unverified';

  @override
  String get settingsApprovalPending =>
      'Bridge did not confirm the write. Check which settings took effect on the original Bridge before retrying.';

  @override
  String get settingsApprovalCheck => 'Check saved settings';

  @override
  String get settingsApprovalRetry => 'Retry approval settings';

  @override
  String get settingsApprovalDraftTargetChanged =>
      'This draft belongs to a different Bridge connection. Reload approval settings before editing this Bridge.';

  @override
  String get settingsApprovalReload => 'Reload approval settings';

  @override
  String get settingsApprovalPolicyUnavailable =>
      'Could not verify the approval policy on this Bridge. Reload before editing.';

  @override
  String get settingsApprovalLocalCopyFailed =>
      'Bridge saved the approval settings. The client copy could not be saved.';

  @override
  String get settingsApprovalRetryLocal => 'Retry saving client copy';

  @override
  String get settingsDiagnosticDetails => 'Diagnostics and error details';

  @override
  String get settingsDiagnosticRecheck => 'Recheck Bridge connection';

  @override
  String get settingsLastError => 'Last settings error (UTC)';

  @override
  String get settingsDiagnosticCopy => 'Copy diagnostics summary';

  @override
  String get settingsDiagnosticConnectionMode => 'Connection mode';

  @override
  String get settingsDiagnosticReachable => 'Status reachable';

  @override
  String get settingsDiagnosticUnavailable => 'Status unavailable';

  @override
  String get settingsDiagnosticUnchecked => 'Not checked';

  @override
  String get settingsDiagnosticDirect => 'Direct';

  @override
  String get settingsDiagnosticBridgeVersion => 'Bridge version';

  @override
  String get settingsDiagnosticConnectionError =>
      'Bridge connection failed. Check that the Bridge is online and review its address and access status.';

  @override
  String get settingsDiagnosticUpdateError =>
      'The update could not be completed. Check the release channel and try again.';

  @override
  String get settingsDiagnosticSaveError =>
      'The settings operation failed. Review the setting and try again.';

  @override
  String get settingsRecoveryTitle => 'Recover client settings';

  @override
  String get settingsRecoveryDescription =>
      'This client could not read its saved settings. Restore the previous backup or reset this client\'s settings to their defaults.';

  @override
  String get settingsRecoveryRestore => 'Restore backup';

  @override
  String get settingsRecoveryReset => 'Reset client settings';

  @override
  String get settingsRecoveryUnavailable => 'No readable backup is available.';

  @override
  String get settingsRecoveryFailed =>
      'Client settings could not be recovered. You can try again.';

  @override
  String get settingsCompatibilityTitle => 'Bridge version is incompatible';

  @override
  String get settingsCompatibilityDetails =>
      'This Bridge can be inspected, but configuration, device access changes, and task requests are paused until you update.';

  @override
  String get settingsCompatibilityUpdate => 'Open update options';

  @override
  String get settingsDirectAddress => 'Direct connection address';

  @override
  String get settingsRegenerateClientId => 'Regenerate client ID';

  @override
  String get settingsRegenerateClientIdWarning =>
      'This client will receive a new ID. A remote direct connection may need to be authorized again.';

  @override
  String get settingsNotifications => 'Notifications';

  @override
  String get settingsNotificationsSummary =>
      'Choose which session and device alerts to receive.';

  @override
  String get settingsNotificationInput => 'Input required';

  @override
  String get settingsNotificationReplies => 'Replies and completion';

  @override
  String get settingsNotificationFailures => 'Task failures';

  @override
  String get settingsNotificationDeviceAccess => 'Device access requests';

  @override
  String get settingsNotificationSyncPending =>
      'Saved on this client. Push settings still need to sync to this Bridge.';

  @override
  String get settingsNotificationTargetUnavailable =>
      'This session is unavailable on the current Bridge. Check the connection and your access.';

  @override
  String get settingsDefaultSessionOptions => 'Default agent and model';

  @override
  String get settingsUseSessionOptions => 'Use this selection';

  @override
  String get settingsConfirmSessionOptions =>
      'Confirm the recommended agent and model for this session.';

  @override
  String get settingsSessionOptionsUnavailable =>
      'The saved agent or model is unavailable. Choose a replacement to keep this draft.';

  @override
  String get settingsNoAvailableAgent =>
      'Set up an available agent for this Bridge before continuing.';

  @override
  String get settingsDefaultSessionOptionsScope =>
      'Applies to new sessions on the current Bridge.';

  @override
  String get settingsDefaultSessionOptionsUnset => 'Choose an agent and model';

  @override
  String get settingsDefaultSessionOptionsTargetChanged =>
      'The Bridge changed. Open the settings again to choose defaults for the current Bridge.';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get assistantSection => 'Assistant';

  @override
  String get automaticTaskAnalysis => 'Automatically analyze tasks';

  @override
  String get automaticTaskAnalysisHelp =>
      'Bridge identifies tasks after replies finish, even when the app is closed. Turning this off also hides task lists.';

  @override
  String get taskAnalysisPrompt => 'Task analysis prompt';

  @override
  String get taskAnalysisPromptHelp =>
      'Only development tasks are identified by default. Customize which requests count as tasks.';

  @override
  String get taskAnalysisPromptEditorHelp =>
      'This prompt is saved on the current Bridge and shared by all clients. The next analysis will reassess existing tasks using these rules. Save an empty prompt to restore the default.';

  @override
  String get taskAnalysisPromptReset => 'Restore default';

  @override
  String get taskAnalysisPromptLoading => 'Loading task analysis prompt…';

  @override
  String get save => 'Save';

  @override
  String get saving => 'Saving...';

  @override
  String get systemSection => 'System';

  @override
  String get languageSection => 'Language and appearance';

  @override
  String get languageLabel => 'App language';

  @override
  String get languageSystem => 'Follow system';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageChinese => 'Chinese';

  @override
  String get bridgeSection => 'Bridge';

  @override
  String get bridgeUrlLabel => 'Bridge URL';

  @override
  String get bridgeHelp =>
      'Use 127.0.0.1:8787 with adb reverse. For LAN access, enter your computer IP. The server can allow requests by token and client ID.';

  @override
  String get appUpdateSection => 'App Update';

  @override
  String get updateManifestUrlLabel => 'Manifest URL';

  @override
  String get updateTargetVersionLabel => 'Target version';

  @override
  String get updateTargetVersionHelp =>
      'Optional. Enter a release version like 0.2.1 to download that specific GitHub release instead of the latest one.';

  @override
  String get checkingUpdate => 'Checking...';

  @override
  String get checkAppUpdate => 'Check app update';

  @override
  String get updateHelp =>
      'By default, updates are checked from the official GitHub release manifest. You can override it with a custom manifest URL, including a self-hosted Bridge manifest. When a new version is found, the system opens the download link and handles installation.';

  @override
  String get speechSection => 'Speech';

  @override
  String get ttsProviderLabel => 'TTS Provider';

  @override
  String get asrProviderLabel => 'ASR Provider';

  @override
  String get bridgeCloudProxy => 'Bridge / Cloud relay';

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
  String get aiApprovalSection => 'AI Approval';

  @override
  String get enableAiApproval => 'Enable AI-assisted approval';

  @override
  String get enableAiApprovalSubtitle =>
      'Use a configured model to approve low-risk commands';

  @override
  String get aiApprovalModel => 'Approval model';

  @override
  String get aiApprovalProvider => 'Approval model provider';

  @override
  String get loadingApprovalModels => 'Loading models...';

  @override
  String get approvalModelsLoadFailed =>
      'Could not load models; configured defaults are shown';

  @override
  String get noApprovalModels => 'No models returned by this provider';

  @override
  String get loadingModelProviders => 'Loading configured models...';

  @override
  String get noConfiguredModels =>
      'Configure and enable a model provider first';

  @override
  String get modelProvidersLoadFailed => 'Could not load configured models';

  @override
  String get selectAiApprovalModel => 'Select an approval model';

  @override
  String get aiApprovalMaxRisk => 'Highest auto-approval risk';

  @override
  String get aiApprovalHelp =>
      'Saved settings sync to the current Bridge. Keeping Low is recommended. High-risk commands, failed calls, or hard-blocked rules still fall back to manual approval on the phone.';

  @override
  String get aiApprovalPrompt => 'Global approval prompt';

  @override
  String get aiApprovalPromptHint => 'Add organization-wide approval guidance';

  @override
  String get aiApprovalPromptEntrySubtitle =>
      'Edit the instructions used for automatic approval decisions';

  @override
  String get projectAiApprovalPrompt => 'Project approval prompt';

  @override
  String get projectAiApprovalPromptHint =>
      'Add approval guidance for this project';

  @override
  String get alwaysAllowedCommands => 'Always allowed commands';

  @override
  String get alwaysAllow => 'Always allow';

  @override
  String get autoApprovalAiReviewTitle => 'AI recommends your review';

  @override
  String get autoApprovalRiskThresholdTitle =>
      'Risk exceeds the automatic approval limit';

  @override
  String get autoApprovalHardBlockTitle => 'Blocked by a safety rule';

  @override
  String get autoApprovalReviewFailedTitle =>
      'Automatic review was unavailable';

  @override
  String get autoApprovalHardBlockReason =>
      'This command affects a protected or project-external resource, so it needs your confirmation.';

  @override
  String get autoApprovalReviewFailedReason =>
      'The approval model could not complete its review, so this request was sent to you instead.';

  @override
  String get projectApprovalSettingsSaved => 'Project approval settings saved';

  @override
  String get riskLow => 'Low';

  @override
  String get riskMedium => 'Medium';

  @override
  String get riskHigh => 'High';

  @override
  String get autoSpeakReplies => 'Auto-play agent replies';

  @override
  String get autoSpeakRepliesSubtitle =>
      'Start playback automatically after the AI reply finishes';

  @override
  String get speechPlaybackPrompt => 'Optimize replies for speech playback';

  @override
  String get trimAsrSilence => 'Trim silence before upload';

  @override
  String get trimAsrSilenceHelp =>
      'Detect speech locally for live recognition and recorded transcription. Keep short pauses and send about one second of silence at longer pauses.';

  @override
  String get speechPlaybackPromptSubtitle =>
      'When a reply will be spoken aloud, ask the agent to avoid hard-to-read-aloud content unless you explicitly request it.';

  @override
  String get compressReplies => 'Compress AI replies';

  @override
  String get compressRepliesSubtitle =>
      'When enabled, new sessions ask the AI to summarize what it did briefly';

  @override
  String get compressReplyMaxChars => 'Compressed reply max chars';

  @override
  String settingsReplyLimitValue(int count) {
    return '$count characters';
  }

  @override
  String get settingsReplyLimitInvalid => 'Enter a positive whole number.';

  @override
  String get settingsSaved => 'Settings saved';

  @override
  String get connectingBridge => 'Connecting...';

  @override
  String get settingsReconnectBridge => 'Reconnect to Bridge';

  @override
  String get settingsSavedBridgeConnected =>
      'Settings saved. Connected to Bridge.';

  @override
  String get settingsSavedBridgeAuthorizationRequired =>
      'Bridge URL saved. Authorize this device on the home screen.';

  @override
  String settingsSavedBridgeConnectionFailed(Object error) {
    return 'Bridge URL saved, but the connection failed: $error';
  }

  @override
  String get bridgeConnectionTimedOut =>
      'Connection timed out. Check the Bridge URL and your network, then save to retry.';

  @override
  String settingsSaveFailed(Object error) {
    return 'Failed to save settings: $error';
  }

  @override
  String alreadyLatestVersion(Object version) {
    return 'Already up to date: $version';
  }

  @override
  String newVersionFound(Object versionName) {
    return 'New version $versionName';
  }

  @override
  String targetVersionReady(Object versionName) {
    return 'Version $versionName is ready';
  }

  @override
  String targetVersionNotFound(Object version) {
    return 'Version $version could not be found or downloaded';
  }

  @override
  String get targetVersionDowngradeWarning =>
      'If this is an older version than the one currently installed, Android may block the install as a downgrade.';

  @override
  String currentVersion(Object version) {
    return 'Current version: $version';
  }

  @override
  String get later => 'Later';

  @override
  String get updateNow => 'Update now';

  @override
  String get downloadingUpdate => 'Downloading update';

  @override
  String downloadedBytes(Object received) {
    return 'Downloaded $received';
  }

  @override
  String downloadProgress(Object received, Object total) {
    return '$received / $total';
  }

  @override
  String get homeManageByProject => 'Manage Codex by project';

  @override
  String homeBridgeAddress(Object address) {
    return 'Current Bridge: $address';
  }

  @override
  String get homeIntro =>
      'Open a project first, then choose an existing session or start a new Codex session under that project.';

  @override
  String get projectsTitle => 'Projects';

  @override
  String get selectProject => 'Select project';

  @override
  String get createProject => 'Create project';

  @override
  String get createNewProject => 'Create new project';

  @override
  String get newProject => 'New project';

  @override
  String get retry => 'Retry';

  @override
  String get changeBridge => 'Change Bridge';

  @override
  String get editMessage => 'Edit';

  @override
  String get withdrawMessage => 'Withdraw';

  @override
  String get removeMessage => 'Remove message';

  @override
  String projectCount(int count) {
    return '$count sessions';
  }

  @override
  String sessionCount(int count) {
    return '$count sessions';
  }

  @override
  String projectsCount(int count) {
    return '$count projects';
  }

  @override
  String projectUpdatedAt(Object time) {
    return 'Updated $time';
  }

  @override
  String loadProjectsFailed(Object error) {
    return 'Failed to load projects: $error';
  }

  @override
  String get noProjectsYet => 'No projects yet';

  @override
  String get noProjectsHelp =>
      'Create a project first, fill in the local code directory, then start or resume a Codex session inside it.';

  @override
  String get projectName => 'Project name';

  @override
  String get localPath => 'Local directory path';

  @override
  String get cancel => 'Cancel';

  @override
  String get projectIntro =>
      'Open any session to continue the existing context, or create a new Codex session under this project.';

  @override
  String get homePrompt => 'Remote agent cockpit';

  @override
  String get homeCreateProjectHint => 'Add local codebase';

  @override
  String get homeBrowseProjects => 'Browse all';

  @override
  String get searchSessions => 'Search session title or summary';

  @override
  String get searchProjects => 'Search project name or path';

  @override
  String get noSearchResultsTitle => 'No matches found';

  @override
  String get noSearchResultsBody =>
      'Try a different project name, path, session title, or summary.';

  @override
  String get themeSection => 'Theme';

  @override
  String get themeFollowSystem => 'Follow system';

  @override
  String get themeLight => 'Light';

  @override
  String get themeDark => 'Dark';

  @override
  String get sessionsTitle => 'Recent';

  @override
  String get recentSessionsTitle => 'Recent sessions';

  @override
  String loadSessionsFailed(Object error) {
    return 'Failed to load sessions: $error';
  }

  @override
  String sessionUpdatedAtWithAgent(Object agent, Object time) {
    return '$agent · Updated $time';
  }

  @override
  String forkedFromSession(Object source) {
    return 'Forked from $source';
  }

  @override
  String loadMoreSessions(int count) {
    return 'Load more ($count)';
  }

  @override
  String get loadMoreSessionsLabel => 'Load more';

  @override
  String get newSession => 'New session';

  @override
  String get sessionStatusIdle => 'Idle';

  @override
  String get sessionStatusRunning => 'Running';

  @override
  String get sessionStatusAwaitingApproval => 'Awaiting approval';

  @override
  String get sessionStatusInterrupted => 'Interrupted';

  @override
  String get sessionStatusWaiting => 'Waiting';

  @override
  String get sessionStatusFailed => 'Failed';

  @override
  String get noSessionsYet => 'No sessions in this project yet';

  @override
  String get noSessionsHelp =>
      'After starting a Codex session, you can return to this project and reopen the same conversation later.';

  @override
  String get noSessionsMatched =>
      'No matching sessions. Try a different keyword.';

  @override
  String get sessionTitleOptional => 'Session title (optional)';

  @override
  String get agentLabel => 'Agent';

  @override
  String get agentInstalledStatus => 'Installed';

  @override
  String get agentNotInstalledStatus => 'Not installed';

  @override
  String get installAgent => 'Install agent';

  @override
  String get installingAgent => 'Installing...';

  @override
  String get create => 'Create';

  @override
  String get creatingSession => 'Creating session...';

  @override
  String get waitingApprovalProcessing => 'Waiting for approval processing...';

  @override
  String get waitingApprovalListening => 'Listening for approval...';

  @override
  String get connectHeader => 'Connect Bridge';

  @override
  String get connectPrompt => 'Connect your Bridge to get started.';

  @override
  String get connectWelcomeTitle => 'Welcome to Omni Code';

  @override
  String get connectWelcomeBody =>
      'Run the Bridge service on your computer, then authorize this device to open projects and continue sessions.';

  @override
  String get connectDesktopWelcomeBody =>
      'Install Bridge on this computer, or connect to a Bridge that is already running.';

  @override
  String get connectExistingBridgeTitle => 'Connect to an existing Bridge';

  @override
  String get connectExistingBridgeBody =>
      'Enter the address of a Bridge running on this or another computer, then authorize this device.';

  @override
  String get localBridgeTitle => 'Run Bridge on this computer';

  @override
  String get localBridgeBody =>
      'Download, install, start, and connect in one click. Bridge starts automatically when you sign in and keeps running after you close the client.';

  @override
  String get localBridgeInstallAction => 'Install and enable auto-start';

  @override
  String get localBridgeChecking => 'Checking this computer…';

  @override
  String get localBridgeDownloading => 'Downloading Bridge…';

  @override
  String get localBridgeInstalling => 'Verifying and installing…';

  @override
  String get localBridgeConfiguring => 'Configuring auto-start…';

  @override
  String get localBridgeStarting => 'Starting Bridge…';

  @override
  String get localBridgeAuthorizing => 'Authorizing and connecting…';

  @override
  String get localBridgeExistingError =>
      'A service is already using local port 8787. Use “Connect to an existing Bridge” below to avoid a duplicate installation.';

  @override
  String get localBridgeIncompatibleError =>
      'This Bridge version is incompatible with the client. Update Bridge to a compatible release, or continue with Agent.';

  @override
  String localBridgeNoCompatibleRelease(String version) {
    return 'GitHub has no Bridge release that meets the minimum version requirement of $version.';
  }

  @override
  String get localBridgeVersionCheckFailed =>
      'Could not read the installed Bridge version using --version.';

  @override
  String localBridgeVersionTooOld(String version) {
    return 'The installed Bridge is older than $version. Update Bridge and try again.';
  }

  @override
  String get localBridgeWorkspaceAgentUnavailable =>
      'The running Bridge does not support the /workspace-agent endpoint. Restart Bridge if you have already updated it.';

  @override
  String get localBridgeDownloadError =>
      'Could not download a Bridge release for this computer. Check your connection to GitHub and retry.';

  @override
  String get localBridgeVerifyError =>
      'The download failed verification or has no checksum and was not run. Retry the download.';

  @override
  String get localBridgeInstallError =>
      'Installation did not finish. Check your home directory permissions and system compatibility, then retry.';

  @override
  String get localBridgeStartupError =>
      'Bridge has not started successfully. Check the logs in .omni-code-bridge in your home directory and startup permissions, then retry.';

  @override
  String get localBridgeAuthError =>
      'Bridge is installed, but local authorization did not finish. Retry or use “Connect to an existing Bridge”.';

  @override
  String get localBridgeUnsupportedError =>
      'Automatic installation is not supported on this system or processor. Connect to an existing Bridge.';

  @override
  String get localBridgeBusyError =>
      'Another window is installing Bridge. Wait for it to finish, then retry.';

  @override
  String get bridgeAgentContinue => 'Continue with Agent';

  @override
  String get bridgeAgentTitle => 'Agent-assisted Bridge setup';

  @override
  String get bridgeAgentIntro =>
      'Use your configured model to analyze the failure and local diagnostics and help finish installation. Repair commands are shown for you to run before they execute.';

  @override
  String get bridgeAgentConfigureModel => 'Configure assistant model';

  @override
  String get bridgeAgentSaveAndContinue => 'Save and continue';

  @override
  String get bridgeAgentInvalidUrl =>
      'Enter an HTTP or HTTPS API address without credentials, query parameters, or fragments.';

  @override
  String get bridgeAgentChooseModel => 'Choose assistant model';

  @override
  String get bridgeAgentInitialRequest =>
      'Analyze the failed installation. Help me install and start the local Bridge, enable startup at sign-in, and connect this desktop client.';

  @override
  String get bridgeAgentModelRequired =>
      'No usable model is configured. Enter the API address, credentials, and a specific model. Setup assistance continues after you save.';

  @override
  String get bridgeAgentSaveError =>
      'Could not save the model configuration. Check local settings storage permissions and retry.';

  @override
  String get bridgeAgentAuthError =>
      'The model endpoint rejected the request. Check the API key, account permissions, and API format.';

  @override
  String get bridgeAgentRateLimit =>
      'The model endpoint is rate limited. Retry later or choose another model.';

  @override
  String get bridgeAgentTurnLimit =>
      'This turn reached the automatic step limit. Add more information to continue with the agent.';

  @override
  String get bridgeAgentRequestError =>
      'The model request did not finish. Check your connection, API address, model name, and API format, then retry.';

  @override
  String get bridgeAgentRunCommand => 'Run this command';

  @override
  String get bridgeAgentDeclineCommand => 'Do not run';

  @override
  String get bridgeAgentMessageHint =>
      'Add environment details or tell the agent what to do next…';

  @override
  String get bridgeAgentActionDone => 'The local action finished.';

  @override
  String get bridgeAgentCommandSkipped =>
      'Command skipped. The agent will consider another approach.';

  @override
  String get bridgeAgentActionFailed =>
      'The local action did not finish. The agent will use the failure details to continue.';

  @override
  String get connectBridgeHint =>
      'Use your computer IP if the phone is on the same LAN.';

  @override
  String get connectDownloadTitle => 'Download Bridge service';

  @override
  String get connectDownloadBody =>
      'Get the service from GitHub on the computer that hosts your local projects.';

  @override
  String get connectDownloadRepo =>
      'github.com/omni-stream-ai/omni-code-bridge';

  @override
  String get authorizeThisDevice => 'Authorize this device';

  @override
  String get connectNextStep => 'Next: approval screen';

  @override
  String get backToWelcome => 'Back to welcome';

  @override
  String get waitingApprovalHeader => 'Authorization';

  @override
  String get waitingApprovalHeaderSubtitle =>
      'Approve this device on your Bridge host.';

  @override
  String get turnPausedWaiting =>
      'This turn is paused and waiting for follow-up results...';

  @override
  String get speechReadyStatus => 'Voice transcription ready';

  @override
  String get waitingProcessApproval => 'Waiting to process approval...';

  @override
  String get stopReply => 'Stop reply';

  @override
  String get sessionStopPending => 'Waiting for the stop to be confirmed';

  @override
  String get sessionStopRejected => 'Could not stop this turn';

  @override
  String get sessionReplyRecordIncomplete =>
      'Some of the execution record may be missing';

  @override
  String get openVisualization => 'Open visualization';

  @override
  String get sessionCompletedWithoutFinalReply =>
      'Completed without a final reply';

  @override
  String get sessionAnswerPending => 'Waiting for your answer to be confirmed';

  @override
  String get sessionAnswerRejected => 'The answer was not accepted';

  @override
  String get sessionTerminalBusy => 'This session is open in the terminal';

  @override
  String get sessionTerminalBusyDetail =>
      'Input unlocks when the terminal closes this session.';

  @override
  String get sessionFork => 'Fork';

  @override
  String sessionForkFailed(String error) {
    return 'Could not fork this session: $error';
  }

  @override
  String get messageInputHint =>
      'Enter a task, for example: Help me inspect why the latest build failed';

  @override
  String get stopVoice => 'Stop voice';

  @override
  String get voiceInput => 'Voice input';

  @override
  String get keyboardInput => 'Keyboard input';

  @override
  String get voiceHoldToTalk => 'Hold to talk';

  @override
  String get voiceHoldRecording => 'Listening...';

  @override
  String get voiceHoldSlideUpHint => 'Slide up for text or cancel';

  @override
  String get voiceHoldReleaseHint => 'Release left for text, right to cancel';

  @override
  String get voiceHoldReleaseToText => 'Text';

  @override
  String get voiceHoldReleaseCancel => 'Cancel';

  @override
  String get voiceChatTitle => 'Voice chat';

  @override
  String get callModeListening => 'Go ahead, I\'m listening';

  @override
  String get callModePreparingListening => 'Preparing microphone';

  @override
  String get callModeSpeaking => 'Replying out loud';

  @override
  String get callModeWorking => 'Thinking through your request';

  @override
  String get callModeIdleSubtitle =>
      'Speak naturally. I will listen, send, and read the reply back.';

  @override
  String get callModePreparingListeningLabel => 'Preparing to listen';

  @override
  String get callModePreparingListeningDetail =>
      'Microphone and speech recognition are starting. Speech may not be captured yet.';

  @override
  String get callModeListeningReadyLabel => 'Listening now';

  @override
  String get callModeListeningReadyDetail =>
      'Start speaking whenever you\'re ready. Live transcription will show up here.';

  @override
  String get callModeWaitingWakeWordLabel => 'Waiting for wake word';

  @override
  String get callModeWaitingWakeWordDetail =>
      'Put the configured wake word at the start or end of the utterance. Middle matches are ignored.';

  @override
  String get callModeWakeWordDetectedLabel => 'Wake word detected';

  @override
  String get callModeWakeWordDetectedDetail =>
      'I am listening. The next utterance will be captured and sent.';

  @override
  String get callModeWakeWordAck => 'I am listening';

  @override
  String get callModeCommandAccepted => 'Let me think';

  @override
  String callModeRejectedSpeakerTranscript(String transcript) {
    return '$transcript (not selected speaker)';
  }

  @override
  String callModeRejectedWakeWordTranscript(String transcript) {
    return '$transcript (wake word not matched)';
  }

  @override
  String get callModeSpeechDetectedLabel => 'Speech detected';

  @override
  String get callModeSpeechDetectedDetail =>
      'Keep talking naturally. The current utterance is still being captured.';

  @override
  String get callModeWaitingForPauseLabel => 'Waiting for you to finish';

  @override
  String get callModeWaitingForPauseDetail =>
      'After a short pause, this utterance will be sent automatically.';

  @override
  String get callModeOpenChatHistory => 'Open chat history';

  @override
  String get showCallModeSubtitles => 'Show subtitles';

  @override
  String get hideCallModeSubtitles => 'Hide subtitles';

  @override
  String get startCallMode => 'Start call mode';

  @override
  String get stopCallMode => 'Stop call mode';

  @override
  String get callModeUnavailable =>
      'Call mode is unavailable until speech services finish initializing.';

  @override
  String get callModeRequiresStreamingAsr =>
      'Call mode requires Omni Bridge Local or a realtime ASR plugin.';

  @override
  String get callModeSection => 'Call settings';

  @override
  String get callModeAllowInterruptionsLabel => 'Allow speaking over replies';

  @override
  String get callModeAllowInterruptionsHelp =>
      'When enabled, speaking again during call mode will stop the current spoken reply and take over the turn.';

  @override
  String get callModeSpeechPauseLabel => 'Speech pause detection';

  @override
  String get callModeSpeechPauseHelp =>
      'How many milliseconds of silence to wait before sending the current utterance. Recommended range: 600-2400 ms.';

  @override
  String callModeSpeechPauseRangeError(int min, int max) {
    return 'Enter a value from $min to $max ms.';
  }

  @override
  String get callModeSpeechPauseBridgeOnlyHint =>
      'This pause setting currently applies precisely to Omni Bridge Local realtime call mode. Other ASR providers may keep their own built-in pause behavior.';

  @override
  String get callModeWakeWordLabel => 'Require wake word';

  @override
  String get callModeWakeWordHelp =>
      'When enabled, Omni Bridge Local uses its local keyword detector before accepting realtime speech. Unsupported phrases are rejected with a setup error.';

  @override
  String get callModeWakeWordsLabel => 'Wake words';

  @override
  String get callModeWakeWordsHelp =>
      'Separate multiple phrases with commas. English phrases and numbered pinyin such as ou1 mi3 are converted to model tokens. Direct Chinese characters are not supported.';

  @override
  String get callModeWakeWordsEmptyError => 'Enter at least one wake word.';

  @override
  String callModeWakeWordsUnsupportedError(String wakeWord, String example) {
    return '\"$wakeWord\" is not supported by the local wake-word model. Use an English phrase, numbered pinyin, or model token sequence such as \"$example\".';
  }

  @override
  String get callModeWakeWordModelUnsupported =>
      'The current speech model does not support wake words. Wake word detection has been automatically disabled.';

  @override
  String get send => 'Send';

  @override
  String get imageAttachment => 'Upload file or image';

  @override
  String get previewImage => 'Preview';

  @override
  String get imagePreviewTitle => 'Image preview';

  @override
  String get imagePreviewLoadFailed => 'Failed to load image preview';

  @override
  String get imagePreviewBgDark => 'Dark';

  @override
  String get imagePreviewBgLight => 'Light';

  @override
  String get imagePreviewBgChecker => 'Checker';

  @override
  String agentAwaitingPermission(Object agent) {
    return '$agent is waiting for permission';
  }

  @override
  String get desktopOnlyApproval =>
      'This request can currently only be handled on desktop.';

  @override
  String get approve => 'Approve';

  @override
  String get approveForSession => 'Allow for this session';

  @override
  String get reject => 'Reject';

  @override
  String get processing => 'Processing...';

  @override
  String get toolActivity => 'Tool activity';

  @override
  String get working => 'Working...';

  @override
  String get stopPlayback => 'Stop playback';

  @override
  String get playback => 'Play';

  @override
  String createSessionFailed(Object error) {
    return 'Failed to create session: $error';
  }

  @override
  String loadMessagesFailed(Object error) {
    return 'Failed to load messages: $error';
  }

  @override
  String restoreSessionFailed(Object error) {
    return 'Failed to restore session: $error';
  }

  @override
  String approvalSubmitFailed(Object error) {
    return 'Failed to submit approval: $error';
  }

  @override
  String get approvalAccepted => 'Approval granted';

  @override
  String get approvalAcceptedForSession =>
      'Similar future requests are allowed in this session';

  @override
  String get approvalAlwaysAllow => 'This kind of request is always allowed';

  @override
  String get approvalRejected => 'Approval rejected';

  @override
  String get approvalCancelled => 'Approval cancelled';

  @override
  String get microphonePermissionMissing =>
      'This device does not have microphone permission';

  @override
  String recordingInitFailed(Object error) {
    return 'Recording init timed out or failed: $error';
  }

  @override
  String ttsFailed(Object error) {
    return 'TTS failed: $error';
  }

  @override
  String get ttsAudioLinkUnavailable =>
      'The speech service did not return a usable audio link. Try generating the audio again.';

  @override
  String get ttsAudioDataMissing =>
      'The speech service did not return audio data. Try generating the audio again.';

  @override
  String get doubaoTtsVoiceResourceMismatch =>
      'This voice ID does not match the selected model. Enter a voice ID supported by that model in the Doubao Speech settings.';

  @override
  String ttsAudioDownloadFailed(int statusCode) {
    return 'Could not download the generated audio (HTTP $statusCode). Try generating it again.';
  }

  @override
  String ttsInitFailed(Object error) {
    return 'TTS init timed out or failed: $error';
  }

  @override
  String get reinitializingRecording => 'Reinitializing recording...';

  @override
  String get recordingInProgress =>
      'Recording. Tap once to stop and transcribe...';

  @override
  String startRecordingFailed(Object error) {
    return 'Failed to start recording: $error';
  }

  @override
  String stopRecordingFailed(Object error) {
    return 'Failed to stop recording: $error';
  }

  @override
  String get uploadingAudio => 'Uploading audio and transcribing...';

  @override
  String get recordingFileMissing => 'No recording file was produced';

  @override
  String get voiceTranscriptionComplete => 'Voice transcription complete';

  @override
  String voiceTranscriptionFailed(Object error) {
    return 'Voice transcription failed: $error';
  }

  @override
  String get voiceTokenPlanStreamingUnsupported =>
      'Token Plan does not support streaming speech recognition yet. Use non-realtime transcription in the Qwen Speech settings instead.';

  @override
  String get voiceHarnessMcpStreamingUnsupported =>
      'The Harness MCP benefit only covers text-to-speech. Use Token Plan or the Workspace API for streaming recognition.';

  @override
  String get voiceHarnessMcpAsrUnsupported =>
      'The Harness MCP benefit only covers text-to-speech. Switch to Token Plan or the Workspace API for recorded-speech transcription.';

  @override
  String get voiceHarnessMcpKeyRequired =>
      'The Harness MCP benefit requires an API key starting with sk-. sk-sp- keys are not supported.';

  @override
  String get voiceMcpApiKeyRequired =>
      'Fill in a DashScope API key starting with sk- in the Qwen Speech plugin first.';

  @override
  String voiceMcpFailed(Object error) {
    return 'MCP speech request failed: $error';
  }

  @override
  String get reinitializingTts => 'Reinitializing TTS...';

  @override
  String get requestingTts => 'Requesting TTS playback...';

  @override
  String ttsPlaybackFailed(Object error) {
    return 'TTS playback failed: $error';
  }

  @override
  String get sessionStillCreating =>
      'The session is still being created. Please wait.';

  @override
  String get sessionStillRunning =>
      'This session is still processing. Wait for this turn to finish before sending again.';

  @override
  String get messageInputRequired =>
      'Enter text or use voice recognition first';

  @override
  String sendFailed(Object error) {
    return 'Send failed: $error';
  }

  @override
  String get replyStopped => 'Stopped this reply';

  @override
  String get allToolActivity => 'All tool activity';

  @override
  String get close => 'Close';

  @override
  String get minimizeWindow => 'Minimize window';

  @override
  String get maximizeWindow => 'Maximize window';

  @override
  String get restoreWindow => 'Restore window';

  @override
  String get toolActivityDetail => 'Tool activity detail';

  @override
  String get detailType => 'Type';

  @override
  String get detailPhase => 'Phase';

  @override
  String get detailContent => 'Content';

  @override
  String get detailItems => 'Items';

  @override
  String get detailExtra => 'Extra';

  @override
  String get detailRawContent => 'Raw content';

  @override
  String get toolKindCommand => 'Command';

  @override
  String get toolKindFile => 'File change';

  @override
  String get toolKindTodo => 'Todo';

  @override
  String get toolKindPlan => 'Plan';

  @override
  String get toolKindSearch => 'Search';

  @override
  String get toolKindFetch => 'Fetch';

  @override
  String get toolKindReasoning => 'Reasoning';

  @override
  String get toolKindThread => 'Thread status';

  @override
  String get toolKindTurn => 'Turn status';

  @override
  String get toolKindApproval => 'Approval';

  @override
  String get toolKindDebug => 'Debug event';

  @override
  String get toolPrimaryCommand => 'Command';

  @override
  String get toolSecondaryResult => 'Result';

  @override
  String toolExitCode(Object code) {
    return 'Exit code $code';
  }

  @override
  String get toolPrimaryFile => 'File';

  @override
  String get toolSecondaryOtherFiles => 'Other files';

  @override
  String toolMoreFiles(Object count) {
    return '$count more files not expanded';
  }

  @override
  String get toolPrimaryTodoItems => 'Items';

  @override
  String get toolSecondaryOtherItems => 'Other items';

  @override
  String get toolPrimarySteps => 'Steps';

  @override
  String get toolSecondaryOtherSteps => 'Other steps';

  @override
  String get toolPrimaryIdentifier => 'Identifier';

  @override
  String get toolSecondaryDetail => 'Detail';

  @override
  String get phaseRunning => 'Running';

  @override
  String get phaseCompleted => 'Completed';

  @override
  String get phaseStarted => 'Started';

  @override
  String get draftPending => 'Pending sync';

  @override
  String get draftQueued => 'Queued';

  @override
  String get sendToCurrentTurn => 'Add to current reply';

  @override
  String get steeringAwaitingConfirmation => 'Addition awaiting confirmation';

  @override
  String get steeringNotAccepted => 'Addition was not delivered';

  @override
  String get steeringQueueInstead => 'Send as next turn';

  @override
  String get draftQueuedDescription =>
      'Waiting for the agent to receive this message';

  @override
  String get draftFailed => 'Send failed, tap to retry';

  @override
  String get whisperApiKeyRequired =>
      'Fill in the Whisper/OpenAI API key in settings first';

  @override
  String whisperAsrRequestFailed(Object statusCode, Object body) {
    return 'Whisper ASR request failed ($statusCode): $body';
  }

  @override
  String get whisperAsrMissingText => 'Whisper ASR response is missing text';

  @override
  String get updateManifestUrlRequired => 'Enter the manifest URL first';

  @override
  String get updateManifestUrlInvalid => 'Manifest URL is invalid';

  @override
  String updateCheckHttpFailed(Object statusCode) {
    return 'Update check failed: HTTP $statusCode';
  }

  @override
  String get updateManifestMustBeJson =>
      'Update manifest must be a JSON object';

  @override
  String updateCheckFailed(Object error) {
    return 'Update check failed: $error';
  }

  @override
  String get apkUrlInvalid => 'APK download URL is invalid';

  @override
  String get apkDownloadIncomplete =>
      'The update download is incomplete. Download it again.';

  @override
  String get apkInstallerOpened =>
      'Download complete. Finish installing in Android’s system installer.';

  @override
  String apkDownloadHttpFailed(Object statusCode) {
    return 'APK download failed: HTTP $statusCode';
  }

  @override
  String get cannotOpenInstaller => 'Unable to open system installer';

  @override
  String get apkInstallPermissionRequired =>
      'Allow Omni Code to install apps in Android settings, then retry using the downloaded update.';

  @override
  String get apkInvalidPackage =>
      'The downloaded package could not be read or belongs to another app.';

  @override
  String get updateManifestMissingVersionName =>
      'Update manifest is missing version_name';

  @override
  String get updateManifestInvalidVersionCode =>
      'Update manifest version_code is invalid';

  @override
  String get updateManifestMissingApkUrl =>
      'Update manifest is missing apk_url or apk_urls';

  @override
  String get copy => 'Copy';

  @override
  String get copied => 'Copied';

  @override
  String get waitingApprovalTitle => 'Waiting for approval';

  @override
  String get waitingApprovalBody =>
      'Approve this request on the Bridge host. The app continues automatically after approval.';

  @override
  String get waitingApprovalInstallHint =>
      'If the Bridge service is not running yet, download it from GitHub and start it first.';

  @override
  String get waitingApprovalDownloadBridge =>
      'Download Bridge service on GitHub';

  @override
  String get waitingApprovalRunCommand =>
      'Run this command on the Bridge host:';

  @override
  String get waitingApprovalRequestAgain => 'Request again';

  @override
  String voiceInputInitFailed(Object error) {
    return 'Voice input init timed out or failed: $error';
  }

  @override
  String startVoiceInputFailed(Object error) {
    return 'Failed to start voice input: $error';
  }

  @override
  String stopVoiceInputFailed(Object error) {
    return 'Failed to stop voice input: $error';
  }

  @override
  String get voiceInputInProgress =>
      'Listening. Tap once to stop and transcribe...';

  @override
  String get reinitializingVoiceInput => 'Reinitializing voice input...';

  @override
  String get voiceTranscriptionNoResult => 'No speech was recognized';

  @override
  String get speechSystem => 'System';

  @override
  String get omniBridgeLocal => 'Omni Bridge Local';

  @override
  String get refresh => 'Refresh';

  @override
  String get refreshing => 'Refreshing...';

  @override
  String get clear => 'Clear';

  @override
  String get speechSystemPreferredHelp =>
      'System is used by default when available. Switch to cloud providers if you need a fallback.';

  @override
  String get systemTtsUnavailableOnLinux =>
      'Linux system TTS requires speech-dispatcher (spd-say) or espeak-ng. Install one and retry, or switch to a cloud provider.';

  @override
  String get systemAsrUnavailableOnLinux =>
      'System ASR is not available on Linux yet. Choose a cloud provider to enable voice input.';

  @override
  String get systemAsrMacosPermissionHint =>
      'System ASR on macOS requires microphone and speech recognition permissions.';

  @override
  String get systemSpeechUnavailable =>
      'System speech is unavailable on this device. Switch providers in Settings to use cloud speech.';

  @override
  String get localBridgeSpeechSection => 'Local Bridge Speech';

  @override
  String get localBridgeModelsSection => 'Local Bridge Models';

  @override
  String get localBridgeSpeechIntro =>
      'Use the local Bridge to run offline ASR, TTS, VAD, and model downloads on your own machine.';

  @override
  String get localBridgeModelsUnavailable =>
      'Local Bridge model status has not loaded yet.';

  @override
  String get bridgeDetails => 'Bridge details';

  @override
  String get localBridgeModelRoot => 'Model root';

  @override
  String get localBridgeDownloadTasksSection => 'Download tasks';

  @override
  String get localBridgeTtsVoiceLabel => 'TTS voice';

  @override
  String get localBridgeTtsVoiceField => 'Voice';

  @override
  String get localBridgeTtsVoiceHelp =>
      'Used for local Bridge reply playback, auto-play, and call mode spoken replies.';

  @override
  String get localBridgeTtsStreamingLabel => 'Stream Bridge Local TTS';

  @override
  String get localBridgeTtsStreamingHelp =>
      'Starts playback while the local Bridge is still generating speech. Disable this if you prefer full audio to be generated before playback begins.';

  @override
  String localBridgeTtsVoiceOption(Object voice) {
    return 'Voice $voice';
  }

  @override
  String localBridgeTtsVoiceDefault(Object voice) {
    return 'Voice $voice (Default)';
  }

  @override
  String localBridgeTtsNamedVoiceDefault(Object voice) {
    return '$voice (Default)';
  }

  @override
  String localBridgeTtsVoiceId(Object voice) {
    return 'ID $voice';
  }

  @override
  String get speechVoiceLanguageChinese => 'Chinese';

  @override
  String get speechVoiceLanguageEnglish => 'English';

  @override
  String get speechVoiceLanguageChineseEnglish => 'Chinese + English';

  @override
  String get speechVoiceLanguageJapanese => 'Japanese';

  @override
  String get speechVoiceLanguageSpanish => 'Spanish';

  @override
  String get speechVoiceLanguageFrench => 'French';

  @override
  String get speechVoiceLanguageHindi => 'Hindi';

  @override
  String get speechVoiceLanguageItalian => 'Italian';

  @override
  String get speechVoiceLanguagePortugueseBr => 'Portuguese (BR)';

  @override
  String get speechVoiceLanguageUnknown => 'Unknown language';

  @override
  String get speechVoiceAccentAmericanEnglish => 'American English';

  @override
  String get speechVoiceAccentBritishEnglish => 'British English';

  @override
  String get speechVoiceAccentBrazilianPortuguese => 'Brazilian Portuguese';

  @override
  String get speechVoiceGenderFemale => 'Female';

  @override
  String get speechVoiceGenderMale => 'Male';

  @override
  String get bridgeLocalTtsHelp =>
      'Uses the bridge-local /v1/audio/speech endpoint and the selected TTS model below.';

  @override
  String get bridgeLocalAsrHelp =>
      'Uses the bridge-local /v1/audio/transcriptions endpoint for recorded voice input.';

  @override
  String get speechNotSelected => 'Not selected';

  @override
  String get speechInstalled => 'Installed';

  @override
  String get speechNotInstalled => 'Not installed';

  @override
  String get speechDownload => 'Download';

  @override
  String get speechDownloading => 'Downloading...';

  @override
  String get speechDelete => 'Delete';

  @override
  String get speechInstalledModels => 'Installed models';

  @override
  String get speechNoInstalledModels => 'No installed models yet.';

  @override
  String get speechModelKindAsr => 'ASR';

  @override
  String get speechModelKindTts => 'TTS';

  @override
  String get speechModelKindVad => 'VAD';

  @override
  String get speechRuntimeStreaming => 'Streaming';

  @override
  String get speechRuntimeOffline => 'Offline';

  @override
  String get speechProfileBatchAsrTitle => 'Batch ASR';

  @override
  String get speechProfileRealtimeAsrTitle => 'Realtime ASR';

  @override
  String get speechProfileTtsTitle => 'TTS';

  @override
  String get speechDownloadStatusQueued => 'Queued';

  @override
  String get speechDownloadStatusDownloading => 'Downloading';

  @override
  String get speechDownloadStatusExtracting => 'Extracting';

  @override
  String get speechDownloadStatusVerifying => 'Verifying';

  @override
  String get speechDownloadStatusCompleted => 'Completed';

  @override
  String get speechDownloadStatusFailed => 'Failed';

  @override
  String speechActiveDownloadsCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count active downloads',
      one: '1 active download',
    );
    return '$_temp0';
  }

  @override
  String speechDownloadProgressPercent(int percent) {
    return '$percent% complete';
  }

  @override
  String speechLocalModelsLoadFailed(Object error) {
    return 'Unable to load local speech models: $error';
  }

  @override
  String speechModelDownloadFailed(Object modelId, Object error) {
    return 'Download failed for $modelId: $error';
  }

  @override
  String get appDownloadSection => 'App Download';

  @override
  String get appDownloadHelp => 'Download the latest release from GitHub.';

  @override
  String get openGithubReleases => 'Open GitHub Releases';

  @override
  String get signOut => 'Sign out';

  @override
  String get signOutConfirmTitle => 'Sign out and reauthorize?';

  @override
  String get signOutConfirmBody =>
      'This clears the current device authorization and returns you to the welcome screen. You will need to reconnect Bridge and authorize this device again.';

  @override
  String get sessionFailedGeneric => 'Session failed';

  @override
  String get modelProvidersSection => 'MODEL PROVIDERS';

  @override
  String get modelProvidersHelp => 'Configure LLM providers for agents';

  @override
  String get addProvider => 'Add Provider';

  @override
  String get editProvider => 'Edit Provider';

  @override
  String get deleteProvider => 'Delete Provider';

  @override
  String get providerName => 'Name';

  @override
  String get providerNameHint => 'e.g. My OpenAI';

  @override
  String get providerBaseUrl => 'Base URL';

  @override
  String get providerBaseUrlHint => 'e.g. https://api.openai.com/v1';

  @override
  String get providerApiKey => 'API Key';

  @override
  String get providerModel => 'Model (required)';

  @override
  String get providerModelHint => 'Enter a model ID';

  @override
  String get providerSelectModel => 'Choose model from API';

  @override
  String get providerSearchModels => 'Search model IDs';

  @override
  String get providerModelsEmpty =>
      'The provider returned no models. Enter a model ID manually.';

  @override
  String get providerModelsLoadFailed =>
      'Could not load models. Check the provider settings or enter a model ID manually.';

  @override
  String get providerModelsNoMatches => 'No matching models';

  @override
  String get providerFormat => 'API Format';

  @override
  String get providerEnabled => 'Enabled';

  @override
  String get providerPriority => 'Priority';

  @override
  String get providerPriorityHelp => 'Lower number = higher priority';

  @override
  String get providerAuto => 'Auto';

  @override
  String get providerDefault => 'Default';

  @override
  String get providerOverride => 'Provider Override';

  @override
  String get noProvidersYet => 'No providers configured';

  @override
  String get noProvidersHelp => 'Add a provider to use custom LLM endpoints';

  @override
  String get providerSaved => 'Provider saved';

  @override
  String get providerDeleted => 'Provider deleted';

  @override
  String get providerSessionLabel => 'Provider';

  @override
  String get providerOverrideFailed => 'Failed to save provider selection';

  @override
  String get reasoningEffortDefault => 'Default';

  @override
  String get reasoningEffortLow => 'Low';

  @override
  String get reasoningEffortMedium => 'Medium';

  @override
  String get reasoningEffortHigh => 'High';

  @override
  String get reasoningEffortXhigh => 'XHigh';

  @override
  String get reasoningEffortMax => 'Max';

  @override
  String get reasoningEffortOverride => 'Reasoning Effort';

  @override
  String get reasoningEffortSessionLabel => 'Reasoning effort';

  @override
  String get reasoningEffortOverrideFailed => 'Failed to save reasoning effort';

  @override
  String get modelDefault => 'Default';

  @override
  String get modelSessionLabel => 'Model';

  @override
  String get modelOverrideFailed => 'Failed to save model selection';

  @override
  String copySessionId(Object agent) {
    return 'Copy $agent ID';
  }

  @override
  String get copyResumeCommand => 'Copy resume command';

  @override
  String get desktopSessionOverview => 'Session overview';

  @override
  String get desktopSessionOverviewSubtitle =>
      'Keep status, context, and actions visible without leaving the conversation.';

  @override
  String get desktopSessionUpdated => 'Updated';

  @override
  String get desktopSessionStatus => 'Status';

  @override
  String get confirm => 'Confirm';

  @override
  String get fieldRequired => 'This field is required';

  @override
  String unknownRoute(Object route) {
    return 'Unknown route: $route';
  }

  @override
  String get recentProjectsTitle => 'Recent projects';

  @override
  String get more => 'More';

  @override
  String get subtitles => 'Subtitles';

  @override
  String get stop => 'Stop';

  @override
  String get hold => 'Hold';

  @override
  String get microphone => 'Microphone';

  @override
  String get end => 'End';

  @override
  String get openNavigation => 'Open navigation';

  @override
  String get providerOrder => 'Provider order';

  @override
  String get configured => 'Configured';

  @override
  String get enabled => 'Enabled';

  @override
  String get defaultLabel => 'Default';

  @override
  String get none => 'None';

  @override
  String get projectDesk => 'Project desk';

  @override
  String get allSessions => 'All sessions';

  @override
  String get inMotion => 'In motion';

  @override
  String get clearSearch => 'Clear search';

  @override
  String get projectContext => 'Project context';

  @override
  String get rootPath => 'Root path';

  @override
  String get branch => 'Branch';

  @override
  String get gitState => 'Git state';

  @override
  String get statusMix => 'Status mix';

  @override
  String get approvals => 'Approvals';

  @override
  String get notes => 'Notes';

  @override
  String get projectNotesNoActiveSessions =>
      'No active sessions yet. Start a new one to turn this project into a working desk.';

  @override
  String get projectNotesWaitingApproval =>
      'There are sessions waiting on approval. Review them before starting parallel work.';

  @override
  String get projectNotesActiveWork =>
      'This project has active work in motion. Keep recent sessions concise and easy to scan.';

  @override
  String get projectNotesQuiet =>
      'The current session mix is quiet. Use this space to restart stalled threads or begin a focused run.';

  @override
  String get sessionOptions => 'Session options';

  @override
  String get collapseSessionDetails => 'Collapse session details';

  @override
  String get customModel => 'Custom model';

  @override
  String get files => 'files';

  @override
  String get scrollToLatest => 'Scroll to latest';

  @override
  String get project => 'Project';

  @override
  String get path => 'Path';

  @override
  String get gitSnapshot => 'Git snapshot';

  @override
  String get summary => 'Summary';

  @override
  String get projectContextUnavailable => 'Project context is unavailable.';

  @override
  String get clientId => 'Client ID';

  @override
  String get replyBehaviorSection => 'Notifications and replies';

  @override
  String get currentVersionLabel => 'Current version';

  @override
  String get updateManifest => 'Update manifest';

  @override
  String get atAGlance => 'At a glance';

  @override
  String get workspaceNote => 'Workspace note';

  @override
  String get threads => 'Threads';

  @override
  String get active => 'Active';

  @override
  String get review => 'Review';

  @override
  String get newLabel => 'New';

  @override
  String get inFocus => 'In focus';

  @override
  String get upNext => 'Up next';

  @override
  String threadsCount(int count) {
    return '$count threads';
  }

  @override
  String get nothingUrgentWaiting => 'Nothing urgent is waiting right now.';

  @override
  String visibleProjectsCount(int count) {
    return '$count visible';
  }

  @override
  String get authorizationNeeded => 'Authorization needed';

  @override
  String connectedBridge(Object address) {
    return 'Connected • $address';
  }

  @override
  String get status => 'Status';

  @override
  String get collapseStatus => 'Collapse status';

  @override
  String get pendingApprovals => 'Pending approvals';

  @override
  String waitingActionsNeedReview(int count) {
    return '$count waiting actions need review';
  }

  @override
  String get noApprovalsWaiting => 'No approvals are waiting right now';

  @override
  String get bridgeStatus => 'Bridge status';

  @override
  String get voiceDevice => 'Voice / device';

  @override
  String activeSessionsMicrophoneReady(int count) {
    return '$count active sessions • microphone ready';
  }

  @override
  String get microphoneReadySystemSpeechAvailable =>
      'Microphone ready • system speech available';

  @override
  String get projectsOverview => 'Projects overview';

  @override
  String activeProjectsCount(int count) {
    return '$count active projects';
  }

  @override
  String get quickActions => 'Quick actions';

  @override
  String get quickActionsBody => 'Open projects or adjust settings';

  @override
  String get pluginManifest => 'Plugin manifest';

  @override
  String get importLabel => 'Import';

  @override
  String get systemDefault => 'System default';

  @override
  String get systemDefaultCapabilitySubtitle =>
      'Use the built-in behavior for this capability.';

  @override
  String get chooseSpeechCapabilityProvider =>
      'Choose system default or pick a plugin for this capability.';

  @override
  String get savingPluginSettings => 'Saving plugin settings...';

  @override
  String get savedToSettings => 'Saved to settings.';

  @override
  String pluginSettingsSaveFailed(Object error) {
    return 'Failed to save plugin settings.\n\nRaw error:\n$error';
  }

  @override
  String get fillRequiredPluginSettings =>
      'Fill in the required settings below before using this plugin.';

  @override
  String get defaultTtsTestText => 'Hello from Omni Code speech settings.';

  @override
  String get systemTtsTestUnavailable =>
      'System TTS test is not available on this platform. Choose a TTS plugin to test playback here.';

  @override
  String get startingPlaybackTest => 'Starting playback test...';

  @override
  String get playbackStartedSuccessfully => 'Playback started successfully.';

  @override
  String get testTts => 'Test TTS';

  @override
  String get systemDefaultTtsCannotBeTested =>
      'System default TTS cannot be tested on this platform.';

  @override
  String get ttsTestUsesCurrentConfiguration =>
      'TTS test uses your current saved speech configuration.';

  @override
  String get testText => 'Test text';

  @override
  String get playing => 'Playing...';

  @override
  String get play => 'Play';

  @override
  String batchAsrAuthOrParameterError(Object error) {
    return 'Authentication or parameter error. Check that APPID and API Key (Access Token) are correct.\n\nRaw error:\n$error';
  }

  @override
  String batchAsrAuthenticationFailed(Object error) {
    return 'Authentication failed. Check that the API Key is correct and enabled for this service.\n\nRaw error:\n$error';
  }

  @override
  String batchAsrAccessDenied(Object error) {
    return 'Access denied. Check that the API Key has permission for the selected Resource ID.\n\nRaw error:\n$error';
  }

  @override
  String get microphonePermissionRequired =>
      'Microphone permission is required.';

  @override
  String linuxRecordingToolsMissing(String tools, String installCommand) {
    return 'Linux recording tools are missing or unavailable ($tools).\nOn Debian or Ubuntu, run $installCommand. On NixOS, use the Nix package or launch from nix develop. Restart the app and try again.';
  }

  @override
  String get recordingStartedSpeakThenStop =>
      'Recording started. Speak a short sentence, then stop.';

  @override
  String get transcribingRecordedAudio => 'Transcribing recorded audio...';

  @override
  String get transcriptionSucceeded => 'Transcription succeeded.';

  @override
  String transcriptionSucceededWithText(Object text) {
    return 'Transcription succeeded: $text';
  }

  @override
  String get testBatchAsr => 'Test Batch ASR';

  @override
  String get batchAsrTestDescription =>
      'Batch ASR test records a short clip, then transcribes it with your current saved speech configuration.';

  @override
  String get record => 'Record';

  @override
  String get transcribing => 'Transcribing...';

  @override
  String get stopAndTranscribe => 'Stop & Transcribe';

  @override
  String get recordingSpeakThenStop =>
      'Recording... speak a short sentence, then stop.';

  @override
  String realtimeAsrAuthenticationRejected(Object error) {
    return 'The current service rejected realtime speech authentication. Check the selected plugin credentials, especially API Key and Resource ID.\n\nRaw error:\n$error';
  }

  @override
  String realtimeAsrAccessRefused(Object error) {
    return 'The current service refused realtime speech access. Check that the API Key is enabled for the selected Volcengine speech resource, and that Resource ID exactly matches the purchased duration or concurrent edition.\n\nRaw error:\n$error';
  }

  @override
  String realtimeAsrStartFailed(Object error) {
    return 'The current service could not start realtime speech. This usually means the selected plugin is not exposing a valid realtime websocket endpoint.\n\nRaw error:\n$error';
  }

  @override
  String get startingRealtimeSpeechTest => 'Starting realtime speech test...';

  @override
  String get realtimeTranscriptReceived => 'Realtime transcript received.';

  @override
  String get realtimeSpeechComingThrough =>
      'Realtime speech is coming through.';

  @override
  String realtimeSpeechComingThroughWithText(Object text) {
    return 'Realtime speech is coming through: $text';
  }

  @override
  String get listeningSpeakShortSentence =>
      'Listening now. Speak a short sentence.';

  @override
  String get testRealtimeAsr => 'Test Realtime ASR';

  @override
  String get realtimeAsrSystemTestDescription =>
      'Realtime ASR test uses the current saved system speech input.';

  @override
  String get realtimeAsrPluginTestDescription =>
      'Realtime ASR test uses the current saved plugin configuration.';

  @override
  String get starting => 'Starting...';

  @override
  String get start => 'Start';

  @override
  String get use => 'Use';

  @override
  String get test => 'Test';

  @override
  String get uninstall => 'Uninstall';

  @override
  String get install => 'Install';

  @override
  String get getApiKey => 'Get API key';

  @override
  String get startService => 'Start Service';

  @override
  String get stopService => 'Stop Service';

  @override
  String get sentAsXApiKey =>
      'Sent using the plugin authentication configuration.';

  @override
  String get targetSpeakerOnly => 'Target speaker only';

  @override
  String get speakerName => 'Speaker name';

  @override
  String get myVoice => 'My voice';

  @override
  String get speaker => 'Speaker';

  @override
  String get enrollSpeakerBeforeFiltering =>
      'Enroll a speaker on the bridge before enabling filtering.';

  @override
  String get batchAsrIgnoresUnmatchedSpeaker =>
      'Batch ASR will ignore speech that does not match the selected voiceprint.';

  @override
  String get voiceprintModelInstalled => 'Voiceprint model installed';

  @override
  String get voiceprintModelRequired => 'Voiceprint model is required';

  @override
  String get savingSpeaker => 'Saving speaker';

  @override
  String get finishEnrollment => 'Finish enrollment';

  @override
  String get recordEnrollmentSample => 'Record enrollment sample';

  @override
  String get speechRoutingSystemDefaultIntro =>
      'Speech uses the system by default. Install a plugin only for the capabilities that need a custom service.';

  @override
  String get realtimeAsrRouteSubtitle =>
      'Mic streaming, live transcripts, and interrupt detection.';

  @override
  String get realtimeAsrRouteFooter =>
      'Good default for on-device dictation and interruption handling.';

  @override
  String get batchAsrRouteSubtitle =>
      'Recorded clips, uploads, and non-realtime recognition.';

  @override
  String get batchAsrRouteFooter =>
      'Useful for cloud transcription providers or higher-accuracy offline jobs.';

  @override
  String get ttsRouteSubtitle =>
      'Reply playback, voice output, and spoken call-mode responses.';

  @override
  String get ttsRouteFooter =>
      'Use a plugin when you want a cloud voice or a local TTS service.';

  @override
  String get systemRealtimeAsrTestUnavailable =>
      'System realtime ASR cannot be tested on this platform. Choose a realtime ASR plugin to test here.';

  @override
  String get systemBatchAsrTestUnavailable =>
      'System default does not provide batch ASR testing. Choose a batch ASR plugin to test transcription here.';

  @override
  String get selectedPluginNotInstalled =>
      'The selected plugin is not installed, so it cannot be tested.';

  @override
  String selectedPluginMissingCapabilityConfig(Object capability) {
    return 'The selected plugin does not expose $capability configuration, so it cannot be tested.';
  }

  @override
  String get expectedTtsEndpoint => 'an OpenAI-compatible TTS endpoint';

  @override
  String get expectedTranscriptionEndpoint =>
      'an OpenAI-compatible transcription endpoint';

  @override
  String get expectedRealtimeWebsocketEndpoint =>
      'a realtime websocket endpoint';

  @override
  String currentSelectionMissingExpectedEndpoint(Object expected) {
    return 'The current selection does not expose $expected, so testing is unavailable.';
  }

  @override
  String currentSelectionMissingRequiredSetting(Object setting) {
    return 'The current selection is missing $setting, so testing is unavailable.';
  }

  @override
  String get currentSelectionMissingRealtimeWebsocketUrl =>
      'The current selection is missing a realtime websocket URL, so testing is unavailable.';

  @override
  String get currentSelectionInvalidRealtimeWebsocketUrl =>
      'The current selection has an invalid realtime websocket URL, so testing is unavailable.';

  @override
  String get currentSelectionNonStreamingEndpoint =>
      'The current selection points to a non-streaming endpoint, so testing is unavailable. Configure a realtime websocket URL first.';

  @override
  String get installedAndReady => 'Installed and ready to use.';

  @override
  String get installBeforeSelectingPlugin =>
      'Install first before selecting this plugin.';

  @override
  String get fillRequiredPluginSettingsBeforeTesting =>
      'Fill in the required settings before testing.';

  @override
  String commandSucceeded(Object command) {
    return 'Command succeeded: $command';
  }

  @override
  String commandFailed(int exitCode, Object stderr) {
    return 'Command failed ($exitCode): $stderr';
  }

  @override
  String get missingKey => 'Missing key';

  @override
  String get keySaved => 'Key saved';

  @override
  String pluginApiKeyTitle(Object pluginName) {
    return '$pluginName · API Key';
  }

  @override
  String get savePluginSettings => 'Save plugin settings';

  @override
  String get saveAndUse => 'Save and use';

  @override
  String get additionalPluginSettings => 'Additional plugin settings';

  @override
  String bridgeErrorWithStatus(Object status, Object error) {
    return 'Bridge error ($status): $error';
  }

  @override
  String get noEnrollmentAudioRecorded => 'No enrollment audio was recorded.';

  @override
  String defaultSpeakerName(int index) {
    return 'Speaker $index';
  }

  @override
  String get gitClean => 'clean';

  @override
  String get gitDirty => 'dirty';

  @override
  String get gitStaged => 'staged';

  @override
  String get gitChanged => 'changed';

  @override
  String get gitUntracked => 'untracked';

  @override
  String gitAhead(int count) {
    return 'ahead $count';
  }

  @override
  String gitBehind(int count) {
    return 'behind $count';
  }

  @override
  String gitChangedCount(int count) {
    return '$count changed';
  }

  @override
  String gitStagedCount(int count) {
    return '$count staged';
  }

  @override
  String gitUnstagedCount(int count) {
    return '$count modified';
  }

  @override
  String get notificationSound => 'Notification sound';

  @override
  String get notificationSoundAll => 'All notifications';

  @override
  String get notificationSoundImportantOnly => 'Important only';

  @override
  String get notificationSoundMuted => 'Muted';

  @override
  String get errorReportingTitle => 'Error diagnostics';

  @override
  String get errorReportingDescription =>
      'Upload anonymous diagnostics when the app encounters an error to help us identify issues and improve stability. Conversations, input text, and credentials are never included.';

  @override
  String agentPluginsTitle(String agent) {
    return '$agent marketplace';
  }

  @override
  String get agentPluginsEmpty => 'No installed plugins.';

  @override
  String get agentPluginsEmptyBody =>
      'Browse the marketplace to find a plugin to install.';

  @override
  String get agentPluginsUnsupported =>
      'Update Bridge to manage these plugins.';

  @override
  String get agentPluginsPartial => 'Some marketplaces could not be read.';

  @override
  String get agentPluginsBrowse => 'Browse plugins';

  @override
  String get agentPluginsSearch => 'Search plugins';

  @override
  String get agentPluginsMarketSearch => 'Search by name or source';

  @override
  String get agentPluginsNoAvailable => 'No matching marketplace plugins.';

  @override
  String get agentPluginsMarketEmpty => 'No plugins available to install';

  @override
  String agentPluginConfirm(String plugin, String agent) {
    return 'Apply this change to $plugin in $agent on the connected computer. The change applies to the user account.';
  }

  @override
  String agentPluginNeedsAuth(String agent) {
    return 'Finish authorizing this plugin in $agent.';
  }

  @override
  String agentPluginNativeManagement(String agent) {
    return 'Managed by $agent';
  }

  @override
  String agentPluginRequestFailed(String detail) {
    return 'Plugin request failed. $detail';
  }

  @override
  String get agentPluginEnable => 'Enable';

  @override
  String get agentPluginDisable => 'Disable';

  @override
  String get agentPluginUpdate => 'Update';

  @override
  String get agentPluginUserScope => 'User';

  @override
  String get agentPluginProjectScope => 'Project';

  @override
  String get agentPluginLocalScope => 'Local to project';

  @override
  String get agentPluginManagedScope => 'Managed';

  @override
  String get pluginCenterTitle => 'Plugins';

  @override
  String get pluginCenterAll => 'All';

  @override
  String get pluginCenterVoice => 'Voice';

  @override
  String get pluginCenterDirectory => 'Plugin directory';

  @override
  String get pluginCenterBack => 'Back to plugins';

  @override
  String pluginCenterViewAll(int count) {
    return 'View all $count';
  }

  @override
  String pluginCenterInstalledCount(int count) {
    return 'Installed $count';
  }

  @override
  String pluginCenterResultCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count results',
      one: '1 result',
    );
    return '$_temp0';
  }

  @override
  String get pluginCenterSearchEmptyBody =>
      'Try a shorter keyword or search by plugin name or source.';

  @override
  String pluginCenterSearchIncomplete(String sources) {
    return 'Some plugins could not be searched ($sources).';
  }

  @override
  String get speechPluginsTitle => 'Speech plugins';

  @override
  String get speechPluginConfigurationTitle => 'Speech plugin settings';

  @override
  String get speechPluginUseFor => 'Use plugin for';

  @override
  String get speechPluginCatalogFailed =>
      'Could not load the speech plugin catalog.';

  @override
  String get speechPluginInstallFailed =>
      'Could not install the speech plugin.';

  @override
  String get pluginUnavailable => 'This plugin is no longer available.';

  @override
  String get pluginDisabled => 'Disabled';

  @override
  String get piPluginsTitle => 'Pi plugins';

  @override
  String get piPluginsSubtitle =>
      'Install and control extensions loaded by Pi sessions';

  @override
  String get piPluginEmpty => 'No Pi plugins installed';

  @override
  String get piPluginEmptyBody =>
      'Install an extension from a package, link, or file.';

  @override
  String get piPluginAdd => 'Install plugin';

  @override
  String get piPluginSource => 'Source';

  @override
  String get piPluginSourceNpm => 'npm package';

  @override
  String get piPluginSourceUrl => 'Direct URL';

  @override
  String get piPluginSourceGit => 'Git repository';

  @override
  String get piPluginSourceUpload => 'Upload file';

  @override
  String get piPluginSourceLocal => 'Bridge local path';

  @override
  String get piPluginId => 'Plugin ID (optional)';

  @override
  String get piPluginChecksum => 'SHA-256 (recommended)';

  @override
  String get piPluginScope => 'Scope';

  @override
  String get piPluginGlobal => 'All projects';

  @override
  String get piPluginSelectProject => 'Select at least one project.';

  @override
  String get piPluginInvalidConfig =>
      'Configuration must be a valid JSON object.';

  @override
  String get piPluginMissingSource => 'Enter a source or upload a file.';

  @override
  String get piPluginTargetChanged =>
      'The Bridge changed. Review the plugin on the current Bridge and try again.';

  @override
  String get piPluginAlreadyInstalled =>
      'The original installation succeeded. Close this form and edit the installed plugin to apply your changes.';

  @override
  String get piPluginSelectedProjects => 'Selected projects';

  @override
  String get piPluginConfig => 'Configuration (JSON)';

  @override
  String get piPluginValidate => 'Validate';

  @override
  String get piPluginValidationFailed => 'Validation failed';

  @override
  String piPluginLoadFailed(Object error) {
    return 'Could not load Pi plugins: $error';
  }

  @override
  String piPluginOperationFailed(Object error) {
    return 'Plugin operation failed: $error';
  }

  @override
  String get piPluginPermissionWarning =>
      'Extensions run on the Bridge host with Pi\'s permissions. Only install code you trust.';

  @override
  String piPluginRemoveConfirm(Object name) {
    return 'Uninstall $name?';
  }

  @override
  String get piPluginNextTurnHint => 'Changes apply to the next Pi turn.';

  @override
  String gitUntrackedCount(int count) {
    return '$count untracked';
  }

  @override
  String get acceptanceTitle => 'Application acceptance';

  @override
  String get acceptancePlugin => 'x11box acceptance plugin';

  @override
  String get acceptancePluginDescription =>
      'Install an isolated desktop on your Bridge server to test applications and control them remotely.';

  @override
  String get acceptanceInstall => 'Install environment';

  @override
  String get acceptanceStart => 'Start acceptance';

  @override
  String get acceptancePlanTitle => 'Test cases';

  @override
  String get acceptancePlanHint =>
      'Review what to test. Edit the cases or discuss changes with the Agent. Environment setup and execution start only after confirmation.';

  @override
  String get acceptancePlanApproved =>
      'Confirmed. Acceptance will follow these test cases.';

  @override
  String get acceptancePlanWaiting => 'Review test cases';

  @override
  String get acceptancePlanGenerating => 'Generating test cases';

  @override
  String get acceptancePlanRetry => 'Regenerate test cases';

  @override
  String get acceptancePlanRevising => 'The Agent is updating the test cases…';

  @override
  String get acceptancePlanConfirm => 'Confirm cases and run';

  @override
  String get acceptancePlanEdit => 'Edit case';

  @override
  String get acceptancePlanDelete => 'Delete case';

  @override
  String get acceptancePlanAdd => 'Add case';

  @override
  String get acceptancePlanCaseTitle => 'Case title';

  @override
  String get acceptancePlanSteps => 'Steps';

  @override
  String get acceptancePlanStepsHint => 'One step per line';

  @override
  String get acceptancePlanStepsLimit =>
      'Use 1 to 12 steps, up to 1000 characters each';

  @override
  String get acceptancePlanExpected => 'Expected result';

  @override
  String get acceptancePlanRequired => 'Required';

  @override
  String get acceptancePlanChat => 'Discuss cases with the Agent';

  @override
  String get acceptancePlanMessageHint =>
      'For example: add a failed login case and skip payments for now…';

  @override
  String get acceptanceCreating => 'Preparing acceptance';

  @override
  String get acceptanceCreatingHint =>
      'Reading requirements and preparing the project. Please wait…';

  @override
  String get acceptanceRequirementsInput => 'Acceptance focus (optional)';

  @override
  String get acceptanceRequirementsHint =>
      'Add specific behaviors to check or narrow the scope. Leave empty to use the conversation\'s requirements.';

  @override
  String get acceptanceSessionScopeHint =>
      'The agent reviews the conversation\'s user requests and follows later corrections to build the checklist.';

  @override
  String get acceptanceRequirementsTitle => 'Acceptance requirements';

  @override
  String acceptanceRequirementSources(int count) {
    return 'Based on $count user messages';
  }

  @override
  String get acceptanceRemoteDesktop => 'Open remote desktop';

  @override
  String get acceptanceEmpty => 'No acceptance runs yet';

  @override
  String get acceptanceProject => 'Project';

  @override
  String get acceptanceCommand => 'Application launch command';

  @override
  String get acceptanceCommitHint =>
      'The environment uses the project’s latest committed version. Commit your changes before starting.';

  @override
  String get acceptanceSize => 'Window size';

  @override
  String get acceptanceTakeControl => 'Open remote desktop';

  @override
  String get acceptanceSwitchLandscape => 'Switch to landscape';

  @override
  String get acceptanceSwitchPortrait => 'Switch to portrait';

  @override
  String get acceptanceOrientationFailed =>
      'Could not change screen orientation';

  @override
  String get acceptanceReleaseControl => 'Return control to automation';

  @override
  String get acceptanceCapture => 'Capture screenshot';

  @override
  String get acceptanceStop => 'Stop acceptance';

  @override
  String get acceptancePass => 'Accept';

  @override
  String get acceptanceFail => 'Report issues';

  @override
  String get acceptanceNotes => 'Acceptance notes';

  @override
  String get acceptanceEvidence => 'Evidence';

  @override
  String get acceptanceNotInstalled => 'Not installed';

  @override
  String get acceptanceChecking => 'Checking environment';

  @override
  String get acceptancePreparing => 'Preparing environment';

  @override
  String get acceptanceVerifying => 'Verifying desktop';

  @override
  String get acceptanceReady => 'Ready';

  @override
  String get acceptanceFailed => 'Failed';

  @override
  String get acceptanceStarting => 'Starting';

  @override
  String get acceptanceRunning => 'Running';

  @override
  String get acceptanceStopping => 'Stopping';

  @override
  String get acceptanceCompleted => 'Completed';

  @override
  String get acceptanceOpenFailed =>
      'Could not connect to the remote desktop. Check the Bridge address and device proxy settings.';

  @override
  String get acceptanceUninstallHint =>
      'Stop active acceptance runs and uninstall the plugin. Saved evidence and reports are retained.';

  @override
  String get acceptanceDownload => 'Download evidence';

  @override
  String get acceptanceHistory => 'Recent runs';

  @override
  String get acceptanceChecks => 'Checks';

  @override
  String get acceptanceDetails => 'Run details';

  @override
  String get acceptanceReview => 'Confirm result';

  @override
  String get acceptanceReviewHint =>
      'Review the checks and evidence before confirming.';

  @override
  String get acceptanceSuggestedPass => 'Agent recommends passing';

  @override
  String get acceptanceSuggestedFail => 'Agent recommends changes';

  @override
  String get acceptanceAutomationFailed =>
      'Agent failed; remote desktop is still available';

  @override
  String get acceptanceAutomationFailedHint =>
      'Automatic judgment stopped, but the acceptance container and remote desktop are still running. You can inspect, operate, or stop this run.';

  @override
  String get acceptanceAwaitingReview => 'Awaiting your confirmation';

  @override
  String get acceptanceNoEvidence =>
      'Screenshots and reports will appear here.';

  @override
  String get acceptanceScreenshot => 'Screenshot';

  @override
  String get acceptanceRecording => 'Recording';

  @override
  String get acceptanceReport => 'Report';

  @override
  String get acceptanceDesktopPreview => 'Remote desktop';

  @override
  String get acceptancePreviewHint =>
      'Open the desktop to inspect and interact with the app.';

  @override
  String get acceptanceCheckPassed => 'Passed';

  @override
  String get acceptanceCheckFailed => 'Failed';

  @override
  String get acceptanceCheckPending => 'Pending';

  @override
  String get acceptanceCheckRunning => 'Running';

  @override
  String get acceptanceCheckBlocked => 'Blocked';

  @override
  String get acceptanceCommandAuto =>
      'Leave blank for the Agent to choose how to launch the web or desktop app.';

  @override
  String get acceptanceReplay => 'Replay acceptance video';

  @override
  String get acceptanceRecordingPending =>
      'The operation video will appear after the automatic checks finish. Screenshots supplement the video.';

  @override
  String get acceptanceExportEvidence => 'Generate video and report';

  @override
  String get acceptanceInitialFrame => 'Initial screen';

  @override
  String get acceptanceCheckFrame => 'Check screenshot';

  @override
  String get acceptanceVideoError => 'Could not play the recording.';

  @override
  String get acceptanceVideoPlay => 'Play';

  @override
  String get acceptanceVideoPause => 'Pause';

  @override
  String get acceptanceVideoReplay => 'Replay';

  @override
  String get acceptanceEnvironmentTitle => 'Project environment';

  @override
  String get acceptanceEnvironmentHint =>
      'The environment is prepared when you next open this project. Verified images and launch settings are reused.';

  @override
  String get acceptanceEnvironmentAuto => 'Let the Agent prepare it';

  @override
  String get acceptanceEnvironmentAutoHint =>
      'The Agent reads the project to choose SDK versions, system dependencies and how to launch the app.';

  @override
  String get acceptanceEnvironmentBase => 'Use the base environment';

  @override
  String get acceptanceEnvironmentBaseHint =>
      'Use the installed x11box image without adding project SDKs.';

  @override
  String get acceptanceEnvironmentDockerfile => 'Custom Dockerfile';

  @override
  String get acceptanceEnvironmentDockerfileHint =>
      'Extend x11box using the template below. Build context contains the committed project. Keep the x11box user and desktop services.';

  @override
  String get acceptanceEnvironmentImage => 'Existing compatible image';

  @override
  String get acceptanceEnvironmentImageHint =>
      'Select a prepared image or enter a local/registry image name. It must include working x11box desktop and control services.';

  @override
  String get acceptanceEnvironmentImageLabel => 'Image name or digest';

  @override
  String get acceptanceEnvironmentAvailable => 'Prepared images';

  @override
  String get acceptanceEnvironmentSave => 'Save environment settings';

  @override
  String get acceptanceEnvironmentSaved =>
      'Saved. These settings apply the next time you open the project.';

  @override
  String get acceptanceEnvironmentRebuild =>
      'Prepare a fresh environment next time';

  @override
  String get acceptanceEnvironmentRebuildHint =>
      'The next run will prepare and verify a new environment. Existing runs keep their current image.';

  @override
  String get acceptanceEnvironmentIdentifying =>
      'Agent is identifying dependencies';

  @override
  String get acceptanceEnvironmentBuilding => 'Preparing the project image';

  @override
  String get acceptanceEnvironmentLogs => 'Environment build logs';

  @override
  String get acceptanceEnvironmentRecipe => 'Environment Dockerfile';

  @override
  String get acceptanceEnvironmentReused => 'Reused a verified environment';

  @override
  String get acceptanceEnvironmentPending =>
      'Waiting to prepare the project environment';

  @override
  String get acceptanceEnvironmentRequired =>
      'Enter an image name or Dockerfile.';

  @override
  String get acceptanceEnvironmentTargetChanged =>
      'The Bridge changed. Reopen this project’s environment on the current Bridge to continue.';

  @override
  String get acceptanceFullscreen => 'Fullscreen desktop';

  @override
  String get acceptanceExitFullscreen => 'Exit fullscreen';

  @override
  String get acceptanceIntro => 'Acceptance workflow';

  @override
  String get acceptanceIntroHint =>
      'Review the test plan, watch the app run, and confirm the result.';

  @override
  String get acceptanceEntryHint =>
      'Test plans · Live desktop · Evidence replay';

  @override
  String get acceptanceStagePlan => 'Plan';

  @override
  String get acceptanceStageEnvironment => 'Prepare';

  @override
  String get acceptanceStageRun => 'Test';

  @override
  String get acceptanceStageReview => 'Review';

  @override
  String get acceptanceAdvanced => 'Launch options';

  @override
  String get acceptanceAdvancedHint =>
      'Launch settings are detected automatically';

  @override
  String get acceptanceEmptyHint =>
      'Start your first acceptance run. Plans and results will appear here.';

  @override
  String get acceptanceEnvironmentOverview => 'A workspace ready for your app';

  @override
  String get acceptanceDeviceMobile => 'Phone';

  @override
  String get acceptanceDeviceTablet => 'Tablet';

  @override
  String get acceptanceDeviceLaptop => 'Laptop';

  @override
  String get acceptanceDeviceDesktop => 'Desktop';

  @override
  String get executionStarting => 'Waiting for task to start';

  @override
  String get executionThinking => 'Processing';

  @override
  String get executionRunningCommand => 'Command running';

  @override
  String get executionAwaitingApproval => 'Waiting for approval';

  @override
  String get executionRetrying => 'Retrying connection';

  @override
  String get executionWaitingForTool => 'Waiting for tool results';

  @override
  String get executionBackground => 'Waiting for background work';

  @override
  String get executionUnconfirmed => 'Execution status unconfirmed';

  @override
  String executionNoProgressMinutes(int minutes) {
    return 'No new progress for $minutes min';
  }

  @override
  String executionNoProgressSeconds(int seconds) {
    return 'No new progress for ${seconds}s';
  }

  @override
  String get executionRecentProgress => 'Recent progress received';

  @override
  String get executionLongWait => 'No recent progress';

  @override
  String get executionStatusTitle => 'Execution status';

  @override
  String get executionCheck => 'Check status';

  @override
  String get executionChecking => 'Checking status';

  @override
  String get executionCheckUnavailable =>
      'Live status checks are unavailable. The saved session state has been refreshed.';

  @override
  String get executionCheckFailed =>
      'Unable to confirm execution status. You can check again or keep waiting.';

  @override
  String get executionProviderApproval =>
      'The agent is waiting for approval. Check pending requests.';

  @override
  String get executionProviderInput =>
      'The agent is waiting for your input. Check pending questions.';

  @override
  String get executionProviderIdle =>
      'The agent is idle, but this turn has no completion result. You can stop and continue.';

  @override
  String get executionProviderError =>
      'The agent encountered an error. You can stop and continue.';

  @override
  String get executionCheckTimeout =>
      'The status check did not respond in time. You can check again.';

  @override
  String get executionKeepWaiting => 'Keep waiting';

  @override
  String get executionStopContinue => 'Stop this turn and continue';

  @override
  String get executionRecovering => 'Continuing task';

  @override
  String get executionRecoveryFailed =>
      'Could not continue the task. Check its current status before trying again.';

  @override
  String get executionContinueMessage =>
      'Continue the unfinished task. First check existing execution results and active processes, then resume the remaining steps without repeating completed operations.';

  @override
  String get relayTitle => 'Relay remote access';

  @override
  String get relayConnectionTitle => 'Remote connection';

  @override
  String get relayConnectionOptions => 'Connection options';

  @override
  String get relayConnectComputer => 'Connect to a remote computer';

  @override
  String get relayUseDirect => 'Switch to direct connection';

  @override
  String get relayUse => 'Connect through Relay';

  @override
  String get relayUrl => 'Relay URL';

  @override
  String get relayDeviceName => 'Device name';

  @override
  String get relayLogin => 'Sign in to Relay';

  @override
  String get relayRefresh => 'Refresh services';

  @override
  String get relayLogout => 'Sign out of Relay';

  @override
  String get relayVerify =>
      'Open the Relay website, sign in with the same account and approve this device code.';

  @override
  String get relayOpenLogin => 'Open sign-in page';

  @override
  String get relayNoServices =>
      'No Omni Code services. Enable remote access on the serving computer first.';

  @override
  String get relayOnline => 'Online';

  @override
  String get relayOffline => 'Offline';

  @override
  String get relayConnect => 'Connect';

  @override
  String get relayRequestAccess => 'Request access';

  @override
  String get relayHost => 'Let other devices access this computer';

  @override
  String get relayHostHint =>
      'Manage Bridge through a direct connection. Once enabled, Bridge connects to Relay automatically.';

  @override
  String get relayServiceName => 'Service name';

  @override
  String get relayConnecting => 'Connecting';

  @override
  String get relayDisabled => 'Remote access disabled';

  @override
  String get relayLoginEnable => 'Sign in and enable remote access';

  @override
  String get relayEnable => 'Enable remote access to this computer';

  @override
  String get relayDisable => 'Disable remote access';

  @override
  String get relayDevices => 'Manage remote devices';

  @override
  String get relayPolicy => 'New device policy';

  @override
  String get relayPolicyAuto => 'Allow the same account automatically';

  @override
  String get relayPolicyApproval => 'Approve each device';

  @override
  String get relayApprove => 'Approve';

  @override
  String get relayRevoke => 'Revoke';

  @override
  String get relayKick => 'Require new login';

  @override
  String get relayBan => 'Ban';

  @override
  String get relayUnban => 'Unban';

  @override
  String get relayLoginRequired => 'Relay login expired. Sign in again.';

  @override
  String relayFailure(String error) {
    return 'Relay operation failed: $error';
  }

  @override
  String get acceptanceBuildTitle => 'Build & dependencies';

  @override
  String get acceptanceBuildHint =>
      'Identify the projects involved in this request, including multiple projects when needed. Edit each project\'s configuration; unknown values stay empty. Commands and output paths are relative to the project root.';

  @override
  String get acceptanceBuildRequirements => 'Current acceptance requirements';

  @override
  String get acceptanceBuildContextHint =>
      'Agent uses this conversation and these requirements to identify related projects. You can also select multiple projects manually.';

  @override
  String get acceptanceBuildRelatedProjects =>
      'Related projects (select multiple)';

  @override
  String get acceptanceBuildTargetDetails => 'Project configuration to edit';

  @override
  String get acceptanceBuildTarget => 'Acceptance target';

  @override
  String get acceptanceBuildTargetHint =>
      'Choose a project to fill its configuration';

  @override
  String get acceptanceBuildLanguage => 'Language / framework';

  @override
  String get acceptanceBuildManager => 'Package manager';

  @override
  String get acceptanceBuildInstall => 'Install dependencies';

  @override
  String get acceptanceBuildCommand => 'Build command';

  @override
  String get acceptanceBuildStart => 'Start command';

  @override
  String get acceptanceBuildOutput => 'Output directory';

  @override
  String get acceptanceBuildEmpty => 'Not detected — enter a value';

  @override
  String get acceptanceBuildAgent => 'Identify again with Agent';

  @override
  String get acceptanceBuildDetecting =>
      'Agent is analyzing the requirements, related projects and build configuration…';

  @override
  String get acceptanceBuildProposal => 'Review detected configuration';

  @override
  String get acceptanceBuildApply => 'Apply to form';

  @override
  String get acceptanceBuildEvidence => 'Detected project files';

  @override
  String get acceptanceBuildReview =>
      'Review and save configuration to continue';

  @override
  String get desktopShortcutsTitle => 'Keyboard shortcuts';

  @override
  String get desktopShortcutsHelp =>
      'Customize desktop shortcuts. Changes take effect immediately and are saved automatically.';

  @override
  String get shortcutSearch => 'Open search';

  @override
  String get shortcutNewWindow => 'New window';

  @override
  String get shortcutNewSession => 'New session';

  @override
  String get shortcutPreviousSession => 'Previous recent session';

  @override
  String get shortcutNextSession => 'Next recent session';

  @override
  String get shortcutSettings => 'Open settings';

  @override
  String get shortcutHome => 'Go to home';

  @override
  String get shortcutProjects => 'Open projects';

  @override
  String get shortcutToggleNavigation => 'Toggle navigation sidebar';

  @override
  String get shortcutEnterZenMode => 'Enter Zen Mode';

  @override
  String get shortcutExitZenMode => 'Exit Zen Mode';

  @override
  String get shortcutGoBack => 'Go back';

  @override
  String get shortcutChange => 'Change shortcut';

  @override
  String get shortcutDisabled => 'Disabled';

  @override
  String get shortcutDisable => 'Disable shortcut';

  @override
  String get shortcutReset => 'Restore default';

  @override
  String get shortcutResetAll => 'Restore all defaults';

  @override
  String get shortcutRecordHelp =>
      'Press a key combination. Use Ctrl, Alt or Cmd/Meta with a key, or a function key (F1–F24). Escape cancels.';

  @override
  String get shortcutInvalid =>
      'Use a modifier with a key, or a function key (F1–F24).';

  @override
  String shortcutConflict(String action) {
    return 'This shortcut is already assigned to $action.';
  }

  @override
  String desktopWindowFailed(String error) {
    return 'Could not open a new window: $error';
  }

  @override
  String get shortcutSearchHint => 'Search tasks, projects and sessions…';

  @override
  String get shortcutConversationSearchHint => 'Search projects and sessions…';

  @override
  String get acceptanceVideoLoading => 'Loading acceptance recording…';

  @override
  String get acceptanceVideoBack => 'Back 10 seconds';

  @override
  String get acceptanceVideoForward => 'Forward 10 seconds';

  @override
  String get acceptanceBuildNext => 'Next: review configuration';

  @override
  String get acceptanceBuildContinue => 'Save and continue';

  @override
  String get acceptanceDesktopConnecting =>
      'Connecting to the acceptance desktop…';

  @override
  String get shortcutsHeroTitle => 'Make the workspace feel familiar';

  @override
  String get shortcutsAutoSaved => 'Saved automatically';

  @override
  String get shortcutsEditHint =>
      'Click a key combination to change it. Your choices are kept after restarting.';

  @override
  String get shortcutsGroupCreate => 'Search & create';

  @override
  String get shortcutsGroupNavigate => 'Workspace navigation';

  @override
  String get shortcutCustomized => 'Customized';

  @override
  String get shortcutPressKeys => 'Press your new shortcut';

  @override
  String get shortcutGuide => 'Shortcut guide';

  @override
  String get shortcutSelect => 'Select';

  @override
  String get shortcutOpen => 'Open';

  @override
  String get shortcutSearchEntry => 'Search';

  @override
  String get relayAccessAllowed => 'Allowed';

  @override
  String get relayAccessApprovalRequired => 'Approval required';

  @override
  String get relayAccessPending => 'Waiting for approval';

  @override
  String get relayAccessRevoked => 'Access revoked';

  @override
  String get relayAccessBanned => 'Device banned';

  @override
  String get relayAccessLoginRequired => 'Sign in again';

  @override
  String get relayCheckConnection =>
      'Check Relay sign-in, service status and access in Settings.';

  @override
  String get projectRuntimeTitle => 'Project runtimes';

  @override
  String get projectRuntimeEntryHint =>
      'Start subprojects on the server or in Docker, and view their status and Agent leases';

  @override
  String get projectRuntimeHint =>
      'Each subproject remembers its location and defaults to the Bridge server. Docker uses frozen source and the configured acceptance image. Running means the process or container is alive; check application readiness separately. Agents can query and exclusively lease a running environment.';

  @override
  String get projectRuntimeConfigure => 'Configure project environment';

  @override
  String get projectRuntimeAddTarget => 'Add subproject';

  @override
  String get projectRuntimeEditTarget => 'Edit settings';

  @override
  String get projectRuntimeRenameTarget => 'Rename';

  @override
  String get projectRuntimeDeleteTarget => 'Delete subproject';

  @override
  String get projectRuntimeDeleteAfterStop => 'Stop before deleting';

  @override
  String get projectRuntimeTargetActions => 'Subproject actions';

  @override
  String get projectRuntimeTargetName => 'Display name';

  @override
  String get projectRuntimeTargetDirectory => 'Subproject directory';

  @override
  String get projectRuntimeTargetDirectoryHint =>
      'An existing directory relative to the project root, such as backend. Use . for the root.';

  @override
  String get projectRuntimeTargetCommandsHint =>
      'Commands run from the project root. Changes to a running service apply on its next start.';

  @override
  String get projectRuntimeTargetRequired => 'This field is required.';

  @override
  String get projectRuntimeTargetRestoreDefaults => 'Restore detected values';

  @override
  String get projectRuntimeTargetDefaultsRestored =>
      'Detected values filled in. Save to apply them.';

  @override
  String get projectRuntimeTargetNoDefaults =>
      'The scanner found no default settings for this subproject. Your draft is still available.';

  @override
  String projectRuntimeDeleteTargetConfirm(String name) {
    return 'Delete $name?';
  }

  @override
  String get projectRuntimeDeleteTargetHint =>
      'Remove this runtime configuration and exclude it from automatic detection. Source files are kept. You can add the directory again manually.';

  @override
  String get projectRuntimeAutoConfigure => 'Detect start commands';

  @override
  String projectRuntimeCommandSummary(int ready, int total) {
    return '$ready of $total subprojects have a start command';
  }

  @override
  String get projectRuntimeAgentDetect => 'Detect with Agent';

  @override
  String get projectRuntimeAgentDiscuss => 'Discuss commands';

  @override
  String get projectRuntimeAgentTitle => 'Runtime commands';

  @override
  String get projectRuntimeAgentGuide =>
      'Tell Agent which project or command to review. You can review its suggestions before applying them.';

  @override
  String get projectRuntimeAgentPrompt => 'e.g. Use make dev to start the API';

  @override
  String get projectRuntimeAgentSend => 'Send to Agent';

  @override
  String get projectRuntimeAgentApply => 'Apply changes';

  @override
  String get projectRuntimeAgentNoChanges =>
      'Agent proposed no command changes.';

  @override
  String get projectRuntimeAgentReconnect =>
      'The Bridge connection changed. Reopen the discussion to continue.';

  @override
  String get projectRuntimeDetectOrStart => 'Detect or start';

  @override
  String get projectRuntimeStatusStale => 'Could not refresh runtimes';

  @override
  String get projectRuntimeAutoConfiguring =>
      'Identifying subproject settings from project files; Agent will fill unresolved settings if needed…';

  @override
  String projectRuntimeAutoConfigured(int total, int ready) {
    return 'Saved settings for $total subprojects; $ready have a start command.';
  }

  @override
  String get projectRuntimeStartRequired =>
      'No start command is configured. Detect one or enter it manually.';

  @override
  String get projectRuntimeConfigHint =>
      'Subproject settings are shared by manual runs and acceptance. Commands run from the project root. Host runs execute only the start command; image settings below apply to Docker.';

  @override
  String get projectRuntimeBuildTitle => 'Subproject build and start settings';

  @override
  String get projectRuntimeBuildHint =>
      'Select subprojects and edit their install, build, and start commands. Saved settings can be used for manual runs and acceptance.';

  @override
  String get projectRuntimeLocation =>
      'Next run location (saved automatically)';

  @override
  String get projectRuntimeHost => 'Bridge server';

  @override
  String get projectRuntimeDocker => 'Acceptance Docker environment';

  @override
  String get projectRuntimeStarting => 'Starting';

  @override
  String get projectRuntimeRunning => 'Running';

  @override
  String get projectRuntimeStopping => 'Stopping';

  @override
  String get projectRuntimeStopped => 'Stopped';

  @override
  String get projectRuntimeFailed => 'Failed';

  @override
  String get projectRuntimeUnknown => 'Unknown';

  @override
  String get projectRuntimeStart => 'Start';

  @override
  String get projectRuntimeStop => 'Stop';

  @override
  String get projectRuntimeLogs => 'Runtime logs';

  @override
  String get projectRuntimeNoLogs => 'No logs yet';

  @override
  String get projectRuntimeDesktop => 'View Docker desktop';

  @override
  String get projectRuntimeEmpty =>
      'No subprojects yet. Detect them or add one manually.';

  @override
  String get projectRuntimeAvailable => 'Available for an Agent to lease';

  @override
  String projectRuntimeOccupied(String session) {
    return 'Leased by Agent: $session';
  }

  @override
  String projectRuntimeCurrentLocation(String location) {
    return 'Current location: $location';
  }

  @override
  String projectRuntimeSnapshot(String revision) {
    return 'Frozen source revision: $revision';
  }

  @override
  String get acceptanceRepairTitle => 'Repair history';

  @override
  String get acceptanceRepairHint =>
      'Automatic repair has paused. Continue with Agent or adjust the configuration, then retry with the original test cases.';

  @override
  String get acceptanceRepairActive =>
      'Agent is using the errors below to repair the environment. You can continue the conversation after automatic repair stops.';

  @override
  String get acceptanceRepairChat => 'Continue repair with Agent';

  @override
  String get acceptanceRepairStartup => 'Edit startup configuration';

  @override
  String get acceptanceRepairEnvironment => 'Edit environment and retry';

  @override
  String get acceptanceRepairRetry => 'Retry after repair';

  @override
  String get acceptanceRepairStartupJson => 'Startup configuration (JSON)';

  @override
  String get acceptanceRepairInvalidStartup =>
      'Enter a valid JSON object for the startup configuration.';

  @override
  String get acceptanceAnalysisTitle => 'Analyze acceptance results';

  @override
  String get acceptanceAnalysisHint =>
      'Ask Agent to analyze the verdict, checks, errors, and evidence references.';

  @override
  String get acceptanceAnalyzeCurrent => 'Analyze in current session';

  @override
  String get acceptanceAnalyzeNew => 'Analyze in new session';

  @override
  String get acceptanceAnalysisNoSession =>
      'This run has no source session. You can analyze it in a new session.';

  @override
  String get sessionReplyUnavailable => 'Unable to retrieve the reply';

  @override
  String get sessionFetchingReply => 'Retrieving the reply…';

  @override
  String sessionReplyRetryCountdown(int seconds) {
    return 'Retrying automatically in ${seconds}s';
  }

  @override
  String get sessionRetryFetchNow => 'Retry now';

  @override
  String get sessionRemoveAttachment => 'Remove attachment';

  @override
  String get sessionReplyFailed => 'Reply failed';

  @override
  String get sessionRetryReply => 'Retry reply';

  @override
  String get sessionOutboxDeliveryUnconfirmed =>
      'Unable to confirm delivery. Check the original task.';

  @override
  String sessionOutboxAttachmentFailures(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count attachments failed',
      one: '1 attachment failed',
    );
    return '$_temp0';
  }

  @override
  String get callMute => 'Mute microphone';

  @override
  String get callUnmute => 'Unmute microphone';

  @override
  String get callMuted => 'Microphone muted';

  @override
  String get callReceived => 'Received.';

  @override
  String get callDetailsInChat => 'I’ve left the details in the conversation.';

  @override
  String get callConnectionFailed =>
      'The voice call stopped. Check your microphone and voice settings, or continue by typing.';

  @override
  String get callReplyFrequency => 'Spoken replies';

  @override
  String get callReplyAll => 'All replies';

  @override
  String get callReplyResults => 'Acknowledgment and results';

  @override
  String get callReplyFrequencyHelp =>
      'Progress stays visible in the conversation.';

  @override
  String get callRealtimeModel => 'Realtime voice model';

  @override
  String get callRealtimeModelHelp =>
      'Sends microphone audio and short announcements to the configured provider. Available in desktop and mobile apps.';

  @override
  String get callRealtimeEndpoint => 'Realtime WebSocket URL';

  @override
  String get callRealtimeModelName => 'Model';

  @override
  String get callRealtimeVoiceName => 'Voice';

  @override
  String get callRealtimeApiKey => 'API key';

  @override
  String get callRealtimeInvalid =>
      'Enter a secure WebSocket URL, model, voice, and API key.';

  @override
  String get callRealtimeTest => 'Test connection';

  @override
  String get callRealtimeTestSucceeded => 'Realtime model connected.';

  @override
  String get callRealtimeTestFailed =>
      'Could not connect to the realtime model. Check the endpoint and credentials.';
}
