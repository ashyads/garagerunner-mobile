import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garagerunner_mobile/core/theme/app_theme.dart';
import 'package:garagerunner_mobile/garage/inventory/batch_ledger_screen.dart';
import 'package:garagerunner_mobile/garage/inventory/inventory_data.dart';
import 'package:garagerunner_mobile/garage/inventory/inventory_screen.dart'
    show CountTabs;
import 'package:intl/date_symbol_data_local.dart';

import 'support/garage_data.dart';

void main() {
  setUpAll(() => initializeDateFormatting('en_IN'));

  test('ledger rows: status, value and Use First follow the dashboard', () {
    final c = ProviderContainer(overrides: [garageDataOverride]);
    addTearDown(c.dispose);
    final rows = ledgerRows(c.read(inventoryStore), c.read(grnNumbersProvider));
    expect(rows, hasLength(20));
    int count(BatchStatus s) => rows.where((r) => r.status == s).length;
    expect(count(BatchStatus.active), 15);
    expect(count(BatchStatus.expiring), 2);
    expect(count(BatchStatus.depleted), 3);
    final live = rows.where((r) => r.status != BatchStatus.depleted);
    expect(live.fold(0.0, (s, r) => s + r.value), closeTo(182150, 0.5));

    // The earliest-expiring usable batch of each product with two or more.
    expect(
      {
        for (final r in rows)
          if (r.fefo) r.batch.batchNo,
      },
      {'BFL-2607-C', 'OIL-2608-B', 'CLT-2608-G', 'FLT-2609-O', 'FLT-2609-A'},
    );
    final opening = rows.where((r) => r.grnNo == null);
    expect(opening.every((r) => r.batch.grnId == null), isTrue);
    final oil = rows.firstWhere((r) => r.batch.batchNo == 'OIL-2611-K');
    expect(oil.grnNo, startsWith('GRN-'));
    expect(oil.used, 4);
  });

  Future<void> pump(
    WidgetTester tester, {
    String title = 'Batch Ledger',
  }) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [garageDataOverride],
        child: MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(body: BatchLedgerScreen(title: title)),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('tabs and search narrow the batches; a card opens the item', (
    tester,
  ) async {
    await pump(tester);
    expect(find.text('Batch Ledger'), findsOneWidget);
    expect(find.text('20 BATCHES'), findsOneWidget);

    final expiring = find.descendant(
      of: find.byType(CountTabs<BatchStatus?>),
      matching: find.text('Expiring'),
    );
    await tester.ensureVisible(expiring);
    await tester.pumpAndSettle();
    await tester.tap(expiring);
    await tester.pumpAndSettle();
    expect(find.text('2 BATCHES'), findsOneWidget);
    expect(find.text('Brake Fluid DOT 4 (500 Ml)'), findsOneWidget);
    expect(find.text('Use First'), findsNWidgets(2));

    final all = find.text('All').first;
    await tester.ensureVisible(all);
    await tester.pumpAndSettle();
    await tester.tap(all);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'OIL-2611');
    await tester.pumpAndSettle();
    expect(find.text('1 BATCH'), findsOneWidget);
    await tester.tap(find.text('Engine Oil 5W-30 (3.5 L)'));
    await tester.pumpAndSettle();
    expect(find.text('Item Details'), findsOneWidget);
  });

  testWidgets('Inventory Report is the same page under its own name', (
    tester,
  ) async {
    await pump(tester, title: 'Inventory Report');
    expect(find.text('Inventory Report'), findsOneWidget);
    expect(find.text('20 BATCHES'), findsOneWidget);
  });
}
