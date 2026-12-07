import 'package:flutter/material.dart';

import '../acceptance_models.dart';
import '../bridge_client.dart';
import '../l10n/app_locale.dart';
import 'acceptance_build_form.dart';

class ProjectRuntimeTargetDialog extends StatefulWidget {
  const ProjectRuntimeTargetDialog({
    super.key,
    required this.client,
    required this.projectId,
    this.target,
    this.name = '',
    this.renameOnly = false,
  });

  final BridgeClient client;
  final String projectId, name;
  final AcceptanceBuildTarget? target;
  final bool renameOnly;

  @override
  State<ProjectRuntimeTargetDialog> createState() =>
      _ProjectRuntimeTargetDialogState();
}

class _ProjectRuntimeTargetDialogState
    extends State<ProjectRuntimeTargetDialog> {
  final form = GlobalKey<FormState>();
  late final name = TextEditingController(text: widget.name);
  late final directory =
      TextEditingController(text: widget.target?.directory ?? '');
  late final fields = {
    for (final key in AcceptanceBuildConfiguration.fields)
      key: TextEditingController(
          text: widget.target?.configuration.values[key] ?? '')
  };
  bool saving = false;
  bool detecting = false;
  bool restored = false;
  late final int connectionRevision;
  Object? error;

  bool get busy => saving || detecting;

  @override
  void initState() {
    super.initState();
    connectionRevision = widget.client.connectionRevision;
  }

  @override
  void dispose() {
    name.dispose();
    directory.dispose();
    for (final controller in fields.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void checkConnection() {
    if (connectionRevision != widget.client.connectionRevision) {
      throw Exception(context.l10n.acceptanceEnvironmentTargetChanged);
    }
  }

  Future<void> restoreDetectedValues() async {
    final target = widget.target;
    if (target == null || widget.renameOnly || busy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      detecting = true;
      error = null;
    });
    try {
      checkConnection();
      final result = await widget.client.detectAcceptanceBuild(
        widget.projectId,
        generalPurpose: true,
      );
      if (!mounted) return;
      checkConnection();
      final detected = result.candidates
          .where((item) => item.directory == target.directory)
          .firstOrNull
          ?.detection;
      final values = detected?.configuration.values;
      if (detected == null ||
          detected.evidence.isEmpty ||
          values == null ||
          values.values.every((value) => value.trim().isEmpty)) {
        setState(() => error = context.l10n.projectRuntimeTargetNoDefaults);
        return;
      }
      for (final field in fields.entries) {
        field.value.text = values[field.key] ?? '';
      }
      setState(() => restored = true);
    } catch (e) {
      if (mounted) setState(() => error = e);
    } finally {
      if (mounted) setState(() => detecting = false);
    }
  }

  Future<void> save() async {
    if (busy || !form.currentState!.validate()) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      checkConnection();
      if (widget.renameOnly) {
        await widget.client.renameProjectRuntimeTarget(
            widget.projectId, widget.target!.directory, name.text.trim());
      } else {
        final target = widget.target ??
            AcceptanceBuildTarget(directory: directory.text.trim());
        final configuration = AcceptanceBuildConfiguration(values: {
          for (final field in fields.entries)
            field.key: field.value.text.trim(),
        });
        await widget.client.saveProjectRuntimeTarget(
            widget.projectId,
            restored
                ? AcceptanceBuildTarget(
                    directory: target.directory,
                    role: target.role,
                    configuration: configuration,
                  )
                : target.withConfiguration(configuration),
            name.text.trim(),
            create: widget.target == null);
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) setState(() => error = e);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final labels = acceptanceBuildLabels(context);
    return PopScope(
      canPop: !saving,
      child: AlertDialog(
        title: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.renameOnly
                ? l.projectRuntimeRenameTarget
                : widget.target == null
                    ? l.projectRuntimeAddTarget
                    : l.projectRuntimeEditTarget),
            if (error != null) ...[
              const SizedBox(height: 12),
              SelectableText(error.toString(),
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: Theme.of(context).colorScheme.error)),
            ],
          ],
        ),
        content: SizedBox(
          width: 600,
          child: SingleChildScrollView(
            child: Form(
              key: form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    key: const Key('runtime-target-name'),
                    controller: name,
                    autofocus: true,
                    enabled: !busy,
                    maxLength: 100,
                    validator: (value) => (value ?? '').trim().isEmpty
                        ? l.projectRuntimeTargetRequired
                        : null,
                    decoration: InputDecoration(
                        labelText: l.projectRuntimeTargetName,
                        border: const OutlineInputBorder()),
                  ),
                  const SizedBox(height: 12),
                  if (widget.renameOnly)
                    Text(widget.target!.directory)
                  else ...[
                    TextFormField(
                      key: const Key('runtime-target-directory'),
                      controller: directory,
                      enabled: !busy,
                      readOnly: widget.target != null,
                      autocorrect: false,
                      validator: (value) => (value ?? '').trim().isEmpty
                          ? l.projectRuntimeTargetRequired
                          : null,
                      decoration: InputDecoration(
                          labelText: l.projectRuntimeTargetDirectory,
                          helperText: l.projectRuntimeTargetDirectoryHint,
                          helperMaxLines: 3,
                          border: const OutlineInputBorder()),
                    ),
                    const SizedBox(height: 16),
                    Text(l.projectRuntimeTargetCommandsHint),
                    if (widget.target != null) ...[
                      const SizedBox(height: 8),
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: OutlinedButton.icon(
                          key: const Key('runtime-target-restore-defaults'),
                          onPressed: busy ? null : restoreDetectedValues,
                          icon: const Icon(Icons.restore_rounded),
                          label: Text(l.projectRuntimeTargetRestoreDefaults),
                        ),
                      ),
                      if (detecting) const LinearProgressIndicator(),
                      if (restored && !detecting && error == null) ...[
                        const SizedBox(height: 8),
                        Semantics(
                          liveRegion: true,
                          child: Text(l.projectRuntimeTargetDefaultsRestored),
                        ),
                      ],
                    ],
                    for (final key in AcceptanceBuildConfiguration.fields) ...[
                      const SizedBox(height: 16),
                      TextField(
                        key: Key('runtime-target-$key'),
                        controller: fields[key],
                        enabled: !busy,
                        minLines: 1,
                        maxLines: key.endsWith('command') ? 4 : 1,
                        autocorrect: false,
                        enableSuggestions: false,
                        decoration: InputDecoration(
                            labelText: labels[key],
                            border: const OutlineInputBorder()),
                      ),
                    ],
                  ],
                  if (saving) ...[
                    const SizedBox(height: 16),
                    const LinearProgressIndicator(),
                  ],
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
              onPressed: saving ? null : () => Navigator.of(context).pop(),
              child: Text(l.cancel)),
          FilledButton(
              key: const Key('runtime-target-save'),
              onPressed: busy ? null : save,
              child: Text(l.save)),
        ],
      ),
    );
  }
}
