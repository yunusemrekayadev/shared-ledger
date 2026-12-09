import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_ledger/core/config.dart';
import 'package:shared_ledger/core/preferences.dart';
import 'package:shared_ledger/main.dart';

import 'support/memory_store.dart';

Future<void> _mount(WidgetTester tester) async {
  await tester.binding.setSurfaceSize(const Size(455, 895));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sessionStoreProvider.overrideWithValue(MemoryStore()),
        preferencesStoreProvider.overrideWithValue((key, value) async {}),
      ],
      child: const SharedLedgerApp(),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tapScroll(WidgetTester tester, Finder finder) async {
  final scrollable = find.byType(Scrollable).first;
  await tester.scrollUntilVisible(finder, 120, scrollable: scrollable);
  await Scrollable.ensureVisible(tester.element(finder), alignment: .5);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('exact shares must add up before an expense can be saved', (
    tester,
  ) async {
    await _mount(tester);
    await tester.tap(find.byKey(const Key('new-expense')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('expense-name')),
      'Picnic supplies',
    );
    await tester.enterText(find.byKey(const Key('expense-amount')), '43,51');
    await _tapScroll(tester, find.text('Exact amounts'));
    await tester.enterText(find.byKey(const Key('share-0')), '20');
    final submit = find.byKey(const Key('save-expense'));
    await _tapScroll(tester, submit);
    expect(
      find.text('Enter valid shares that add up to the expense total.'),
      findsOneWidget,
    );
    final share = find.byKey(const Key('share-1'));
    await Scrollable.ensureVisible(tester.element(share), alignment: .5);
    await tester.enterText(share, '23.51');
    await _tapScroll(tester, submit);
    expect(find.text('Picnic supplies'), findsOneWidget);
  });

  testWidgets(
    'changes language and theme and shows stale read-only data offline',
    (tester) async {
      await _mount(tester);
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('System'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dark').last);
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.text('Settings'))).brightness,
        Brightness.dark,
      );
      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Türkçe').last);
      await tester.pumpAndSettle();
      expect(find.text('Ayarlar'), findsOneWidget);
      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('Pay Defteri'), findsOneWidget);
      expect(find.text('Aegean Weekend'), findsOneWidget);
      expect(
        find.text(
          'Son kaydedilen defter gösteriliyor. Değişiklik yapmak için bağlanın.',
        ),
        findsOneWidget,
      );
      final add = tester.widget<FilledButton>(
        find.byKey(const Key('new-expense')),
      );
      expect(add.onPressed, isNull);
    },
  );
}
