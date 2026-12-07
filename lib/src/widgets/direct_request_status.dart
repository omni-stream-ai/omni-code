import 'dart:async';

import 'package:flutter/material.dart';

import '../bridge_client.dart';
import '../l10n/app_locale.dart';
import '../models.dart';

class DirectRequestStatus extends StatefulWidget {
  const DirectRequestStatus(
      {super.key,
      required this.client,
      required this.requestId,
      this.onReapply,
      this.onApproved});

  final BridgeClient client;
  final String requestId;
  final VoidCallback? onReapply;
  final Future<void> Function(ClientAuthRequest record, String origin)?
      onApproved;

  @override
  State<DirectRequestStatus> createState() => _DirectRequestStatusState();
}

class _DirectRequestStatusState extends State<DirectRequestStatus> {
  ClientAuthRequest? _record;
  Timer? _timer;
  bool _loading = false;
  bool _uncertain = false;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load({bool withdraw = false}) async {
    if (_loading) return;
    _timer?.cancel();
    setState(() => _loading = true);
    final origin = widget.client.baseUrl;
    final revision = widget.client.connectionRevision;
    try {
      final record = withdraw
          ? await widget.client.withdrawClientAuthRequest(widget.requestId)
          : await widget.client.checkClientAuthStatus(widget.requestId);
      if (!mounted) return;
      if (record.requestId != widget.requestId) throw const FormatException();
      if (origin != widget.client.baseUrl ||
          revision != widget.client.connectionRevision)
        throw StateError('Connection changed');
      if (record.status == 'approved' && widget.onApproved != null) {
        if (!record.isApproved)
          throw const FormatException('Missing direct access credential');
        await widget.onApproved!(record, origin);
        if (!mounted) return;
      }
      setState(() {
        _record = record;
        _uncertain = false;
      });
      if (record.isPending) {
        _timer = Timer(const Duration(seconds: 5), () => _load());
      }
    } catch (_) {
      if (mounted) {
        setState(() => _uncertain = true);
        _timer = Timer(const Duration(seconds: 5), () => _load());
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final labels = context.l10n;
    final deadline = _record?.expiresAt?.toLocal();
    final status = _uncertain
        ? labels.directRequestUnknown
        : switch (_record?.status) {
            'pending' => labels.directRequestPending,
            'approved' => labels.directRequestApproved,
            'expired' => labels.directRequestExpired,
            'withdrawn' => labels.directRequestWithdrawn,
            'rejected' => labels.directRequestRejected,
            'disabled' => labels.deviceAccessDisabled,
            _ => _loading ? labels.refreshing : labels.directRequestUnknown,
          };
    final dates = MaterialLocalizations.of(context);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(labels.directRequestTitle,
          style: Theme.of(context).textTheme.titleSmall),
      Text(status),
      if (deadline != null && _record!.isPending)
        Text(
            '${labels.directRequestDeadline} · ${dates.formatShortDate(deadline)} ${dates.formatTimeOfDay(TimeOfDay.fromDateTime(deadline))}'),
      Wrap(children: [
        if (!_uncertain &&
            const {'rejected', 'withdrawn', 'expired'}
                .contains(_record?.status))
          TextButton(
              onPressed: _loading ? null : widget.onReapply,
              child: Text(labels.directReapply)),
        if (_record?.isPending == true && !_uncertain)
          TextButton(
              onPressed: _loading ? null : () => _load(withdraw: true),
              child: Text(labels.directRequestWithdraw)),
        TextButton(
            onPressed: _loading ? null : () => _load(),
            child: Text(labels.refresh)),
      ]),
    ]);
  }
}
