import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_ledger/features/ledger/presentation/widgets.dart';
import 'package:shared_ledger/main.dart' as app;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('adds an expense and records a repayment', (tester) async {
    await app.main();
    await tester.pumpAndSettle(const Duration(milliseconds: 100));
    final create = find.text('Create a group');
    if (create.evaluate().isNotEmpty) {
      await tester.tap(create);
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('group-name')),
        'Family Weekend',
      );
      await tester.enterText(
        find.byKey(const Key('group-members')),
        'Deniz\nMaya',
      );
      await _tapScroll(tester, find.byKey(const Key('group-submit')));
    }
    final add = find.byKey(const Key('new-expense'));
    await _waitFor(tester, add);
    await tester.tap(add);
    await tester.pumpAndSettle();
    final name = 'Cafe ${DateTime.now().microsecondsSinceEpoch}';
    await tester.enterText(find.byKey(const Key('expense-name')), name);
    await tester.enterText(find.byKey(const Key('expense-amount')), '42.00');
    await _tapScroll(tester, find.byKey(const Key('save-expense')));
    await _waitFor(tester, find.text(name));
    await tester.tap(find.text('Balances'));
    await tester.pumpAndSettle();
    await _tapScroll(tester, find.text('Record').first);
    await tester.tap(find.byKey(const Key('repay-confirm')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Activity'));
    await tester.pumpAndSettle();
    await _waitFor(tester, find.text('Repayment'));
  });
}

Future<void> _tapScroll(WidgetTester tester, Finder target) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  final pageScroll = find
      .descendant(of: find.byType(PageBody), matching: find.byType(Scrollable))
      .first;
  final visible = target.hitTestable();
  for (var attempt = 0; attempt < 20 && visible.evaluate().isEmpty; attempt++) {
    await tester.drag(pageScroll, const Offset(0, -90));
    await tester.pumpAndSettle();
  }
  expect(visible, findsOneWidget);
  await tester.tap(visible);
  await tester.pumpAndSettle();
}

Future<void> _waitFor(WidgetTester tester, Finder target) async {
  for (var attempt = 0; attempt < 60 && target.evaluate().isEmpty; attempt++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
  expect(target, findsWidgets);
}
