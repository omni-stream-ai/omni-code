import 'dart:async';
import 'dart:io' show File, Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' show ClientException;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../widgets/app_snack_bar.dart';
import '../bridge_client.dart';
import '../relay/relay_settings_card.dart';
import '../l10n/app_locale.dart';
import '../models.dart';
import '../responsive/app_responsive_layout.dart';
import '../services/app_update_service.dart';
import '../services/local_bridge_setup.dart';
import '../services/local_desktop_access.dart';
import 'device_access_screen.dart';
import 'mobile_adb_screen.dart';
import 'direct_connection_scanner.dart';
import '../services/sentry_service.dart';
import '../services/bridge_setup_agent_controller.dart'
    show redactBridgeAgentText;
import '../services/push_service.dart';
import '../services/session_event_service.dart';
import '../app_routes.dart';
import '../settings/app_settings.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../theme/app_theme.dart';
import '../widgets/direct_request_status.dart';
import '../widgets/app_navigation_scaffold.dart';
import '../widgets/app_page_header.dart';
import '../widgets/copyable_message.dart';
import '../widgets/new_session_flow.dart';
import '../widgets/default_session_options.dart';
import '../widgets/task_analysis_prompt_dialog.dart';
import 'model_provider_screen.dart';
import '../widgets/workspace_agent_panel.dart' show agentText;
import 'mcp_servers_screen.dart';
import 'agent_resources_screen.dart';
import 'pi_plugins_screen.dart';
import 'acceptance_screen.dart';
import 'ai_approval_prompt_screen.dart';
import 'speech_settings_screen.dart';
import 'keyboard_shortcuts_screen.dart';
import '../shortcuts/desktop_shortcut.dart';
import '../shortcuts/desktop_shortcut_scope.dart';
import '../../l10n/generated/app_localizations.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({
    super.key,
    this.client,
    this.deviceAccess,
    this.openDirectAddress = false,
  });

  static const routeName = '/settings';

  final BridgeClient? client;
  final LocalDeviceAccess? deviceAccess;
  final bool openDirectAddress;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

enum _SettingsCategory { connection, preferences, tools, speech, diagnostics }

enum _SettingsFailure { connection, save, update }

const _settingsMobileInset = 20.0;

class _SettingsScreenState extends State<SettingsScreen> {
  _SettingsCategory _desktopCategory = _SettingsCategory.connection;
  _SettingsCategory? _mobileCategory;
  final _homeScroll = ScrollController();
  final _desktopDetailsScroll = ScrollController();
  final _mobileDetailsScroll = ScrollController();
  static const _bridgeConnectionTimeout = Duration(seconds: 10);
  final _bridgeUrlController = TextEditingController();
  final _bridgeUrlFocus = FocusNode();
  final _updateManifestUrlController = TextEditingController();
  final _updateTargetVersionController = TextEditingController();
  final _aiApprovalPromptController = TextEditingController();
  final _approvalEditorRevision = ValueNotifier(0);

  late bool _aiApprovalEnabled;
  late String _aiApprovalMaxRisk;
  String _aiApprovalProviderId = '';
  List<ModelProviderConfig> _modelProviders = const [];
  List<String> _aiApprovalModels = const [];
  String _aiApprovalModel = '';
  bool _loadingModelProviders = true;
  bool _loadingAiApprovalModels = false;
  String? _aiApprovalModelsError;
  String? _modelProvidersError;
  bool _aiApprovalDirty = false;
  bool _loadingApprovalPolicy = false;
  int? _approvalPolicyRevision;
  int? _approvalDraftRevision;
  BridgeApprovalPolicy? _unconfirmedApproval;
  bool _approvalSavedRemotely = false;
  String? _approvalError;
  late AppSettings _lastSettings;
  late AppThemeModeSetting _themeMode;
  late bool _autoSpeakReplies;
  late bool _errorReportingEnabled;
  late bool _compressAssistantReplies;
  late bool _autoTaskAnalysisEnabled;
  late NotificationSoundMode _notificationSoundMode;
  late String _appLanguage;
  String _currentVersion = '';
  BridgeAgentRuntimePolicy? _agentRuntimePolicy;
  bool _loadingAgentRuntimePolicy = true;
  String? _agentRuntimePolicyError;
  bool _savingAgentRuntimePolicy = false;
  bool _saving = false;
  bool _connectingBridge = false;
  bool _retryBridgeConnection = false;
  bool _checkingUpdate = false;
  ({DateTime at, _SettingsFailure kind})? _lastSettingsFailure;

  BridgeClient get _client => widget.client ?? bridgeClient;

  @override
  void initState() {
    super.initState();
    _syncFromSettings(appSettingsController.settings);
    appSettingsController.addListener(_onSettingsChanged);
    _client.compatibility.addListener(_onCompatibilityChanged);
    unawaited(_client.refreshCompatibility());
    unawaited(_loadCurrentVersion());
    unawaited(_loadModelProviders());
    unawaited(_loadAgentRuntimePolicy());
    if (widget.openDirectAddress) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_openDirectAddress());
      });
    }
  }

  @override
  void dispose() {
    appSettingsController.removeListener(_onSettingsChanged);
    _client.compatibility.removeListener(_onCompatibilityChanged);
    _bridgeUrlController.dispose();
    _bridgeUrlFocus.dispose();
    _homeScroll.dispose();
    _desktopDetailsScroll.dispose();
    _mobileDetailsScroll.dispose();
    _updateManifestUrlController.dispose();
    _updateTargetVersionController.dispose();
    _aiApprovalPromptController.dispose();
    _approvalEditorRevision.dispose();
    super.dispose();
  }

  void _syncFromSettings(AppSettings settings) {
    _lastSettings = settings;
    _bridgeUrlController.text = settings.bridgeUrl;
    _appLanguage = settings.appLanguage;
    _updateManifestUrlController.text = settings.updateManifestUrl;
    _aiApprovalProviderId = settings.aiApprovalProviderId;
    _aiApprovalModel = settings.aiApprovalModel;
    _aiApprovalEnabled = settings.aiApprovalEnabled;
    _aiApprovalMaxRisk = settings.aiApprovalMaxRisk;
    _themeMode = settings.themeMode;
    _autoSpeakReplies = settings.autoSpeakReplies;
    _errorReportingEnabled = settings.errorReportingEnabled;
    _compressAssistantReplies = settings.compressAssistantReplies;
    _autoTaskAnalysisEnabled = settings.autoTaskAnalysisEnabled;
    _notificationSoundMode = settings.notificationSoundMode;
  }

  Future<void> _loadModelProviders() async {
    final revision = _client.connectionRevision;
    try {
      final providers = await _client.getModelProviders();
      if (!mounted || revision != _client.connectionRevision) return;
      final enabledProviders =
          providers.where((provider) => provider.enabled).toList();
      var selectedId = _aiApprovalProviderId;
      if (!enabledProviders.any((provider) => provider.id == selectedId)) {
        final legacyModel =
            appSettingsController.settings.aiApprovalModel.trim();
        selectedId = enabledProviders
                .where((provider) => provider.model?.trim() == legacyModel)
                .map((provider) => provider.id)
                .firstOrNull ??
            '';
      }
      _updateApprovalEditor(() {
        _modelProviders = enabledProviders;
        _aiApprovalProviderId = selectedId;
        _loadingModelProviders = false;
        _modelProvidersError = null;
      });
      final selectedProvider = enabledProviders
          .where((provider) => provider.id == selectedId)
          .firstOrNull;
      if (selectedProvider != null) {
        await _loadAiApprovalModels(
          selectedProvider,
          preferredModel: _aiApprovalModel,
        );
      }
    } catch (error) {
      if (!mounted || revision != _client.connectionRevision) return;
      _updateApprovalEditor(() {
        _loadingModelProviders = false;
        _modelProvidersError = '$error';
      });
    }
  }

  Future<void> _loadAgentRuntimePolicy() async {
    final revision = _client.connectionRevision;
    if (mounted) {
      setState(() {
        _loadingAgentRuntimePolicy = true;
        _agentRuntimePolicyError = null;
      });
    }
    try {
      final policy = await _client.getAgentRuntimePolicy();
      if (!mounted || revision != _client.connectionRevision) return;
      setState(() {
        _agentRuntimePolicy = policy;
        _loadingAgentRuntimePolicy = false;
      });
    } catch (error) {
      if (!mounted || revision != _client.connectionRevision) return;
      setState(() {
        _loadingAgentRuntimePolicy = false;
        _agentRuntimePolicyError = '$error';
      });
    }
  }

  Future<void> _editAgentRuntimeMaxProcesses(AppLocalizations l10n) async {
    final policy = _agentRuntimePolicy;
    if (policy == null) {
      await _loadAgentRuntimePolicy();
      return;
    }
    var draft = '${policy.maxProcessesPerPlugin}';
    final formKey = GlobalKey<FormState>();
    final selected = await showDialog<int>(
      context: context,
      builder: (dialog) => AlertDialog(
        title:
            Text(agentText(dialog, '并行 Agent 进程数', 'Parallel agent processes')),
        content: Form(
          key: formKey,
          child: TextFormField(
            key: const Key('settings-agent-runtime-max-processes-field'),
            initialValue: draft,
            autofocus: true,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            onChanged: (value) => draft = value,
            decoration: InputDecoration(
              labelText: agentText(dialog, '进程上限', 'Process limit'),
              helperText: agentText(
                  dialog, '1–64，修改后立即生效', '1–64, applies immediately'),
            ),
            validator: (text) {
              final parsed = int.tryParse(text?.trim() ?? '');
              if (parsed == null || parsed < 1 || parsed > 64) {
                return agentText(dialog, '请输入 1 到 64 之间的整数',
                    'Enter a whole number from 1 to 64');
              }
              return null;
            },
            onFieldSubmitted: (value) {
              if (formKey.currentState?.validate() ?? false) {
                Navigator.of(dialog).pop(int.tryParse(value.trim()));
              }
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () {
              if (formKey.currentState?.validate() ?? false) {
                Navigator.of(dialog).pop(int.tryParse(draft.trim()));
              }
            },
            child: Text(l10n.save),
          ),
        ],
      ),
    );
    if (selected == null || selected == policy.maxProcessesPerPlugin) return;
    await _saveAgentRuntimeMaxProcesses(policy, selected, l10n);
  }

  Future<void> _saveAgentRuntimeMaxProcesses(
    BridgeAgentRuntimePolicy policy,
    int maxProcesses,
    AppLocalizations l10n,
  ) async {
    final revision = _client.connectionRevision;
    setState(() => _savingAgentRuntimePolicy = true);
    try {
      await _client.updateAgentRuntimeDefaults(
        lifecycle: policy.lifecycle,
        idleTimeoutSeconds: policy.idleTimeoutSeconds,
        shutdownGraceSeconds: policy.shutdownGraceSeconds,
        maxProcessesPerPlugin: maxProcesses,
      );
      if (!mounted || revision != _client.connectionRevision) return;
      setState(() {
        _agentRuntimePolicy = (
          lifecycle: policy.lifecycle,
          idleTimeoutSeconds: policy.idleTimeoutSeconds,
          shutdownGraceSeconds: policy.shutdownGraceSeconds,
          maxProcessesPerPlugin: maxProcesses,
        );
      });
      ScaffoldMessenger.of(context).showSnackBar(
        AppSnackBar(content: Text(l10n.settingsSaved)),
      );
    } catch (error) {
      if (mounted) {
        _showCopyableErrorSnackBar(l10n.settingsSaveFailed(error.toString()));
      }
    } finally {
      if (mounted) setState(() => _savingAgentRuntimePolicy = false);
    }
  }

  Future<void> _loadAiApprovalModels(
    ModelProviderConfig provider, {
    String? preferredModel,
  }) async {
    _updateApprovalEditor(() {
      _loadingAiApprovalModels = true;
      _aiApprovalModelsError = null;
    });
    try {
      final fetched = await _client.getProviderModels(provider);
      if (!mounted || provider.id != _aiApprovalProviderId) return;
      final models = <String>{...fetched};
      final configuredModel = provider.model?.trim();
      if (configuredModel?.isNotEmpty == true) models.add(configuredModel!);
      final preferred = preferredModel?.trim() ?? '';
      if (preferred.isNotEmpty) models.add(preferred);
      final sorted = models.toList()..sort();
      _updateApprovalEditor(() {
        _aiApprovalModels = sorted;
        _aiApprovalModel = models.contains(preferred)
            ? preferred
            : (configuredModel?.isNotEmpty == true
                ? configuredModel!
                : (sorted.firstOrNull ?? ''));
        _loadingAiApprovalModels = false;
      });
    } catch (error) {
      if (!mounted || provider.id != _aiApprovalProviderId) return;
      final fallback = <String>{
        if (provider.model?.trim().isNotEmpty == true) provider.model!.trim(),
        if (preferredModel?.trim().isNotEmpty == true) preferredModel!.trim(),
      }.toList();
      _updateApprovalEditor(() {
        _aiApprovalModels = fallback;
        _aiApprovalModel = fallback.firstOrNull ?? '';
        _loadingAiApprovalModels = false;
        _aiApprovalModelsError = '$error';
      });
    }
  }

  void _onSettingsChanged() {
    if (!mounted) return;
    final next = appSettingsController.settings;
    final previous = _lastSettings;
    final connectionChanged = previous.connectionUrl != next.connectionUrl ||
        previous.clientId != next.clientId ||
        previous.bridgeToken != next.bridgeToken ||
        previous.relay.token != next.relay.token;
    _updateApprovalEditor(() {
      _lastSettings = next;
      if (previous.bridgeUrl != next.bridgeUrl) {
        _bridgeUrlController.text = next.bridgeUrl;
      }
      if (!_aiApprovalDirty &&
          (connectionChanged ||
              previous.aiApprovalProviderId != next.aiApprovalProviderId ||
              previous.aiApprovalModel != next.aiApprovalModel ||
              previous.aiApprovalEnabled != next.aiApprovalEnabled ||
              previous.aiApprovalMaxRisk != next.aiApprovalMaxRisk)) {
        _aiApprovalProviderId = next.aiApprovalProviderId;
        _aiApprovalModel = next.aiApprovalModel;
        _aiApprovalEnabled = next.aiApprovalEnabled;
        _aiApprovalMaxRisk = next.aiApprovalMaxRisk;
      }
      _appLanguage = next.appLanguage;
      _themeMode = next.themeMode;
      _autoSpeakReplies = next.autoSpeakReplies;
      _compressAssistantReplies = next.compressAssistantReplies;
      _autoTaskAnalysisEnabled = next.autoTaskAnalysisEnabled;
      _notificationSoundMode = next.notificationSoundMode;
      _errorReportingEnabled = next.errorReportingEnabled;
      if (connectionChanged) {
        _loadingModelProviders = true;
        _modelProvidersError = null;
        _modelProviders = const [];
        _aiApprovalModels = const [];
      }
    });
    if (connectionChanged) {
      unawaited(_client.refreshCompatibility());
      unawaited(_loadModelProviders());
      unawaited(_loadAgentRuntimePolicy());
    }
  }

  void _onCompatibilityChanged() {
    if (mounted) _updateApprovalEditor(() {});
  }

  bool get _bridgeIncompatible =>
      _client.compatibility.value?.isIncompatible == true;

  Future<void> _loadCurrentVersion() async {
    var version = '0.4.1';
    try {
      if (kIsWeb) {
        version = const String.fromEnvironment(
          'PACKAGE_VERSION',
          defaultValue: '0.4.1',
        );
      } else {
        final info = await PackageInfo.fromPlatform();
        if (info.version.trim().isNotEmpty) {
          version = info.version.trim();
        }
      }
    } catch (_) {
      version = '0.4.1';
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _currentVersion = version;
    });
  }

  String _redactSettingsError(String message) {
    final settings = appSettingsController.settings;
    return redactBridgeAgentText(message, [
      settings.bridgeToken,
      settings.relay.token,
      settings.relay.clientKey,
      settings.aiApprovalApiKey,
      for (final provider in _modelProviders) provider.apiKey,
    ]);
  }

  void _showCopyableErrorSnackBar(String rawMessage) =>
      _showSettingsError(rawMessage, _SettingsFailure.save);

  void _showSettingsError(String rawMessage, _SettingsFailure kind) {
    _lastSettingsFailure = (at: DateTime.now(), kind: kind);
    final message = _redactSettingsError(rawMessage);
    final brightness = Theme.of(context).brightness;
    ScaffoldMessenger.of(context).showSnackBar(
      AppSnackBar(
        isError: true,
        content: CopyableMessage(
          message: message,
          copyLabel: context.l10n.copy,
          copiedLabel: context.l10n.copied,
          showCopyButton: false,
          backgroundColor: Colors.transparent,
          borderColor: Colors.transparent,
          iconColor: AppColors.errorIconFor(brightness),
          textColor: AppColors.errorTextFor(brightness),
        ),
        action: SnackBarAction(
          label: context.l10n.copy,
          onPressed: () {
            Clipboard.setData(ClipboardData(text: message));
          },
        ),
      ),
    );
  }

  TextStyle _formValueTextStyle(BuildContext context) {
    final theme = Theme.of(context);
    return theme.textTheme.bodyLarge?.copyWith(
          color: theme.colorScheme.onSurface,
          fontWeight: FontWeight.w400,
        ) ??
        TextStyle(
          fontSize: 14,
          height: 1.45,
          color: theme.colorScheme.onSurface,
          fontWeight: FontWeight.w400,
        );
  }

  Future<void> _startNewSession() async {
    await startNewSessionFlow(context, client: _client);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final desktopSidebarCollapsed =
        appSettingsController.settings.desktopNavigationCollapsed;
    return AppNavigationScaffold(
      client: _client,
      activeRoute: AppRouteKind.settings,
      desktopBreakpoint: AppResponsiveLayout.desktopBreakpoint,
      desktopSidebarWidth: AppResponsiveLayout.desktopSidebarWidth,
      desktopSidebarCollapsedWidth:
          AppResponsiveLayout.desktopSidebarCollapsedWidth,
      desktopSidebarCollapsed: desktopSidebarCollapsed,
      onToggleDesktopSidebar: _toggleDesktopSidebarCollapsed,
      onNavigateHome: () => Navigator.of(context).popUntil(
        (route) => route.settings.name == AppRoutes.home || route.isFirst,
      ),
      onNavigateProjects: () =>
          Navigator.of(context).pushNamed(AppRoutes.projects),
      onNavigateSettings: () {},
      onOpenProject: (project) {
        Navigator.of(context).pushNamed(
          AppRoutes.project(project.id),
          arguments: project,
        );
      },
      onOpenSession: (session) {
        Navigator.of(context).pushNamed(
          AppRoutes.session(session.projectId, session.id),
          arguments: session,
        );
      },
      onNewSession: _startNewSession,
      onNewSessionForProject: (project) => startNewSessionFlow(
        context,
        client: _client,
        projectId: project.id,
      ),
      onNewSessionForSession: (session) => startNewSessionFlow(
        context,
        client: _client,
        projectId: session.projectId,
      ),
      agentLabelFor: bridgeClient.agentLabelFor,
      bodyBuilder: (context, useDesktop, constraints) {
        final theme = AppTheme.settings(Theme.of(context));
        return Theme(
          data: theme,
          child: Builder(builder: (context) {
            final formValueTextStyle = _formValueTextStyle(context);
            final content = useDesktop
                ? _buildDesktopLayout(context, l10n, theme, formValueTextStyle)
                : _buildMobileLayout(context, l10n, theme, formValueTextStyle);
            if (!appSettingsController.loadFailed) return content;
            return Column(
              children: [
                TextButton.icon(
                  onPressed: _openSettingsRecovery,
                  icon: const Icon(Icons.warning_amber_rounded),
                  label: Text(l10n.settingsRecoveryTitle),
                ),
                Expanded(child: content),
              ],
            );
          }),
        );
      },
    );
  }

  ({String label, String description, IconData icon}) _categoryInfo(
    BuildContext context,
    _SettingsCategory category,
  ) {
    final l10n = context.l10n;
    return switch (category) {
      _SettingsCategory.connection => (
          label: l10n.settingsConnectionCategory,
          description: l10n.settingsConnectionCategoryDescription,
          icon: Icons.link_rounded,
        ),
      _SettingsCategory.preferences => (
          label: l10n.settingsPreferencesCategory,
          description: l10n.settingsPreferencesCategoryDescription,
          icon: Icons.tune_rounded,
        ),
      _SettingsCategory.tools => (
          label: l10n.settingsToolsCategory,
          description: l10n.settingsToolsCategoryDescription,
          icon: Icons.extension_outlined,
        ),
      _SettingsCategory.speech => (
          label: l10n.settingsSpeechCategory,
          description: l10n.settingsSpeechCategoryDescription,
          icon: Icons.mic_none_rounded,
        ),
      _SettingsCategory.diagnostics => (
          label: l10n.settingsDiagnosticsCategory,
          description: l10n.settingsDiagnosticsCategoryDescription,
          icon: Icons.shield_outlined,
        ),
    };
  }

  void _selectCategory(_SettingsCategory category, {required bool desktop}) {
    final scroll = desktop ? _desktopDetailsScroll : _mobileDetailsScroll;
    if (scroll.hasClients) scroll.jumpTo(0);
    if (!desktop) FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      if (desktop) {
        _desktopCategory = category;
      } else {
        _mobileCategory = category;
      }
    });
  }

  String _connectionStatus(AppLocalizations l10n, AppSettings settings,
      {bool? checked}) {
    if (_bridgeIncompatible) return l10n.settingsCompatibilityTitle;
    if (!settings.relay.enabled &&
        settings.pendingClientAuthRequestId.isNotEmpty) {
      return l10n.directRequestPending;
    }
    if (checked == null && _loadingModelProviders) return l10n.connectingBridge;
    return (checked ?? (_modelProvidersError == null))
        ? l10n.settingsBridgeConnected
        : l10n.settingsBridgeUnverified;
  }

  Widget _buildCompatibilityNotice(BuildContext context,
      {required bool desktop, bool showUpdateAction = true}) {
    final l10n = context.l10n;
    final bridge = _client.compatibility.value;
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.errorContainer,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.settingsCompatibilityTitle,
                style: TextStyle(
                    color: colors.onErrorContainer,
                    fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(
                '${l10n.currentVersionLabel} ${_currentVersion.isEmpty ? '—' : _currentVersion} / Bridge ${bridge?.version.isNotEmpty == true ? bridge!.version : '—'}',
                style: TextStyle(color: colors.onErrorContainer)),
            Text(l10n.settingsCompatibilityDetails,
                style: TextStyle(color: colors.onErrorContainer)),
            if (showUpdateAction)
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(
                  onPressed: () => _selectCategory(
                      _SettingsCategory.diagnostics,
                      desktop: desktop),
                  child: Text(l10n.settingsCompatibilityUpdate),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _openDiagnostics() async {
    final l10n = context.l10n;
    var refreshing = false;
    int? checkedRevision;
    Map<String, bool> checks = const {};
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) => StatefulBuilder(
          builder: (context, refreshPage) {
            final settings = appSettingsController.settings;
            String checkStatus(String key) {
              final result = checkedRevision == _client.connectionRevision
                  ? checks[key]
                  : null;
              return switch (result) {
                true => l10n.settingsDiagnosticReachable,
                false => l10n.settingsDiagnosticUnavailable,
                null => l10n.settingsDiagnosticUnchecked,
              };
            }

            VoidCallback open(String route) =>
                () => Navigator.of(context).pushNamed(route);
            final services = <(String, String, VoidCallback)>[
              (
                'models',
                l10n.modelProvidersSection,
                open(ModelProviderScreen.routeName),
              ),
              (
                'mcp',
                'MCP · Codex',
                () => Navigator.of(context).push(MaterialPageRoute<void>(
                      builder: (_) => McpServersScreen(client: _client),
                    )),
              ),
              ('pi', l10n.piPluginsTitle, open(PiPluginsScreen.routeName)),
              (
                'speech',
                l10n.speechSection,
                open(SpeechSettingsScreen.routeName)
              ),
              (
                'acceptance',
                l10n.acceptanceTitle,
                open(AcceptanceScreen.routeName),
              ),
            ];
            final version = _client.compatibility.value?.version ?? '';
            final failure = _lastSettingsFailure;
            final failureDetail = switch (failure?.kind) {
              _SettingsFailure.connection =>
                l10n.settingsDiagnosticConnectionError,
              _SettingsFailure.save => l10n.settingsDiagnosticSaveError,
              _SettingsFailure.update => l10n.settingsDiagnosticUpdateError,
              null => null,
            };
            final rows = <(String, String)>[
              (
                l10n.currentVersionLabel,
                _currentVersion.isEmpty ? '—' : _currentVersion,
              ),
              (
                l10n.bridgeSection,
                _connectionStatus(l10n, settings,
                    checked: checkedRevision == _client.connectionRevision
                        ? checks['models']
                        : null),
              ),
              // Health responses are remote input. Only include a version identifier.
              if (RegExp(r'^v?\d+\.\d+\.\d+(?:[+-][0-9A-Za-z.+-]+)?$')
                  .hasMatch(version))
                (
                  l10n.settingsDiagnosticBridgeVersion,
                  _redactSettingsError(version),
                ),
              (
                l10n.settingsDiagnosticConnectionMode,
                settings.relay.enabled
                    ? l10n.relayTitle
                    : l10n.settingsDiagnosticDirect,
              ),
              (
                l10n.errorReportingTitle,
                settings.errorReportingEnabled
                    ? l10n.enabled
                    : l10n.shortcutDisabled,
              ),
              if (failure != null)
                (l10n.settingsLastError, failure.at.toUtc().toIso8601String()),
            ];
            final recovery = appSettingsController.loadFailed
                ? l10n.settingsRecoveryDescription
                : null;
            final summary = [
              for (final (label, value) in rows) '$label: $value',
              for (final (key, label, _) in services)
                '$label: ${checkStatus(key)}',
              if (failureDetail != null) failureDetail,
              if (recovery != null) recovery,
            ].join('\n');
            return Scaffold(
              appBar: appPageHeader(context,
                  title: Text(l10n.settingsDiagnosticDetails)),
              body: SafeArea(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                        maxWidth: AppSpacing.contentMaxWidth),
                    child: ListView(
                      padding: const EdgeInsets.all(_settingsMobileInset),
                      children: [
                        for (final (label, value) in rows)
                          _buildLabeledRow(context, label: label, value: value),
                        if (failureDetail != null) Text(failureDetail),
                        if (recovery != null) Text(recovery),
                        const SizedBox(height: AppSpacing.block),
                        OutlinedButton(
                          onPressed: () =>
                              Clipboard.setData(ClipboardData(text: summary)),
                          child: Text(l10n.settingsDiagnosticCopy),
                        ),
                        TextButton(
                          onPressed: refreshing
                              ? null
                              : () async {
                                  final revision = _client.connectionRevision;
                                  refreshPage(() => refreshing = true);
                                  try {
                                    final results =
                                        await _checkDiagnosticServices();
                                    if (revision ==
                                        _client.connectionRevision) {
                                      checkedRevision = revision;
                                      checks = results;
                                    }
                                  } finally {
                                    if (context.mounted) {
                                      refreshPage(() => refreshing = false);
                                    }
                                  }
                                },
                          child: Text(l10n.settingsDiagnosticRecheck),
                        ),
                        for (final (key, label, open) in services)
                          _buildSettingsLink(
                            label: label,
                            value: checkStatus(key),
                            onTap: open,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Future<Map<String, bool>> _checkDiagnosticServices() async {
    Future<(String, bool)> probe(
      String key,
      Future<Object?> Function() request,
    ) async {
      try {
        await request().timeout(const Duration(seconds: 8));
        return (key, true);
      } catch (_) {
        return (key, false);
      }
    }

    final health = _client.refreshCompatibility();
    final results = await Future.wait([
      probe('models', _client.getModelProviders),
      probe('mcp', () => _client.mcpRequest('config')),
      probe('pi', _client.getPiPlugins),
      probe('speech', _client.getSpeechStatus),
      probe('acceptance', _client.getAcceptanceInstallation),
    ]);
    await health;
    return {for (final (key, available) in results) key: available};
  }

  Future<void> _openSettingsRecovery() async {
    final controller = appSettingsController;
    final backupAvailable = await controller.hasReadableBackup();
    if (!mounted || !controller.loadFailed) return;
    var recovering = false;
    var failed = false;
    await Navigator.of(context).push<void>(MaterialPageRoute(
      builder: (context) => StatefulBuilder(
        builder: (context, refreshPage) {
          final l10n = context.l10n;
          Future<void> recover(bool restore) async {
            refreshPage(() {
              recovering = true;
              failed = false;
            });
            try {
              await controller.recover(restoreBackup: restore);
              if (context.mounted) Navigator.of(context).pop();
            } catch (_) {
              if (context.mounted) {
                refreshPage(() {
                  recovering = false;
                  failed = true;
                });
              }
            }
          }

          return PopScope(
            canPop: !recovering,
            child: Scaffold(
              appBar: appPageHeader(context,
                  title: Text(l10n.settingsRecoveryTitle)),
              body: SafeArea(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: AppSpacing.contentMaxWidth,
                    ),
                    child: ListView(
                      padding: const EdgeInsets.all(_settingsMobileInset),
                      children: [
                        Text(l10n.settingsRecoveryDescription),
                        if (!backupAvailable)
                          Text(l10n.settingsRecoveryUnavailable),
                        if (failed) Text(l10n.settingsRecoveryFailed),
                        if (recovering) const LinearProgressIndicator(),
                        FilledButton(
                          onPressed: recovering || !backupAvailable
                              ? null
                              : () => recover(true),
                          child: Text(l10n.settingsRecoveryRestore),
                        ),
                        OutlinedButton(
                          onPressed: recovering ? null : () => recover(false),
                          child: Text(l10n.settingsRecoveryReset),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    ));
    if (!mounted || controller.loadFailed) return;
    try {
      await setSentryReportingEnabled(
          controller.settings.errorReportingEnabled);
    } catch (_) {
      if (mounted) {
        _showCopyableErrorSnackBar(context.l10n.settingsRecoveryFailed);
      }
    }
  }

  Widget _buildMobileLayout(
    BuildContext context,
    AppLocalizations l10n,
    ThemeData theme,
    TextStyle formValueTextStyle,
  ) {
    final category = _mobileCategory;
    final title = category == null
        ? l10n.settingsTitle
        : _categoryInfo(context, category).label;
    final header = appPageHeader(
      context,
      title: Text(title),
      primary: false,
      leading: category == null
          ? OpenNavigationButton(onPressed: Scaffold.of(context).openDrawer)
          : null,
      onBack: category == null
          ? null
          : () => setState(() => _mobileCategory = null),
    );
    return PopScope<Object?>(
      canPop: category == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && category != null) {
          setState(() => _mobileCategory = null);
        }
      },
      child: Column(
        children: [
          SizedBox(height: header.preferredSize.height, child: header),
          Expanded(
            child: IndexedStack(
              index: category == null ? 0 : 1,
              children: [
                ListView(
                  key: const Key('settings-mobile-category-list'),
                  controller: _homeScroll,
                  padding: const EdgeInsets.all(_settingsMobileInset),
                  children: [
                    if (_bridgeIncompatible) ...[
                      _buildCompatibilityNotice(context, desktop: false),
                      const SizedBox(height: AppSpacing.block),
                    ],
                    for (final item in _SettingsCategory.values) ...[
                      ListTile(
                        key: ValueKey('settings-category-${item.name}'),
                        contentPadding:
                            const EdgeInsetsDirectional.only(start: 4),
                        minTileHeight: 63,
                        minLeadingWidth: 18,
                        horizontalTitleGap: 13,
                        leading:
                            Icon(_categoryInfo(context, item).icon, size: 18),
                        title: Text(_categoryInfo(context, item).label),
                        subtitle:
                            Text(_categoryInfo(context, item).description),
                        trailing:
                            const Icon(Icons.chevron_right_rounded, size: 16),
                        onTap: () => _selectCategory(item, desktop: false),
                      ),
                      if (item != _SettingsCategory.values.last)
                        const Divider(height: 1, indent: 35),
                    ],
                  ],
                ),
                ListView(
                  controller: _mobileDetailsScroll,
                  padding: const EdgeInsets.all(_settingsMobileInset),
                  children: [
                    if (_bridgeIncompatible && category != null) ...[
                      _buildCompatibilityNotice(context,
                          desktop: false,
                          showUpdateAction:
                              category != _SettingsCategory.diagnostics),
                      const SizedBox(height: AppSpacing.fieldGap),
                    ],
                    if (category != null)
                      _buildCategory(
                          context, category, l10n, theme, formValueTextStyle),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDesktopLayout(
    BuildContext context,
    AppLocalizations l10n,
    ThemeData theme,
    TextStyle formValueTextStyle,
  ) {
    final zenMode = DesktopShortcutScope.zenModeOf(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(40, 25, 40, 0),
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 944),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!zenMode) ...[
                Text(l10n.settingsTitle, style: theme.textTheme.headlineMedium),
                const SizedBox(height: 38),
              ],
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!zenMode)
                      SizedBox(
                        width: 158,
                        child: ListView(
                          children: [
                            for (final item in _SettingsCategory.values)
                              ListTile(
                                key: ValueKey('settings-category-${item.name}'),
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8)),
                                contentPadding:
                                    const EdgeInsets.symmetric(horizontal: 10),
                                minTileHeight: 44,
                                minLeadingWidth: 18,
                                horizontalTitleGap: 10,
                                leading: Icon(_categoryInfo(context, item).icon,
                                    size: 18),
                                titleTextStyle: theme.textTheme.bodyLarge,
                                title: Text(_categoryInfo(context, item).label),
                                selected: _desktopCategory == item,
                                selectedColor: theme.colorScheme.primary,
                                selectedTileColor:
                                    theme.brightness == Brightness.dark
                                        ? const Color(0xFF28433E)
                                        : const Color(0xFFE8F2EF),
                                onTap: () =>
                                    _selectCategory(item, desktop: true),
                              ),
                          ],
                        ),
                      ),
                    if (!zenMode) const SizedBox(width: 24),
                    Expanded(
                      child: ListView(
                        controller: _desktopDetailsScroll,
                        padding: const EdgeInsets.only(bottom: 24),
                        children: [
                          if (_bridgeIncompatible) ...[
                            _buildCompatibilityNotice(context,
                                desktop: true,
                                showUpdateAction: _desktopCategory !=
                                    _SettingsCategory.diagnostics),
                            const SizedBox(height: AppSpacing.fieldGap),
                          ],
                          Text(_categoryInfo(context, _desktopCategory).label,
                              style: theme.textTheme.headlineMedium),
                          const SizedBox(height: AppSpacing.compact),
                          _buildCategory(context, _desktopCategory, l10n, theme,
                              formValueTextStyle),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCategory(
    BuildContext context,
    _SettingsCategory category,
    AppLocalizations l10n,
    ThemeData theme,
    TextStyle formValueTextStyle,
  ) {
    final children = switch (category) {
      _SettingsCategory.connection => [
          _buildSystemSection(context, l10n),
          if (_retryBridgeConnection)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: FilledButton(
                onPressed: _saving || _connectingBridge
                    ? null
                    : _reconnectFromConnectionPage,
                child: Text(_connectingBridge
                    ? l10n.connectingBridge
                    : l10n.settingsReconnectBridge),
              ),
            ),
        ],
      _SettingsCategory.preferences => [
          Text(l10n.settingsPreferencesScope, style: theme.textTheme.bodySmall),
          const SizedBox(height: AppSpacing.compact),
          _buildAppearanceSection(context, l10n),
          const SizedBox(height: AppSpacing.stack),
          _buildReplyBehaviorSection(context, l10n),
          if (supportsDesktopShortcuts) ...[
            const SizedBox(height: AppSpacing.stack),
            _buildKeyboardShortcutsSection(context, l10n),
          ],
        ],
      _SettingsCategory.tools => [
          _buildSettingsLink(
            key: const Key('settings-default-session-options'),
            label: l10n.settingsDefaultSessionOptions,
            description: l10n.settingsDefaultSessionOptionsScope,
            value: _defaultSessionSummary(l10n),
            onTap: _editDefaultSessionOptions,
          ),
          _buildAgentRuntimeSection(context, l10n),
          _buildModelProvidersSection(context, l10n),
          _buildMcpSection(context),
          _buildPiPluginsSection(context, l10n),
          _buildSettingsLink(
            key: const Key('settings-approval-entry'),
            label: l10n.aiApprovalSection,
            onTap: _openApprovalEditor,
          ),
          _buildAssistantSection(context, l10n),
        ],
      _SettingsCategory.speech => [
          _buildSpeechSection(context, l10n),
          _buildAcceptanceSection(context, l10n),
        ],
      _SettingsCategory.diagnostics => [
          _buildUpdateSection(context, l10n, theme, formValueTextStyle),
          _buildSettingsLink(
            label: l10n.settingsDiagnosticDetails,
            onTap: _openDiagnostics,
          ),
          _buildSectionCard(context,
              title: l10n.errorReportingTitle,
              children: [
                SwitchListTile(
                  key: const Key('error-reporting-toggle'),
                  value: _errorReportingEnabled,
                  onChanged: _saving ? null : _saveErrorReportingToggle,
                  title: Text(l10n.errorReportingTitle),
                  subtitle: Text(l10n.errorReportingDescription),
                  contentPadding: EdgeInsets.zero,
                ),
              ]),
        ],
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: _interleave(children),
    );
  }

  Future<void> _toggleDesktopSidebarCollapsed() async {
    await toggleDesktopNavigationCollapsed();
    if (mounted) setState(() {});
  }

  String _defaultSessionSummary(AppLocalizations l10n) {
    final choice = appSettingsController.settings.defaultSessionOptions;
    if (choice == null) return l10n.settingsDefaultSessionOptionsUnset;
    return '${_client.agentLabelFor(choice.agent)} · ${choice.model ?? l10n.modelDefault}';
  }

  Future<void> _editDefaultSessionOptions() async {
    final l10n = context.l10n;
    final revision = _client.connectionRevision;
    final current = appSettingsController.settings;
    await pickDefaultSessionOptions(
      context,
      client: _client,
      saveDefault: true,
      initial: current.defaultSessionOptions,
      hint: l10n.settingsDefaultSessionOptionsScope,
      onSave: (selected) async {
        final saved = await appSettingsController.updateIf(
          (settings) =>
              mounted &&
              revision == _client.connectionRevision &&
              settings.connectionUrl == current.connectionUrl,
          (settings) => settings.copyWith(defaultSessionOptionsByBridge: {
            ...settings.defaultSessionOptionsByBridge,
            current.connectionUrl: selected,
          }),
        );
        return saved ? null : l10n.settingsDefaultSessionOptionsTargetChanged;
      },
    );
  }

  Widget _buildAssistantSection(BuildContext context, AppLocalizations l10n) =>
      _buildSectionCard(context, title: l10n.assistantSection, children: [
        SwitchListTile(
            key: const Key('automatic-task-analysis-toggle'),
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.automaticTaskAnalysis),
            subtitle: Text(l10n.automaticTaskAnalysisHelp),
            value: _autoTaskAnalysisEnabled,
            onChanged: _saving ? null : _saveAutomaticTaskAnalysis),
        ListTile(
          key: const Key('task-analysis-prompt-settings'),
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.taskAnalysisPrompt),
          subtitle: Text(l10n.taskAnalysisPromptHelp),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: _saving
              ? null
              : () => showTaskAnalysisPromptDialog(context, client: _client),
        ),
      ]);

  Widget _buildSettingsLink({
    Key? key,
    required String label,
    String? description,
    String? value,
    IconData trailingIcon = Icons.chevron_right_rounded,
    required VoidCallback? onTap,
  }) {
    final heading = value == null
        ? Text(label)
        : Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(child: Text(label)),
              const SizedBox(width: AppSpacing.compact),
              Expanded(child: Text(value, textAlign: TextAlign.end)),
              const SizedBox(width: 9),
              Icon(trailingIcon, size: 18),
            ],
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ListTile(
          key: key,
          contentPadding: EdgeInsets.zero,
          minTileHeight: description == null ? 52 : 62,
          title: description == null
              ? heading
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    heading,
                    const SizedBox(height: 2),
                    Builder(builder: (context) {
                      final theme = Theme.of(context);
                      return Text(description,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ));
                    }),
                  ],
                ),
          trailing: value == null ? Icon(trailingIcon, size: 18) : null,
          onTap: onTap,
        ),
        const Divider(height: 1),
      ],
    );
  }

  Widget _buildKeyboardShortcutsSection(
    BuildContext context,
    AppLocalizations l10n,
  ) =>
      _buildSettingsLink(
        key: const Key('keyboard-shortcuts-settings'),
        label: l10n.desktopShortcutsTitle,
        description: l10n.shortcutsEditHint,
        onTap: () =>
            Navigator.of(context).pushNamed(KeyboardShortcutsScreen.routeName),
      );

  Widget _buildSpeechSection(BuildContext context, AppLocalizations l10n) =>
      _buildSettingsLink(
        label: l10n.speechSection,
        onTap: () =>
            Navigator.of(context).pushNamed(SpeechSettingsScreen.routeName),
      );

  Widget _buildAcceptanceSection(BuildContext context, AppLocalizations l10n) =>
      _buildSettingsLink(
        label: l10n.acceptanceTitle,
        description: l10n.acceptancePluginDescription,
        onTap: () =>
            Navigator.of(context).pushNamed(AcceptanceScreen.routeName),
      );

  Widget _buildMcpSection(BuildContext context) => _buildSettingsLink(
        label: agentText(context, 'Skill 与 MCP', 'Skills and MCP'),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
              builder: (_) => AgentResourcesScreen(client: _client)),
        ),
      );

  Widget _buildPiPluginsSection(BuildContext context, AppLocalizations l10n) =>
      _buildSettingsLink(
        label: l10n.piPluginsTitle,
        description: l10n.piPluginsSubtitle,
        onTap: () => Navigator.of(context).pushNamed(PiPluginsScreen.routeName),
      );

  Widget _buildAgentRuntimeSection(
    BuildContext context,
    AppLocalizations l10n,
  ) {
    final failed = _agentRuntimePolicyError != null;
    final value = _loadingAgentRuntimePolicy
        ? '…'
        : (_agentRuntimePolicy?.maxProcessesPerPlugin.toString() ?? '—');
    return _buildSettingsLink(
      key: const Key('settings-agent-runtime-max-processes'),
      label: agentText(context, '并行 Agent 进程数', 'Parallel agent processes'),
      description: failed
          ? agentText(context, '无法读取当前上限，点击重试',
              'Could not load the current limit. Tap to retry.')
          : agentText(
              context,
              '每个 Agent 同时运行的进程上限，超出后新任务会排队等待；单独 Agent 的覆盖设置优先',
              'Maximum concurrent processes per agent; extra turns wait in a queue (per-agent overrides take precedence)',
            ),
      value: value,
      onTap: _loadingAgentRuntimePolicy || _savingAgentRuntimePolicy
          ? null
          : (failed
              ? _loadAgentRuntimePolicy
              : () => _editAgentRuntimeMaxProcesses(l10n)),
    );
  }

  Widget _buildModelProvidersSection(
          BuildContext context, AppLocalizations l10n) =>
      _buildSettingsLink(
        label: l10n.modelProvidersSection,
        description: l10n.modelProvidersHelp,
        onTap: () async {
          await Navigator.of(context).pushNamed(ModelProviderScreen.routeName);
          if (mounted) unawaited(_loadModelProviders());
        },
      );

  Widget _buildAppearanceSection(BuildContext context, AppLocalizations l10n) {
    final selectedLanguage = switch (_appLanguage) {
      'system' || 'en' || 'zh' => _appLanguage,
      _ => 'system',
    };
    return _buildSectionCard(
      context,
      title: l10n.languageSection,
      compactRows: true,
      children: [
        _buildPreferenceChoice(
          context,
          label: l10n.languageLabel,
          value: selectedLanguage,
          choices: {
            'system': l10n.languageSystem,
            'en': l10n.languageEnglish,
            'zh': l10n.languageChinese,
          },
          onChanged: (value) => _saveLocalPreference(
            (settings) => settings.copyWith(appLanguage: value),
          ),
        ),
        const Divider(height: 1),
        _buildPreferenceChoice(
          context,
          label: l10n.themeSection,
          value: _themeMode,
          choices: {
            AppThemeModeSetting.system: l10n.themeFollowSystem,
            AppThemeModeSetting.light: l10n.themeLight,
            AppThemeModeSetting.dark: l10n.themeDark,
          },
          onChanged: (value) => _saveLocalPreference(
            (settings) => settings.copyWith(themeMode: value),
          ),
        ),
      ],
    );
  }

  Widget _buildPreferenceChoice<T extends Object>(
    BuildContext context, {
    Key? key,
    required String label,
    required T value,
    required Map<T, String> choices,
    required ValueChanged<T> onChanged,
  }) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 52),
      child: Row(
        children: [
          Expanded(child: Text(label, style: _formValueTextStyle(context))),
          const SizedBox(width: AppSpacing.compact),
          Flexible(
            child: DropdownButtonHideUnderline(
              child: DropdownButton<T>(
                key: key,
                isExpanded: true,
                itemHeight: null,
                alignment: AlignmentDirectional.centerEnd,
                value: value,
                style: _formValueTextStyle(context),
                icon: const Icon(Icons.keyboard_arrow_down, size: 18),
                selectedItemBuilder: (context) => [
                  for (final choice in choices.values)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 9),
                      child: Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: Text(choice, textAlign: TextAlign.end),
                      ),
                    ),
                ],
                items: [
                  for (final choice in choices.entries)
                    DropdownMenuItem<T>(
                      value: choice.key,
                      child: Text(choice.value),
                    ),
                ],
                onChanged: _saving
                    ? null
                    : (value) {
                        if (value != null) onChanged(value);
                      },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _openDirectAddress() async {
    final l10n = context.l10n;
    final settings = appSettingsController.settings;
    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (routeContext) {
          String? problem;
          var busy = false;
          return StatefulBuilder(
            builder: (editorContext, update) {
              Future<void> submit() async {
                if (_saving || busy) return;
                update(() {
                  busy = true;
                  problem = null;
                });
                try {
                  void showFailure(String message) {
                    if (editorContext.mounted) {
                      _lastSettingsFailure = (
                        at: DateTime.now(),
                        kind: _SettingsFailure.connection,
                      );
                      update(() => problem = _redactSettingsError(message));
                    }
                  }

                  if (_bridgeUrlController.text.trim() ==
                          appSettingsController.settings.bridgeUrl.trim() &&
                      _canStartDirectRequest) {
                    final previous = appSettingsController
                        .settings.pendingClientAuthRequestId;
                    await _requestCurrentBridge(onError: showFailure);
                    if (editorContext.mounted &&
                        appSettingsController
                                .settings.pendingClientAuthRequestId !=
                            previous) {
                      Navigator.of(editorContext).pop();
                    }
                  } else {
                    await _save(onError: showFailure);
                  }
                } finally {
                  if (editorContext.mounted) update(() => busy = false);
                }
              }

              final canScan = !kIsWeb &&
                  !settings.relay.enabled &&
                  {TargetPlatform.android, TargetPlatform.iOS}
                      .contains(defaultTargetPlatform);
              return PopScope<bool>(
                canPop: !busy,
                child: Scaffold(
                  appBar: appPageHeader(editorContext,
                      title: Text(l10n.settingsDirectAddress)),
                  body: SafeArea(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                            maxWidth: AppSpacing.contentMaxWidth),
                        child: Column(
                          children: [
                            Expanded(
                              child: ListView(
                                padding:
                                    const EdgeInsets.all(_settingsMobileInset),
                                children: [
                                  TextField(
                                    key: const Key('settings-bridge-url'),
                                    controller: _bridgeUrlController,
                                    focusNode: _bridgeUrlFocus,
                                    readOnly: busy,
                                    keyboardType: TextInputType.url,
                                    autocorrect: false,
                                    enableSuggestions: false,
                                    textInputAction: TextInputAction.go,
                                    onSubmitted: (_) => submit(),
                                    style: _formValueTextStyle(editorContext),
                                    decoration: InputDecoration(
                                      labelText: l10n.bridgeUrlLabel,
                                      hintText: 'http://127.0.0.1:8787',
                                      suffixIcon: canScan
                                          ? IconButton(
                                              tooltip: l10n.directScanTitle,
                                              icon: const Icon(
                                                  Icons.qr_code_scanner),
                                              onPressed: busy
                                                  ? null
                                                  : () => _scanBridgeAddress(
                                                      editorContext),
                                            )
                                          : null,
                                    ),
                                  ),
                                  if (problem case final message?) ...[
                                    const SizedBox(height: AppSpacing.fieldGap),
                                    Semantics(
                                      liveRegion: true,
                                      child: SelectableText(
                                        message,
                                        style: TextStyle(
                                            color: Theme.of(editorContext)
                                                .colorScheme
                                                .error),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            Padding(
                              padding:
                                  const EdgeInsets.all(_settingsMobileInset),
                              child: OverflowBar(
                                alignment: MainAxisAlignment.end,
                                spacing: AppSpacing.compact,
                                children: [
                                  TextButton(
                                    onPressed: busy
                                        ? null
                                        : () =>
                                            Navigator.of(editorContext).pop(),
                                    child: Text(l10n.cancel),
                                  ),
                                  FilledButton(
                                    onPressed: busy ? null : submit,
                                    child: Text(busy
                                        ? l10n.connectingBridge
                                        : l10n.save),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
    if (!mounted) return;
    final saved = appSettingsController.settings.bridgeUrl;
    if (_bridgeUrlController.text != saved) _bridgeUrlController.text = saved;
    if (result != null || widget.openDirectAddress) {
      Navigator.of(context).pop(result);
    }
  }

  Future<void> _scanBridgeAddress(BuildContext editorContext) async {
    final result = await Navigator.of(editorContext).push<DirectScanResult>(
      MaterialPageRoute(builder: (_) => const DirectConnectionScanner()),
    );
    if (!mounted || !editorContext.mounted || result == null) return;
    final address = result.address;
    if (address == null) {
      _bridgeUrlFocus.requestFocus();
      return;
    }
    _bridgeUrlController.value = TextEditingValue(
      text: address,
      selection: TextSelection.collapsed(offset: address.length),
    );
  }

  Future<void> _openRelay() => RelayConnectionScreen.open(
        context,
        _client,
        onConnectionChanged: () {
          if (mounted) setState(() => _retryBridgeConnection = true);
        },
      );

  Widget _buildSystemSection(BuildContext context, AppLocalizations l10n) {
    final settings = appSettingsController.settings;
    return _buildSectionCard(
      context,
      title: l10n.bridgeSection,
      children: [
        if (settings.relay.enabled ||
            settings.pendingClientAuthRequestId.isEmpty)
          _buildLabeledRow(
            context,
            label: l10n.bridgeSection,
            value: _connectionStatus(l10n, settings),
          ),
        _buildSettingsLink(
          key: const Key('settings-direct-address-entry'),
          label: l10n.settingsDirectAddress,
          value: settings.bridgeUrl,
          onTap: _openDirectAddress,
        ),
        if (_canStartDirectRequest)
          Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                  onPressed: _saving ? null : _requestCurrentBridge,
                  child: Text(l10n.directSubmitRequest))),
        if (!appSettingsController.settings.relay.enabled &&
            appSettingsController
                .settings.pendingClientAuthRequestId.isNotEmpty)
          DirectRequestStatus(
            key: ValueKey((
              _client.baseUrl,
              appSettingsController.settings.pendingClientAuthRequestId
            )),
            client: _client,
            requestId:
                appSettingsController.settings.pendingClientAuthRequestId,
            onReapply: _saving ? null : _requestCurrentBridge,
            onApproved: (record, origin) async {
              final saved = await appSettingsController.updateIf(
                (current) =>
                    !current.relay.enabled &&
                    _client.baseUrl == origin &&
                    current.pendingClientAuthRequestId == record.requestId,
                (current) => current.copyWith(
                  bridgeToken: record.token!,
                  pendingClientAuthRequestId: '',
                ),
              );
              if (!saved || !context.mounted) return;
              setState(() => _retryBridgeConnection = true);
              ScaffoldMessenger.of(context).showSnackBar(AppSnackBar(
                  content: Text(context.l10n.directRequestApproved)));
            },
          ),
        if ((widget.deviceAccess ?? localDeviceAccess()) case final access?)
          ListTile(
            key: const Key('settings-device-access'),
            leading: const Icon(Icons.devices_outlined),
            title: Text(l10n.deviceAccessTitle),
            subtitle: Text(_bridgeIncompatible &&
                    isLocalDesktopOrigin(
                        appSettingsController.settings.connectionUrl)
                ? l10n.settingsCompatibilityTitle
                : l10n.deviceAccessLocal),
            trailing: const Icon(Icons.chevron_right),
            onTap: _bridgeIncompatible &&
                    isLocalDesktopOrigin(
                        appSettingsController.settings.connectionUrl)
                ? null
                : () => Navigator.of(context).push(MaterialPageRoute<void>(
                    builder: (_) => DeviceAccessScreen(access: access))),
          ),
        if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
          ListTile(
              leading: const Icon(Icons.adb),
              title: Text(l10n.mobileAdbTitle),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => MobileAdbScreen(client: _client)))),
        _buildSettingsLink(
          key: const Key('settings-relay-entry'),
          label: l10n.relayTitle,
          value: settings.relay.enabled ? settings.relay.serviceId : null,
          onTap: _openRelay,
        ),
        _buildLabeledRow(
          context,
          label: l10n.clientId,
          value: settings.clientId,
        ),
        _buildSettingsLink(
          key: const Key('settings-reset-client-id'),
          label: l10n.settingsRegenerateClientId,
          onTap: _regenerateClientId,
        ),
      ],
    );
  }

  void _updateApprovalEditor(VoidCallback update) {
    setState(update);
    _approvalEditorRevision.value++;
  }

  Future<void> _openApprovalEditor() {
    if (!_aiApprovalDirty) unawaited(_loadApprovalPolicy());
    return Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (context) => ListenableBuilder(
          listenable: _approvalEditorRevision,
          builder: (context, _) {
            final l10n = context.l10n;
            final settings = appSettingsController.settings;
            final target = settings.relay.enabled
                ? settings.relay.serviceId
                : settings.bridgeUrl;
            return Theme(
              data: AppTheme.settings(Theme.of(context)),
              child: Scaffold(
                appBar:
                    appPageHeader(context, title: Text(l10n.aiApprovalSection)),
                body: SafeArea(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: AppSpacing.contentMaxWidth,
                      ),
                      child: ListView(
                        padding: const EdgeInsets.all(_settingsMobileInset),
                        children: [
                          Text('${l10n.bridgeSection} · $target'),
                          if (_bridgeIncompatible)
                            _buildCompatibilityNotice(context,
                                desktop: false, showUpdateAction: false),
                          const SizedBox(height: AppSpacing.block),
                          _buildApprovalEditor(
                              context, l10n, _formValueTextStyle(context)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _loadApprovalPolicy() async {
    if (_loadingApprovalPolicy || _aiApprovalDirty) return;
    final revision = _client.connectionRevision;
    _updateApprovalEditor(() {
      _loadingApprovalPolicy = true;
      _approvalPolicyRevision = null;
    });
    try {
      final policy =
          await _client.getAiApprovalPolicy().timeout(_bridgeConnectionTimeout);
      if (mounted &&
          revision == _client.connectionRevision &&
          _loadingModelProviders) {
        await _loadModelProviders();
      }
      if (!mounted ||
          _aiApprovalDirty ||
          revision != _client.connectionRevision) {
        return;
      }
      final matchingProviders = _modelProviders
          .where((provider) => provider.baseUrl.trim() == policy.baseUrl)
          .toList();
      final provider = matchingProviders
              .where((item) => item.id == _aiApprovalProviderId)
              .firstOrNull ??
          (matchingProviders.length == 1 ? matchingProviders.single : null);
      _updateApprovalEditor(() {
        _approvalPolicyRevision = revision;
        _aiApprovalEnabled = policy.enabled;
        _aiApprovalMaxRisk =
            const {'low', 'medium', 'high'}.contains(policy.maxRisk)
                ? policy.maxRisk
                : _aiApprovalMaxRisk;
        _aiApprovalModel = policy.model;
        _aiApprovalProviderId = provider?.id ?? '';
        _aiApprovalModels = policy.model.isEmpty ? const [] : [policy.model];
        _aiApprovalPromptController.text = policy.prompt;
      });
      if (provider != null) {
        await _loadAiApprovalModels(provider, preferredModel: policy.model);
      }
    } catch (_) {
      // The form stays unavailable until the Bridge confirms its current policy.
    } finally {
      if (mounted) {
        _updateApprovalEditor(() => _loadingApprovalPolicy = false);
      }
    }
  }

  Widget _buildApprovalEditor(
    BuildContext context,
    AppLocalizations l10n,
    TextStyle style,
  ) {
    final changedTarget = _aiApprovalDirty &&
        _approvalDraftRevision != _client.connectionRevision;
    final pending = _unconfirmedApproval != null;
    final policyUnverified =
        _approvalPolicyRevision != _client.connectionRevision &&
            !_aiApprovalDirty;
    final editingPaused = _saving ||
        _loadingApprovalPolicy ||
        _bridgeIncompatible ||
        changedTarget ||
        pending ||
        _approvalSavedRemotely;
    final message = changedTarget
        ? l10n.settingsApprovalDraftTargetChanged
        : pending
            ? l10n.settingsApprovalPending
            : _approvalSavedRemotely
                ? l10n.settingsApprovalLocalCopyFailed
                : policyUnverified && !_loadingApprovalPolicy
                    ? l10n.settingsApprovalPolicyUnavailable
                    : _approvalError;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_loadingApprovalPolicy) const LinearProgressIndicator(),
        if (message != null) ...[
          Text(message),
          const SizedBox(height: AppSpacing.fieldGap),
        ],
        if (!policyUnverified)
          ExcludeFocus(
            excluding: editingPaused,
            child: IgnorePointer(
              ignoring: editingPaused,
              child: _buildAiApprovalSection(context, l10n, style),
            ),
          ),
        const SizedBox(height: AppSpacing.fieldGap),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: FilledButton(
            onPressed: _saving ||
                    _loadingApprovalPolicy ||
                    (_bridgeIncompatible && !pending && !_approvalSavedRemotely)
                ? null
                : changedTarget
                    ? _reloadApprovalEditor
                    : pending
                        ? _checkApprovalSave
                        : _approvalSavedRemotely
                            ? _retryApprovalClientCopy
                            : policyUnverified
                                ? _loadApprovalPolicy
                                : _saveApproval,
            child: Text(changedTarget || policyUnverified
                ? l10n.settingsApprovalReload
                : pending
                    ? l10n.settingsApprovalCheck
                    : _approvalSavedRemotely
                        ? l10n.settingsApprovalRetryLocal
                        : _approvalError != null
                            ? l10n.settingsApprovalRetry
                            : _saveButtonLabel(l10n)),
          ),
        ),
      ],
    );
  }

  Widget _buildAiApprovalSection(
    BuildContext context,
    AppLocalizations l10n,
    TextStyle formValueTextStyle,
  ) {
    return _buildSectionCard(
      context,
      title: l10n.aiApprovalSection.toUpperCase(),
      children: [
        SwitchListTile(
          value: _aiApprovalEnabled,
          onChanged: (value) {
            _updateApprovalEditor(() {
              _aiApprovalEnabled = value;
              _markApprovalDirty();
            });
          },
          title: Text(l10n.enableAiApproval),
          dense: true,
          visualDensity: VisualDensity.compact,
          contentPadding: EdgeInsets.zero,
        ),
        DropdownButtonFormField<String>(
          key: ValueKey('ai-approval-provider-$_aiApprovalProviderId'),
          isExpanded: true,
          initialValue: _modelProviders
                  .any((provider) => provider.id == _aiApprovalProviderId)
              ? _aiApprovalProviderId
              : null,
          style: formValueTextStyle,
          decoration: InputDecoration(
            labelText: l10n.aiApprovalProvider,
            helperText: _loadingModelProviders
                ? l10n.loadingModelProviders
                : _modelProvidersError == null
                    ? (_modelProviders.isEmpty ? l10n.noConfiguredModels : null)
                    : l10n.modelProvidersLoadFailed,
            suffixIcon: _modelProvidersError == null
                ? null
                : IconButton(
                    tooltip: l10n.retry,
                    onPressed: _loadModelProviders,
                    icon: const Icon(Icons.refresh_rounded),
                  ),
          ),
          items: [
            for (final provider in _modelProviders)
              DropdownMenuItem(
                value: provider.id,
                child: Text(
                  provider.model?.trim().isNotEmpty == true
                      ? '${provider.name} · ${provider.model}'
                      : provider.name,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: _loadingModelProviders
              ? null
              : (value) {
                  if (value != null) {
                    final provider = _modelProviders
                        .where((item) => item.id == value)
                        .firstOrNull;
                    _updateApprovalEditor(() {
                      _aiApprovalProviderId = value;
                      _aiApprovalModels = const [];
                      _aiApprovalModel = '';
                      _markApprovalDirty();
                    });
                    if (provider != null) {
                      unawaited(_loadAiApprovalModels(provider));
                    }
                  }
                },
        ),
        const SizedBox(height: AppSpacing.compact),
        DropdownButtonFormField<String>(
          key: ValueKey('ai-approval-model-$_aiApprovalModel'),
          isExpanded: true,
          initialValue: _aiApprovalModels.contains(_aiApprovalModel)
              ? _aiApprovalModel
              : null,
          style: formValueTextStyle,
          decoration: InputDecoration(
            labelText: l10n.aiApprovalModel,
            helperText: _loadingAiApprovalModels
                ? l10n.loadingApprovalModels
                : _aiApprovalModelsError != null
                    ? l10n.approvalModelsLoadFailed
                    : (_aiApprovalProviderId.isNotEmpty &&
                            _aiApprovalModels.isEmpty
                        ? l10n.noApprovalModels
                        : null),
            suffixIcon: _aiApprovalModelsError == null
                ? null
                : IconButton(
                    tooltip: l10n.retry,
                    onPressed: () {
                      final provider = _modelProviders
                          .where(
                            (item) => item.id == _aiApprovalProviderId,
                          )
                          .firstOrNull;
                      if (provider != null) {
                        unawaited(_loadAiApprovalModels(provider));
                      }
                    },
                    icon: const Icon(Icons.refresh_rounded),
                  ),
          ),
          items: [
            for (final model in _aiApprovalModels)
              DropdownMenuItem(
                value: model,
                child: Text(model, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: _loadingAiApprovalModels
              ? null
              : (value) {
                  if (value != null) {
                    _updateApprovalEditor(() {
                      _aiApprovalModel = value;
                      _markApprovalDirty();
                    });
                  }
                },
        ),
        const SizedBox(height: AppSpacing.compact),
        DropdownButtonFormField<String>(
          key: ValueKey('ai-approval-risk-$_aiApprovalMaxRisk'),
          initialValue: _aiApprovalMaxRisk,
          style: formValueTextStyle,
          decoration: InputDecoration(
            labelText: l10n.aiApprovalMaxRisk,
          ),
          items: [
            DropdownMenuItem(
              value: 'low',
              child: Text(l10n.riskLow),
            ),
            DropdownMenuItem(
              value: 'medium',
              child: Text(l10n.riskMedium),
            ),
            DropdownMenuItem(
              value: 'high',
              child: Text(l10n.riskHigh),
            ),
          ],
          onChanged: (value) {
            if (value != null) {
              _updateApprovalEditor(() {
                _aiApprovalMaxRisk = value;
                _markApprovalDirty();
              });
            }
          },
        ),
        const SizedBox(height: AppSpacing.compact),
        ListTile(
          key: const Key('ai-approval-prompt-entry'),
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.rule_rounded),
          title: Text(l10n.aiApprovalPrompt),
          subtitle: Text(l10n.aiApprovalPromptEntrySubtitle),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () async {
            final prompt = await showAiApprovalPromptDialog(
              context,
              client: _client,
              initialPrompt: _aiApprovalPromptController.text,
            );
            if (prompt != null && mounted) {
              _aiApprovalPromptController.text = prompt;
            }
          },
        ),
      ],
    );
  }

  Widget _buildReplyBehaviorSection(
    BuildContext context,
    AppLocalizations l10n,
  ) {
    return _buildSectionCard(
      context,
      title: l10n.replyBehaviorSection,
      compactRows: true,
      children: [
        _buildSettingsLink(
          key: const Key('settings-notifications-entry'),
          label: l10n.settingsNotifications,
          description: l10n.settingsNotificationsSummary,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (context) => Theme(
                data: AppTheme.settings(Theme.of(context)),
                child: const _NotificationPreferencesScreen(),
              ),
            ),
          ),
        ),
        _buildPreferenceChoice(
          context,
          key: const Key('notification-sound-mode'),
          label: l10n.notificationSound,
          value: _notificationSoundMode,
          choices: {
            NotificationSoundMode.all: l10n.notificationSoundAll,
            NotificationSoundMode.importantOnly:
                l10n.notificationSoundImportantOnly,
            NotificationSoundMode.muted: l10n.notificationSoundMuted,
          },
          onChanged: (value) => _saveLocalPreference(
            (settings) => settings.copyWith(notificationSoundMode: value),
          ),
        ),
        const _NotificationSyncStatus(),
        const Divider(height: 1),
        _buildPreferenceSwitch(
          context,
          label: l10n.autoSpeakReplies,
          value: _autoSpeakReplies,
          onChanged: _saving
              ? null
              : (value) => _saveLocalPreference(
                    (settings) => settings.copyWith(
                      autoSpeakReplies: value,
                    ),
                  ),
        ),
        const Divider(height: 1),
        _buildPreferenceSwitch(
          context,
          label: l10n.compressReplies,
          value: _compressAssistantReplies,
          onChanged: _saving
              ? null
              : (value) => _saveLocalPreference(
                    (settings) => settings.copyWith(
                      compressAssistantReplies: value,
                    ),
                  ),
        ),
        const Divider(height: 1),
        if (_compressAssistantReplies)
          _buildSettingsLink(
            key: const Key('settings-reply-limit'),
            label: l10n.compressReplyMaxChars,
            value: l10n.settingsReplyLimitValue(
                _lastSettings.compressAssistantReplyMaxChars),
            trailingIcon: Icons.edit_outlined,
            onTap: _saving ? null : _editReplyLimit,
          ),
      ],
    );
  }

  Widget _buildPreferenceSwitch(
    BuildContext context, {
    required String label,
    required bool value,
    required ValueChanged<bool>? onChanged,
  }) {
    // Material 3 centers a 51 px track inside a 60 px switch.
    final inset = Theme.of(context).useMaterial3 ? 4.5 : 0.0;
    final direction = Directionality.of(context) == TextDirection.ltr ? 1 : -1;
    return MergeSemantics(
      child: ListTile(
        minTileHeight: 52,
        contentPadding: EdgeInsets.zero,
        title: Text(label, style: _formValueTextStyle(context)),
        enabled: onChanged != null,
        onTap: onChanged == null ? null : () => onChanged(!value),
        internalAddSemanticForOnTap: false,
        trailing: Transform.translate(
          offset: Offset(inset * direction, 0),
          child: ExcludeFocus(
            child: Switch(
              value: value,
              onChanged: onChanged,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildUpdateSection(
    BuildContext context,
    AppLocalizations l10n,
    ThemeData theme,
    TextStyle formValueTextStyle,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildSectionCard(
          context,
          title: l10n.appUpdateSection.toUpperCase(),
          children: [
            _buildLabeledRow(
              context,
              label: l10n.currentVersionLabel,
              value: _currentVersion.isEmpty ? '...' : 'v$_currentVersion',
            ),
            const SizedBox(height: AppSpacing.micro),
            _buildLabeledRow(
              context,
              label: l10n.updateManifest,
              value: 'GitHub releases',
            ),
            TextField(
              controller: _updateTargetVersionController,
              style: formValueTextStyle,
              decoration: InputDecoration(
                labelText: l10n.updateTargetVersionLabel,
                hintText: '0.2.1',
                helperText: l10n.updateTargetVersionHelp,
              ),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.micro),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(38),
              backgroundColor: AppColors.panelFor(theme.brightness),
              foregroundColor: theme.colorScheme.onSurface,
              side: BorderSide(
                color: AppColors.outlineFor(theme.brightness),
              ),
              shape: const StadiumBorder(),
            ),
            onPressed: kIsWeb
                ? _openGithubReleases
                : (_saving || _checkingUpdate ? null : _checkAppUpdate),
            child: Text(l10n.checkAppUpdate),
          ),
        ),
      ],
    );
  }

  Widget _buildSectionCard(
    BuildContext context, {
    required String title,
    required List<Widget> children,
    bool compactRows = false,
  }) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: theme.textTheme.titleLarge,
        ),
        const SizedBox(height: AppSpacing.micro),
        ...(compactRows ? children : _interleave(children)),
      ],
    );
  }

  Widget _buildLabeledRow(
    BuildContext context, {
    required String label,
    required String value,
  }) {
    final theme = Theme.of(context);
    return Container(
      constraints: const BoxConstraints(minHeight: 52),
      alignment: AlignmentDirectional.centerStart,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Expanded(child: Text(label, style: theme.textTheme.bodySmall)),
          const SizedBox(width: AppSpacing.compact),
          Expanded(
              flex: 2,
              child: SelectableText(
                value,
                textAlign: TextAlign.end,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: theme.colorScheme.onSurface,
                ),
              )),
        ],
      ),
    );
  }

  List<Widget> _interleave(List<Widget> children) {
    if (children.isEmpty) {
      return const [];
    }
    final result = <Widget>[];
    for (var index = 0; index < children.length; index++) {
      if (index > 0) {
        result.add(const SizedBox(height: AppSpacing.stackTight));
      }
      result.add(children[index]);
    }
    return result;
  }

  String _saveButtonLabel(AppLocalizations l10n) {
    if (_connectingBridge) return l10n.connectingBridge;
    return _saving ? l10n.saving : l10n.save;
  }

  bool get _canStartDirectRequest {
    final current = appSettingsController.settings;
    return !current.relay.enabled &&
        !isLocalDesktopOrigin(current.bridgeUrl) &&
        current.bridgeToken.isEmpty &&
        current.pendingClientAuthRequestId.isEmpty;
  }

  Future<void> _requestCurrentBridge({ValueChanged<String>? onError}) async {
    if (_saving) return;
    final previous = appSettingsController.settings;
    final origin = previous.bridgeUrl;
    final revision = _client.connectionRevision;
    bool unchanged() =>
        mounted &&
        revision == _client.connectionRevision &&
        !appSettingsController.settings.relay.enabled &&
        appSettingsController.settings.bridgeUrl == origin &&
        appSettingsController.settings.bridgeToken == previous.bridgeToken &&
        appSettingsController.settings.pendingClientAuthRequestId ==
            previous.pendingClientAuthRequestId;
    final labels = context.l10n;
    setState(() => _saving = true);
    try {
      final firstRequest = previous.pendingClientAuthRequestId.isEmpty;
      if (firstRequest) {
        if (!_canStartDirectRequest || directAddressFromCode(origin) == null) {
          throw const FormatException();
        }
        await _client
            .verifyDirectBridge(origin)
            .timeout(_bridgeConnectionTimeout);
        if (!unchanged()) return;
      }
      if (!mounted) return;
      final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialog) => AlertDialog(
                  title: Text(firstRequest
                      ? labels.directSubmitRequest
                      : labels.directReapply),
                  content: SelectableText(origin),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(dialog),
                        child: Text(labels.cancel)),
                    FilledButton(
                        onPressed: () => Navigator.pop(dialog, true),
                        child: Text(labels.directSubmitRequest))
                  ]));
      if (confirmed != true || !unchanged()) return;
      final record = await _client
          .registerDirectClientAt(origin)
          .timeout(_bridgeConnectionTimeout);
      if (!unchanged()) return;
      if (!record.isPending ||
          record.token != null ||
          record.requestId.isEmpty ||
          record.requestId == previous.pendingClientAuthRequestId) {
        throw StateError(labels.directRequestUnknown);
      }
      await appSettingsController.updateIf(
        (_) => unchanged(),
        (current) =>
            current.copyWith(pendingClientAuthRequestId: record.requestId),
      );
    } catch (_) {
      if (mounted) {
        (onError ?? _showCopyableErrorSnackBar)(labels.directRequestUnknown);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _markApprovalDirty() {
    _approvalDraftRevision ??= _client.connectionRevision;
    _aiApprovalDirty = true;
    _approvalError = null;
  }

  void _reloadApprovalEditor() {
    _updateApprovalEditor(() {
      _clearApprovalDraft();
      final current = appSettingsController.settings;
      _aiApprovalEnabled = current.aiApprovalEnabled;
      _aiApprovalProviderId = current.aiApprovalProviderId;
      _aiApprovalModel = current.aiApprovalModel;
      _aiApprovalMaxRisk = current.aiApprovalMaxRisk;
      _aiApprovalPromptController.clear();
    });
    unawaited(_loadModelProviders());
    unawaited(_loadApprovalPolicy());
  }

  void _clearApprovalDraft() {
    _aiApprovalDirty = false;
    _approvalDraftRevision = null;
    _unconfirmedApproval = null;
    _approvalSavedRemotely = false;
    _approvalError = null;
  }

  AppSettings _applyApprovalDraft(AppSettings settings) => settings.copyWith(
        aiApprovalEnabled: _aiApprovalEnabled,
        aiApprovalProviderId: _aiApprovalProviderId,
        aiApprovalModel: _aiApprovalModel.trim(),
        aiApprovalMaxRisk: _aiApprovalMaxRisk,
      );

  Future<void> _saveApproval() async {
    if (_saving ||
        !_aiApprovalDirty ||
        _approvalPolicyRevision != _client.connectionRevision ||
        _client.connectionRevision != _approvalDraftRevision) {
      return;
    }
    final l10n = context.l10n;
    final draft = _applyApprovalDraft(appSettingsController.settings);
    final provider = _modelProviders
        .where((item) => item.id == draft.aiApprovalProviderId)
        .firstOrNull;
    if (draft.aiApprovalEnabled &&
        (draft.aiApprovalModel.isEmpty || provider == null)) {
      _showCopyableErrorSnackBar(l10n.selectAiApprovalModel);
      return;
    }
    final policy = (
      enabled: draft.aiApprovalEnabled,
      baseUrl: provider?.baseUrl.trim() ?? '',
      model: draft.aiApprovalModel,
      maxRisk: draft.aiApprovalMaxRisk.trim(),
      prompt: _aiApprovalPromptController.text.trim(),
    );
    _updateApprovalEditor(() => _saving = true);
    try {
      await _client
          .updateBridgeSettings(
            draft,
            includeAiApproval: true,
            aiApprovalProvider: provider?.copyWith(model: policy.model),
            aiApprovalPrompt: policy.prompt,
          )
          .timeout(_bridgeConnectionTimeout);
      _approvalSavedRemotely = true;
      await _persistConfirmedApproval();
    } on TimeoutException {
      _unconfirmedApproval = policy;
    } on ClientException {
      _unconfirmedApproval = policy;
    } catch (error) {
      if (mounted) {
        _approvalError =
            _redactSettingsError(l10n.settingsSaveFailed(error.toString()));
        _showCopyableErrorSnackBar(_approvalError!);
      }
    } finally {
      if (mounted) _updateApprovalEditor(() => _saving = false);
    }
  }

  Future<void> _checkApprovalSave() async {
    if (_saving || _client.connectionRevision != _approvalDraftRevision) return;
    final l10n = context.l10n;
    _updateApprovalEditor(() => _saving = true);
    try {
      final remote =
          await _client.getAiApprovalPolicy().timeout(_bridgeConnectionTimeout);
      if (!mounted || _client.connectionRevision != _approvalDraftRevision) {
        return;
      }
      _approvalSavedRemotely = remote == _unconfirmedApproval;
      _unconfirmedApproval = null;
      if (_approvalSavedRemotely) await _persistConfirmedApproval();
    } catch (error) {
      if (mounted) {
        _showCopyableErrorSnackBar(l10n.settingsSaveFailed(error.toString()));
      }
    } finally {
      if (mounted) _updateApprovalEditor(() => _saving = false);
    }
  }

  Future<void> _retryApprovalClientCopy() async {
    if (_saving) return;
    _updateApprovalEditor(() => _saving = true);
    try {
      await _persistConfirmedApproval();
    } finally {
      if (mounted) _updateApprovalEditor(() => _saving = false);
    }
  }

  Future<void> _persistConfirmedApproval() async {
    if (!mounted || _client.connectionRevision != _approvalDraftRevision) {
      return;
    }
    final bool saved;
    try {
      saved = await appSettingsController.updateIf(
        (_) => mounted && _client.connectionRevision == _approvalDraftRevision,
        _applyApprovalDraft,
      );
    } catch (_) {
      if (mounted) {
        _showCopyableErrorSnackBar(
            context.l10n.settingsApprovalLocalCopyFailed);
      }
      return;
    }
    if (!mounted || !saved) return;
    _clearApprovalDraft();
    ScaffoldMessenger.of(context).showSnackBar(
      AppSnackBar(content: Text(context.l10n.settingsSaved)),
    );
  }

  Future<void> _saveLocalPreference(
    AppSettings Function(AppSettings) apply,
  ) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await appSettingsController.updateIf((_) => true, apply);
    } catch (error) {
      if (mounted) {
        _showCopyableErrorSnackBar(
            context.l10n.settingsSaveFailed(error.toString()));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _saveAutomaticTaskAnalysis(bool enabled) async {
    setState(() => _saving = true);
    try {
      await _client.setAutomaticTaskAnalysis(enabled);
    } catch (error) {
      if (mounted) {
        _showCopyableErrorSnackBar(
            context.l10n.settingsSaveFailed(error.toString()));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _editReplyLimit() async {
    var draft = _lastSettings.compressAssistantReplyMaxChars.toString();
    var saving = false;
    String? problem;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => StatefulBuilder(
        builder: (context, update) {
          final l10n = context.l10n;
          Future<void> save() async {
            if (saving) return;
            final value = int.tryParse(draft);
            if (value == null || value <= 0) {
              update(() => problem = l10n.settingsReplyLimitInvalid);
              return;
            }
            update(() {
              saving = true;
              problem = null;
            });
            try {
              await appSettingsController.updateIf(
                (_) => true,
                (settings) => settings.copyWith(
                  compressAssistantReplyMaxChars: value,
                ),
              );
              if (context.mounted) Navigator.of(context).pop();
            } catch (_) {
              if (!context.mounted) return;
              update(() {
                saving = false;
                problem = l10n.settingsDiagnosticSaveError;
              });
            }
          }

          return PopScope(
            canPop: !saving,
            child: Theme(
              data: AppTheme.settings(Theme.of(context)),
              child: AlertDialog(
                title: Text(l10n.compressReplyMaxChars),
                scrollable: true,
                content: TextFormField(
                  key: const Key('settings-reply-limit-input'),
                  initialValue: draft,
                  autofocus: true,
                  readOnly: saving,
                  style: _formValueTextStyle(context),
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onChanged: (value) => draft = value,
                  onFieldSubmitted: (_) => save(),
                  decoration:
                      InputDecoration(errorText: problem, errorMaxLines: 3),
                ),
                actions: [
                  TextButton(
                    onPressed:
                        saving ? null : () => Navigator.of(context).pop(),
                    child: Text(l10n.cancel),
                  ),
                  FilledButton(
                    onPressed: saving ? null : save,
                    child: Text(saving ? l10n.saving : l10n.save),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _save({ValueChanged<String>? onError}) async {
    if (_saving) return;
    final scope = _client.connectionRevision;
    setState(() {
      _saving = true;
    });
    try {
      var next = appSettingsController.settings.copyWith(
        bridgeUrl: _bridgeUrlController.text.trim(),
      );
      final reconnectBridge = _retryBridgeConnection ||
          next.bridgeUrl != appSettingsController.settings.bridgeUrl.trim();
      final switching =
          next.bridgeUrl != appSettingsController.settings.bridgeUrl.trim();
      if (switching) {
        final origin = directAddressFromCode(next.bridgeUrl);
        if (origin == null) {
          throw FormatException(context.l10n.directScanInvalid);
        }
        next = next.copyWith(
            bridgeUrl: origin, bridgeToken: '', pendingClientAuthRequestId: '');
        if (!next.relay.enabled) {
          final revision = _client.connectionRevision;
          setState(() => _connectingBridge = true);
          await _client
              .verifyDirectBridge(origin)
              .timeout(_bridgeConnectionTimeout);
          if (!mounted || _client.connectionRevision != revision) return;
          if (isLocalDesktopOrigin(origin)) {
            await _client.verifyLocalDesktopAccess(origin);
            if (!mounted || _client.connectionRevision != revision) return;
            next = next.copyWith(bridgeToken: localDesktopMarker);
          } else {
            final labels = context.l10n;
            final confirmed = await showDialog<bool>(
                context: context,
                builder: (dialog) => AlertDialog(
                        title: Text(labels.directSubmitRequest),
                        content: SelectableText(origin),
                        actions: [
                          TextButton(
                              onPressed: () => Navigator.pop(dialog),
                              child: Text(labels.cancel)),
                          FilledButton(
                              onPressed: () => Navigator.pop(dialog, true),
                              child: Text(labels.directSubmitRequest))
                        ]));
            if (!mounted ||
                confirmed != true ||
                _client.connectionRevision != revision) {
              return;
            }
            final record = await _client
                .registerDirectClientAt(origin)
                .timeout(_bridgeConnectionTimeout);
            if (!mounted || _client.connectionRevision != revision) return;
            if (!record.isPending ||
                record.requestId.isEmpty ||
                record.token != null) {
              throw StateError(labels.directRequestUnknown);
            }
            next = next.copyWith(pendingClientAuthRequestId: record.requestId);
          }
        }
      }
      final saved = await appSettingsController.updateIf(
        (_) => mounted && _client.connectionRevision == scope,
        (current) => current.copyWith(
          bridgeUrl: next.bridgeUrl,
          bridgeToken: next.bridgeToken,
          pendingClientAuthRequestId: next.pendingClientAuthRequestId,
        ),
      );
      if (!mounted || !saved) {
        return;
      }
      var feedback = context.l10n.settingsSaved;
      bool? bridgeConnectionResult;
      if (switching && !next.relay.enabled) {
        Navigator.of(context).pop(next.bridgeToken == localDesktopMarker);
        return;
      }
      if (reconnectBridge && !switching) {
        bridgeConnectionResult = await _reconnectBridgeAfterSave();
        if (!mounted) return;
        if (bridgeConnectionResult != true) {
          Navigator.of(context).pop(false);
          return;
        }
        feedback = context.l10n.settingsSavedBridgeConnected;
        sessionEventService.refreshConnection();
      }
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        AppSnackBar(content: Text(feedback)),
      );
      Navigator.of(context).pop(bridgeConnectionResult);
    } catch (error) {
      if (!mounted) {
        return;
      }
      (onError ?? _showCopyableErrorSnackBar)(
          context.l10n.settingsSaveFailed('$error'));
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
          _connectingBridge = false;
        });
      }
    }
  }

  Future<bool> _reconnectBridgeAfterSave() async {
    final revision = _client.connectionRevision;
    setState(() {
      _connectingBridge = true;
      _retryBridgeConnection = true;
    });
    try {
      await _client
          .listProjects(forceRefresh: true)
          .timeout(_bridgeConnectionTimeout);
      if (!mounted || revision != _client.connectionRevision) return false;
      _retryBridgeConnection = false;
      return true;
    } on ClientUnauthorizedException {
      if (!mounted || revision != _client.connectionRevision) return false;
      _retryBridgeConnection = false;
      return false;
    } catch (error) {
      if (!mounted || revision != _client.connectionRevision) return false;
      final message = error is TimeoutException
          ? context.l10n.bridgeConnectionTimedOut
          : '$error';
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      _showCopyableErrorSnackBar(
        context.l10n.settingsSavedBridgeConnectionFailed(message),
      );
      return false;
    } finally {
      if (mounted) {
        setState(() => _connectingBridge = false);
      }
    }
  }

  Future<void> _reconnectFromConnectionPage() async {
    final connected = await _reconnectBridgeAfterSave();
    if (!mounted || !connected) return;
    sessionEventService.refreshConnection();
    Navigator.of(context).pop(true);
  }

  Future<void> _saveErrorReportingToggle(bool value) async {
    if (_saving) return;
    final previous = appSettingsController.settings.errorReportingEnabled;
    setState(() => _saving = true);
    try {
      await appSettingsController.updateIf(
        (_) => true,
        (settings) => settings.copyWith(errorReportingEnabled: value),
      );
      try {
        await setSentryReportingEnabled(value);
      } catch (_) {
        await appSettingsController.updateIf(
          (settings) => settings.errorReportingEnabled == value,
          (settings) => settings.copyWith(errorReportingEnabled: previous),
        );
        rethrow;
      }
    } catch (error) {
      if (!mounted) return;
      _showCopyableErrorSnackBar(context.l10n.settingsSaveFailed('$error'));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _regenerateClientId() async {
    if (_saving) return;
    final l10n = context.l10n;
    final revision = _client.connectionRevision;
    final currentId = appSettingsController.settings.clientId;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text(l10n.settingsRegenerateClientId),
        content: Text(l10n.settingsRegenerateClientIdWarning),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialog).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialog).pop(true),
            child: Text(l10n.settingsRegenerateClientId),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() => _saving = true);
    try {
      final clientId = AppSettings.defaults().clientId;
      final saved = await appSettingsController.updateIf(
        (settings) =>
            mounted &&
            settings.clientId == currentId &&
            revision == _client.connectionRevision,
        (settings) => settings.copyWith(
          clientId: clientId,
          bridgeToken: isLocalDesktopOrigin(settings.bridgeUrl) &&
                  settings.bridgeToken == localDesktopMarker
              ? localDesktopMarker
              : '',
          pendingClientAuthRequestId: '',
        ),
      );
      if (mounted && saved) {
        ScaffoldMessenger.of(context).showSnackBar(
          AppSnackBar(content: Text(l10n.settingsSaved)),
        );
      }
    } catch (error) {
      if (mounted) {
        _showCopyableErrorSnackBar(l10n.settingsSaveFailed(error.toString()));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _checkAppUpdate() async {
    setState(() {
      _checkingUpdate = true;
    });
    try {
      await appSettingsController.save(
        appSettingsController.settings.copyWith(
          updateManifestUrl: _updateManifestUrlController.text.trim(),
        ),
      );
      final result = await appUpdateService.checkForUpdate(
        manifestUrl: _resolvedUpdateManifestUrl(),
        targetVersion: _normalizedUpdateTargetVersion(),
      );
      if (!mounted) {
        return;
      }
      if (!result.hasUpdate) {
        ScaffoldMessenger.of(context).showSnackBar(
          AppSnackBar(
            content: Text(
              result.isTargetedDownload
                  ? context.l10n.targetVersionNotFound(result.targetVersion)
                  : context.l10n
                      .alreadyLatestVersion(result.currentVersionName),
            ),
          ),
        );
        return;
      }
      await _showUpdateDialog(result);
    } catch (error) {
      if (!mounted) {
        return;
      }
      _showSettingsError(error.toString(), _SettingsFailure.update);
    } finally {
      if (mounted) {
        setState(() {
          _checkingUpdate = false;
        });
      }
    }
  }

  Future<void> _openGithubReleases() async {
    final uri = Uri.parse(
      'https://github.com/omni-stream-ai/omni-code/releases/latest',
    );
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  String _resolvedUpdateManifestUrl() {
    final configured = _updateManifestUrlController.text.trim();
    if (configured.isNotEmpty) {
      return configured;
    }
    return appSettingsController.settings.updateManifestUrl.trim();
  }

  String _normalizedUpdateTargetVersion() {
    return AppUpdateService.normalizeTargetVersion(
      _updateTargetVersionController.text,
    );
  }

  Future<void> _showUpdateDialog(AppUpdateCheckResult result) async {
    final update = result.update!;
    await showDialog<void>(
      context: context,
      barrierDismissible: !update.force,
      builder: (context) {
        return AlertDialog(
          title: Text(
            result.isTargetedDownload
                ? context.l10n.targetVersionReady(update.versionName)
                : context.l10n.newVersionFound(update.versionName),
          ),
          content: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(context.l10n.currentVersion(result.currentVersionName)),
                const SizedBox(height: AppSpacing.compact),
                if (result.isDowngrade) ...[
                  Text(context.l10n.targetVersionDowngradeWarning),
                  const SizedBox(height: AppSpacing.compact),
                ],
                if (update.releaseNotes.trim().isNotEmpty)
                  Text(update.releaseNotes.trim()),
              ],
            ),
          ),
          actions: [
            if (!update.force)
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(context.l10n.later),
              ),
            FilledButton(
              onPressed: () async {
                Navigator.of(context).pop();
                if (Platform.isAndroid) {
                  await _downloadAndInstallUpdate(update);
                } else {
                  await launchUrl(
                    Uri.parse(update.releasesPageUrl),
                    mode: LaunchMode.externalApplication,
                  );
                }
              },
              child: Text(context.l10n.updateNow),
            ),
          ],
        );
      },
    );
  }

  Future<void> _downloadAndInstallUpdate(AppUpdateInfo update) async {
    final progress = ValueNotifier<AppUpdateDownloadProgress?>(null);
    final navigator = Navigator.of(context, rootNavigator: true);
    final route = DialogRoute<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: Text(context.l10n.downloadingUpdate),
          content: ValueListenableBuilder<AppUpdateDownloadProgress?>(
            valueListenable: progress,
            builder: (context, value, _) {
              final fraction = value?.fraction;
              final received = _formatBytes(value?.receivedBytes ?? 0);
              final total = value?.totalBytes == null
                  ? null
                  : _formatBytes(value!.totalBytes!);
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LinearProgressIndicator(value: fraction),
                  const SizedBox(height: AppSpacing.stack),
                  Text(
                    total == null
                        ? context.l10n.downloadedBytes(received)
                        : context.l10n.downloadProgress(received, total),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
    unawaited(navigator.push(route));
    try {
      final file = await appUpdateService.downloadApk(
        update.apkUrl,
        onProgress: (value) {
          progress.value = value;
        },
      );
      if (!mounted) {
        return;
      }
      if (route.isActive) navigator.removeRoute(route);
      await _openDownloadedUpdate(file);
    } catch (error) {
      if (!mounted) {
        return;
      }
      _showSettingsError(error.toString(), _SettingsFailure.update);
    } finally {
      if (navigator.mounted && route.isActive) navigator.removeRoute(route);
      progress.dispose();
    }
  }

  Future<void> _openDownloadedUpdate(File file) async {
    while (mounted) {
      try {
        await appUpdateService.installApk(file);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            AppSnackBar(content: Text(context.l10n.apkInstallerOpened)),
          );
        }
        return;
      } catch (error) {
        if (!mounted) return;
        _lastSettingsFailure =
            (at: DateTime.now(), kind: _SettingsFailure.update);
        final canRetry = error is! AppUpdateException ||
            !const {'INVALID_UPDATE_PACKAGE', 'FILE_NOT_FOUND'}
                .contains(error.code);
        final retry = await showDialog<bool>(
          context: context,
          builder: (context) {
            final l10n = context.l10n;
            return AlertDialog(
              title: Text(l10n.cannotOpenInstaller),
              content: Text(error is AppUpdateException
                  ? error.message
                  : l10n.cannotOpenInstaller),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: Text(l10n.cancel),
                ),
                if (canRetry)
                  FilledButton(
                    onPressed: () => Navigator.of(context).pop(true),
                    child: Text(l10n.retry),
                  ),
              ],
            );
          },
        );
        if (retry != true) return;
      }
    }
  }

  String _formatBytes(int bytes) {
    const units = ['B', 'KB', 'MB', 'GB'];
    var value = bytes.toDouble();
    var unitIndex = 0;
    while (value >= 1024 && unitIndex < units.length - 1) {
      value /= 1024;
      unitIndex++;
    }
    if (unitIndex == 0) {
      return '${value.toStringAsFixed(0)} ${units[unitIndex]}';
    }
    return '${value.toStringAsFixed(1)} ${units[unitIndex]}';
  }
}

class _NotificationPreferencesScreen extends StatefulWidget {
  const _NotificationPreferencesScreen();

  @override
  State<_NotificationPreferencesScreen> createState() =>
      _NotificationPreferencesScreenState();
}

class _NotificationPreferencesScreenState
    extends State<_NotificationPreferencesScreen> {
  bool _saving = false;
  String? _error;

  Future<void> _update(SettingsNotification kind, bool enabled) async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await appSettingsController.updateIf((_) => true, (current) {
        final disabled = {...current.disabledNotifications};
        if (enabled) {
          disabled.remove(kind);
        } else {
          disabled.add(kind);
        }
        return current.copyWith(
            disabledNotifications: Set.unmodifiable(disabled));
      });
      if (kind != SettingsNotification.deviceAccess) {
        await pushService.syncNotificationSettings();
      }
    } catch (error) {
      if (mounted) _error = context.l10n.settingsSaveFailed(error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final labels = {
      SettingsNotification.approval: l10n.sessionStatusAwaitingApproval,
      SettingsNotification.input: l10n.settingsNotificationInput,
      SettingsNotification.reply: l10n.settingsNotificationReplies,
      SettingsNotification.failure: l10n.settingsNotificationFailures,
      SettingsNotification.deviceAccess: l10n.settingsNotificationDeviceAccess,
    };
    return Scaffold(
      appBar: appPageHeader(context, title: Text(l10n.settingsNotifications)),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints:
                const BoxConstraints(maxWidth: AppSpacing.contentMaxWidth),
            child: ListView(
              padding:
                  const EdgeInsets.symmetric(horizontal: _settingsMobileInset),
              children: [
                for (final entry in labels.entries) ...[
                  SwitchListTile(
                    key: ValueKey('notification-${entry.key.name}'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(entry.value),
                    value: appSettingsController.settings
                        .allowsNotification(entry.key),
                    onChanged: _saving
                        ? null
                        : (enabled) => _update(entry.key, enabled),
                  ),
                  const Divider(height: 1),
                ],
                if (_error case final message?) Text(message),
                _NotificationSyncStatus(disabled: _saving),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NotificationSyncStatus extends StatefulWidget {
  const _NotificationSyncStatus({this.disabled = false});

  final bool disabled;

  @override
  State<_NotificationSyncStatus> createState() =>
      _NotificationSyncStatusState();
}

class _NotificationSyncStatusState extends State<_NotificationSyncStatus> {
  bool _retrying = false;

  Future<void> _retry() async {
    setState(() => _retrying = true);
    try {
      await pushService.syncNotificationSettings();
    } finally {
      if (mounted) setState(() => _retrying = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: pushService,
        builder: (context, _) {
          if (!pushService.notificationSettingsPending) {
            return const SizedBox.shrink();
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(context.l10n.settingsNotificationSyncPending),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(
                  onPressed: widget.disabled || _retrying ? null : _retry,
                  child: Text(context.l10n.retry),
                ),
              ),
            ],
          );
        },
      );
}
