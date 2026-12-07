import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../bridge_client.dart';
import '../l10n/app_locale.dart';
import '../settings/app_settings.dart';
import '../services/local_bridge_setup.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import 'relay_api.dart';
import 'relay_settings.dart';

class RelayConnectionScreen extends StatelessWidget {
  const RelayConnectionScreen({
    super.key,
    required this.client,
    required this.onConnectionChanged,
  });

  final BridgeClient client;
  final VoidCallback onConnectionChanged;

  static Future<void> open(
    BuildContext context,
    BridgeClient client, {
    VoidCallback? onConnectionChanged,
  }) =>
      Navigator.of(context).push<void>(MaterialPageRoute<void>(
        builder: (_) => RelayConnectionScreen(
          client: client,
          onConnectionChanged: onConnectionChanged ?? () {},
        ),
      ));

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(context.l10n.relayConnectionTitle)),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints:
                  const BoxConstraints(maxWidth: AppSpacing.contentMaxWidth),
              child: ListView(
                padding: const EdgeInsets.all(AppSpacing.screenX),
                children: [
                  RelaySettingsCard(
                    client: client,
                    onConnectionChanged: onConnectionChanged,
                    onComputerSelected: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}

class RelaySettingsCard extends StatefulWidget {
  const RelaySettingsCard(
      {super.key,
      required this.client,
      required this.onConnectionChanged,
      this.onComputerSelected,
      this.connectionPicker = false,
      this.autoStartLogin = false,
      this.api});
  final RelayApi? api;
  final BridgeClient client;
  final VoidCallback onConnectionChanged;
  final VoidCallback? onComputerSelected;
  final bool connectionPicker;
  final bool autoStartLogin;
  @override
  State<RelaySettingsCard> createState() => _RelaySettingsCardState();
}

class _RelaySettingsCardState extends State<RelaySettingsCard> {
  late final _api = widget.api ?? RelayApi();
  late final _origin =
      TextEditingController(text: appSettingsController.settings.relay.origin);
  final _name = TextEditingController(text: 'Omni Code');
  final _hostName = TextEditingController(text: 'Omni Code Bridge');
  RelayLogin? _login;
  bool _codeCopied = false;
  List<RelayService>? _services;
  RelaySettings? _listedSession;
  Map<String, dynamic>? _host, _devices;
  Timer? _loginTimer, _hostTimer;
  Timer? _pendingTimer;
  bool _busy = false;
  String? _error;
  Future<void> Function()? _retry;
  RelaySettings get _session => appSettingsController.settings.relay;
  @override
  void initState() {
    super.initState();
    appSettingsController.addListener(_settingsChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.connectionPicker && widget.client.relayHostOrigin != null) {
        unawaited(_loadHost().catchError((Object _) {}));
      }
      unawaited(_run(() async {
        await Future.wait([
          if (_session.signedIn)
            _refresh()
          else if (widget.autoStartLogin)
            _startLogin(),
          if (!widget.connectionPicker && widget.client.relayHostOrigin != null)
            _loadHost(),
        ]);
      }));
    });
  }

  @override
  void dispose() {
    appSettingsController.removeListener(_settingsChanged);
    _pendingTimer?.cancel();
    _loginTimer?.cancel();
    _hostTimer?.cancel();
    _origin.dispose();
    _name.dispose();
    _hostName.dispose();
    if (widget.api == null) _api.close();
    super.dispose();
  }

  void _settingsChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _retry = action;
    });
    try {
      await action();
    } catch (error) {
      if (mounted) {
        setState(() => _error =
            error is RelayException && error.code == 'login_required'
                ? context.l10n.relayLoginRequired
                : context.l10n.relayFailure('$error'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save(RelaySettings value,
      {required RelaySettings previous}) async {
    final saved = await appSettingsController.updateIf(
      (settings) => mounted && identical(settings.relay, previous),
      (settings) => settings.copyWith(relay: value),
    );
    if (!saved) throw const RelayException('connection_changed');
    if (mounted) {
      setState(() {});
      widget.onConnectionChanged();
    }
  }

  Future<void> _refresh() async {
    final session = _session;
    final directory = await _api.directory(session);
    if (!mounted ||
        session.origin != _session.origin ||
        session.token != _session.token) {
      return;
    }
    setState(() {
      _services = directory.services;
      _listedSession = session;
    });
    await appSettingsController.updateIf(
      (settings) => mounted && identical(settings.relay, session),
      (settings) {
        final updated = directory.updateMetadata(session);
        return identical(updated, session)
            ? settings
            : settings.copyWith(relay: updated);
      },
    );
    if (!mounted) return;
    _schedulePendingCheck();
  }

  void _schedulePendingCheck() {
    _pendingTimer?.cancel();
    if (!_session.signedIn ||
        !(_services?.any((service) => service.access == 'pending') ?? false)) {
      return;
    }
    _pendingTimer = Timer(const Duration(seconds: 5), () {
      if (_busy) {
        _schedulePendingCheck();
      } else {
        unawaited(_run(_refresh));
      }
    });
  }

  Future<void> _startLogin() async {
    _loginTimer?.cancel();
    final previous = _session;
    final flow =
        await _api.beginLogin(_origin.text, _name.text, previous: previous);
    if (!mounted) return;
    if (!identical(_session, previous)) {
      throw const RelayException('connection_changed');
    }
    setState(() {
      _login = flow;
      _codeCopied = false;
    });
    _scheduleLogin(flow, previous);
  }

  void _scheduleLogin(RelayLogin flow, RelaySettings previous) {
    _loginTimer = Timer(Duration(seconds: flow.interval), () {
      if (_busy) {
        _scheduleLogin(flow, previous);
        return;
      }
      unawaited(_run(() async {
        if (!identical(_session, previous)) {
          setState(() => _login = null);
          _retry = null;
          throw const RelayException('connection_changed');
        }
        final session = await _api.pollLogin(flow);
        if (!mounted || !identical(_login, flow)) return;
        if (session == null) {
          _scheduleLogin(flow, previous);
          return;
        }
        Future<void> commitLogin() async {
          if (!mounted || !identical(_login, flow)) return;
          if (!identical(_session, previous)) {
            setState(() => _login = null);
            _retry = null;
            throw const RelayException('connection_changed');
          }
          await _save(session, previous: previous);
          if (!mounted) return;
          setState(() => _login = null);
          _retry = _refresh;
          await _refresh();
        }

        _retry = commitLogin;
        await commitLogin();
      }));
    });
  }

  Future<void> _hostOperation(String path,
      {RelaySettings? session, Map<String, dynamic>? body}) async {
    final value = await widget.client.relayHostRequest(
      '/relay/$path',
      body: body,
      session: session,
    );
    if (!mounted) return;
    setState(() {
      if (_host?['service_id'] != value['service_id']) _devices = null;
      _host = value;
    });
    _hostTimer?.cancel();
    if (!widget.connectionPicker && value['enabled'] == true) {
      _hostTimer = Timer(const Duration(seconds: 5), _refreshHostStatus);
    }
  }

  Future<void> _copyDeviceCode(RelayLogin login) async {
    await Clipboard.setData(ClipboardData(text: login.userCode));
    if (mounted && identical(_login, login)) {
      setState(() => _codeCopied = true);
    }
  }

  Widget _pairingInstructions(BuildContext context, RelayLogin login) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.relayVerify, style: theme.textTheme.bodyMedium),
        const SizedBox(height: AppSpacing.stack),
        DecoratedBox(
          decoration: BoxDecoration(
            color: AppColors.panelAltFor(brightness),
            borderRadius: BorderRadius.circular(AppSpacing.radiusControl),
          ),
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
              AppSpacing.tileX,
              AppSpacing.compact,
              AppSpacing.micro,
              AppSpacing.compact,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    login.userCode,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontFamily: 'monospace',
                      letterSpacing: 2,
                    ),
                  ),
                ),
                IconButton(
                  key: const Key('relay-copy-device-code'),
                  tooltip: _codeCopied ? l10n.copied : l10n.relayCopyDeviceCode,
                  onPressed: () => _copyDeviceCode(login),
                  icon: Icon(_codeCopied
                      ? Icons.check_rounded
                      : Icons.content_copy_rounded),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.compact),
        Text(l10n.relayPairingUpdates, style: theme.textTheme.bodySmall),
        const SizedBox(height: AppSpacing.block),
        OverflowBar(
          alignment: MainAxisAlignment.end,
          overflowAlignment: OverflowBarAlignment.end,
          spacing: AppSpacing.compact,
          children: [
            TextButton(
              onPressed: _busy
                  ? null
                  : () {
                      _loginTimer?.cancel();
                      setState(() => _login = null);
                    },
              child: Text(l10n.cancel),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.assistantActionFor(brightness),
                foregroundColor: AppColors.assistantActionOnFor(brightness),
              ),
              onPressed: () => launchUrl(Uri.parse(login.verificationUri),
                  mode: LaunchMode.externalApplication),
              child: Text(l10n.relayOpenLogin),
            ),
          ],
        ),
      ],
    );
  }

  void _refreshHostStatus() {
    if (!mounted) return;
    if (_busy) {
      _hostTimer = Timer(const Duration(seconds: 5), _refreshHostStatus);
    } else {
      unawaited(_run(() => _hostOperation('status')));
    }
  }

  Future<void> _loadHost() async {
    await _hostOperation('status');
    if (mounted) _hostName.text = _host?['name'] as String? ?? _hostName.text;
  }

  Future<void> _enableHost(RelaySettings session, String name) async {
    if (!identical(_session, session)) {
      throw const RelayException('connection_changed');
    }
    await _hostOperation('enable/from-session',
        body: {'name': name}, session: session);
    if (!mounted || !identical(_session, session)) return;
    _retry = _refresh;
    await _refresh();
  }

  Future<void> _loadDevices() async {
    final service = _host!['service_id'] as String;
    final value = await localRelayAccess()!.relayDevices(service);
    if (mounted && _host?['service_id'] == service) {
      setState(() => _devices = value);
    }
  }

  Future<void> _manage(String action, {String? client, String? policy}) async {
    final service = _host!['service_id'] as String;
    final labels = context.l10n;
    final name = _host!['name'] as String? ?? service;
    final target = client == null
        ? null
        : (_devices?['clients'] as List?)
            ?.whereType<Map>()
            .where((device) => device['id'] == client)
            .firstOrNull;
    final title = switch (action) {
      'approve' => labels.deviceAccessRelayAllow(
          target?['name'] as String? ?? client!, name),
      'policy' =>
        policy == 'auto' ? labels.relayPolicyAuto : labels.relayPolicyApproval,
      'kick' => labels.relayKick,
      'ban' => labels.relayBan,
      'unban' => labels.relayUnban,
      _ => labels.relayRevoke,
    };
    final yes = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
                title: Text(title),
                content: Text(
                    'Relay · $name\n$service${client == null ? '' : '\n${target?['name'] ?? ''} · $client'}'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(dialog),
                      child: Text(labels.cancel)),
                  FilledButton(
                      onPressed: () => Navigator.pop(dialog, true),
                      child: Text(labels.confirm))
                ]));
    if (!mounted || yes != true || _host?['service_id'] != service) return;
    _retry = _loadDevices;
    await localRelayAccess()!
        .manageRelayDevice(service, action, (policy ?? client)!);
    await _loadDevices();
  }

  String _accessLabel(String value) {
    final l10n = context.l10n;
    return switch (value) {
      'allowed' || 'approved' => l10n.relayAccessAllowed,
      'pending' => l10n.relayAccessPending,
      'expired' => l10n.directRequestExpired,
      'withdrawn' => l10n.directRequestWithdrawn,
      'rejected' => l10n.directRequestRejected,
      'revoked' => l10n.relayAccessRevoked,
      'banned' => l10n.relayAccessBanned,
      'login_required' => l10n.relayAccessLoginRequired,
      'approval_required' => l10n.relayAccessApprovalRequired,
      _ => l10n.relayCheckConnection
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final session = _session;
    final login = _login;
    final host = _host;
    final hostEnabled = host?['enabled'] == true;
    final theme = Theme.of(context);
    final services = _listedSession?.origin == session.origin &&
            _listedSession?.token == session.token
        ? _services?.where((service) =>
            host?['relay'] != session.origin ||
            service.id != host?['service_id'])
        : null;

    return Column(
      key: const Key('relay-settings'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!session.signedIn &&
            login == null &&
            (!widget.connectionPicker || (!_busy && _error == null))) ...[
          Align(
            alignment: widget.connectionPicker
                ? AlignmentDirectional.centerEnd
                : AlignmentDirectional.centerStart,
            child: FilledButton(
              onPressed: _busy ? null : () => _run(_startLogin),
              child: Text(widget.connectionPicker
                  ? l10n.accountSignIn
                  : l10n.relayLogin),
            ),
          ),
          if (!widget.connectionPicker)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(l10n.relayConnectionOptions),
              children: [
                TextField(
                  key: const Key('relay-origin'),
                  controller: _origin,
                  enabled: !_busy,
                  decoration: InputDecoration(labelText: l10n.relayUrl),
                ),
                TextField(
                  controller: _name,
                  maxLength: 100,
                  enabled: !_busy,
                  decoration: InputDecoration(labelText: l10n.relayDeviceName),
                ),
              ],
            ),
        ],
        if (!session.signedIn && login != null)
          _pairingInstructions(context, login),
        if (session.signedIn) ...[
          if (!widget.connectionPicker)
            Text(l10n.relayConnectComputer, style: theme.textTheme.titleLarge),
          if (services == null && _busy)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.compact),
              child: Text(l10n.relayLoadingComputers),
            ),
          if (services?.isEmpty == true)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.compact),
              child: Text(l10n.relayNoServices),
            ),
          for (final service in services ?? <RelayService>[])
            ListTile(
              contentPadding: EdgeInsets.zero,
              selected: session.enabled && session.serviceId == service.id,
              title: Text(service.name),
              subtitle: Text(
                  '${service.online ? l10n.relayOnline : l10n.relayOffline} · ${_accessLabel(service.access)}'),
              trailing: const {'allowed', 'approved'}.contains(service.access)
                  ? TextButton(
                      onPressed: !service.online ||
                              _busy ||
                              (session.enabled &&
                                  session.serviceId == service.id)
                          ? null
                          : () => _run(() async {
                                await _save(
                                  session.copyWith(
                                      serviceId: service.id,
                                      serviceName: service.name,
                                      enabled: true),
                                  previous: session,
                                );
                                if (mounted) widget.onComputerSelected?.call();
                              }),
                      child: Text(l10n.relayConnect),
                    )
                  : const {
                      'approval_required',
                      'revoked',
                      'expired',
                      'withdrawn',
                      'rejected'
                    }.contains(service.access)
                      ? TextButton(
                          onPressed: _busy
                              ? null
                              : () => _run(() async {
                                    _retry = _refresh;
                                    await _api.requestAccess(
                                        session, service.id);
                                    await _refresh();
                                  }),
                          child: Text(l10n.relayRequestAccess),
                        )
                      : null,
            ),
          Wrap(spacing: 8, children: [
            TextButton(
              onPressed: _busy ? null : () => _run(_refresh),
              child: Text(l10n.relayRefresh),
            ),
            if (session.enabled)
              TextButton(
                onPressed: _busy
                    ? null
                    : () => _run(() async {
                          await _save(session.copyWith(enabled: false),
                              previous: session);
                          if (mounted && widget.connectionPicker) {
                            widget.onComputerSelected?.call();
                          }
                        }),
                child: Text(l10n.relayUseDirect),
              ),
            if (!widget.connectionPicker)
              TextButton(
                onPressed: _busy
                    ? null
                    : () => _run(() async {
                          if (!identical(_session, session)) {
                            throw const RelayException('connection_changed');
                          }
                          await _api.logout(session);
                          Future<void> commitLogout() async {
                            if (!await appSettingsController
                                .forgetRelaySession(session)) {
                              throw const RelayException('connection_changed');
                            }
                            if (mounted) {
                              setState(() => _services = null);
                              widget.onConnectionChanged();
                            }
                          }

                          _retry = commitLogout;
                          await commitLogout();
                        }),
                child: Text(l10n.relayLogout),
              ),
          ]),
        ],
        if (!widget.connectionPicker &&
            host != null &&
            (session.signedIn || hostEnabled)) ...[
          const Divider(),
          Text(l10n.relayHost, style: theme.textTheme.titleLarge),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.compact),
            child: Text(hostEnabled
                ? '${host['name']} · ${(host['connection'] as Map?)?['state'] == 'online' ? l10n.relayOnline : l10n.relayConnecting}'
                : l10n.relayDisabled),
          ),
          if (!hostEnabled && host['service_id'] == null)
            TextField(
              controller: _hostName,
              maxLength: 100,
              enabled: !_busy,
              decoration: InputDecoration(labelText: l10n.relayServiceName),
            ),
          Wrap(spacing: 8, children: [
            if (hostEnabled)
              TextButton(
                onPressed:
                    _busy ? null : () => _run(() => _hostOperation('disable')),
                child: Text(l10n.relayDisable),
              )
            else if (session.signedIn)
              FilledButton.tonal(
                onPressed: _busy
                    ? null
                    : () {
                        final name = _hostName.text;
                        unawaited(_run(() => _enableHost(session, name)));
                      },
                child: Text(l10n.relayEnable),
              ),
            if (host['service_id'] != null && localRelayAccess() != null)
              TextButton(
                onPressed: _busy ? null : () => _run(_loadDevices),
                child: Text(l10n.relayDevices),
              ),
          ]),
          if (_devices != null) ...[
            DropdownButtonFormField<String>(
                initialValue: _devices!['policy'] as String,
                decoration: InputDecoration(labelText: l10n.relayPolicy),
                items: [
                  DropdownMenuItem(
                      value: 'auto', child: Text(l10n.relayPolicyAuto)),
                  DropdownMenuItem(
                      value: 'approval', child: Text(l10n.relayPolicyApproval))
                ],
                onChanged: _busy
                    ? null
                    : (value) {
                        if (value != null) {
                          unawaited(
                              _run(() => _manage('policy', policy: value)));
                        }
                      }),
            for (final device in _devices!['clients'] as List<dynamic>)
              ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(device['name'] as String),
                  subtitle: Text(_accessLabel(
                      device['banned'] == 1 || device['service_banned'] == 1
                          ? 'banned'
                          : device['grant_state'] as String? ??
                              (_devices!['policy'] == 'auto'
                                  ? 'allowed'
                                  : 'approval_required'))),
                  trailing: PopupMenuButton<String>(
                      enabled: !_busy && device['banned'] != 1,
                      onSelected: (action) => _run(() =>
                          _manage(action, client: device['id'] as String)),
                      itemBuilder: (_) => [
                            PopupMenuItem(
                                value: 'approve',
                                child: Text(l10n.relayApprove)),
                            PopupMenuItem(
                                value: 'revoke', child: Text(l10n.relayRevoke)),
                            PopupMenuItem(
                                value: 'kick', child: Text(l10n.relayKick)),
                            PopupMenuItem(
                                value: device['service_banned'] == 1
                                    ? 'unban'
                                    : 'ban',
                                child: Text(device['service_banned'] == 1
                                    ? l10n.relayUnban
                                    : l10n.relayBan))
                          ])),
          ],
        ],
        if (_busy) const LinearProgressIndicator(),
        if (_error != null)
          Column(children: [
            Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
            TextButton(
              onPressed: _busy || _retry == null ? null : () => _run(_retry!),
              child: Text(l10n.retry),
            ),
          ]),
      ],
    );
  }
}
