import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garagerunner_mobile/core/theme/app_theme.dart';
import 'package:garagerunner_mobile/garage/inventory/csv_export.dart';
import 'package:garagerunner_mobile/garage/inventory/grn_form.dart';
import 'package:garagerunner_mobile/garage/inventory/grn_scan.dart';
import 'package:garagerunner_mobile/garage/inventory/inventory_data.dart';
import 'package:garagerunner_mobile/garage/inventory/inventory_screen.dart';
import 'package:garagerunner_mobile/garage/inventory/procurement_data.dart';
import 'package:garagerunner_mobile/garage/inventory/product_import.dart';

import 'support/garage_data.dart';

// The buttons that were "coming soon" on Master Inventory and GRNs: Export,
// Import, Manage Categories and Scan GRN, as the dashboard has them.

ProviderContainer _container() {
  final c = ProviderContainer(overrides: [garageDataOverride]);
  addTearDown(c.dispose);
  return c;
}

Future<ProviderContainer> _pump(WidgetTester tester, Widget home) async {
  tester.view.physicalSize = const Size(1084, 2412);
  tester.view.devicePixelRatio = 2.625;
  addTearDown(tester.view.reset);
  final c = _container();
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: c,
      child: MaterialApp(theme: AppTheme.light, home: home),
    ),
  );
  await tester.pumpAndSettle();
  return c;
}

const _gst = [0.0, 5.0, 12.0, 18.0, 28.0];

void main() {
  test('CSV is quoted as the web writes it and reads back', () {
    final csv = csvOf([
      ['Code', 'Name'],
      ['A-1', 'Pads, "front"'],
      ['B-2', 'Two\nlines'],
    ]);
    expect(csv, 'Code,Name\nA-1,"Pads, ""front"""\nB-2,"Two\nlines"');
    expect(parseCsv('﻿$csv\r\n\r\n'), [
      ['Code', 'Name'],
      ['A-1', 'Pads, "front"'],
      ['B-2', 'Two\nlines'],
    ]);
    expect(csvNum(18), '18');
    expect(csvNum(2.5), '2.5');
  });

  test('Import adds new codes with opening stock and updates known ones', () {
    final c = _container();
    final inv = c.read(inventoryStore);
    final stockBefore = inv.batches
        .where((b) => b.productId == 'P-02')
        .fold(0.0, (s, b) => s + b.current);
    final plan = planImport(
      [
        importColumns.join(','),
        'BRK-PAD-R08,rear brake pads (set),"Brakes, Body Parts",Brembo,'
            '87083000,6,1450,1900,28%,2100,Set,Set,1',
        'flt-oil-118,Oil Filter,Filters,Bosch,84212300,99,2100,395,18%,420,'
            'Box,Piece,10',
        'BAD-ROW,,Brakes,,,,,500,7%,400,,,',
        'BRK-PAD-R08,Again,Brakes,,,,,10,18,20,,,',
      ].join('\n'),
      inv,
      _gst,
    );
    expect(plan.error, isNull);
    expect(
      [for (final r in plan.rows) (r.line, r.action)],
      [
        (2, ImportAction.add),
        (3, ImportAction.update),
        (4, ImportAction.error),
        (5, ImportAction.error),
      ],
    );
    expect(plan.rows[2].errors, [
      'Product Name is required',
      'Selling Price is above MRP',
      'GST must be one of 0, 5, 12, 18, 28%',
    ]);
    expect(plan.rows[3].errors, ['Code appears twice in the file']);

    final done = applyImport(c.read(inventoryStore.notifier), plan.rows);
    expect((done.added, done.updated), (1, 1));
    final now = c.read(inventoryStore);
    final pads = now.products.firstWhere((p) => p.code == 'BRK-PAD-R08');
    expect(pads.name, 'Rear Brake Pads (Set)');
    expect(pads.categories, ['Brakes', 'Body Parts']);
    expect(now.categories, contains('Body Parts'));
    expect(pads.ledger, 'gst');
    final opening = now.batches.where((b) => b.productId == pads.id).single;
    expect((opening.batchNo, opening.current), ('BRK-OPEN', 6));
    // The known code takes the new price; its stock stays as it was.
    final oil = now.products.firstWhere((p) => p.id == 'P-02');
    expect(oil.selling, 395);
    expect(
      now.batches
          .where((b) => b.productId == 'P-02')
          .fold(0.0, (s, b) => s + b.current),
      stockBefore,
    );
  });

  test('Import refuses a file without the needed columns', () {
    final c = _container();
    final plan = planImport('Name,Price\nX,1', c.read(inventoryStore), _gst);
    expect(
      plan.error,
      'Missing columns: Code, Product Name, Selling Price, MRP. '
      'Use the template.',
    );
  });

  test('categories rename onto their products and delete once unused', () {
    final c = _container();
    final store = c.read(inventoryStore.notifier);
    store.saveCategory(
      'Oils & Fluids',
      const CategoryInfo(gst: 18, hsn: '2710'),
      from: 'Lubricants',
    );
    store.saveCategory('Coolants', const CategoryInfo(parent: 'Oils & Fluids'));
    var inv = c.read(inventoryStore);
    expect(inv.categories.first, 'Oils & Fluids');
    expect(inv.categoryCount('Oils & Fluids'), 4);
    expect(inv.categoryCount('Lubricants'), 0);
    expect(inv.orderedCategories.take(2).toList(), [
      (name: 'Oils & Fluids', child: false),
      (name: 'Coolants', child: true),
    ]);
    // Used by products, or a parent: kept.
    expect(store.deleteCategory('Filters'), isFalse);
    expect(store.deleteCategory('Oils & Fluids'), isFalse);
    expect(store.deleteCategory('Coolants'), isTrue);
    inv = c.read(inventoryStore);
    expect(inv.categories, isNot(contains('Coolants')));
    expect(inv.categoryInfo['Oils & Fluids']?.hsn, '2710');
  });

  test('Scan GRN reads a draft: the item first, one line unmatched', () {
    final c = _container();
    final proc = c.read(procurementProvider);
    final s = extractInvoice(proc, id: 1, images: 2, preferProductId: 'P-07');
    expect(s.supplierId, proc.suppliers.first.id);
    expect(s.lines, hasLength(4));
    expect(s.lines.first.productId, 'P-07');
    expect(s.lines.last.productId, isNull);
    expect(s.invoiceDate, '2026-12-05');
    expect(s.lines.first.batchNo, startsWith('BAT-2612-A1'));
    expect(c.read(scanUsageProvider).remaining, 18);
    c.read(scanUsageProvider.notifier).take();
    expect(c.read(scanUsageProvider).remaining, 17);
  });

  testWidgets('Master Inventory menu has Export, Import and categories', (
    tester,
  ) async {
    await _pump(tester, const Scaffold(body: InventoryScreen()));
    expect(find.text('Export is coming soon'), findsNothing);
    final more = find.byTooltip('More');
    await tester.tap(more.first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Manage Categories'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        '9 categories · used to group products and fill GST '
        'and HSN on new ones',
      ),
      findsOneWidget,
    );
    expect(find.text('Add Category'), findsOneWidget);
  });

  testWidgets('a scanned draft opens for review with the invoice lines', (
    tester,
  ) async {
    final c = await _pump(tester, const SizedBox());
    final scan = extractInvoice(c.read(procurementProvider), id: 1, images: 2);
    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    nav.push(
      MaterialPageRoute<void>(builder: (_) => GrnFormScreen(scanned: scan)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Review Scanned GRN'), findsOneWidget);
    expect(find.text('Scanned draft — review required'), findsOneWidget);
    expect(
      find.text('2 images · 4 extracted lines · 1 scan used'),
      findsOneWidget,
    );
    expect(find.textContaining('could not be matched safely'), findsOneWidget);
    expect(find.text('Create GRN'), findsOneWidget);
  });
}
