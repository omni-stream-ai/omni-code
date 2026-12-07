import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:omni_code/l10n/generated/app_localizations.dart';
import 'package:omni_code/src/widgets/reply_recovery_card.dart';

void main() {
  testWidgets('manual retry changes the same card to fetching', (tester) async {
    var attempts = 0;
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('zh'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: StatefulBuilder(
          builder: (context, setState) => ReplyRecoveryCard(
            nextAttempt: attempts == 0 ? deadline : null,
            onRetry: () => setState(() => attempts++),
          ),
        ),
      ),
    ));

    expect(find.textContaining('秒后再试'), findsOneWidget);
    await tester.tap(find.text('立即重试'));
    await tester.pump();
    expect(attempts, 1);
    expect(find.text('正在重新获取…'), findsOneWidget);
    expect(find.text('立即重试'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
