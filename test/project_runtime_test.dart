import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:omni_code/l10n/generated/app_localizations.dart';
import 'package:omni_code/src/bridge_client.dart';
import 'package:omni_code/src/screens/project_runtime_screen.dart';

http.Response response(Object data) =>
    http.Response(jsonEncode({'data': data}), 200,
        headers: {'content-type': 'application/json'});

Map<String, dynamic> target(String directory) => {
      'directory': directory,
      'configuration': {
        'language': 'typescript',
        'start_command': 'cd $directory && npm start'
      }
    };

Map<String, dynamic> runtime(String directory,
        {String phase = 'running', bool occupied = false}) =>
    {
      'directory': directory,
      'location': 'host',
      'phase': phase,
      'command': 'cd $directory && npm start',
      'working_directory': '/workspace',
      if (occupied)
        'lease': {
          'session_id': 'other-agent',
          'expires_at':
              DateTime.now().add(const Duration(minutes: 5)).toIso8601String()
        },
    };

Widget app(BridgeClient client) => MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: ProjectRuntimeScreen(client: client, projectId: 'p'),
    );

void main() {
  testWidgets('subprojects can be added, renamed, edited and deleted',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final targets = <Map<String, dynamic>>[target('api')];
    final names = <String, String>{};
    final mutations = <String>[];
    final client = BridgeClient(httpClient: MockClient((request) async {
      if (request.method == 'POST') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        mutations.add(request.url.path);
        if (request.url.path.endsWith('/targets')) {
          final value = body['target'] as Map<String, dynamic>;
          expect(body['create'], targets.length == 1);
          targets.removeWhere(
              (target) => target['directory'] == value['directory']);
          targets.add(value);
          names[value['directory'] as String] = body['name'] as String;
        } else if (request.url.path.endsWith('/rename')) {
          expect(body, {'directory': 'worker', 'name': 'Renamed worker'});
          names[body['directory'] as String] = body['name'] as String;
        } else {
          expect(request.url.path, '/v2/projects/p/runtime/targets/delete');
          expect(body, {'directory': 'worker'});
          targets.removeWhere((target) => target['directory'] == 'worker');
          names.remove('worker');
        }
        return response({'saved': true});
      }
      expect(request.url.path, '/v2/projects/p/runtime');
      return response({
        'preferences': {'names': names},
        'targets': targets,
        'runtimes': []
      });
    }));
    addTearDown(client.dispose);
    await tester.pumpWidget(app(client));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('runtime-add-target')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('runtime-target-save')));
    await tester.pumpAndSettle();
    expect(find.text('This field is required.'), findsNWidgets(2));
    expect(mutations, isEmpty);
    await tester.enterText(
        find.byKey(const Key('runtime-target-name')), 'Background worker');
    await tester.enterText(
        find.byKey(const Key('runtime-target-directory')), 'worker');
    final start = find.byKey(const Key('runtime-target-start_command'));
    await tester.ensureVisible(start);
    await tester.enterText(start, 'cd worker && ./serve');
    await tester.tap(find.byKey(const Key('runtime-target-save')));
    await tester.pumpAndSettle();
    expect(find.text('Background worker'), findsOneWidget);
    expect(find.text('worker'), findsOneWidget);
    expect(
        tester
            .widget<FilledButton>(
                find.byKey(const ValueKey('runtime-start-worker')))
            .onPressed,
        isNotNull);

    await tester.tap(find.byKey(const ValueKey('runtime-target-menu-worker')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rename'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('runtime-target-start_command')), findsNothing);
    await tester.enterText(
        find.byKey(const Key('runtime-target-name')), 'Renamed worker');
    await tester.tap(find.byKey(const Key('runtime-target-save')));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(app(client));
    await tester.pumpAndSettle();
    expect(find.text('Renamed worker'), findsOneWidget);
    expect(targets.last['directory'], 'worker');
    expect(
        targets.last['configuration']['start_command'], 'cd worker && ./serve');

    await tester.tap(find.byKey(const ValueKey('runtime-target-menu-worker')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit settings'));
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<TextFormField>(
                find.byKey(const Key('runtime-target-directory')))
            .initialValue,
        'worker');
    expect(
        tester
            .widget<TextField>(find.descendant(
                of: find.byKey(const Key('runtime-target-directory')),
                matching: find.byType(TextField)))
            .readOnly,
        true);
    await tester.ensureVisible(start);
    await tester.enterText(start, 'cd worker && ./serve --port 3001');
    await tester.tap(find.byKey(const Key('runtime-target-save')));
    await tester.pumpAndSettle();
    expect(targets.last['configuration']['start_command'],
        'cd worker && ./serve --port 3001');

    await tester.tap(find.byKey(const ValueKey('runtime-target-menu-worker')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete subproject'));
    await tester.pumpAndSettle();
    expect(find.text('Delete Renamed worker?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(targets.length, 2);
    expect(mutations.length, 3);
    await tester.tap(find.byKey(const ValueKey('runtime-target-menu-worker')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete subproject'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('runtime-target-confirm-delete')));
    await tester.pumpAndSettle();
    expect(targets.length, 1);
    expect(find.byKey(const ValueKey('runtime-start-worker')), findsNothing);
    expect(mutations.length, 4);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('restoring detected values keeps them as a draft until save',
      (tester) async {
    tester.view.physicalSize = const Size(1000, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var stored = <String, dynamic>{
      'directory': 'api',
      'role': 'API service',
      'reason': 'Agent suggested a custom command',
      'configuration': {
        'language': 'typescript',
        'build_command': './custom-build',
        'start_command': './broken-start',
        'artifact_directory': 'custom-artifacts',
      },
    };
    final pending = Completer<http.Response>();
    var scans = 0;
    var saves = 0;
    final client = BridgeClient(httpClient: MockClient((request) async {
      if (request.url.path.endsWith('/environment/detect')) {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['agent'], false);
        expect(body.containsKey('all_targets'), isFalse);
        expect(body.containsKey('current_targets'), isFalse);
        scans++;
        if (scans == 1) return pending.future;
        return response({
          'candidates': [
            {
              'directory': 'api',
              'evidence': ['api/Makefile'],
              'configuration': {
                'language': 'typescript',
                'build_command': 'cd api && make build',
                'start_command': 'cd api && make dev',
              },
            },
          ],
          'targets': [stored],
        });
      }
      if (request.url.path.endsWith('/runtime/targets')) {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['name'], 'My API');
        expect(body['create'], false);
        stored = body['target'] as Map<String, dynamic>;
        saves++;
        return response({'saved': true});
      }
      expect(request.url.path, '/v2/projects/p/runtime');
      return response({
        'preferences': {
          'names': {'api': 'My API'},
          'locations': {'api': 'docker'},
        },
        'targets': [stored],
        'runtimes': [],
      });
    }));
    addTearDown(client.dispose);
    await tester.pumpWidget(app(client));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('runtime-target-menu-api')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit settings'));
    await tester.pumpAndSettle();
    final restore = find.byKey(const Key('runtime-target-restore-defaults'));
    final save = find.byKey(const Key('runtime-target-save'));
    String fieldValue(String field) => tester
        .widget<TextField>(find.byKey(Key('runtime-target-$field')))
        .controller!
        .text;

    await tester.ensureVisible(restore);
    await tester.tap(restore);
    await tester.pump();
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    pending.complete(response({
      'candidates': [stored],
    }));
    await tester.pumpAndSettle();
    expect(find.textContaining('no default settings'), findsOneWidget);
    expect(fieldValue('start_command'), './broken-start');

    await tester.ensureVisible(restore);
    await tester.tap(restore);
    await tester.pumpAndSettle();
    expect(scans, 2);
    expect(saves, 0);
    expect(fieldValue('start_command'), 'cd api && make dev');
    expect(fieldValue('build_command'), 'cd api && make build');
    expect(fieldValue('artifact_directory'), isEmpty);
    expect(find.text('Detected values filled in. Save to apply them.'),
        findsOneWidget);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(saves, 1);
    expect(stored['configuration']['start_command'], 'cd api && make dev');
    expect(stored['reason'], isEmpty);
    expect(stored['role'], 'API service');
    expect(find.byKey(const ValueKey('runtime-location-api-docker')),
        findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
      'failed saves keep the editor open and block duplicate submissions',
      (tester) async {
    final pending = Completer<http.Response>();
    var saves = 0;
    final client = BridgeClient(httpClient: MockClient((request) async {
      if (request.method == 'POST') {
        saves++;
        return pending.future;
      }
      return response({
        'targets': [target('api')],
        'runtimes': []
      });
    }));
    addTearDown(client.dispose);
    await tester.pumpWidget(app(client));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('runtime-target-menu-api')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rename'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const Key('runtime-target-name')), 'API service');
    await tester.tap(find.byKey(const Key('runtime-target-save')));
    await tester.pump();
    expect(saves, 1);
    expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('runtime-target-save')))
            .onPressed,
        isNull);
    pending.complete(http.Response(
        jsonEncode({'error': 'Could not save profile'}), 400,
        headers: {'content-type': 'application/json'}));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('runtime-target-name')), findsOneWidget);
    expect(find.textContaining('Could not save profile'), findsOneWidget);
    expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('runtime-target-save')))
            .onPressed,
        isNotNull);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
      'one click reviews commands and applies them while preserving Docker settings',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    var targets = <Map<String, dynamic>>[
      {
        'directory': 'api',
        'configuration': {'start_command': ''}
      },
      {
        'directory': 'client',
        'configuration': {'start_command': './custom-client'}
      },
    ];
    final proposal = [
      target('api'),
      targets[1],
      {
        'directory': 'shared',
        'reason': 'Shared library has no independent start command.',
        'configuration': {'start_command': ''}
      },
    ];
    final detection = Completer<http.Response>();
    var detections = 0;
    var starts = 0;
    Map<String, dynamic>? saved;
    final client = BridgeClient(httpClient: MockClient((request) async {
      if (request.url.path.endsWith('/runtime')) {
        expect(request.method, 'GET');
        return response({
          'preferences': {
            'locations': {'api': 'docker'}
          },
          'targets': targets,
          'runtimes': [if (starts > 0) runtime('api', phase: 'starting')]
        });
      }
      if (request.url.path.endsWith('/runtime/start')) {
        expect(request.method, 'POST');
        expect(jsonDecode(request.body), {'directory': 'api'});
        starts++;
        return response(runtime('api', phase: 'starting'));
      }
      if (request.url.path.endsWith('/environment/detect')) {
        detections++;
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        expect(body['agent'], true);
        expect(body['all_targets'], true);
        expect(body['runtime_review'], true);
        expect(body['current_targets'][1]['configuration']['start_command'],
            './custom-client');
        expect(body.containsKey('target_directory'), false);
        expect(body.containsKey('requirements'), false);
        return detection.future;
      }
      expect(request.url.path, '/v2/projects/p/environment');
      if (request.method == 'POST') {
        saved = jsonDecode(request.body) as Map<String, dynamic>;
        targets =
            (saved!['build_targets'] as List).cast<Map<String, dynamic>>();
        return response({'config': saved});
      }
      return response({
        'config': {
          'mode': 'image',
          'image': 'local/custom-image:latest',
          'dockerfile': 'FROM local/base',
          'build_targets': targets,
        }
      });
    }));
    addTearDown(client.dispose);
    await tester.pumpWidget(app(client));
    await tester.pumpAndSettle();
    expect(detections, 0);
    expect(find.text('./custom-client'), findsOneWidget);
    expect(find.byKey(const ValueKey('runtime-start-required-api')),
        findsOneWidget);
    expect(
        tester
            .widget<FilledButton>(
                find.byKey(const ValueKey('runtime-start-api')))
            .onPressed,
        isNull);
    await tester.tap(find.byKey(const Key('runtime-auto-configure')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(detections, 1);
    expect(
        find.descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(LinearProgressIndicator)),
        findsOneWidget);
    expect(saved, isNull);
    detection.complete(response({
      'targets': proposal,
      'reasoning': 'Configure the full project; shared is a library.',
    }));
    await tester.pumpAndSettle();
    expect(detections, 1);
    expect(saved, isNull);
    expect(find.text('Configure the full project; shared is a library.'),
        findsOneWidget);
    await tester.tap(find.byKey(const Key('runtime-agent-apply')));
    await tester.pumpAndSettle();
    expect(saved!['mode'], 'image');
    expect(saved!['image'], 'local/custom-image:latest');
    expect(saved!['dockerfile'], 'FROM local/base');
    expect(saved!['rebuild'], false);
    expect((saved!['build_targets'] as List).length, 3);
    expect((saved!['expected_runtime_targets'] as List).length, 2);
    expect(saved!['build_targets'][1]['configuration']['start_command'],
        './custom-client');
    expect(
        find.text('2 of 3 subprojects have a start command'), findsOneWidget);
    expect(
        find.byKey(const ValueKey('runtime-start-required-api')), findsNothing);
    expect(find.byKey(const ValueKey('runtime-location-api-docker')),
        findsOneWidget);
    expect(
        tester
            .widget<FilledButton>(
                find.byKey(const ValueKey('runtime-start-api')))
            .onPressed,
        isNotNull);
    expect(
        tester
            .widget<FilledButton>(
                find.byKey(const ValueKey('runtime-start-shared')))
            .onPressed,
        isNull);
    expect(find.text('Shared library has no independent start command.'),
        findsOneWidget);
    expect(starts, 0);
    await tester.tap(find.byKey(const ValueKey('runtime-start-api')));
    await tester.pumpAndSettle();
    expect(starts, 1);
    expect(
      tester.widget<Text>(find.byKey(const ValueKey('runtime-phase-api'))).data,
      'Starting',
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('auto-configuration errors remain visible after status polling',
      (tester) async {
    var saves = 0;
    var detections = 0;
    final client = BridgeClient(httpClient: MockClient((request) async {
      if (request.url.path.endsWith('/runtime')) {
        return response({
          'targets': [target('api')],
          'runtimes': []
        });
      }
      if (request.url.path.endsWith('/detect')) {
        detections++;
        return http.Response(jsonEncode({'error': 'No model configured'}), 400,
            headers: {'content-type': 'application/json'});
      }
      if (request.method == 'POST') saves++;
      return response({
        'config': {
          'build_targets': [target('api')]
        }
      });
    }));
    addTearDown(client.dispose);
    await tester.pumpWidget(app(client));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('runtime-auto-configure')));
    await tester.pumpAndSettle();
    expect(find.textContaining('No model configured'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(find.textContaining('No model configured'), findsOneWidget);
    expect(saves, 0);
    expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('runtime-agent-apply')))
            .onPressed,
        isNull);
    await tester.tap(find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Detect with Agent')));
    await tester.pumpAndSettle();
    expect(detections, 2);
    expect(saves, 0);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('discusses revisions before applying a command change',
      (tester) async {
    tester.view.physicalSize = const Size(390, 730);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final initial = target('api');
    var requests = 0;
    final client = BridgeClient(httpClient: MockClient((request) async {
      if (request.url.path.endsWith('/runtime')) {
        return response({
          'targets': [initial],
          'runtimes': []
        });
      }
      expect(request.url.path, '/v2/projects/p/environment/detect');
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      final requirements = body['requirements'] as String;
      requests++;
      if (requests == 1) {
        expect(requirements, 'Use make for the API');
        return response({
          'targets': [initial],
          'reasoning': 'Which Make target should start the API?',
        });
      }
      expect(jsonDecode(requirements)['latest_request'], 'Use the dev target');
      expect(requirements, contains('Which Make target'));
      return response({
        'targets': [
          {
            ...initial,
            'configuration': {'start_command': "cd 'api' && make dev"},
          },
        ],
        'reasoning': 'Use the dev target from the API Makefile.',
      });
    }));
    addTearDown(client.dispose);
    await tester.pumpWidget(app(client));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('runtime-discuss-commands')));
    await tester.pumpAndSettle();
    expect(requests, 0);
    final input = find.byKey(const Key('runtime-agent-message'));
    final send = find.byKey(const Key('runtime-agent-send'));
    await tester.enterText(input, 'Use make for the API');
    await tester.pump();
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(
        find.text('Which Make target should start the API?'), findsOneWidget);
    await tester.enterText(input, 'Use the dev target');
    await tester.pump();
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(requests, 2);
    expect(find.text("cd 'api' && make dev"), findsOneWidget);
    expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('runtime-agent-apply')))
            .onPressed,
        isNotNull);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    expect(find.text("cd 'api' && make dev"), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('location is saved per subproject and restored when reopening',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final locations = <String, String>{};
    var starts = 0;
    final client = BridgeClient(httpClient: MockClient((request) async {
      if (request.method == 'POST') {
        final body = jsonDecode(request.body) as Map<String, dynamic>;
        if (request.url.path.endsWith('/start')) {
          starts++;
          expect(body, {'directory': 'api'});
        } else {
          expect(request.url.path, '/v2/projects/p/runtime');
          locations[body['directory'] as String] = body['location'] as String;
        }
        return response({'saved': true});
      }
      return response({
        'preferences': {'locations': locations},
        'targets': [target('api'), target('client')],
        'runtimes': []
      });
    }));
    addTearDown(client.dispose);
    await tester.pumpWidget(app(client));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('runtime-location-api-host')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Acceptance Docker environment').last);
    await tester.pumpAndSettle();
    expect(locations, {'api': 'docker'});
    expect(find.byKey(const ValueKey('runtime-location-client-host')),
        findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(app(client));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('runtime-location-api-docker')),
        findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('runtime-start-api')));
    await tester.pumpAndSettle();
    expect(starts, 1);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets(
      'occupied and uncertain runtimes block duplicate starts and show their state',
      (tester) async {
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final client = BridgeClient(
        httpClient: MockClient((request) async => response({
              'preferences': {'locations': {}},
              'targets': [target('api'), target('client')],
              'runtimes': [
                runtime('api', occupied: true),
                runtime('client', phase: 'unknown')
              ]
            })));
    addTearDown(client.dispose);
    await tester.pumpWidget(app(client));
    await tester.pumpAndSettle();
    expect(find.text('Leased by Agent: other-agent'), findsOneWidget);
    expect(find.text('Unknown'), findsOneWidget);
    expect(
        tester
            .widget<FilledButton>(
                find.byKey(const ValueKey('runtime-start-api')))
            .onPressed,
        isNull);
    expect(
        tester
            .widget<OutlinedButton>(
                find.byKey(const ValueKey('runtime-stop-api')))
            .onPressed,
        isNull);
    expect(
        tester
            .widget<FilledButton>(
                find.byKey(const ValueKey('runtime-start-client')))
            .onPressed,
        isNull);
    await tester.tap(find.byKey(const ValueKey('runtime-target-menu-api')));
    await tester.pumpAndSettle();
    expect(
        tester
            .widget<PopupMenuItem<String>>(find.widgetWithText(
                PopupMenuItem<String>, 'Stop before deleting'))
            .enabled,
        false);
    expect(
        tester
            .widget<PopupMenuItem<String>>(
                find.widgetWithText(PopupMenuItem<String>, 'Rename'))
            .enabled,
        true);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });
}
