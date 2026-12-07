import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:omni_code/l10n/generated/app_localizations.dart';
import 'package:omni_code/src/bridge_client.dart';
import 'package:omni_code/src/models.dart';
import 'package:omni_code/src/settings/app_settings.dart';
import 'package:omni_code/src/widgets/default_session_options.dart';

void main() {
  testWidgets(
      'a usable saved choice is reused and an explicit choice overrides it',
      (tester) async {
    final client = _OptionsClient();
    addTearDown(client.dispose);
    final settings = appSettingsController.settings;
    addTearDown(() => appSettingsController.debugReplaceSettings(settings));
    appSettingsController.debugReplaceSettings(
      settings.copyWith(defaultSessionOptionsByBridge: {
        settings.connectionUrl: (
          agent: 'codex',
          provider: 'primary',
          model: 'current'
        ),
      }),
    );
    DefaultSessionOptions? result;
    await tester.pumpWidget(_harness((context) async {
      result = await resolveNewSessionOptions(context,
          client: client, projectId: 'alpha');
    }));
    await tester.tap(find.text('Resolve'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(result, (agent: 'codex', provider: 'primary', model: 'current'));

    await tester.pumpWidget(_harness((context) async {
      result = await resolveNewSessionOptions(
        context,
        client: client,
        projectId: 'alpha',
        explicitOptions: (null, 'pi', null, null, null),
      );
    }));
    await tester.tap(find.text('Resolve'));
    await tester.pumpAndSettle();
    expect(result, (agent: 'pi', provider: null, model: null));
  });

  testWidgets('a removed model must be replaced through explicit confirmation',
      (tester) async {
    final client = _OptionsClient();
    addTearDown(client.dispose);
    final settings = appSettingsController.settings;
    addTearDown(() => appSettingsController.debugReplaceSettings(settings));
    appSettingsController.debugReplaceSettings(
      settings.copyWith(defaultSessionOptionsByBridge: {
        settings.connectionUrl: (
          agent: 'codex',
          provider: 'primary',
          model: 'removed'
        ),
      }),
    );
    DefaultSessionOptions? result;
    await tester.pumpWidget(_harness((context) async {
      result = await resolveNewSessionOptions(context,
          client: client, projectId: 'alpha');
    }));
    await tester.tap(find.text('Resolve'));
    await tester.pumpAndSettle();
    expect(result, isNull);
    expect(find.textContaining('is unavailable. Choose a replacement'),
        findsOneWidget);
    final useSelection =
        find.widgetWithText(FilledButton, 'Use this selection');
    expect(tester.widget<FilledButton>(useSelection).onPressed, isNull);

    final modelPicker = find.byKey(const Key('new-session-model-selector'));
    await tester.tap(modelPicker);
    await tester.pumpAndSettle();
    await tester.tap(find.text('current').last);
    await tester.pumpAndSettle();
    expect(result, isNull);
    await tester.tap(useSelection);
    await tester.pumpAndSettle();
    expect(result, (agent: 'codex', provider: 'primary', model: 'current'));
    expect(
        appSettingsController.settings.defaultSessionOptions?.model, 'removed');
  });
}

Widget _harness(Future<void> Function(BuildContext) resolve) => MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Builder(
          builder: (context) => FilledButton(
            onPressed: () => resolve(context),
            child: const Text('Resolve'),
          ),
        ),
      ),
    );

class _OptionsClient extends BridgeClient {
  @override
  Future<List<AgentSummary>> listAgents({bool forceRefresh = false}) async => [
        const AgentSummary(
          descriptor: AgentDescriptor(
              id: 'codex', label: 'Codex', defaultSelected: true),
          installed: true,
          installHint: '',
        ),
        const AgentSummary(
          descriptor: AgentDescriptor(id: 'pi', label: 'Pi'),
          installed: true,
          installHint: '',
        ),
      ];

  @override
  Future<List<ModelProviderConfig>> getModelProviders() async => [
        const ModelProviderConfig(
          id: 'primary',
          name: 'Primary',
          baseUrl: 'https://example.test/v1',
          model: 'removed',
        ),
      ];

  @override
  Future<List<String>> getProviderModels(ModelProviderConfig provider) async =>
      ['current'];
}
