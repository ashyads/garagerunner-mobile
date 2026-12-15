import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garagerunner_mobile/core/theme/app_theme.dart';
import 'package:garagerunner_mobile/features/returns/returns_api.dart';
import 'package:garagerunner_mobile/features/returns/returns_screen.dart';
import 'package:garagerunner_mobile/features/returns/returns_store.dart';
import 'package:garagerunner_mobile/garage/returns/garage_returns.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'support/garage_data.dart';

ProviderContainer _container() => ProviderContainer(
  overrides: [
    garageDataOverride,
    returnsApiProvider.overrideWith((ref) => ref.watch(garageReturnsApi)),
  ],
);

void main() {
  setUpAll(() => initializeDateFormatting('en_IN'));

  test('sales returns follow the dashboard rules', () async {
    final c = _container();
    addTearDown(c.dispose);
    final api = c.read(returnsApiProvider)!;
    expect(api.local, isTrue);

    final list = await api.clientReturns('local');
    expect(list.rows.map((r) => r.number), [
      'SR-2026-0003',
      'SR-2026-0002',
      'SR-2026-0001',
    ]);
    final first = list.rows.first;
    expect(first.invoiceNumber, 'CO-1045');
    expect(first.amount, 459.22);
    expect(first.stockLabel, 'Restocked');
    expect(first.receipts.single.method, 'Card POS');
    expect((await api.clientReturns('local', search: 'rajesh')).rows, [
      isA<ClientReturn>().having((r) => r.number, 'no', 'SR-2026-0002'),
    ]);

    // CO-1045: one of the two coolants is back; a unit refunds 459.22.
    final inv = await api.returnInvoice('local', 1045);
    final coolant = inv.items.firstWhere((i) => i.name == 'Coolant (1 L)');
    expect(coolant.billed, 2);
    expect(coolant.remaining, 1);
    expect(coolant.unitRefund, 459.22);
    // It goes back on the batch stock leaves first (earliest expiry).
    expect(coolant.batches.single.number, 'CLT-2608-G');
    expect(inv.items.firstWhere((i) => i.service).batches, isEmpty);

    // Return the other coolant as a cash refund to UPI.
    final made = await api.createClientReturn('local', {
      'invoiceId': 1045,
      'returnDate': '2026-12-15',
      'action': 'CASH_REFUND',
      'reason': 'Defective part',
      'restockSellable': false,
      'refundPayments': [
        {'paymentSourceId': 2, 'amount': 459.22},
      ],
      'items': [
        {
          'invoiceDetailId': inv.items.indexOf(coolant) + 1,
          'quantity': 1,
          'unitRefund': 459.22,
        },
      ],
    });
    expect(made.number, 'SR-2026-0004');
    expect(made.stockLabel, 'Damaged');
    expect(made.receipts.single.method, 'UPI · HDFC Bank');
    expect(made.receipts.single.receiptNumber, 'RF-0004');
    expect((await api.clientReturns('local')).rows.first.id, made.id);
    final after = await api.returnInvoice('local', 1045);
    expect(
      after.items.firstWhere((i) => i.name == 'Coolant (1 L)').remaining,
      0,
    );
    final eligible = (await api.eligibleInvoices(
      'local',
      search: '1045',
    )).rows.single;
    expect(eligible.refundable, closeTo(3787.2 - 459.22 * 2, 0.01));
  });

  test('returns to suppliers take stock off the GRN batch', () async {
    final c = _container();
    addTearDown(c.dispose);
    final api = c.read(returnsApiProvider)!;
    expect((await api.grns('local')).map((g) => g.id), [118, 121, 124]);
    final pads = (await api.grnBatches(
      'local',
      118,
    )).firstWhere((b) => b.product.startsWith('Front brake'));
    expect(pads.returnable, 8);

    final r = await api.createSupplierReturn('local', {
      'grnId': 118,
      'returnDate': '2026-12-15',
      'settlement': 'DEBIT_NOTE',
      'reason': 'Quality concern',
      'items': [
        {'grnItemId': pads.grnItemId, 'batchId': pads.batchId, 'quantity': 3},
      ],
    });
    expect(r.number, 'RTV-2026-0004');
    expect(r.status, 'PENDING_PICKUP');
    expect(r.amount, 3 * 1650);
    expect(r.vendorName, 'Bosch Auto Parts, Gurgaon');
    final left = (await api.grnBatches(
      'local',
      118,
    )).firstWhere((b) => b.batchId == pads.batchId);
    expect(left.returnable, 5);
  });

  testWidgets('Returns lists both sides and the sheets load', (tester) async {
    tester.view.physicalSize = const Size(1084, 2412);
    tester.view.devicePixelRatio = 2.8;
    addTearDown(tester.view.reset);
    final c = _container();
    addTearDown(c.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp(theme: AppTheme.light, home: const ReturnsScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('From Customers'), findsOneWidget);
    expect(find.text('SR-2026-0003'), findsOneWidget);

    // The sheet keeps its form: the invoice search has loaded.
    await tester.tap(find.text('New Sales Return'));
    await tester.pumpAndSettle();
    expect(c.read(clientReturnForm).options, isNotEmpty);
    Navigator.of(tester.element(find.text('Customer Return'))).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.text('To Suppliers'));
    await tester.pumpAndSettle();
    expect(find.text('RTV-2026-0003'), findsOneWidget);
    await tester.tap(find.text('New Return To Supplier'));
    await tester.pumpAndSettle();
    expect(c.read(supplierReturnForm).grns, hasLength(3));
    expect(find.text('Select GRN'), findsOneWidget);
    // No reason is picked for the staff.
    expect(c.read(supplierReturnForm).reason, isEmpty);
  });
}
