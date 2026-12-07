part of 'generate_readme_previews_test.dart';

const _additionalPreviewScenes = [
  'device-access-review',
  'device-access-empty',
  'home-loading',
  'home-empty',
  'home-project-picker',
  'home-first-draft',
  'home-error',
  'home-reconnecting',
  'home-connect',
  'home-auth-pending',
  'home-local-install',
  'home-local-install-failed',
  'home-conversation',
  'home-history',
  'home-display',
  'home-new-session',
  'projects',
  'projects-empty',
  'project-empty',
  'project-search',
  'project-approval-policy',
  'project-runtime',
  'project-runtime-empty',
  'project-runtime-target',
  'settings-speech',
  'settings-model-providers',
  'settings-model-editor',
  'settings-shortcuts',
  'settings-ai-approval',
  'settings-mcp',
  'settings-mcp-unavailable',
  'settings-mcp-editor',
  'settings-pi-plugins',
  'settings-pi-install',
  'bridge-setup-model',
  'bridge-setup-agent',
  'acceptance',
  'acceptance-empty',
  'acceptance-start',
  'acceptance-installing',
  'acceptance-install-failed',
  'acceptance-environment',
  'acceptance-environment-running',
  'acceptance-environment-failed',
  'acceptance-plan',
  'acceptance-running',
  'acceptance-approval',
  'acceptance-completed',
  'acceptance-evidence',
  'acceptance-failed',
  'acceptance-recovery',
  'acceptance-recording-loading',
  'acceptance-recording-error',
  'acceptance-desktop-loading',
  'acceptance-desktop-error',
  'session-empty',
  'session-approval',
  'session-streaming',
  'session-queued',
  'session-retrying',
  'session-image-fullscreen',
  'session-media-error',
  'session-attachments',
  'session-file-preview',
  'session-call',
];

DateTime _previewNow() => DateTime.utc(2026, 5, 29, 10);

class _PreviewDeviceAccess implements LocalDeviceAccess {
  const _PreviewDeviceAccess({this.empty = false});
  final bool empty;

  @override
  Future<List<Map<String, dynamic>>> listDevices() async => empty ? [] : [
        for (final device in [('Pixel 9', 'phone', 'A7F2'), ('iPad Air', 'tablet', 'B6D1')])
          {'device_name': device.$1, 'device_kind': device.$2,
           'client_id': device.$3, 'request_id': 'preview-${device.$3}',
           'status': 'pending', 'created_at': '2026-11-28T10:22:00Z'}
      ];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _additionalPreviewScreen(
    WidgetTester tester, String scene, bool desktop) {
  if (scene == 'device-access-review' || scene == 'device-access-empty') {
    if (scene == 'device-access-empty' && desktop) {
      return SettingsScreen(client: _PreviewBridge(), deviceAccess: _PreviewDeviceAccess(empty: true));
    }
    return DeviceAccessScreen(access: _PreviewDeviceAccess(empty: scene == 'device-access-empty'));
  }
  final client = _PreviewBridge(scene);
  addTearDown(client.dispose);
  final previewFile =
      const {'session-file-preview', 'session-attachments'}.contains(scene)
          ? _previewFile()
          : null;
  if (scene.startsWith('home-')) {
    if (scene == 'home-auth-pending') {
      appSettingsController.debugReplaceSettings(appSettingsController.settings
          .copyWith(pendingClientAuthRequestId: 'preview-device'));
    }
    return HomeScreen(
      history: scene == 'home-history',
      client: client,
      now: _previewNow,
      localBridgeSetup: _PreviewLocalSetup(
          scene, desktop || scene.startsWith('home-local-install')),
    );
  }
  if (scene.startsWith('acceptance-environment')) {
    return AcceptanceEnvironmentScreen(
      client: client,
      projectId: _projects.first.id,
      requirements: 'Verify the greeting flow and collect evidence.',
      reviewBeforeStart: scene == 'acceptance-environment',
    );
  }
  if (scene.startsWith('acceptance-recording')) {
    final previous = PathProviderPlatform.instance;
    PathProviderPlatform.instance =
        _PreviewRecordingPath(scene.endsWith('error'));
    addTearDown(() => PathProviderPlatform.instance = previous);
    return AcceptanceVideoScreen(
        client: client, runId: 'preview-run', name: 'verification.mp4');
  }
  if (scene.startsWith('acceptance-desktop')) {
    final previous = WebViewPlatform.instance;
    WebViewPlatform.instance = _PreviewWebView(scene.endsWith('error'));
    if (previous != null)
      addTearDown(() => WebViewPlatform.instance = previous);
    final url = Uri.parse('https://desktop.example.invalid/preview');
    return AcceptanceDesktopScreen(
        url: url,
        title: 'Verification desktop',
        onReload: () async => url,
        onClose: () async {});
  }
  if (scene.startsWith('acceptance-') &&
      !const {
        'acceptance-empty',
        'acceptance-start',
        'acceptance-installing',
        'acceptance-install-failed'
      }.contains(scene)) {
    return AcceptanceDetailScreen(
        run: _previewAcceptanceRun(scene), client: client);
  }
  return switch (scene) {
    'projects' || 'projects-empty' => ProjectsScreen(client: client),
    'project-empty' ||
    'project-search' ||
    'project-approval-policy' =>
      ProjectDetailScreen(project: _projects.first, client: client),
    'project-runtime' ||
    'project-runtime-empty' ||
    'project-runtime-target' =>
      ProjectRuntimeScreen(client: client, projectId: _projects.first.id),
    'settings-speech' => SpeechSettingsScreen(
        client: client,
        debugPlatformOverride:
            desktop ? TargetPlatform.linux : TargetPlatform.android),
    'settings-shortcuts' => const KeyboardShortcutsScreen(),
    'settings-model-providers' ||
    'settings-model-editor' =>
      ModelProviderScreen(client: client),
    'settings-ai-approval' => SettingsScreen(client: client),
    'settings-mcp' ||
    'settings-mcp-unavailable' ||
    'settings-mcp-editor' =>
      McpServersScreen(client: client),
    'settings-pi-plugins' ||
    'settings-pi-install' =>
      PiPluginsScreen(client: client),
    'bridge-setup-model' || 'bridge-setup-agent' => BridgeSetupAgentScreen(
        client: client,
        setup: _PreviewLocalSetup(scene, true),
        host: _PreviewSetupHost(),
        model: _PreviewSetupModel(),
        failure: LocalBridgeSetupFailure.startupFailed,
        diagnostic: 'The service did not respond after installation.'),
    'acceptance' ||
    'acceptance-empty' ||
    'acceptance-start' ||
    'acceptance-installing' ||
    'acceptance-install-failed' =>
      AcceptanceScreen(client: client),
    'session-call' => const _CallPreviewScreen(),
    _ when scene.startsWith('session-') => SessionDetailScreen(
        session: _imagePreviewSession,
        client: _imagePreviewSessionClient(
            scene: scene,
            previewFile: scene == 'session-file-preview' ? previewFile : null),
        enableSpeechServices: false,
        audioRecordingService: _FakeAudioRecordingService(),
        speechInputService: _FakeSpeechInputService(),
        ttsService: _FakeTtsService(),
        bridgeRealtimeAsrService: _FakeBridgeRealtimeAsrService(),
        pickImages:
            scene == 'session-attachments' ? () async => [previewFile!] : null),
    _ => throw ArgumentError.value(scene),
  };
}

String _previewFile() {
  final directory = Directory.systemTemp.createTempSync('omni-preview-');
  addTearDown(() => directory.deleteSync(recursive: true));
  return (File('${directory.path}/verification.md')..writeAsStringSync('''
# Verification report

The named greeting works on **desktop** and **mobile**.

| Check | Result |
| --- | --- |
| App launches | Passed |
| Greeting displays the entered name | Passed |

> Ready for review.
''')).path;
}

Future<void> _interactWithPreview(WidgetTester tester, String scene) async {
  final context = tester.element(find.byType(Scaffold).first);
  final locale = AppLocalizations.of(context)!;
  Finder? action;
  switch (scene) {
    case 'device-access-empty':
      final entry = find.byKey(const Key('settings-device-access'));
      if (entry.evaluate().isNotEmpty) {
        await tester.ensureVisible(entry);
        await tester.tap(entry);
        await tester.pumpAndSettle();
      }
      return;
    case 'device-access-review':
      action = find.text('Pixel 9');
    case 'home-first-draft':
      action = find.text('Explain the project structure');
    case 'home-local-install':
    case 'home-local-install-failed':
      action = find.byKey(const Key('install-local-bridge'));
    case 'home-history':
      return;
    case 'home-display':
      action = find.byTooltip('Home display');
    case 'home-conversation':
      action = find.byKey(const Key('home-agent-open-conversation'));
    case 'home-reconnecting':
      final status = find.byTooltip('Reconnecting');
      await tester.ensureVisible(status);
      await tester.pump();
    case 'home-new-session':
      final button = find.byTooltip(locale.newSession).hitTestable();
      action = button.evaluate().isNotEmpty
          ? button.first
          : find.text(locale.newSession).hitTestable().first;
    case 'project-search':
      final search = find.byKey(const Key('project-session-search-field'));
      await tester.enterText(search, 'voice');
      await tester.pump(const Duration(milliseconds: 500));
    case 'project-runtime-target':
      action = find.text(locale.projectRuntimeAddTarget);
    case 'settings-model-editor':
      action = find.text(locale.addProvider).hitTestable().first;
    case 'settings-mcp-editor':
      action = find.byKey(const Key('mcp-add-server'));
    case 'settings-pi-install':
      action = find.text(locale.piPluginAdd);
    case 'acceptance-start':
      action = find.text(locale.acceptanceStart).first;
    case 'acceptance-environment-running':
    case 'acceptance-environment-failed':
      final status = scene.endsWith('failed')
          ? 'The desktop image could not be prepared.'
          : 'Preparing the application and its dependencies…';
      await tester.scrollUntilVisible(find.text(status), 220,
          scrollable: find.byType(Scrollable).first);
      await tester.pump();
    case 'acceptance-recovery':
      await tester.scrollUntilVisible(
          find.text(locale.acceptanceRepairTitle), 220,
          scrollable: find.byType(Scrollable).first);
      await tester.pump();
    case 'acceptance-evidence':
      await tester.scrollUntilVisible(find.text(locale.acceptanceEvidence), 260,
          scrollable: find.byType(Scrollable).first);
      await tester.pump();
    case 'project-approval-policy':
      final client = _PreviewBridge(scene);
      addTearDown(client.dispose);
      unawaited(showProjectAiApprovalPromptDialog(context,
          client: client, projectId: _projects.first.id));
    case 'settings-ai-approval':
      final client = _PreviewBridge(scene);
      addTearDown(client.dispose);
      unawaited(showAiApprovalPromptDialog(context,
          client: client, initialPrompt: _previewApprovalPrompt));
    case 'session-image-fullscreen':
    case 'session-media-error':
      action = find.byKey(const ValueKey(
          'assistant-image-card-preview-message-2-assets/result-sunrise.svg'));
    case 'session-attachments':
      action = find.byKey(const Key('session-image-picker-button'));
    case 'session-file-preview':
      await tester.runAsync(() async {
        await tester.tap(find.text('Open verification report'));
        await Future<void>.delayed(const Duration(milliseconds: 40));
      });
      await tester.pump();
      for (var attempt = 0;
          attempt < 12 &&
              find
                  .byKey(const ValueKey('markdown-file-preview-rendered'))
                  .evaluate()
                  .isEmpty;
          attempt++) {
        await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 25)));
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byKey(const ValueKey('markdown-file-preview-rendered')),
          findsOneWidget);
  }
  if (action != null) {
    await tester.ensureVisible(action);
    await tester.tap(action);
  }
  if (action != null ||
      scene == 'settings-ai-approval' ||
      scene == 'project-approval-policy') {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }
  if (scene == 'home-conversation') {
    expect(find.textContaining('I split the review into two tasks'),
        findsOneWidget);
    expect(
        find.byKey(const Key('conversation-progress-request')), findsOneWidget);
  }
  if (scene == 'session-attachments') {
    final strip = find.byKey(const Key('session-pending-image-strip'));
    expect(find.descendant(of: strip, matching: find.text('verification.md')),
        findsOneWidget);
  }
  if (scene == 'session-image-fullscreen' || scene == 'session-media-error') {
    expect(
        find.byKey(const ValueKey('image-preview-fullscreen')), findsOneWidget);
    if (scene == 'session-media-error') {
      await tester.tap(find.byKey(const ValueKey('image-preview-next')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }
  }
}

const _previewApprovalPrompt =
    'Allow read-only project checks. Ask before making changes outside the workspace.';

const _previewProvider = ModelProviderConfig(
  id: 'preview-provider',
  name: 'Workspace',
  baseUrl: 'https://models.example.invalid/v1',
  model: 'assistant',
);

const _previewStartCommand = 'flutter run -d linux';
const _previewBuild = AcceptanceBuildConfiguration(values: {
  'language': 'Dart / Flutter',
  'package_manager': 'flutter pub',
  'install_command': 'flutter pub get',
  'build_command': 'flutter build linux',
  'start_command': _previewStartCommand,
  'artifact_directory': 'build/linux/x64/release/bundle',
});

const _previewBuildTarget = AcceptanceBuildTarget(
  directory: 'app',
  role: 'Application',
  configuration: _previewBuild,
);

const _previewApproval = ApprovalRequest(
  requestId: 'preview-approval',
  kind: 'command',
  command: 'flutter test test/greeting_test.dart',
  reason: 'Verify the updated greeting behavior.',
  allowAcceptForSession: true,
  allowCancel: true,
  resolvable: true,
);

final _previewApprovalJson = <String, Object?>{
  'request_id': _previewApproval.requestId,
  'kind': _previewApproval.kind,
  'command': _previewApproval.command,
  'reason': _previewApproval.reason,
  'allow_accept_for_session': true,
  'allow_cancel': true,
};

AcceptanceRun _previewAcceptanceRun(String scene) {
  final passed =
      const {'acceptance-completed', 'acceptance-evidence'}.contains(scene);
  final failed = scene == 'acceptance-failed';
  final recovering = scene == 'acceptance-recovery';
  const firstCheck = 'Launch the app';
  const secondCheck = 'Verify the personalized greeting';
  return AcceptanceRun(
    id: 'preview-run',
    projectId: _projects.first.id,
    sessionId: _imagePreviewSession.id,
    revision: 'a81c03f',
    command: _previewStartCommand,
    phase: scene == 'acceptance-plan'
        ? 'planning'
        : passed
            ? 'completed'
            : failed || recovering
                ? 'failed'
                : 'running',
    createdAt: _previewNow(),
    requirements:
        'Launch the application and verify the personalized greeting.',
    automatic: true,
    automation: switch (scene) {
      'acceptance-plan' => 'awaiting_plan_approval',
      'acceptance-completed' || 'acceptance-evidence' => 'completed',
      'acceptance-failed' => 'failed',
      'acceptance-recovery' => 'failed',
      _ => 'running',
    },
    automationProgress: 'Verify the personalized greeting',
    testPlan: AcceptanceTestPlan(
        version: 1,
        approvedVersion: scene == 'acceptance-plan' ? null : 1,
        cases: const [
          AcceptanceTestCase(
              id: 'launch',
              title: firstCheck,
              steps: ['Open the app from the application menu'],
              expected: 'The welcome screen is visible'),
          AcceptanceTestCase(
              id: 'greeting',
              title: secondCheck,
              steps: ['Enter a name and continue'],
              expected: 'The greeting displays the entered name'),
        ]),
    checklist: [
      const AcceptanceCheck(id: 'launch', title: firstCheck, status: 'passed'),
      AcceptanceCheck(
          id: 'greeting',
          title: secondCheck,
          status: passed
              ? 'passed'
              : failed
                  ? 'failed'
                  : 'pending'),
    ],
    passed: passed ? true : null,
    notes: passed ? 'Verified on the application desktop.' : null,
    error:
        failed || recovering ? 'The application did not become ready.' : null,
    recovery: recovering
        ? const AcceptanceRecovery(
            stage: 'build',
            attempt: 2,
            maxAttempts: 3,
            waitingForUser: true,
            failures: [
                AcceptanceRepairFailure(
                    attempt: 1, error: 'The app did not open a window.')
              ])
        : null,
    pendingApprovals: scene == 'acceptance-approval'
        ? [
            AcceptanceApproval(
                sessionId: _imagePreviewSession.id, request: _previewApproval),
          ]
        : const [],
    artifacts: passed
        ? const [
            AcceptanceArtifact(
                name: 'verification.mp4',
                contentType: 'video/mp4',
                bytes: 248000),
            AcceptanceArtifact(
                name: 'report.md', contentType: 'text/markdown', bytes: 1200),
          ]
        : const [],
  );
}

class _PreviewBridge extends BridgeClient {
  _PreviewBridge([this.scene = ''])
      : super(httpClient: _FakeHttpClient((request) async {
          if (const {
            'home-connect',
            'home-auth-pending',
            'home-local-install',
            'home-local-install-failed'
          }.contains(scene)) {
            return http.Response('unauthorized', 401);
          }
          final path = request.url.path;
          if (scene == 'home-reconnecting' &&
              path.startsWith('/workspace-agent')) {
            throw http.ClientException('Bridge connection interrupted');
          }
          if (path == '/workspace-agent')
            return _jsonResponse(_workspacePreview(scene));
          if (path == '/workspace-agent/analyze')
            return _jsonResponse({'running': false});
          if (path == '/projects') {
            if (scene == 'home-first-draft')
              return _jsonResponse([_projectJson(_projects.first)]);
            if (scene == 'home-error')
              return http.Response('Bridge connection is unavailable', 503);
            return _jsonResponse(
                const {'home-empty', 'projects-empty'}.contains(scene)
                    ? []
                    : _projects.map(_projectJson).toList());
          }
          if (path == '/v2/sessions') {
            if (scene == 'home-short-window') {
              return _jsonResponse([
                for (var index = 0; index < 10; index++)
                  {
                    ..._sessionJson(_sessions[index % _sessions.length]),
                    'id': 'short-$index',
                    'title': 'Work item ${index + 1}',
                    'updated_at': _previewNow()
                        .subtract(Duration(minutes: index + 1))
                        .toIso8601String(),
                    'status': 'running',
                    'pending_approval': null,
                  }
              ]);
            }
            return _jsonResponse(const {
              'home-empty',
              'project-empty',
              'home-project-picker',
              'home-first-draft'
            }.contains(scene)
                ? []
                : _sessions.map(_sessionJson).toList());
          }
          if (path == '/speech') return _jsonResponse({'available': false});
          if (path.startsWith('/speech/')) return _jsonResponse([]);
          return http.Response('not found', 404);
        }));

  final String scene;

  @override
  Future<List<ProjectSummary>> listProjects({bool forceRefresh = false}) =>
      scene == 'home-loading'
          ? Completer<List<ProjectSummary>>().future
          : super.listProjects(forceRefresh: forceRefresh);

  @override
  Future<List<SessionSummary>> listDomainSessions(
          {String? projectId, String? profileId, bool forceRefresh = false}) =>
      scene == 'home-loading'
          ? Completer<List<SessionSummary>>().future
          : super.listDomainSessions(
              projectId: projectId,
              profileId: profileId,
              forceRefresh: forceRefresh);

  @override
  Future<ClientAuthRequest> checkClientAuthStatus(String requestId) async =>
      ClientAuthRequest.fromJson(
          {'request_id': requestId, 'status': 'pending'});

  @override
  Future<List<ModelProviderConfig>> getModelProviders() async =>
      scene == 'bridge-setup-model' ? [] : [_previewProvider];

  @override
  Future<List<String>> getProviderModels(ModelProviderConfig provider) async =>
      ['assistant'];

  @override
  Future<String> getAiApprovalPrompt() async => _previewApprovalPrompt;

  @override
  Future<ProjectAiApprovalSettings> getProjectAiApprovalSettings(
          String projectId) async =>
      const ProjectAiApprovalSettings(prompt: _previewApprovalPrompt);

  @override
  Future<List<CodexProfileSummary>> listCodexProfiles(
          {bool forceRefresh = false}) async =>
      const [CodexProfileSummary(id: 'default', name: 'Default')];

  @override
  Future<List<PiPlugin>> getPiPlugins({String? projectId}) async => [
        PiPlugin.fromJson({
          'id': 'project-notes',
          'name': 'Project Notes',
          'version': '1.2.0',
          'enabled': true,
          'entry_path': 'extensions/project-notes/index.ts',
          'permissions': ['project:read']
        }),
        PiPlugin.fromJson({
          'id': 'summary',
          'name': 'Session Summary',
          'version': '0.9.0',
          'validation_error': 'Missing extension manifest'
        }),
      ];

  @override
  Future<Map<String, dynamic>> mcpRequest(String path,
      {String method = 'GET',
      Map<String, dynamic>? body,
      String profileId = 'default',
      String? sessionId}) async {
    if (path == 'config')
      return {
        'revision': '1',
        'servers': {
          'documentation': {
            'url': 'https://docs.example.invalid/mcp',
            'enabled': true
          },
          'project-index': {
            'command': 'project-index',
            'args': ['--stdio'],
            'enabled': false
          },
        }
      };
    if (path == 'status' && scene == 'settings-mcp-unavailable') {
      throw StateError('The Codex runtime is unavailable.');
    }
    return {
      'servers': [
        {
          'name': 'documentation',
          'runtimeStatus': 'connected',
          'authStatus': 'unsupported',
          'tools': {
            'search_docs': {'title': 'Search documentation'}
          }
        },
      ],
      'connection': {'events': []},
      'requests': [],
      'events': [],
    };
  }

  @override
  Future<ProjectRuntimeOverview> getProjectRuntime(String projectId) async =>
      ProjectRuntimeOverview.fromJson({
        'targets': scene == 'project-runtime-empty'
            ? []
            : [_previewBuildTarget.toJson()],
        'runtimes': scene == 'project-runtime-empty'
            ? []
            : [
                {
                  'directory': 'app',
                  'location': 'host',
                  'phase': 'running',
                  'command': _previewStartCommand,
                  'revision': 'a81c03f',
                  'working_directory': '/workspace/app'
                },
              ],
      });

  @override
  Future<AcceptanceInstallation> getAcceptanceInstallation() async =>
      AcceptanceInstallation(
        phase: switch (scene) {
          'acceptance-installing' => 'preparing',
          'acceptance-install-failed' => 'failed',
          _ => 'ready',
        },
        error: scene == 'acceptance-install-failed'
            ? 'Unable to start the container engine.'
            : null,
      );

  @override
  Future<List<AcceptanceRun>> listAcceptanceRuns() async =>
      scene == 'acceptance'
          ? [_previewAcceptanceRun('acceptance-completed')]
          : [];

  @override
  Future<AcceptanceRun> getAcceptanceRun(String id) async =>
      _previewAcceptanceRun(scene);

  @override
  Future<Uint8List> acceptancePreview(String id) async =>
      File('designs/assets/samples/review-result.png').readAsBytesSync();

  @override
  Future<AcceptanceEnvironmentSettings> getAcceptanceEnvironment(
          String projectId,
          {bool generalPurpose = false}) async =>
      AcceptanceEnvironmentSettings(
        config: const AcceptanceEnvironmentConfig(
            build: _previewBuild, buildTargets: [_previewBuildTarget]),
        available: const [
          AcceptanceEnvironmentImage(
              name: 'Flutter desktop', imageId: 'preview-image')
        ],
        current: AcceptanceEnvironment(
          id: 'preview-env',
          name: 'Flutter desktop',
          phase: switch (scene) {
            'acceptance-environment-running' => 'building',
            'acceptance-environment-failed' => 'failed',
            _ => 'ready',
          },
          progress: 'Preparing the application and its dependencies…',
          error: scene.endsWith('failed')
              ? 'The desktop image could not be prepared.'
              : null,
        ),
      );
}

Map<String, Object?> _workspacePreview(String scene) => {
      'scope': {
        'recent_days': 7,
        'max_sessions': 12,
        'include_other_sessions': true
      },
      'projects': _projects.map(_projectJson).toList(),
      'tasks': [
        if (scene.isEmpty)
          {
            'session_id': _sessions.first.id,
            'project_id': _sessions.first.projectId,
            'updated_at': _sessions.first.updatedAt.toIso8601String(),
            'task': {
              'id': 'voice-progress',
              'title': 'Continuous voice',
              'summary': 'Audio capture works; checking reconnects.',
              'status': 'in_progress'
            }
          }
      ],
      'selected_sessions': 3,
      'cached_sessions': 3,
      'chat': scene == 'home-conversation'
          ? [
              {
                'id': 'request',
                'dispatch_request_id': 'request',
                'role': 'user',
                'content': 'Review the greeting flow on mobile and desktop.'
              },
              {
                'id': 'answer',
                'dispatch_request_id': 'request',
                'role': 'assistant',
                'content':
                    'I split the review into two tasks. The desktop check is running; the mobile check is queued.'
              },
            ]
          : [],
      'dispatch_tasks': scene == 'home-conversation'
          ? [
              for (final (id, title, status) in [
                ('desktop-check', 'Review desktop layout', 'running'),
                ('mobile-check', 'Check mobile interactions', 'queued'),
              ])
                {
                  'id': id,
                  'request_id': 'request',
                  'title': title,
                  'status': status,
                  'agent': 'Codex',
                  'project_id': _projects.first.id,
                  'session_id': _sessions.first.id,
                  'created_at': _previewNow().toIso8601String()
                },
            ]
          : [],
    };

class _PreviewLocalSetup implements LocalBridgeSetupService {
  const _PreviewLocalSetup(this.scene, this.isSupported);
  final String scene;
  @override
  final bool isSupported;

  @override
  Future<LocalBridgeSetupResult> installAndStart(
      {required String clientId,
      required void Function(LocalBridgeSetupProgress) onProgress}) async {
    if (scene.endsWith('failed')) {
      throw const LocalBridgeSetupException(
          LocalBridgeSetupFailure.startupFailed);
    }
    onProgress(const LocalBridgeSetupProgress(LocalBridgeSetupStage.downloading,
        fraction: 0.42));
    return Completer<LocalBridgeSetupResult>().future;
  }
}

class _PreviewSetupHost implements BridgeSetupAgentHost {
  @override
  bool get isSupported => true;
  @override
  Future<List<ModelProviderConfig>> discoverProviders() async => [];
  @override
  Future<Map<String, dynamic>> diagnostics() async =>
      {'service': 'not running'};
  @override
  Future<BridgeAgentCommandResult> runCommand(String command) =>
      throw UnsupportedError('Screenshot fixtures never execute commands');
  @override
  Future<LocalBridgeSetupResult> connect(String clientId) =>
      throw UnsupportedError('Screenshot fixtures never connect to Bridge');
  @override
  void close() {}
}

class _PreviewSetupModel implements BridgeSetupAgentModel {
  @override
  Future<BridgeAgentMessage> next(ModelProviderConfig provider,
          List<BridgeAgentMessage> messages) async =>
      const BridgeAgentMessage('assistant',
          'The Bridge service is not running. Check the installation logs before retrying setup.');
  @override
  void close() {}
}

class _PreviewWebView extends WebViewPlatform {
  _PreviewWebView(this.fail);
  final bool fail;
  @override
  PlatformWebViewController createPlatformWebViewController(
          PlatformWebViewControllerCreationParams params) =>
      _PreviewWebController(params, fail);
  @override
  PlatformNavigationDelegate createPlatformNavigationDelegate(
          PlatformNavigationDelegateCreationParams params) =>
      _PreviewWebDelegate(params);
  @override
  PlatformWebViewWidget createPlatformWebViewWidget(
          PlatformWebViewWidgetCreationParams params) =>
      _PreviewWebWidget(params);
  @override
  PlatformWebViewCookieManager createPlatformCookieManager(
          PlatformWebViewCookieManagerCreationParams params) =>
      _PreviewWebCookies(params);
}

class _PreviewWebController extends PlatformWebViewController {
  _PreviewWebController(super.params, this.fail) : super.implementation();
  final bool fail;
  @override
  Future<void> setJavaScriptMode(JavaScriptMode mode) async {}
  @override
  Future<void> addJavaScriptChannel(JavaScriptChannelParams params) async {}
  @override
  Future<void> setBackgroundColor(Color color) async {}
  @override
  Future<void> setPlatformNavigationDelegate(
      PlatformNavigationDelegate handler) async {}
  @override
  Future<void> loadRequest(LoadRequestParams params) async {
    if (fail) throw StateError('The verification desktop is unavailable.');
  }
}

class _PreviewWebDelegate extends PlatformNavigationDelegate {
  _PreviewWebDelegate(super.params) : super.implementation();
  @override
  Future<void> setOnPageStarted(PageEventCallback callback) async {}
  @override
  Future<void> setOnPageFinished(PageEventCallback callback) async {}
  @override
  Future<void> setOnHttpError(HttpResponseErrorCallback callback) async {}
  @override
  Future<void> setOnWebResourceError(WebResourceErrorCallback callback) async {}
}

class _PreviewWebWidget extends PlatformWebViewWidget {
  _PreviewWebWidget(super.params) : super.implementation();
  @override
  Widget build(BuildContext context) => const ColoredBox(color: Colors.black);
}

class _PreviewWebCookies extends PlatformWebViewCookieManager {
  _PreviewWebCookies(super.params) : super.implementation();
  @override
  Future<bool> clearCookies() async => true;
}

class _PreviewRecordingPath extends PathProviderPlatform {
  _PreviewRecordingPath(this.fail);
  final bool fail;
  @override
  Future<String?> getTemporaryPath() async {
    if (fail) throw StateError('The recording is unavailable.');
    return Completer<String>().future;
  }
}
