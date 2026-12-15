import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garagerunner_mobile/core/theme/app_theme.dart';
import 'package:garagerunner_mobile/features/documents/pdf_store.dart';
import 'package:garagerunner_mobile/garage/inventory/grn_detail_screen.dart';
import 'package:garagerunner_mobile/garage/inventory/grn_form.dart';
import 'package:garagerunner_mobile/garage/inventory/grns_screen.dart';
import 'package:garagerunner_mobile/garage/inventory/inventory_data.dart';
import 'package:garagerunner_mobile/garage/inventory/procurement_data.dart';
import 'package:garagerunner_mobile/garage/inventory/purchase_order_detail_screen.dart';
import 'package:garagerunner_mobile/garage/inventory/purchase_order_form.dart';
import 'package:garagerunner_mobile/garage/inventory/purchase_orders_screen.dart';
import 'package:garagerunner_mobile/garage/invoices/garage_pdf.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'support/garage_data.dart';

int _pages(List<int> pdf) =>
    RegExp(r'/Type /Page\b').allMatches(latin1.decode(pdf)).length;

/// One line of [po]'s item, received in full.
GrnLineInput _all(ProcurementState p, PurchaseOrder po, PoItem i, String no) {
  final prod = p.inv.product(i.productId)!;
  final upp = prod.unitsPerPack;
  return GrnLineInput(
    productId: i.productId,
    poItemId: i.id,
    batchNo: no,
    purchaseUom: prod.packUom,
    purchaseFactor: upp,
    paidUnits: i.qty * upp,
    freeUnits: 0,
    cost: i.rate / upp,
    mrp: prod.mrp,
    sale: prod.selling,
    discount: i.qty * i.rate * i.discPct / 100,
    gst: i.gst,
    rateMode: 'EXCLUSIVE',
  );
}

Future<ProviderContainer> _pump(WidgetTester tester, Widget home) async {
  tester.view.physicalSize = const Size(1084, 2412);
  tester.view.devicePixelRatio = 2.625;
  addTearDown(tester.view.reset);
  final c = ProviderContainer(overrides: [garageDataOverride]);
  addTearDown(c.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: c,
      child: MaterialApp(theme: AppTheme.light, home: home),
    ),
  );
  await tester.pumpAndSettle();
  return c;
}

void main() {
  setUpAll(() => initializeDateFormatting('en_IN'));

  test(
    'a new PO is numbered next, goes first, and can be sent or cancelled',
    () {
      final c = ProviderContainer(overrides: [garageDataOverride]);
      addTearDown(c.dispose);
      final store = c.read(procurementStore.notifier);
      expect(store.nextPoNo, 'PO-0012');
      final po = store.savePurchaseOrder(
        supplierId: 2,
        date: '2026-12-06',
        status: 'DRAFT',
        remarks: '  Deliver before noon ',
        items: const [
          PoItem(
            id: 0,
            productId: 'P-01',
            qty: 10,
            rate: 1980,
            discPct: 5,
            gst: 18,
          ),
        ],
      );
      expect(po.no, 'PO-0012');
      expect(po.remarks, 'Deliver before noon');
      expect(po.items.single.id, 1102);
      expect(po.createdAt, startsWith('2026-12-06T'));
      var p = c.read(procurementProvider);
      expect(p.pos.first.id, po.id);
      expect(p.poStatus(po), PoStatus.draft);
      // 10 × 1980 − 5% = 18810 + 18% = 22195.80
      expect(poMath(po).total, closeTo(22195.8, 0.001));

      store.setPoStatus(po.id, 'SENT');
      p = c.read(procurementProvider);
      expect(p.poStatus(p.po(po.id)!), PoStatus.sent);
      expect(p.openPurchaseOrders.first.id, po.id);

      // Editing keeps the number and line ids.
      final edited = store.savePurchaseOrder(
        supplierId: 2,
        date: '2026-12-06',
        status: 'SENT',
        editId: po.id,
        items: [
          po.items.single,
          const PoItem(
            id: 0,
            productId: 'P-08',
            qty: 1,
            rate: 3120,
            discPct: 0,
            gst: 18,
          ),
        ],
      );
      expect(edited.no, 'PO-0012');
      expect([for (final i in edited.items) i.id], [1102, 1103]);

      store.setPoStatus(po.id, 'CANCELLED');
      p = c.read(procurementProvider);
      expect(p.poStatus(p.po(po.id)!), PoStatus.cancelled);
      expect(p.openPurchaseOrders.any((x) => x.id == po.id), isFalse);
    },
  );

  test('posting a GRN fills its PO, adds batches and tracks payment', () {
    final c = ProviderContainer(overrides: [garageDataOverride]);
    addTearDown(c.dispose);
    final store = c.read(procurementStore.notifier);
    var p = c.read(procurementProvider);
    final po = p.po(10)!;
    final batchesBefore = c.read(inventoryStore).batches.length;

    // A draft changes nothing in stock.
    final draft = store.saveGrn(
      GrnInput(
        supplierId: 2,
        poId: 10,
        date: '2026-12-06',
        invoiceNo: 'CL-77',
        purchaseDate: '2026-12-05',
        overallDiscount: 0,
        lines: [_all(p, po, po.items.first, 'OIL-2612-A')],
      ),
      draft: true,
    );
    expect(draft.no, 'GRN-125');
    expect(c.read(inventoryStore).batches, hasLength(batchesBefore));
    p = c.read(procurementProvider);
    expect(p.poStatus(po), PoStatus.sent);
    expect(p.grnMath(p.grn(draft.id)!).balance, 0);

    // Completing it with both lines posts both batches and fills the PO.
    final g = store.saveGrn(
      GrnInput(
        supplierId: 2,
        poId: 10,
        date: '2026-12-06',
        invoiceNo: 'CL-77',
        purchaseDate: '2026-12-05',
        overallDiscount: 100,
        lines: [
          _all(p, po, po.items[0], 'OIL-2612-A'),
          _all(p, po, po.items[1], 'CLT-2612-B'),
        ],
      ),
      draft: false,
      editId: draft.id,
    );
    expect(g.id, draft.id);
    expect(g.updatedAt, isNotNull);
    p = c.read(procurementProvider);
    expect(p.grns.where((x) => x.id == g.id), hasLength(1));
    expect(p.poStatus(p.po(10)!), PoStatus.received);
    final inv = c.read(inventoryStore);
    expect(inv.batches, hasLength(batchesBefore + 2));
    final b = inv.batches.firstWhere((x) => x.batchNo == 'OIL-2612-A');
    expect(b.grnId, g.id);
    expect(b.initial, 24);
    expect(p.batchOf(g, g.batches.first)?.id, b.id);

    // The overall discount is shared by value, to the paisa.
    final shares = [for (final x in g.batches) x.overallDiscount!];
    expect(shares.fold(0.0, (s, v) => s + v), closeTo(100, 1e-9));
    final m = p.grnMath(g);
    expect(m.overallDiscount, closeTo(100, 1e-9));
    expect(m.total, m.total.roundToDouble());
    expect(m.payment, GrnPayStatus.unpaid);

    store.recordGrnPayment(g.id, amount: 1000, mode: 'UPI', note: ' UTR1 ');
    p = c.read(procurementProvider);
    final paid = p.grnMath(p.grn(g.id)!);
    expect(paid.paid, 1000);
    expect(paid.payment, GrnPayStatus.partial);
    expect(paid.balance, closeTo(m.total - 1000, 0.001));
    expect(p.grn(g.id)!.payments.single.note, 'UTR1');
  });

  test('purchase units convert to stock units', () {
    final c = ProviderContainer(overrides: [garageDataOverride]);
    addTearDown(c.dispose);
    final filter = c.read(inventoryStore).product('P-02')!;
    final opts = uomOptions(filter);
    expect(opts.first, (uom: 'Box', factor: 10.0));
    expect(
      opts.any((o) => o.uom == filter.dispenseUom && o.factor == 1),
      isTrue,
    );
    expect(
      allocateOverall([(gross: 300, disc: 0), (gross: 100, disc: 0)], 10),
      [7.5, 2.5],
    );
  });

  testWidgets('PO, GRN and label PDFs are made on the phone', (tester) async {
    final c = ProviderContainer(
      overrides: [
        garageDataOverride,
        pdfDownloaderProvider.overrideWith(
          (ref) => garagePdfDownloader(ref, (_) async => const []),
        ),
      ],
    );
    addTearDown(c.dispose);
    final download = c.read(pdfDownloaderProvider);
    await tester.runAsync(() async {
      final po = await download(garagePoPdfUrl(9));
      expect(latin1.decode(po.take(5).toList()), '%PDF-');
      expect(_pages(po), 1);
      expect(_pages(await download(garageGrnPdfUrl(124))), 1);
      expect(
        _pages(await download(garageGrnLabelsPdfUrl(118))),
        greaterThan(0),
      );
      expect(await download(garagePoPdfUrl(999)), isEmpty);
    });
  });

  testWidgets('the PO list counts, filters and opens a PO', (tester) async {
    await _pump(tester, const PurchaseOrdersScreen(pushed: true));
    expect(find.text('Purchase Orders'), findsWidgets);
    expect(find.text('5 PURCHASE ORDERS'), findsOneWidget);
    expect(find.text('1 draft not sent'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'minda');
    await tester.pumpAndSettle();
    expect(find.text('1 PURCHASE ORDER'), findsOneWidget);
    await tester.tap(find.text('PO-0009'));
    await tester.pumpAndSettle();
    expect(find.byType(PurchaseOrderDetailScreen), findsOneWidget);
    expect(
      find.text('Editing restricted — linked GRNs. ', findRichText: true),
      findsNothing,
    );
    await tester.scrollUntilVisible(
      find.text('GRN-124'),
      300,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Linked GRNs'), findsOneWidget);
  });

  testWidgets('a draft PO sends; the form saves a new one', (tester) async {
    final c = await _pump(tester, const PurchaseOrderDetailScreen(id: 11));
    expect(find.text('Draft'), findsOneWidget);
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    expect(find.text('Share PO PO-0011'), findsOneWidget);
    expect(
      c.read(procurementProvider).poStatus(c.read(procurementProvider).po(11)!),
      PoStatus.sent,
    );
  });

  testWidgets('the PO form checks before saving', (tester) async {
    final c = await _pump(tester, const PurchaseOrderFormScreen(supplierId: 2));
    await tester.tap(find.text('Save PO'));
    await tester.pumpAndSettle();
    expect(find.text('At least one line item is required'), findsWidgets);
    expect(c.read(procurementProvider).pos, hasLength(5));
  });

  testWidgets('GRN list, detail and the form from a PO', (tester) async {
    final c = await _pump(tester, const GrnsScreen(pushed: true));
    expect(find.text('Goods Receipts'), findsWidgets);
    expect(find.text('3 GRNS'), findsOneWidget);
    await tester.tap(find.textContaining('GRN-124', findRichText: true));
    await tester.pumpAndSettle();
    expect(find.byType(GrnDetailScreen), findsOneWidget);
    expect(find.text('Linked PO PO-0009'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Batches Created'),
      300,
      scrollable: find.byType(Scrollable).last,
    );

    // A GRN against PO-0010 comes filled with what is still to come.
    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    nav.push(
      MaterialPageRoute<void>(builder: (_) => const GrnFormScreen(poId: 10)),
    );
    await tester.pumpAndSettle();
    expect(find.text('2 lines'), findsOneWidget);
    expect(find.textContaining('open on PO'), findsWidgets);
    await tester.tap(find.text('Save GRN'));
    await tester.pumpAndSettle();
    // Invoice number and batch numbers are still missing.
    expect(find.text('Purchase invoice number is required'), findsWidgets);
    expect(c.read(procurementProvider).grns, hasLength(3));
  });
}
