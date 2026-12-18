import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garagerunner_mobile/core/theme/app_theme.dart';
import 'package:garagerunner_mobile/core/widgets/app_button.dart';
import 'package:garagerunner_mobile/garage/data/garage_models.dart';
import 'package:garagerunner_mobile/garage/inventory/inventory_data.dart';
import 'package:garagerunner_mobile/garage/inventory/inventory_screen.dart';
import 'package:garagerunner_mobile/garage/invoices/garage_invoices.dart';
import 'package:garagerunner_mobile/garage/returns/garage_returns.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'support/garage_data.dart';

Future<void> _tapIn(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() => initializeDateFormatting('en_IN'));

  test('stock follows the dashboard: counts, value, batch status', () {
    final c = ProviderContainer(overrides: [garageDataOverride]);
    addTearDown(c.dispose);
    final inv = c.read(inventoryStore);
    expect(inv.products, hasLength(15));
    final live = inv.products.where((p) => !p.archived).toList();
    expect(live, hasLength(14));
    int count(StockStatus s) =>
        live.where((p) => inv.stockOf(p).status == s).length;
    expect(count(StockStatus.inStock), 11);
    expect(count(StockStatus.low), 1);
    expect(count(StockStatus.out), 2);
    final value = live.fold(0.0, (s, p) => s + inv.stockOf(p).value);
    expect(value, closeTo(182150, 0.5));
    expect(lakhs(value, formatInr), '₹1.8L');

    final oil = inv.product('P-01')!;
    final s = inv.stockOf(oil);
    expect(s.qty, 24);
    expect(qtyText(s.qty, oil.dispenseUom), '24 Cans');
    expect(qtyText(1, 'Can'), '1 Can');
    // The archived coolant's batch ran out and expired.
    final old = inv.batchesOf('P-15').single;
    expect(inv.batchStatus(old), BatchStatus.depleted);
  });

  test('the movement log adds up to the stock on hand', () {
    final c = ProviderContainer(overrides: [garageDataOverride]);
    addTearDown(c.dispose);
    final inv = c.read(inventoryStore);
    for (final p in inv.products) {
      final moves = movementsOf(
        p,
        inv,
        bills: c.read(garageBillsProvider),
        returns: c.read(garageReturnsStore),
        grnNumbers: c.read(grnNumbersProvider),
      );
      // As on the web: stock the log can't explain is put down to job
      // cards, so the log never shows more than is on hand.
      final net = moves.fold(0.0, (s, m) => s + m.qty);
      expect(net, lessThanOrEqualTo(inv.stockOf(p).qty + 0.01), reason: p.name);
    }
    final oil = inv.product('P-01')!;
    final moves = movementsOf(
      oil,
      inv,
      bills: c.read(garageBillsProvider),
      returns: c.read(garageReturnsStore),
      grnNumbers: c.read(grnNumbersProvider),
    );
    expect(moves.where((m) => m.type == MoveType.sold), isNotEmpty);
    expect(moves.first.at.isAfter(moves.last.at), isTrue);
  });

  test('a new product with opening stock gets its own batch', () {
    final c = ProviderContainer(overrides: [garageDataOverride]);
    addTearDown(c.dispose);
    final store = c.read(inventoryStore.notifier);
    final id = store.nextId();
    expect(id, 'P-16');
    store.add(
      Product(
        id: id,
        code: 'HRN-12V',
        name: 'Horn 12V',
        brand: 'Bosch',
        categories: const ['Electrical'],
        hsn: '85123010',
        tags: const [],
        packUom: 'Box',
        dispenseUom: 'Piece',
        unitsPerPack: 2,
        purchase: 600,
        selling: 450,
        mrp: 500,
        gst: 18,
        saleEnabled: true,
        ledger: 'gst',
        critical: 3,
        createdOn: DateTime(2026, 12, 6),
      ),
      openingQty: 4,
      openingRate: 600,
    );
    final inv = c.read(inventoryStore);
    expect(inv.products.first.id, id);
    final s = inv.stockOf(inv.products.first);
    expect(s.qty, 4);
    expect(s.status, StockStatus.inStock);
    expect(s.value, closeTo(1200, 0.01));
    expect(inv.batchesOf(id).single.batchNo, 'HRN-OPEN');
  });

  Future<void> pumpList(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [garageDataOverride],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: InventoryScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('tabs, search and archive with undo', (tester) async {
    await pumpList(tester);
    expect(find.text('Master Inventory'), findsOneWidget);
    expect(find.text('14 ITEMS'), findsOneWidget);

    await _tapIn(tester, find.text('Out of Stock').last);
    expect(find.text('2 ITEMS'), findsOneWidget);
    expect(find.text('Front wheel bearing'), findsOneWidget);

    await _tapIn(tester, find.text('Archived').first);
    expect(find.text('Coolant green (old stock)'), findsOneWidget);

    await _tapIn(tester, find.text('All').first);
    await tester.enterText(find.byType(TextField).first, 'brembo');
    await tester.pumpAndSettle();
    expect(find.text('1 ITEM'), findsOneWidget);
    expect(find.text('Front Brake Pads (Set)'), findsOneWidget);

    await tester.tap(find.byTooltip('Options for Front Brake Pads (Set)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Archive'));
    await tester.pumpAndSettle();
    expect(find.text('0 ITEMS'), findsOneWidget);
    expect(find.textContaining('archived'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('1 ITEM'), findsOneWidget);
  });

  testWidgets('a card opens the item; New Product checks and saves', (
    tester,
  ) async {
    await pumpList(tester);
    await tester.scrollUntilVisible(
      find.text('Timing belt kit'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Timing belt kit'));
    await tester.pumpAndSettle();
    expect(find.text('Item Details'), findsOneWidget);
    expect(find.text('Low · Reorder soon'), findsOneWidget);
    // The tabs sit under the gauge, built once scrolled to
    await tester.scrollUntilVisible(
      find.text('Overview'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await _tapIn(tester, find.text('Overview'));
    expect(find.text('Auto Procure · GST Ledger'), findsOneWidget);
    Navigator.of(tester.element(find.text('Item Details'))).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(AppButton, 'New Product'));
    await tester.pumpAndSettle();
    expect(find.text('Add New Product'), findsOneWidget);
    expect(find.text('Fill 9 required fields to save'), findsOneWidget);
    await tester.tap(find.widgetWithText(AppButton, 'Save Product'));
    await tester.pumpAndSettle();
    expect(find.text('Product Name is required'), findsOneWidget);
  });
}
