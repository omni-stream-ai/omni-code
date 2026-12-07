import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../widgets/app_page_header.dart';
import '../l10n/app_locale.dart';
import '../models.dart' show ClientAuthRequest;
import '../responsive/app_responsive_layout.dart';
import '../services/local_bridge_setup.dart';
import '../settings/app_settings.dart';
import 'direct_connection_code_screen.dart';
import '../widgets/workspace_page_navigation.dart';

const _accessReadTimeout = Duration(seconds: 12);
const _lightAccessAccent = Color(0xFF226249);

Color _accessRule(BuildContext context) =>
    Theme.of(context).brightness == Brightness.light
        ? const Color(0xFFDEE5E0)
        : Theme.of(context).colorScheme.outlineVariant;

ButtonStyle? _approvalStyle(BuildContext context) =>
    Theme.of(context).brightness == Brightness.light
        ? FilledButton.styleFrom(
            backgroundColor: _lightAccessAccent, foregroundColor: Colors.white)
        : null;

String directRequestReference(String requestId) =>
    sha256.convert(utf8.encode('direct-request:$requestId')).toString();

class DeviceAccessScreen extends StatefulWidget {
  const DeviceAccessScreen(
      {super.key, required this.access, this.initialDirectReference});
  final String? initialDirectReference;
  final LocalDeviceAccess access;

  @override
  State<DeviceAccessScreen> createState() => _DeviceAccessScreenState();
}

class _DeviceAccessScreenState extends State<DeviceAccessScreen>
    with WidgetsBindingObserver {
  Timer? _queueTimer;
  Future<void>? _activeRefresh;
  List<Map<String, dynamic>>? _items;
  List<Map<String, dynamic>> _relayRows = [];
  bool _relayUnavailable = false;
  String? _selectedId;
  String? _decisionResult;
  ({String requestId, String device})? _directDecisionCheck;
  String? _grantResult;
  List<Map<String, dynamic>>? _bulkCheck;
  ({Map<String, dynamic> row, DirectGrantAction action})? _grantCheck;
  bool _pending = true;
  bool _busy = false;
  bool _uncertain = false;
  bool _handledReference = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _queueTimer =
        Timer.periodic(const Duration(seconds: 15), (_) => _refreshIfVisible());
    _refresh();
  }

  void _refreshIfVisible() {
    if (!_busy &&
        WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed &&
        ModalRoute.of(context)?.isCurrent == true) {
      unawaited(_refresh());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshIfVisible();
  }

  @override
  void dispose() {
    _queueTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _refresh() => _activeRefresh ??=
      _refreshSources().whenComplete(() => _activeRefresh = null);

  Future<void> _refreshSources() async {
    setState(() => _busy = true);
    final access = widget.access;
    await Future.wait([
      _readDirectQueue(),
      if (access is LocalRelayAccess)
        _readRelayQueue(access as LocalRelayAccess),
    ]);
    if (mounted) {
      setState(() {
        _busy = false;
        _reconcileDirectDecision();
        _reconcileGrant();
        _reconcileBulk();
      });
    }
  }

  Future<void> _readDirectQueue() async {
    try {
      final items =
          await widget.access.listDevices().timeout(_accessReadTimeout);
      if (mounted) {
        setState(() {
          _items = items;
          _uncertain = false;
        });
        _openReferencedRequest();
      }
    } catch (_) {
      if (mounted) setState(() => _uncertain = true);
    }
  }

  Future<void> _readRelayQueue(LocalRelayAccess access) async {
    try {
      final rows = await relayAccessRows(access).timeout(_accessReadTimeout);
      if (mounted) {
        setState(() {
          _relayRows = rows;
          _relayUnavailable = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _relayUnavailable = true);
    }
  }

  void _openReferencedRequest() {
    final reference = widget.initialDirectReference;
    if (_handledReference ||
        reference == null ||
        _uncertain ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    _handledReference = true;
    final row = _items
        ?.where((item) =>
            item['request_id'] is String &&
            directRequestReference(item['request_id'] as String) == reference)
        .firstOrNull;
    if (row == null) {
      setState(() => _decisionResult = context.l10n.deviceAccessRequestMissing);
    } else if (AppResponsiveLayout.isDesktopWidth(MediaQuery.sizeOf(context).width)) {
      setState(() => _selectedId = row['request_id'] as String);
    } else {
      unawaited(_review(row));
    }
  }

  bool _sourceUnavailable(Map<String, dynamic> row) =>
      row['service_id'] != null ? _relayUnavailable : _uncertain;

  Future<void> _review(Map<String, dynamic> row) async {
    final labels = context.l10n;
    Future<void> finishReview(BuildContext page, bool allow) async {
      if (allow && !await _confirmApproval(page, row)) return;
      if (page.mounted && ModalRoute.of(page)?.isCurrent == true) {
        Navigator.pop(page, allow);
      }
    }

    final allow = await Navigator.of(context).push<bool>(MaterialPageRoute(
        builder: (page) => Scaffold(
            appBar: appPageHeader(page, title: Text(labels.deviceAccessTitle)),
            body: SafeArea(
                child: ListView(padding: const EdgeInsets.all(20), children: [
              _LiveRequestDetail(
                  row: row,
                  access: widget.access,
                  onDecision: (decision) => finishReview(page, decision))
            ])))));
    if (!mounted) return;
    if (allow == null) {
      if (!_busy) await _refresh();
      return;
    }
    await _activeRefresh;
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
    await _decide(row, allow, confirmed: true);
  }

  Future<bool> _confirmApproval(
      BuildContext context, Map<String, dynamic> row) async {
    final labels = context.l10n;
    final device =
        row['device_name'] as String? ?? labels.deviceAccessUnknownDevice;
    return await showDialog<bool>(
            context: context,
            builder: (dialog) => AlertDialog(
                  scrollable: true,
                  title: Text(row['service_id'] != null
                      ? labels.deviceAccessRelayAllow(
                          device, row['service_name'] as String)
                      : labels.deviceAccessAllowPrompt(device)),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SelectableText(
                          '${labels.deviceAccessIdentifier} · ${row['client_id'] ?? labels.deviceAccessNotProvided}'),
                      const SizedBox(height: 12),
                      Text(row['service_id'] == null
                          ? labels.deviceAccessScope
                          : labels.deviceAccessRelayScope),
                    ],
                  ),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(dialog),
                        child: Text(labels.cancel)),
                    FilledButton(
                        style: _approvalStyle(dialog),
                        onPressed: () => Navigator.pop(dialog, true),
                        child: Text(labels.approve))
                  ],
                )) ==
        true;
  }

  Future<void> _decide(Map<String, dynamic> row, bool allow,
      {bool confirmed = false}) async {
    final labels = context.l10n;
    final device =
        row['device_name'] as String? ?? labels.deviceAccessUnknownDevice;
    if (allow && !confirmed && !await _confirmApproval(context, row)) return;
    if (!mounted || _busy || _sourceUnavailable(row)) return;
    setState(() {
      _busy = true;
      _decisionResult = null;
      _directDecisionCheck = row['service_id'] == null
          ? (requestId: row['request_id'] as String, device: device)
          : null;
    });
    try {
      final relay = row['service_id'] != null;
      final current = await (relay
              ? relayAccessRows(widget.access as LocalRelayAccess)
              : widget.access.listDevices())
          .timeout(_accessReadTimeout);
      if (!mounted) return;
      final latest = current.where((item) => relay
              ? item['service_id'] == row['service_id'] &&
                  item['client_id'] == row['client_id']
              : item['request_id'] == row['request_id']).firstOrNull;
      if (latest?['status'] != 'pending') {
        setState(() {
          _selectedId = null;
          if (relay) {
            final state = switch (latest?['status']) {
              'revoked' => labels.deviceAccessRemoved,
              'disabled' => labels.deviceAccessDisabled,
              'approved' => labels.directRequestApproved,
              _ => labels.directRequestUnknown,
            };
            _decisionResult = 'Relay · ${row['service_name']} · $device · $state';
          }
        });
        await _refresh();
        return;
      }
      if (relay) {
        if (!allow) throw StateError('Relay request rejection is unavailable');
        await (widget.access as LocalRelayAccess).manageRelayDevice(
            row['service_id'] as String, 'approve', row['client_id'] as String);
      } else {
        await widget.access.decide(row['request_id'] as String, allow: allow);
      }
      if (mounted) {
        setState(() => _selectedId = null);
        await _refresh();
        if (!mounted || row['service_id'] == null || _sourceUnavailable(row)) {
          return;
        }
        final confirmed = _relayRows.any((item) =>
            item['request_id'] == row['request_id'] &&
            item['status'] == 'approved');
        final target = 'Relay · ${row['service_name']}';
        setState(() => _decisionResult = !confirmed
            ? labels.directRequestUnknown
            : allow
                ? labels.deviceAccessApprovedResult(device, target)
                : labels.deviceAccessRejectedResult(device, target));
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          if (row['service_id'] != null) {
            _relayUnavailable = true;
          } else {
            _uncertain = true;
          }
        });
      }
    }
  }

  void _reconcileDirectDecision() {
    final check = _directDecisionCheck;
    if (check == null) return;
    final labels = context.l10n;
    final status = _uncertain
        ? null
        : _items
            ?.where((item) => item['request_id'] == check.requestId)
            .firstOrNull?['status'];
    _decisionResult = switch (status) {
      'approved' => labels.deviceAccessApprovedResult(
          check.device, labels.deviceAccessDirect),
      'rejected' => labels.deviceAccessRejectedResult(
          check.device, labels.deviceAccessDirect),
      'expired' => labels.directRequestExpired,
      'withdrawn' => labels.directRequestWithdrawn,
      'disabled' => labels.deviceAccessDisabled,
      _ => labels.directRequestUnknown,
    };
    if (const {'approved', 'rejected', 'expired', 'withdrawn', 'disabled'}
        .contains(status)) {
      _directDecisionCheck = null;
    }
  }

  bool _isLocalGrant(Map<String, dynamic> row) {
    final settings = appSettingsController.settings;
    return row['service_id'] == null && settings.clientId.isNotEmpty && row['client_id'] == settings.clientId;
  }

  bool _canRemove(Map<String, dynamic> row) => !_isLocalGrant(row) && (row['service_id'] == null ||
      (row['service_banned'] != true && row['globally_banned'] != true && row['has_grant'] == true));

  Future<void> _removeGrant(Map<String, dynamic> row) => row['service_id'] == null
      ? widget.access.changeGrant(row['request_id'] as String, DirectGrantAction.remove)
      : (widget.access as LocalRelayAccess).manageRelayDevice(row['service_id'] as String, 'revoke', row['client_id'] as String);

  Future<void> _removeAll(List<Map<String, dynamic>> targets) async {
    final labels = context.l10n;
    final confirmed = await showDialog<bool>(context: context, builder: (dialog) => AlertDialog(
      title: Text(labels.deviceAccessRevokeAll),
      content: Text(labels.deviceAccessBulkWarning(targets.length)),
      actions: [TextButton(onPressed: () => Navigator.pop(dialog), child: Text(labels.cancel)),
        FilledButton(style: FilledButton.styleFrom(backgroundColor: Theme.of(dialog).colorScheme.error),
          onPressed: () => Navigator.pop(dialog, true), child: Text(labels.confirm))],
    ));
    if (!mounted || confirmed != true || _busy || _uncertain || _relayUnavailable) return;
    setState(() { _busy = true; _grantCheck = null; _bulkCheck = targets; _grantResult = null; });
    for (final row in targets) {
      if (!_canRemove(row)) continue;
      try {
        await _removeGrant(row).timeout(_accessReadTimeout);
      } catch (_) {
        continue;
      }
    }
    if (mounted) await _refresh();
  }

  void _reconcileBulk() {
    final targets = _bulkCheck;
    if (targets == null) return;
    final confirmed = targets.where((row) {
      if (_sourceUnavailable(row)) return false;
      if (row['service_id'] == null) return _items!.every((item) => item['request_id'] != row['request_id']);
      return _relayRows.any((item) => item['request_id'] == row['request_id'] && item['status'] == 'revoked');
    }).length;
    _grantResult = context.l10n.deviceAccessBulkResult(confirmed, targets.length - confirmed);
    if (confirmed == targets.length) _bulkCheck = null;
  }

  Future<void> _changeGrant(
      Map<String, dynamic> row, DirectGrantAction action, String title) async {
    final labels = context.l10n;
    final service = row['service_id'] as String?;
    final device =
        row['device_name'] as String? ?? labels.deviceAccessUnknownDevice;
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
                scrollable: true,
                title: Text(title),
                content: Text(
                    '${service == null ? labels.deviceAccessGrantTarget(device) : "$device · Relay · ${row['service_name']}"}\n${row['client_id']}${action == DirectGrantAction.remove && service == null ? '\n\n${labels.deviceAccessRemoveHint}' : ''}'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(dialog),
                      child: Text(labels.cancel)),
                  FilledButton(
                      onPressed: () => Navigator.pop(dialog, true),
                      child: Text(labels.confirm))
                ]));
    if (!mounted || confirmed != true) return;
    setState(() {
      _busy = true;
      _grantResult = null;
      _grantCheck = (row: row, action: action);
      _bulkCheck = null;
    });
    try {
      if (action == DirectGrantAction.remove) {
        await _removeGrant(row);
      } else if (service == null) {
        await widget.access.changeGrant(row['request_id'] as String, action);
      } else {
        throw UnsupportedError('Relay grant suspension is unavailable');
      }
      if (!mounted) return;
      await _refresh();
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          if (service == null) {
            _uncertain = true;
          } else {
            _relayUnavailable = true;
          }
        });
      }
    }
  }

  void _reconcileGrant() {
    final check = _grantCheck;
    if (check == null || _sourceUnavailable(check.row)) return;
    final (:row, :action) = check;
    final labels = context.l10n;
    final service = row['service_id'];
    final device =
        row['device_name'] as String? ?? labels.deviceAccessUnknownDevice;
    final records = service == null ? _items! : _relayRows;
    final current = records
        .where((item) => item['request_id'] == row['request_id'])
        .firstOrNull;
    final observed = switch (action) {
      DirectGrantAction.enable => current?['status'] == 'approved',
      DirectGrantAction.disable => current?['status'] == 'disabled',
      DirectGrantAction.remove =>
        service == null ? current == null : current?['status'] == 'revoked',
    };
    final target = service == null
        ? labels.deviceAccessGrantTarget(device)
        : "$device · Relay · ${row['service_name']}";
    final state = switch (action) {
      DirectGrantAction.enable => labels.deviceAccessEnabled,
      DirectGrantAction.disable => labels.deviceAccessDisabled,
      DirectGrantAction.remove => labels.deviceAccessRemoved,
    };
    _grantResult =
        '$target · ${observed ? state : labels.directRequestUnknown}';
    if (observed) _grantCheck = null;
  }

  @override
  Widget build(BuildContext context) {
    final labels = context.l10n;
    final theme = Theme.of(context);
    final selectionInk = theme.brightness == Brightness.light
        ? _lightAccessAccent
        : theme.colorScheme.primary;
    final devices = [...?_items, ..._relayRows];
    final pendingCount = devices.where((row) => row['status'] == 'pending').length;
    final rows = devices.where((row) => _pending
        ? row['status'] == 'pending'
        : const {'approved', 'disabled'}.contains(row['status']));
    final actions = {
      DirectGrantAction.enable: labels.deviceAccessEnable,
      DirectGrantAction.disable: labels.deviceAccessDisable,
      DirectGrantAction.remove: labels.deviceAccessRemove
    };
    String actionLabel(Map<String, dynamic> row, DirectGrantAction action) =>
        row['service_id'] == null ? actions[action]! : labels.relayRevoke;
    final wide = AppResponsiveLayout.isDesktopWidth(MediaQuery.sizeOf(context).width);
    final selected = [...?_items, ..._relayRows]
        .where((row) =>
            row['request_id'] == _selectedId &&
            (row['service_id'] == null || row['status'] == 'pending'))
        .firstOrNull;
    bool isSelected(Map<String, dynamic> row) =>
        wide && _pending && _selectedId == row['request_id'];
    final localGrants = _pending ? <Map<String, dynamic>>[] : rows.where(_isLocalGrant).toList();
    final groups = <Object, List<Map<String, dynamic>>>{};
    for (final row in rows) {
      if (!_pending && _isLocalGrant(row)) continue;
      final client = row['client_id'];
      final identity = !_pending && client is String && client.isNotEmpty
          ? (row['service_id'] == null ? 'direct' : 'relay', client)
          : Object();
      (groups[identity] ??= []).add(row);
    }
    final queue = Column(children: [
      for (final group in groups.values) ...[
        if (group.length > 1)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: _DeviceArt(kind: group.first['device_kind'], size: 32),
            title: Text(group.first['device_name'] as String? ??
                labels.deviceAccessUnknownDevice),
            subtitle: Text('${labels.deviceAccessIdentifier} · ${group.first['client_id']}'),
          ),
        for (final row in group) ...[
        ListTile(
            dense: true,
            selected: isSelected(row),
            selectedColor: selectionInk,
            contentPadding: EdgeInsets.zero,
            leading: group.length > 1 ? const SizedBox(width: 32) : Container(
                padding: const EdgeInsetsDirectional.only(start: 6),
                decoration: BoxDecoration(
                    border: BorderDirectional(
                        start: BorderSide(
                            width: 3,
                            color: isSelected(row)
                                ? selectionInk
                                : Colors.transparent))),
                child: _DeviceArt(kind: row['device_kind'], size: 32)),
            title: group.length > 1
                ? Text(row['service_id'] == null ? labels.deviceAccessDirect : 'Relay · ${row['service_name']}')
                : Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                children: [
                  Tooltip(
                      message: row['device_name'] as String? ??
                          labels.deviceAccessUnknownDevice,
                      excludeFromSemantics: true,
                      child: Text(
                          row['device_name'] as String? ??
                              labels.deviceAccessUnknownDevice,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis)),
                  if (_pending && row['service_id'] == null)
                    if (ClientAuthRequest.fromJson(row).expiresAt
                        case final DateTime deadline)
                      Text(
                          labels.deviceAccessQueueDeadline(
                              MaterialLocalizations.of(context).formatTimeOfDay(
                                  TimeOfDay.fromDateTime(deadline.toLocal()),
                                  alwaysUse24HourFormat:
                                      MediaQuery.alwaysUse24HourFormatOf(
                                          context))),
                          style: Theme.of(context).textTheme.labelSmall),
                ]),
            subtitle: group.length > 1
                ? Text(row['status'] == 'disabled' ? labels.deviceAccessDisabled : labels.deviceAccessEnabled)
                : Text(
                '${row['service_id'] != null ? 'Relay · ${row['service_name']}' : labels.deviceAccessDirect} · ${row['client_id']}${_pending ? '' : ' · ${row['status'] == 'disabled' ? labels.deviceAccessDisabled : labels.deviceAccessEnabled}'}'),
            trailing: _pending ||
                    (row['service_id'] != null &&
                        (row['service_banned'] == true ||
                            row['globally_banned'] == true ||
                            row['has_grant'] != true))
                ? null
                : PopupMenuButton<DirectGrantAction>(
                    enabled: !_busy && !_sourceUnavailable(row),
                    onSelected: (action) =>
                        _changeGrant(row, action, actionLabel(row, action)),
                    itemBuilder: (_) => [
                          for (final action in [
                            if (row['service_id'] == null)
                              row['status'] == 'disabled'
                                  ? DirectGrantAction.enable
                                  : DirectGrantAction.disable,
                            if (row['service_banned'] != true)
                              DirectGrantAction.remove
                          ])
                            PopupMenuItem(
                                value: action,
                                child: Text(actionLabel(row, action)))
                        ]),
            onTap: _pending && !_busy && !_sourceUnavailable(row)
                ? () => wide
                    ? setState(() => _selectedId = row['request_id'] as String)
                    : _review(row)
                : null),
        Divider(height: 1, color: _accessRule(context)),
        ],
      ],
    ]);
    void showConnectionCode() =>
        Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => DirectConnectionCodeScreen(access: widget.access)));
    return WorkspacePageNavigation(
        child: Scaffold(
            appBar: wide ? null : appPageHeader(context, title: Text(labels.deviceAccessTitle), showDrawer: true, actions: [
                IconButton(
                    icon: const Icon(Icons.qr_code),
                    tooltip: labels.directConnectionCode,
                    onPressed: showConnectionCode)
            ]),
            body: SafeArea(
                child: Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1020),
                        child: ListView(
                            padding: const EdgeInsets.all(20),
                            children: [
                              if (wide) ...[
                                Row(children: [
                                  if (Navigator.canPop(context))
                                    Tooltip(message: MaterialLocalizations.of(context).backButtonTooltip,
                                      child: InkWell(onTap: () => Navigator.of(context).maybePop(),
                                        child: Padding(padding: const EdgeInsets.symmetric(vertical: 6),
                                          child: Text(labels.settingsTitle, style: theme.textTheme.bodySmall))))
                                  else Text(labels.settingsTitle, style: theme.textTheme.bodySmall),
                                  Text(' / ${labels.deviceAccessTitle}',
                                      style: theme.textTheme.bodySmall),
                                ]),
                                const SizedBox(height: 8),
                                Row(children: [
                                  Expanded(child: Text(labels.deviceAccessTitle,
                                      style: theme.textTheme.titleLarge?.copyWith(fontSize: 24, fontWeight: FontWeight.w700))),
                                  IconButton(tooltip: labels.refresh, onPressed: _busy ? null : _refresh,
                                      style: IconButton.styleFrom(backgroundColor: Colors.transparent, side: BorderSide.none),
                                      icon: const Icon(Icons.refresh, size: 18)),
                                  const SizedBox(width: 8),
                                  OutlinedButton(style: OutlinedButton.styleFrom(backgroundColor: theme.colorScheme.surface,
                                      side: BorderSide(color: _accessRule(context)), minimumSize: const Size(132, 42)), onPressed: showConnectionCode,
                                      child: Text(labels.directConnectionCode)),
                                ]),
                              ],
                              SizedBox(height: wide ? 2 : 12),
                              Row(children: [
                                Expanded(
                                    child: DefaultTabController(
                                        length: 2,
                                        initialIndex: _pending ? 1 : 0,
                                        child: TabBar(
                                            dividerColor: wide ? Colors.transparent : _accessRule(context),
                                            labelColor: selectionInk,
                                            indicatorColor: selectionInk,
                                            isScrollable: true,
                                            tabAlignment: TabAlignment.start,
                                            indicatorSize:
                                                TabBarIndicatorSize.label,
                                            tabs: [
                                              Tab(
                                                  text: labels
                                                      .deviceAccessRecords),
                                              Tab(
                                                  text: !_busy &&
                                                          !_uncertain &&
                                                          !_relayUnavailable &&
                                                          _items != null && pendingCount > 0
                                                      ? '${labels.deviceAccessPending} ($pendingCount)'
                                                      : labels
                                                          .deviceAccessPending)
                                            ],
                                            onTap: (index) {
                                              if (_pending == (index == 1))
                                                return;
                                              setState(() {
                                                _pending = index == 1;
                                                _selectedId = null;
                                                _decisionResult = null;
                                                _grantResult = null;
                                                _grantCheck = null;
                                              });
                                            }))),
                                if (!wide) IconButton(
                                    tooltip: labels.refresh,
                                    onPressed: _busy ? null : _refresh,
                                    icon: const Icon(Icons.refresh))
                              ]),
                              if (wide) Divider(height: 1, thickness: 1, color: _accessRule(context)),
                              if (_busy) const LinearProgressIndicator(),
                              if (!_pending) ...[
                                ListTile(dense: true, contentPadding: EdgeInsets.zero,
                                  leading: const Icon(Icons.computer_outlined),
                                  title: Text(labels.deviceAccessLocalSection),
                                  subtitle: Text(labels.deviceAccessOsUser)),
                                for (final row in localGrants)
                                  ListTile(dense: true, contentPadding: EdgeInsets.zero,
                                    title: Text(labels.deviceAccessLegacyDirect),
                                    subtitle: Text('${row['client_id']}'),
                                    trailing: TextButton(onPressed: _busy || _sourceUnavailable(row) ? null : () => _changeGrant(row, DirectGrantAction.remove, labels.deviceAccessRemove), child: Text(labels.deviceAccessRemove))),
                                if (groups.isNotEmpty) Text(labels.deviceAccessOtherSection, style: theme.textTheme.titleSmall),
                              ],
                              if (!_pending && rows.any(_canRemove))
                                Align(alignment: AlignmentDirectional.centerEnd,
                                  child: TextButton(onPressed: _busy || _uncertain || _relayUnavailable ? null : () => _removeAll(rows.where(_canRemove).toList()),
                                    style: TextButton.styleFrom(foregroundColor: theme.colorScheme.error),
                                    child: Text(labels.deviceAccessRevokeAll))),
                              if (!_pending && _grantResult != null)
                                Padding(
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 8),
                                    child: Semantics(
                                        liveRegion: true,
                                        child: Text(_grantResult!))),
                              if (_pending && _decisionResult != null)
                                Padding(
                                    padding:
                                        const EdgeInsets.symmetric(vertical: 8),
                                    child: Semantics(
                                        liveRegion: true,
                                        child: Text(_decisionResult!))),
                              if (_uncertain) Text(labels.directRequestUnknown),
                              if (_relayUnavailable)
                                Text(labels.deviceAccessRelayUnavailable),
                              if (!_busy &&
                                  !_uncertain &&
                                  !_relayUnavailable &&
                                  _items != null &&
                                  rows.isEmpty)
                                Padding(
                                    padding: EdgeInsets.symmetric(vertical: wide ? 28 : 24),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(_pending ? labels.deviceAccessNoPending : labels.deviceAccessNoGrants,
                                            style: theme.textTheme.titleMedium?.copyWith(fontSize: wide ? 18 : null, fontWeight: FontWeight.w600)),
                                        if (_pending) ...[
                                          SizedBox(height: wide ? 14 : 8),
                                          Text(labels.deviceAccessNoPendingHint, style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
                                        ],
                                      ],
                                    )),
                              if (wide && selected != null && _pending)
                                Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(flex: 35, child: queue),
                                      const SizedBox(width: 24),
                                      Expanded(
                                          flex: 65,
                                          child: selected['service_id'] == null
                                              ? _LiveRequestDetail(
                                                  key: ValueKey(
                                                      selected['request_id']),
                                                  row: selected,
                                                  access: widget.access,
                                                  onTerminal: (status) =>
                                                      setState(() {
                                                    _items = _items
                                                        ?.map((item) => item[
                                                                    'request_id'] ==
                                                                selected[
                                                                    'request_id']
                                                            ? {
                                                                ...item,
                                                                'status': status
                                                              }
                                                            : item)
                                                        .toList();
                                                  }),
                                                  onDecision: _busy ||
                                                          _uncertain ||
                                                          selected['status'] !=
                                                              'pending'
                                                      ? null
                                                      : (allow) => _decide(
                                                          selected, allow),
                                                )
                                              : _LiveRequestDetail(
                                                  key: ValueKey(
                                                      selected['request_id']),
                                                  access: widget.access,
                                                  row: selected,
                                                  onDecision: _busy ||
                                                          _sourceUnavailable(
                                                              selected)
                                                      ? null
                                                      : (allow) => _decide(
                                                          selected, allow)))
                                    ])
                              else
                                queue,
                            ]))))));
  }
}

class _LiveRequestDetail extends StatefulWidget {
  const _LiveRequestDetail(
      {super.key,
      required this.row,
      required this.access,
      required this.onDecision,
      this.onTerminal});
  final Map<String, dynamic> row;
  final LocalDeviceAccess access;
  final ValueChanged<bool>? onDecision;
  final ValueChanged<String>? onTerminal;

  @override
  State<_LiveRequestDetail> createState() => _LiveRequestDetailState();
}

class _LiveRequestDetailState extends State<_LiveRequestDetail> {
  Timer? _timer;
  String? _status;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    String? status;
    try {
      final rows = await (widget.row['service_id'] == null
              ? widget.access.listDevices()
              : relayAccessRows(widget.access as LocalRelayAccess))
          .timeout(_accessReadTimeout);
      status = rows
          .where((row) => row['request_id'] == widget.row['request_id'])
          .firstOrNull?['status'] as String?;
    } catch (_) {
      status = null;
    }
    if (!mounted) return;
    setState(() => _status = status);
    if (status == 'pending' || status == null) {
      _timer = Timer(const Duration(seconds: 5), _check);
    } else {
      widget.onTerminal?.call(status);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final labels = context.l10n;
    final statusLabel = switch (_status) {
      'pending' => labels.directRequestPending,
      'expired' => labels.directRequestExpired,
      'withdrawn' => labels.directRequestWithdrawn,
      'approved' => labels.directRequestApproved,
      'rejected' => labels.directRequestRejected,
      'disabled' => labels.deviceAccessDisabled,
      'revoked' => labels.deviceAccessRemoved,
      _ => labels.directRequestUnknown,
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Semantics(
          liveRegion: true,
          child: Row(children: [
            if (_status == 'pending') ...[
              DecoratedBox(decoration: BoxDecoration(shape: BoxShape.circle,
                  color: Theme.of(context).brightness == Brightness.light
                      ? const Color(0xFF895D15) : const Color(0xFFE8C9A2)),
                  child: const SizedBox.square(dimension: 8)),
              const SizedBox(width: 6),
            ],
            Text(statusLabel, style: Theme.of(context).textTheme.labelMedium),
          ])),
      const SizedBox(height: 8),
      _RequestDetail(
          row: widget.row,
          onDecision: _status == 'pending' ? widget.onDecision : null),
    ]);
  }
}

class _RequestDetail extends StatelessWidget {
  const _RequestDetail({required this.row, required this.onDecision});
  final Map<String, dynamic> row;
  final ValueChanged<bool>? onDecision;

  @override
  Widget build(BuildContext context) {
    final labels = context.l10n;
    final dates = MaterialLocalizations.of(context);
    final created =
        DateTime.tryParse(row['created_at'] as String? ?? '')?.toLocal();
    String display(DateTime value) =>
        '${dates.formatShortDate(value)} ${dates.formatTimeOfDay(TimeOfDay.fromDateTime(value), alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context))}';
    Widget fact(String label, String value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Flexible(
                flex: 2,
                fit: FlexFit.tight,
                child: Text(label,
                    style: Theme.of(context).textTheme.labelMedium)),
            const SizedBox(width: 12),
            Expanded(
                flex: 4,
                child:
                    Text(value, style: Theme.of(context).textTheme.bodyMedium)),
          ]),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
              row['device_name'] as String? ?? labels.deviceAccessUnknownDevice,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(
              row['service_id'] != null
                  ? 'Relay · ${row['service_name']}'
                  : labels.deviceAccessDirect,
              style: Theme.of(context).textTheme.labelMedium),
          const SizedBox(height: 6),
          SelectableText(
              '${labels.deviceAccessIdentifier} · ${row['client_id'] ?? ''}',
              style: Theme.of(context).textTheme.bodySmall),
        ])),
        const SizedBox(width: 12),
        _DeviceArt(kind: row['device_kind'], size: 108)
      ]),
      Divider(height: 32, color: _accessRule(context)),
      fact(labels.deviceAccessTargetLabel,
          row['service_name'] as String? ?? labels.deviceAccessThisDevice),
      Divider(height: 1, color: _accessRule(context)),
      fact(labels.deviceAccessRequestedAt,
          created == null ? labels.deviceAccessNotProvided : display(created)),
      if (row['service_id'] == null &&
          ClientAuthRequest.fromJson(row).expiresAt != null) ...[
        Divider(height: 1, color: _accessRule(context)),
        fact(labels.directRequestDeadline,
            display(ClientAuthRequest.fromJson(row).expiresAt!.toLocal())),
      ],
      Divider(height: 24, color: _accessRule(context)),
      Text(labels.deviceAccessScopeTitle,
          style: Theme.of(context).textTheme.titleSmall),
      const SizedBox(height: 8),
      Text(row['service_id'] != null
          ? labels.deviceAccessRelayScope
          : labels.deviceAccessScope),
      Divider(height: 32, color: _accessRule(context)),
      Wrap(spacing: 12, runSpacing: 8, children: [
        FilledButton(
            style: _approvalStyle(context),
            onPressed: onDecision == null ? null : () => onDecision!(true),
            child: Text(row['service_id'] == null
                ? labels.deviceAccessAllowDirect
                : labels.deviceAccessAllowRelay)),
        if (row['service_id'] == null)
          OutlinedButton(
              style: OutlinedButton.styleFrom(backgroundColor: Colors.transparent),
              onPressed: onDecision == null ? null : () => onDecision!(false),
              child: Text(labels.deviceAccessRejectRequest))
      ]),
    ]);
  }
}

class _DeviceArt extends StatelessWidget {
  const _DeviceArt({required this.kind, required this.size});
  final Object? kind;
  final double size;

  @override
  Widget build(BuildContext context) {
    final asset = const {'phone', 'tablet', 'laptop', 'desktop'}.contains(kind)
        ? kind
        : 'unknown';
    return SvgPicture.asset('assets/device_access/$asset.svg',
        width: size, height: size, excludeFromSemantics: true);
  }
}
