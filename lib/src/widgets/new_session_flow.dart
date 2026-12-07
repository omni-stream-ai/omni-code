import 'dart:async';

import 'package:flutter/material.dart';

import 'app_snack_bar.dart';
import 'project_avatar.dart';
import '../bridge_client.dart';
import '../l10n/app_locale.dart';
import '../models.dart';
import '../screens/session_detail_screen.dart';
import '../settings/app_settings.dart';
import 'default_session_options.dart';
import '../theme/app_colors.dart';
import '../theme/app_spacing.dart';
import '../app_routes.dart';

final _creatingSession = Expando<bool>();

Future<void> startNewSessionFlow(
  BuildContext context, {
  BridgeClient? client,
  List<ProjectSummary>? initialProjects,
  String? projectId,
  DefaultSessionOptions? initialOptions,
  String? Function(String sessionId)? initialDraft,
  FutureOr<void> Function()? onSessionClosed,
}) async {
  final resolvedClient = client ?? bridgeClient;
  final connectionRevision = resolvedClient.connectionRevision;
  final messenger = ScaffoldMessenger.of(context);
  final l10n = context.l10n;
  final origin = ModalRoute.of(context) ?? context;
  if (_creatingSession[origin] == true) return;
  _creatingSession[origin] = true;

  try {
    var targetId = projectId ??
        AppRoutes.parse(ModalRoute.of(context)?.settings.name).projectId;
    if (targetId == null || targetId.isEmpty) {
      var projects = initialProjects ?? resolvedClient.peekProjects();
      if (projects == null) {
        try {
          projects = await resolvedClient.listProjects(forceRefresh: true);
        } catch (error) {
          if (context.mounted) {
            messenger.showSnackBar(AppSnackBar(
                isError: true,
                content: Text(l10n.loadProjectsFailed('$error'))));
          }
          return;
        }
      }
      if (!context.mounted ||
          connectionRevision != resolvedClient.connectionRevision) {
        return;
      }

      if (projects.isEmpty) {
        targetId = (await _createProject(context, resolvedClient))?.id;
      } else {
        final selection = await showDialog<_ProjectSelection>(
          context: context,
          builder: (context) => SelectProjectDialog(projects: projects!),
        );
        if (selection == null ||
            !context.mounted ||
            connectionRevision != resolvedClient.connectionRevision) {
          return;
        }
        if (selection is ExistingProjectSelection) {
          targetId = selection.project.id;
        } else {
          targetId = (await _createProject(context, resolvedClient))?.id;
        }
      }
    }
    final selectedProjectId = targetId;
    if (selectedProjectId == null ||
        selectedProjectId.isEmpty ||
        !context.mounted ||
        connectionRevision != resolvedClient.connectionRevision) {
      return;
    }

    final choice = await resolveNewSessionOptions(
      context,
      client: resolvedClient,
      projectId: selectedProjectId,
      explicitOptions: initialOptions == null
          ? null
          : (
              null,
              initialOptions.agent,
              initialOptions.provider,
              initialOptions.model,
              null
            ),
      useSuggestedAgent: initialDraft == null,
    );
    if (!context.mounted ||
        choice == null ||
        connectionRevision != resolvedClient.connectionRevision) {
      return;
    }
    final clientId = BridgeClient.newClientSessionId();
    final sessionId = initialDraft == null ? 'first-work-$clientId' : clientId;
    final briefReplyMode =
        appSettingsController.settings.compressAssistantReplies;
    Future<SessionSummary> createSession() async {
      if (connectionRevision != resolvedClient.connectionRevision) {
        throw StateError('Connection changed while creating the session');
      }
      final session = await resolvedClient
          .createSession(
            projectId: selectedProjectId,
            agent: choice.agent,
            providerId: choice.provider,
            model: choice.model,
            briefReplyMode: briefReplyMode,
            clientSessionId: sessionId,
            publishOnCreate: false,
          )
          .timeout(const Duration(seconds: 35));
      if (connectionRevision != resolvedClient.connectionRevision) {
        throw StateError('Connection changed while creating the session');
      }
      if (session.id != sessionId || session.projectId != selectedProjectId) {
        throw const FormatException('Session acknowledgement mismatch');
      }
      return session;
    }

    final session = initialDraft == null
        ? SessionSummary(
            id: sessionId,
            projectId: selectedProjectId,
            title: l10n.newSession,
            agentId: choice.agent,
            providerId: choice.provider,
            model: choice.model,
            briefReplyMode: briefReplyMode,
            status: SessionStatus.idle,
            updatedAt: DateTime.now(),
            unreadCount: 0,
          )
        : await createSession();
    if (!context.mounted ||
        connectionRevision != resolvedClient.connectionRevision) {
      return;
    }
    if (initialDraft != null) resolvedClient.syncSessionSummary(session);
    final draft = initialDraft?.call(session.id);
    await Navigator.of(context).push(MaterialPageRoute<void>(
      settings: RouteSettings(
          name: AppRoutes.session(session.projectId, session.id),
          arguments: session),
      builder: (_) => SessionDetailScreen(
        session: session,
        client: resolvedClient,
        sessionInitializer: initialDraft == null ? createSession : null,
        initialDraft: draft,
      ),
    ));
  } catch (error) {
    if (context.mounted) {
      messenger
          .showSnackBar(AppSnackBar(isError: true, content: Text('$error')));
    }
    return;
  } finally {
    _creatingSession[origin] = false;
  }
  if (!context.mounted) return;
  await onSessionClosed?.call();
}

Future<ProjectSummary?> _createProject(
  BuildContext context,
  BridgeClient client,
) async {
  final revision = client.connectionRevision;
  final result = await showDialog<(String, String)>(
    context: context,
    builder: (context) => const CreateProjectDialog(),
  );
  if (result == null ||
      !context.mounted ||
      revision != client.connectionRevision) {
    return null;
  }
  return client.createProject(name: result.$1, rootPath: result.$2);
}

sealed class _ProjectSelection {}

class ExistingProjectSelection extends _ProjectSelection {
  ExistingProjectSelection(this.project);

  final ProjectSummary project;
}

class CreateProjectSelection extends _ProjectSelection {}

class SelectProjectDialog extends StatelessWidget {
  const SelectProjectDialog({super.key, required this.projects});

  final List<ProjectSummary> projects;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return AlertDialog(
      backgroundColor: AppColors.panelFor(brightness),
      title: Text(context.l10n.selectProject),
      content: SizedBox(
        width: double.maxFinite,
        child: ListView.separated(
          shrinkWrap: true,
          itemCount: projects.length + 1,
          separatorBuilder: (_, __) => Divider(
            height: 1,
            color: AppColors.outlineFor(brightness),
          ),
          itemBuilder: (context, index) {
            if (index == projects.length) {
              return ListTile(
                leading: const Icon(Icons.add_circle_outline),
                title: Text(context.l10n.createNewProject),
                onTap: () =>
                    Navigator.of(context).pop(CreateProjectSelection()),
              );
            }
            final project = projects[index];
            return ListTile(
              leading: ProjectAvatar(
                  name: project.name, iconDataUri: project.iconDataUri),
              title: Text(
                project.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: Text(
                project.rootPath,
                style: const TextStyle(fontSize: 12),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              onTap: () => Navigator.of(
                context,
              ).pop(ExistingProjectSelection(project)),
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.l10n.cancel),
        ),
      ],
    );
  }
}

class CreateProjectDialog extends StatefulWidget {
  const CreateProjectDialog({super.key});

  @override
  State<CreateProjectDialog> createState() => _CreateProjectDialogState();
}

class _CreateProjectDialogState extends State<CreateProjectDialog> {
  final _nameController = TextEditingController();
  final _pathController = TextEditingController();

  @override
  void dispose() {
    _nameController.dispose();
    _pathController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    return AlertDialog(
      backgroundColor: AppColors.panelFor(brightness),
      title: Text(context.l10n.newProject),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _nameController,
            decoration: InputDecoration(labelText: context.l10n.projectName),
          ),
          const SizedBox(height: AppSpacing.stack),
          TextField(
            controller: _pathController,
            decoration: InputDecoration(labelText: context.l10n.localPath),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.l10n.cancel),
        ),
        FilledButton(
          onPressed: () {
            final name = _nameController.text.trim();
            final path = _pathController.text.trim();
            if (name.isEmpty || path.isEmpty) {
              return;
            }
            Navigator.of(context).pop((name, path));
          },
          child: Text(context.l10n.createProject),
        ),
      ],
    );
  }
}
