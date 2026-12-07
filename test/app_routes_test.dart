import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:omni_code/src/app_routes.dart';
import 'package:omni_code/src/bridge_client.dart';
import 'package:omni_code/src/providers/api_providers.dart';

void main() {
  group('AppRoutes', () {
    test('builds project and session paths using raw IDs', () {
      expect(AppRoutes.project('project-1'), '/projects/project-1');
      expect(
        AppRoutes.session('project-1', 'session-1'),
        '/projects/project-1/session-1',
      );
    });

    test('builds paths for IDs without project- prefix', () {
      expect(AppRoutes.project('alpha'), '/projects/alpha');
      expect(
        AppRoutes.session('alpha', 's-1'),
        '/projects/alpha/s-1',
      );
    });

    test('roundtrips project and session paths', () {
      final projectMatch = AppRoutes.parse('/projects/project-1');
      expect(projectMatch.kind, AppRouteKind.project);
      expect(projectMatch.projectId, 'project-1');

      final sessionMatch = AppRoutes.parse('/projects/project-1/session-1');
      expect(sessionMatch.kind, AppRouteKind.session);
      expect(sessionMatch.projectId, 'project-1');
      expect(sessionMatch.sessionId, 'session-1');
    });

    test('roundtrips IDs without project- prefix', () {
      final projectMatch = AppRoutes.parse('/projects/alpha');
      expect(projectMatch.kind, AppRouteKind.project);
      expect(projectMatch.projectId, 'alpha');

      final sessionMatch = AppRoutes.parse('/projects/alpha/s-1');
      expect(sessionMatch.kind, AppRouteKind.session);
      expect(sessionMatch.projectId, 'alpha');
      expect(sessionMatch.sessionId, 's-1');
    });

    test('parses root and settings paths', () {
      expect(AppRoutes.parse('/').kind, AppRouteKind.home);
      expect(AppRoutes.parse('/projects').kind, AppRouteKind.projects);
      expect(AppRoutes.parse('/settings').kind, AppRouteKind.settings);
      expect(AppRoutes.parse('/plugins').kind, AppRouteKind.plugins);
      expect(AppRoutes.parse(AppRoutes.statistics).kind,
          AppRouteKind.statistics);
      expect(AppRoutes.parse(AppRoutes.scheduledTasks).kind,
          AppRouteKind.scheduledTasks);
    });

    test('parses legacy session paths with sessions segment', () {
      final sessionMatch = AppRoutes.parse(
        '/projects/project-1/sessions/session-1',
      );
      expect(sessionMatch.kind, AppRouteKind.session);
      expect(sessionMatch.projectId, 'project-1');
      expect(sessionMatch.sessionId, 'session-1');
    });

    test('decodes escaped path segments', () {
      final roundTrip =
          AppRoutes.parse(AppRoutes.session('a/b?', 'one%2Ftwo#'));
      expect(roundTrip.projectId, 'a/b?');
      expect(roundTrip.sessionId, 'one%2Ftwo#');
      final match = AppRoutes.parse(
        '/projects/abc%20def/session%2Fone',
      );
      expect(match.kind, AppRouteKind.session);
      expect(match.projectId, 'abc def');
      expect(match.sessionId, 'session/one');
    });
  });

  test('an empty new session route reloads with its own project only',
      () async {
    const id = 'first-work-blank';
    final client = BridgeClient(httpClient: MockClient((request) async {
      expect(request.url.path, '/v2/sessions/$id');
      return http.Response(
          jsonEncode({
            'data': {
              'session': {
                'id': id,
                'project_id': 'alpha',
                'title': 'New session',
                'agent': 'codex',
                'status': 'idle',
                'unread_count': 0,
                'updated_at': '2026-05-09T10:00:00Z',
              },
            },
          }),
          200,
          headers: {'content-type': 'application/json'});
    }));
    final container = ProviderContainer(
        overrides: [bridgeClientProvider.overrideWithValue(client)]);
    addTearDown(() {
      container.dispose();
      client.dispose();
    });

    final session = await container
        .read(sessionProvider((projectId: 'alpha', sessionId: id)).future);
    expect(session.id, id);
    await expectLater(
        container
            .read(sessionProvider((projectId: 'beta', sessionId: id)).future),
        throwsStateError);
  });
}
