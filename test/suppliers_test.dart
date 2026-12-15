import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garagerunner_mobile/core/theme/app_theme.dart';
import 'package:garagerunner_mobile/core/widgets/app_button.dart';
import 'package:garagerunner_mobile/garage/inventory/inventory_data.dart';
import 'package:garagerunner_mobile/garage/inventory/inventory_screen.dart'
    show CountTabs;
import 'package:garagerunner_mobile/garage/inventory/procurement_data.dart';
import 'package:garagerunner_mobile/garage/inventory/suppliers_screen.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'support/garage_data.dart';

void main() {
  setUpAll(() => initializeDateFormatting('en_IN'));

  test('supplier totals follow the dashboard', () {
    final c = ProviderContainer(overrides: [garageDataOverride]);
    addTearDown(c.dispose);
    final p = c.read(procurementProvider);
    expect(p.suppliers, hasLength(5));

    final bosch = p.supplierStats(1);
    expect(bosch.billed, 39386);
    expect(bosch.paid, 37176);
    expect(bosch.debitNotes, 2210);
    expect(bosch.outstanding, 0);
    expect(bosch.status, SupplierPay.paid);
    expect(p.poStatus(bosch.pos.single), PoStatus.received);

    final castrol = p.supplierStats(2);
    expect(castrol.outstanding, 33437);
    expect(castrol.status, SupplierPay.partial);
    expect(castrol.pending, closeTo(60633.12, 0.01));

    final minda = p.supplierStats(3);
    expect(minda.outstanding, 79632);
    expect(minda.status, SupplierPay.due);
    expect(minda.pending, closeTo(11008, 0.01));
    expect(p.poStatus(minda.pos.single), PoStatus.partial);

    expect(p.supplierStats(4).poValue, closeTo(27520, 0.01));
    expect(
      [for (final po in p.openPurchaseOrders) po.no],
      ['PO-0010', 'PO-0009'],
    );
    // Every sample supplier has a PO or a GRN, so none can go.
    expect(p.suppliers.any((s) => p.canDeleteSupplier(s.id)), isFalse);
  });

  test('a rename follows into GRNs and batches', () {
    final c = ProviderContainer(overrides: [garageDataOverride]);
    addTearDown(c.dispose);
    final bosch = c.read(procurementProvider).supplier(1)!;
    c
        .read(procurementStore.notifier)
        .updateSupplier(
          Supplier(
            id: 1,
            name: 'Bosch Car Service',
            gstRegistered: true,
            gstin: bosch.gstin,
            createdOn: '',
          ),
        );
    final p = c.read(procurementProvider);
    expect(p.supplier(1)!.name, 'Bosch Car Service');
    expect(p.supplier(1)!.createdOn, bosch.createdOn);
    expect(p.grns.firstWhere((g) => g.id == 118).supplier, 'Bosch Car Service');
    final inv = c.read(inventoryStore);
    expect(
      inv.batches.where((b) => b.supplier == 'Bosch Car Service'),
      isNotEmpty,
    );
    expect(inv.batches.where((b) => b.supplier == bosch.name), isEmpty);
    // The totals still find its GRNs.
    expect(p.supplierStats(1).billed, 39386);
  });

  Future<void> pump(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [garageDataOverride],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: SuppliersScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tapIn(WidgetTester tester, Finder f) async {
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  testWidgets('tabs and search; a card opens the supplier', (tester) async {
    await pump(tester);
    expect(find.text('5 SUPPLIERS'), findsOneWidget);
    await tapIn(
      tester,
      find.descendant(
        of: find.byType(CountTabs<SupplierPay?>),
        matching: find.text('Due'),
      ),
    );
    expect(find.text('1 SUPPLIER'), findsOneWidget);
    expect(find.text('Minda Filters & Electricals'), findsOneWidget);

    await tapIn(
      tester,
      find.descendant(
        of: find.byType(CountTabs<SupplierPay?>),
        matching: find.text('All'),
      ),
    );
    await tester.enterText(find.byType(TextField).first, 'faridabad');
    await tester.pumpAndSettle();
    expect(find.text('1 SUPPLIER'), findsOneWidget);

    await tester.tap(find.text('Minda Filters & Electricals'));
    await tester.pumpAndSettle();
    expect(find.text('Supplier Details'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('GRN-124'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('GRN-124'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('PO-0009'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('PO-0009'), findsOneWidget);
  });

  testWidgets('Delete is refused while a supplier has history', (tester) async {
    await pump(tester);
    await tester.scrollUntilVisible(
      find.byTooltip('Delete Exide Battery House'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tapIn(tester, find.byTooltip('Delete Exide Battery House'));
    expect(
      find.text(
        "Exide Battery House has purchase orders or GRNs, so it can't be "
        'deleted.',
      ),
      findsOneWidget,
    );
    expect(find.text('Yes, Delete'), findsNothing);
  });

  testWidgets('New Supplier checks, saves, and a new one can be deleted', (
    tester,
  ) async {
    await pump(tester);
    await tester.tap(find.widgetWithText(AppButton, 'New Supplier'));
    await tester.pumpAndSettle();
    expect(find.text('Add supplier name to save'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'lucas tvs');
    await tester.pumpAndSettle();
    expect(find.text('Ready to save'), findsOneWidget);
    await tester.tap(find.widgetWithText(AppButton, 'Save Supplier'));
    await tester.pumpAndSettle();
    expect(find.text('6 SUPPLIERS'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.byTooltip('Delete Lucas Tvs'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tapIn(tester, find.byTooltip('Delete Lucas Tvs'));
    await tester.tap(find.text('Yes, Delete'));
    await tester.pumpAndSettle();
    final c = ProviderScope.containerOf(
      tester.element(find.byType(SuppliersScreen)),
    );
    expect(c.read(procurementProvider).suppliers, hasLength(5));
    expect(find.text('Lucas Tvs'), findsNothing);
  });
}
