import 'dart:async';

import 'package:flutter/material.dart';

import 'app_page_header.dart';

import '../bridge_client.dart';
import '../l10n/app_locale.dart';
import '../relay/relay_api.dart';
import '../relay/relay_settings.dart';
import '../relay/relay_settings_card.dart';
import '../services/local_desktop_access.dart';
import '../settings/app_settings.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';

class AccountConnectionEntry extends StatefulWidget {
  const AccountConnectionEntry({
    super.key,
    required this.client,
    required this.collapsed,
    required this.onPressed,
  });

  final BridgeClient client;
  final bool collapsed;
  final VoidCallback onPressed;

  @override
  State<AccountConnectionEntry> createState() => _AccountConnectionEntryState();
}

class _AccountConnectionEntryState extends State<AccountConnectionEntry>
    with WidgetsBindingObserver {
  late Listenable _changes;
  (int, bool)? _scope;
  late Future<BridgeComputerInfo> _computer;
  RelaySettings? _directorySession;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _bindClient();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _directorySession = null;
      _refresh();
    }
  }

  @override
  void didUpdateWidget(AccountConnectionEntry oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.client == widget.client) return;
    _changes.removeListener(_refresh);
    _scope = null;
    _bindClient();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _changes.removeListener(_refresh);
    super.dispose();
  }

  void _bindClient() {
    _changes = Listenable.merge([
      widget.client.sessionCacheRevision,
      appSettingsController,
    ]);
    _changes.addListener(_refresh);
    _refresh();
  }

  void _refresh() {
    final client = widget.client;
    final scope = (client.connectionRevision, client.hasWorkspaceConnection);
    final session = appSettingsController.settings.relay;
    setState(() {
      if (_scope != scope) {
        _scope = scope;
        _computer = client.inspectComputer();
      }
    });
    if (session.signedIn && !session.matchesSession(_directorySession)) {
      _directorySession = session;
      unawaited(_refreshRelayAccount(session));
    }
  }

  Future<void> _refreshRelayAccount(RelaySettings session) async {
    final api = RelayApi();
    try {
      final directory = await api.directory(session);
      await appSettingsController.updateIf(
        (settings) => settings.relay.matchesSession(session),
        (settings) {
          final current = settings.relay;
          final next = directory.updateMetadata(current);
          return identical(next, current)
              ? settings
              : settings.copyWith(relay: next);
        },
      );
    } catch (_) {
      // The directory may be temporarily unavailable.
    } finally {
      api.close();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final labels = context.l10n;
    return FutureBuilder<BridgeComputerInfo>(
      key: ValueKey(_scope),
      future: _computer,
      builder: (context, snapshot) {
        final connection = _ConnectionDetails(widget.client, snapshot.data);
        final subtitle = connection.session.signedIn
            ? connection.connected
                ? '${connection.computerLabel(context)} · ${labels.accountConnected}'
                : connection.computerLabel(context)
            : connection.connected
                ? connection.methodLabel(context)
                : labels.accountConnectionOptions;
        final title = connection.session.signedIn
            ? connection.accountLabel(context)
            : connection.computerLabel(context);
        final radius = BorderRadius.circular(AppSpacing.radiusControl);
        return Tooltip(
          message: '$title · $subtitle',
          child: Material(
            color: AppColors.panelFor(brightness),
            shape: RoundedRectangleBorder(borderRadius: radius),
            clipBehavior: Clip.antiAlias,
            child: Semantics(
              button: true,
              label: widget.collapsed ? '$title, $subtitle' : null,
              child: InkWell(
                key: const Key('navigation-account-connection'),
                onTap: widget.onPressed,
                child: Padding(
                  padding: EdgeInsets.symmetric(
                    horizontal: widget.collapsed ? 0 : AppSpacing.compact,
                    vertical: AppSpacing.compact,
                  ),
                  child: Row(
                    mainAxisAlignment: widget.collapsed
                        ? MainAxisAlignment.center
                        : MainAxisAlignment.start,
                    children: [
                      _ConnectionIcon(connection: connection),
                      if (!widget.collapsed) ...[
                        const SizedBox(width: AppSpacing.compact),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelLarge),
                              Text(subtitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: AppColors.mutedFor(brightness),
                                  )),
                            ],
                          ),
                        ),
                        const SizedBox(width: AppSpacing.micro),
                        Icon(Icons.unfold_more_rounded,
                            size: 16, color: AppColors.mutedFor(brightness)),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ConnectionDetails {
  _ConnectionDetails(this.client, this.computer);

  final BridgeClient client;
  final BridgeComputerInfo? computer;
  final RelaySettings session = appSettingsController.settings.relay;

  bool get connected => computer?.connected ?? client.hasWorkspaceConnection;
  bool get local =>
      connected && !session.enabled && localDesktopKey(client.baseUrl) != null;
  String? get address {
    final uri = Uri.tryParse(client.baseUrl);
    if (uri == null || uri.host.isEmpty) return null;
    return Uri(host: uri.host, port: uri.hasPort ? uri.port : null).authority;
  }

  IconData get icon => session.signedIn
      ? Icons.person_outline_rounded
      : local
          ? Icons.laptop_rounded
          : Icons.desktop_windows_outlined;

  String accountLabel(BuildContext context) {
    if (session.accountName.isNotEmpty) return session.accountName;
    if (session.accountEmail.isNotEmpty) return session.accountEmail;
    return context.l10n.accountSignedIn;
  }

  String computerLabel(BuildContext context) {
    final labels = context.l10n;
    if (!connected) return labels.accountNoComputer;
    if (local) return labels.accountThisComputer;
    if (session.enabled && session.serviceName.isNotEmpty) {
      return session.serviceName;
    }
    final name = computer?.name?.trim();
    if (name != null && name.isNotEmpty) return name;
    return session.enabled
        ? labels.accountCurrentComputer
        : address ?? labels.accountCurrentComputer;
  }

  String methodLabel(BuildContext context) {
    final labels = context.l10n;
    if (!connected) return labels.accountNoConnection;
    if (local) return labels.accountLocalConnection;
    return session.enabled
        ? labels.accountRelayConnection
        : labels.accountDirectConnection;
  }
}

class _ConnectionIcon extends StatelessWidget {
  const _ConnectionIcon({required this.connection});

  final _ConnectionDetails connection;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = AppColors.assistantActionFor(theme.brightness);
    final session = connection.session;
    final initials = session.accountName.isEmpty
        ? session.accountEmail
        : session.accountName;
    final fallback = session.signedIn && initials.isNotEmpty
        ? Text(
            initials.characters.first.toUpperCase(),
            style: theme.textTheme.titleSmall?.copyWith(color: accent),
          )
        : Icon(connection.icon, size: 18, color: accent);
    final avatar =
        session.signedIn ? relayAvatarUri(session.accountAvatarUrl) : null;
    return Container(
      width: 34,
      height: 34,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: accent.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(AppSpacing.radiusControl),
      ),
      child: avatar == null
          ? fallback
          : ClipOval(
              child: Image.network(
                avatar.toString(),
                width: 34,
                height: 34,
                fit: BoxFit.cover,
                excludeFromSemantics: true,
                webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
                errorBuilder: (_, __, ___) => fallback,
              ),
            ),
    );
  }
}

class AccountConnectionDialog extends StatefulWidget {
  const AccountConnectionDialog({
    super.key,
    required this.client,
    this.api,
  });

  final BridgeClient client;
  final RelayApi? api;

  @override
  State<AccountConnectionDialog> createState() =>
      _AccountConnectionDialogState();
}

class _AccountConnectionDialogState extends State<AccountConnectionDialog> {
  late final _api = widget.api ?? RelayApi();
  late final _changes = Listenable.merge([
    appSettingsController,
    widget.client.sessionCacheRevision,
  ]);
  late Future<BridgeComputerInfo> _computer;
  (int, bool)? _scope;
  bool _pickComputer = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    if (widget.api == null) _api.close();
    super.dispose();
  }

  Future<void> _signOut() async {
    final session = appSettingsController.settings.relay;
    final revision = widget.client.connectionRevision;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _api.logout(session);
      final saved = await appSettingsController.forgetRelaySession(session);
      if (!mounted) return;
      if (!saved) throw const RelayException('connection_changed');
      if (revision != widget.client.connectionRevision) {
        Navigator.of(context).pop();
      }
    } catch (error) {
      if (mounted) setState(() => _error = context.l10n.relayFailure('$error'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _changes,
      builder: (context, _) {
        final client = widget.client;
        final scope =
            (client.connectionRevision, client.hasWorkspaceConnection);
        if (_scope != scope) {
          _scope = scope;
          _computer = widget.client.inspectComputer();
        }
        return FutureBuilder<BridgeComputerInfo>(
          future: _computer,
          builder: (context, snapshot) => _buildDialog(
            context,
            _ConnectionDetails(
              client,
              snapshot.connectionState == ConnectionState.done
                  ? snapshot.data
                  : null,
            ),
          ),
        );
      },
    );
  }

  Widget _buildDialog(BuildContext context, _ConnectionDetails connection) {
    final labels = context.l10n;
    final theme = Theme.of(context);
    final session = connection.session;
    final primaryStyle = FilledButton.styleFrom(
      backgroundColor: AppColors.assistantActionFor(theme.brightness),
      foregroundColor: AppColors.assistantActionOnFor(theme.brightness),
    );
    final signedIn = session.signedIn;
    final address = connection.address;
    final title = _pickComputer
        ? (signedIn ? labels.relayConnectComputer : labels.accountSignIn)
        : (signedIn ? labels.accountAndConnection : labels.accountConnection);
    return PopScope(
      canPop: !_busy,
      child: Dialog(
        alignment: Alignment.center,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        constraints: const BoxConstraints(maxWidth: 400),
        backgroundColor: AppColors.panelFor(theme.brightness),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
        ),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.block),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [
                Expanded(
                    child: Text(title, style: theme.textTheme.titleMedium)),
                CloseButton(
                  style: pageHeaderButtonStyle(),
                  onPressed: () {
                    if (!_busy) Navigator.of(context).pop();
                  },
                ),
              ]),
              if (_pickComputer) const SizedBox(height: AppSpacing.stack),
              Flexible(
                child: SingleChildScrollView(
                  child: _pickComputer
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (signedIn) ...[
                              _connectionSummary(context, connection),
                              const SizedBox(height: AppSpacing.stack),
                              const Divider(),
                            ],
                            RelaySettingsCard(
                              key: const ValueKey('account-computer-picker'),
                              api: _api,
                              client: widget.client,
                              onConnectionChanged: () {},
                              onComputerSelected: () =>
                                  Navigator.of(context).pop(),
                              connectionPicker: true,
                              autoStartLogin: !signedIn,
                            ),
                          ],
                        )
                      : ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 176),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              _connectionSummary(context, connection),
                              const SizedBox(height: AppSpacing.compact),
                              const Divider(),
                              if (signedIn)
                                _DetailRow(labels.accountCurrentComputer,
                                    connection.computerLabel(context)),
                              _DetailRow(labels.accountConnectionMethod,
                                  connection.methodLabel(context)),
                              if (!signedIn)
                                _DetailRow(labels.accountLabel,
                                    labels.accountSignedOut),
                              if (connection.connected &&
                                  !connection.local &&
                                  !session.enabled &&
                                  address != null)
                                _DetailRow(
                                    labels.accountComputerAddress, address),
                              if (_error case final error?)
                                Text(error,
                                    style: TextStyle(
                                        color: theme.colorScheme.error)),
                            ],
                          ),
                        ),
                ),
              ),
              if (!_pickComputer) ...[
                const Divider(),
                OverflowBar(
                  alignment: signedIn
                      ? MainAxisAlignment.start
                      : connection.connected
                          ? MainAxisAlignment.end
                          : MainAxisAlignment.spaceBetween,
                  overflowAlignment: OverflowBarAlignment.end,
                  spacing: AppSpacing.compact,
                  children: [
                    if (signedIn) ...[
                      FilledButton(
                        style: primaryStyle,
                        onPressed: _busy
                            ? null
                            : () => setState(() => _pickComputer = true),
                        child: Text(labels.accountSwitchComputer),
                      ),
                      TextButton(
                        onPressed: _busy ? null : _signOut,
                        child: Text(labels.signOut),
                      ),
                    ] else ...[
                      if (!connection.connected)
                        TextButton(
                          onPressed: () => Navigator.of(context).pop(true),
                          child: Text(labels.accountUseAddress),
                        ),
                      FilledButton(
                        key: const Key('account-sign-in'),
                        style: primaryStyle,
                        onPressed: () => setState(() => _pickComputer = true),
                        child: Text(labels.accountSignIn),
                      ),
                    ],
                  ],
                ),
              ],
              if (_busy) const LinearProgressIndicator(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _connectionSummary(
      BuildContext context, _ConnectionDetails connection) {
    final labels = context.l10n;
    final theme = Theme.of(context);
    final session = connection.session;
    final title = session.signedIn
        ? connection.accountLabel(context)
        : connection.computerLabel(context);
    final subtitle = session.signedIn
        ? (session.accountEmail.isNotEmpty && title != session.accountEmail
            ? session.accountEmail
            : title != labels.accountSignedIn
                ? labels.accountSignedIn
                : null)
        : connection.connected
            ? labels.accountConnected
            : labels.accountConnectionPrompt;
    return Row(
      children: [
        _ConnectionIcon(connection: connection),
        const SizedBox(width: AppSpacing.tileX),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: theme.textTheme.titleSmall),
              if (subtitle != null)
                Text(subtitle, style: theme.textTheme.bodySmall),
            ],
          ),
        ),
      ],
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.micro),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Text(label,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: AppColors.mutedFor(theme.brightness),
                )),
          ),
          const SizedBox(width: AppSpacing.compact),
          Expanded(
              flex: 5, child: Text(value, style: theme.textTheme.bodySmall)),
        ],
      ),
    );
  }
}
