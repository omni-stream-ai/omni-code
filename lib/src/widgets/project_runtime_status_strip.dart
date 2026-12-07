import 'dart:async';

import 'package:flutter/material.dart';

import '../../l10n/generated/app_localizations.dart';
import '../bridge_client.dart';
import '../l10n/app_locale.dart';
import '../project_runtime_models.dart';
import '../theme/app_colors.dart';

String projectRuntimePhaseLabel(AppLocalizations l, String? phase) =>
    switch (phase) {
      'starting' => l.projectRuntimeStarting,
      'running' => l.projectRuntimeRunning,
      'stopping' => l.projectRuntimeStopping,
      'failed' => l.projectRuntimeFailed,
      'unknown' => l.projectRuntimeUnknown,
      _ => l.projectRuntimeStopped,
    };

/// Shows the same Bridge-managed services in the workspace and project scopes.
class ProjectRuntimeStatusStrip extends StatefulWidget {
  const ProjectRuntimeStatusStrip({
    super.key,
    required this.client,
    required this.openProject,
    this.projectId,
    this.showWhenEmpty = false,
    this.padding = EdgeInsets.zero,
    this.flat = false,
  });

  final BridgeClient client;
  final Future<void> Function(String projectId) openProject;
  final String? projectId;
  final bool showWhenEmpty;
  final EdgeInsets padding;
  final bool flat;

  @override
  State<ProjectRuntimeStatusStrip> createState() =>
      _ProjectRuntimeStatusStripState();
}

class _ProjectRuntimeStatusStripState extends State<ProjectRuntimeStatusStrip>
    with WidgetsBindingObserver {
  List<ProjectRuntimeStatusGroup> _groups = const [];
  late final Timer _timer;
  late int _connectionRevision;
  int _generation = 0;
  bool _refreshing = false;
  bool _reloadPending = false;
  bool _supported = true;
  bool _stale = false;
  bool _foreground = true;
  bool _routeVisible = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    _foreground = lifecycle == null || lifecycle == AppLifecycleState.resumed;
    _listen();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (_supported && !_refreshing) unawaited(_load());
    });
  }

  void _listen() {
    _connectionRevision = widget.client.connectionRevision;
    widget.client.sessionCacheRevision.addListener(_connectionChanged);
  }

  void _connectionChanged() {
    if (_connectionRevision == widget.client.connectionRevision) return;
    _connectionRevision = widget.client.connectionRevision;
    setState(_reset);
    unawaited(_load());
  }

  void _reset() {
    _generation++;
    _groups = const [];
    _supported = true;
    _refreshing = false;
    _reloadPending = false;
    _stale = false;
  }

  @override
  void didUpdateWidget(covariant ProjectRuntimeStatusStrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.client != widget.client) {
      oldWidget.client.sessionCacheRevision.removeListener(_connectionChanged);
      _listen();
    } else if (oldWidget.projectId == widget.projectId) {
      return;
    }
    _reset();
    unawaited(_load());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = ModalRoute.isCurrentOf(context) != false;
    if (visible == _routeVisible) return;
    _routeVisible = visible;
    if (visible) unawaited(_load());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (_foreground) unawaited(_load());
  }

  Future<void> _load() async {
    if (!_foreground || !_routeVisible) return;
    if (_refreshing) {
      _reloadPending = true;
      return;
    }
    final generation = _generation;
    _refreshing = true;
    try {
      final groups = await widget.client
          .listProjectRuntimeStatus(projectId: widget.projectId);
      if (!mounted || generation != _generation) return;
      setState(() {
        _groups = groups ?? const [];
        _supported = groups != null;
        _stale = false;
      });
    } on ClientUnauthorizedException {
      if (mounted && generation == _generation) {
        setState(() {
          _groups = const [];
          _stale = true;
        });
      }
    } catch (_) {
      if (mounted && generation == _generation) setState(() => _stale = true);
    } finally {
      if (mounted && generation == _generation) {
        _refreshing = false;
        if (_reloadPending) {
          _reloadPending = false;
          unawaited(_load());
        }
      }
    }
  }

  Future<void> _open() async {
    final generation = _generation;
    final projectId = widget.projectId ?? await _chooseProject();
    if (projectId == null || !mounted || generation != _generation) return;
    await widget.openProject(projectId);
    if (mounted) unawaited(_load());
  }

  Future<String?> _chooseProject() => showDialog<String>(
        context: context,
        builder: (context) {
          final l = context.l10n;
          return AlertDialog(
            title: Text(l.projectRuntimeTitle),
            content: SizedBox(
              width: 440,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_stale) Text(l.projectRuntimeStatusStale),
                    for (final group in _groups)
                      for (final runtime in group.runtimes)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.terminal),
                          title: Text(_serviceName(group, runtime)),
                          subtitle: Text(
                            '${group.projectName} · '
                            '${projectRuntimePhaseLabel(l, runtime.phase)} · '
                            '${runtime.location == 'docker' ? l.projectRuntimeDocker : l.projectRuntimeHost}',
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () =>
                              Navigator.of(context).pop(group.projectId),
                        ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(l.close),
              ),
            ],
          );
        },
      );

  String _serviceName(
          ProjectRuntimeStatusGroup group, ProjectRuntimeStatus runtime) =>
      runtime.name == '.' ? group.projectName : runtime.name;

  @override
  Widget build(BuildContext context) {
    final firstGroup = _groups.firstOrNull;
    final first = firstGroup?.runtimes.firstOrNull;
    if (first == null && !widget.showWhenEmpty) return const SizedBox.shrink();

    final l = context.l10n;
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final accent = AppColors.assistantActionFor(brightness);
    final muted = AppColors.mutedSoftFor(brightness);
    final count =
        _groups.fold(0, (total, group) => total + group.runtimes.length);
    final service = first == null
        ? null
        : [
            if (widget.projectId == null && first.name != '.')
              firstGroup!.projectName,
            _serviceName(firstGroup!, first),
          ].join(' · ');
    final status = _stale
        ? l.projectRuntimeStatusStale
        : first == null
            ? l.projectRuntimeDetectOrStart
            : projectRuntimePhaseLabel(l, first.phase);
    final statusColor = switch ((_stale, first?.phase)) {
      (false, 'failed') => theme.colorScheme.error,
      (false, 'running' || null) => accent,
      _ => muted,
    };
    return Padding(
      padding: widget.padding,
      child: Material(
        color:
            widget.flat ? Colors.transparent : AppColors.boardFor(brightness),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: widget.flat
              ? BorderSide.none
              : BorderSide(color: AppColors.outlineFor(brightness)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const Key('project-runtime-status-strip'),
          onTap: _open,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: widget.flat ? 52 : 44),
            child: Padding(
              padding: EdgeInsets.symmetric(
                  horizontal: widget.flat ? 0 : 12, vertical: 6),
              child: Row(
                children: [
                  if (!widget.flat) ...[
                    Icon(Icons.terminal, color: accent, size: 17),
                    const SizedBox(width: 8),
                  ],
                  if (widget.flat)
                    Expanded(
                      flex: 3,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(l.projectRuntimeTitle,
                              style: theme.textTheme.bodyLarge),
                          if (service != null)
                            Text(service, style: theme.textTheme.bodySmall),
                        ],
                      ),
                    )
                  else
                    Flexible(
                      flex: 4,
                      child: Text(l.projectRuntimeTitle,
                          style: theme.textTheme.labelLarge),
                    ),
                  if (count > (widget.flat ? 1 : 0)) ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppColors.panelAltFor(brightness),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text('$count', style: theme.textTheme.labelSmall),
                    ),
                  ],
                  if (!widget.flat) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 6,
                      child: service == null
                          ? const SizedBox.shrink()
                          : Text(
                              service,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall
                                  ?.copyWith(color: muted),
                            ),
                    ),
                  ],
                  const SizedBox(width: 8),
                  Flexible(
                    flex: widget.flat ? 2 : 4,
                    fit: widget.flat ? FlexFit.tight : FlexFit.loose,
                    child: Text(
                      status,
                      textAlign: TextAlign.end,
                      style: theme.textTheme.labelMedium
                          ?.copyWith(color: statusColor),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(Icons.chevron_right, color: accent, size: 17),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _timer.cancel();
    widget.client.sessionCacheRevision.removeListener(_connectionChanged);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
}
