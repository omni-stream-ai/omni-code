import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:omni_code/l10n/generated/app_localizations.dart';
import 'package:omni_code/src/bridge_client.dart';
import 'package:omni_code/src/models.dart';
import 'package:omni_code/src/widgets/direct_request_status.dart';

class _RequestClient extends BridgeClient {
  bool failWithdrawal = true;
  int withdrawals = 0;
  String status = 'pending';

  @override
  Future<ClientAuthRequest> checkClientAuthStatus(String requestId) async =>
      ClientAuthRequest(
          requestId: requestId,
          status: status,
          createdAt: DateTime.utc(2026, 11, 28, 12));

  @override
  Future<ClientAuthRequest> withdrawClientAuthRequest(String requestId) async {
    withdrawals++;
    if (failWithdrawal) throw StateError('No confirmation');
    return ClientAuthRequest(requestId: requestId, status: 'withdrawn');
  }
}

void main() {
  testWidgets('uncertain withdrawal recovers by reading, never resending',
      (tester) async {
    final client = _RequestClient();
    await tester.pumpWidget(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
            body: DirectRequestStatus(
                client: client, requestId: 'direct-request'))));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Withdraw request'));
    await tester.pumpAndSettle();
    expect(find.text('Awaiting approval'), findsNothing);
    client.status = 'approved';
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(find.text('Approved'), findsOneWidget);
    expect(client.withdrawals, 1);
  });
  testWidgets('withdrawal needs confirmation and uncertainty requires refresh',
      (tester) async {
    final client = _RequestClient();
    await tester.pumpWidget(MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
          body:
              DirectRequestStatus(client: client, requestId: 'direct-request')),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('Expires at'), findsOneWidget);
    await tester.tap(find.text('Withdraw request'));
    await tester.pumpAndSettle();
    expect(find.text('Withdrawn'), findsNothing);
    expect(
        find.text('Status not confirmed. Refresh to check.'), findsOneWidget);
    await tester.tap(find.text('Refresh'));
    await tester.pumpAndSettle();
    client.failWithdrawal = false;
    await tester.tap(find.text('Withdraw request'));
    await tester.pumpAndSettle();
    expect(find.text('Withdrawn'), findsOneWidget);
    expect(find.text('Withdraw request'), findsNothing);
  });
}
