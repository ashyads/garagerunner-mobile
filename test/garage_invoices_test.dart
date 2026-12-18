import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garagerunner_mobile/core/theme/app_theme.dart';
import 'package:garagerunner_mobile/features/invoices/invoice_view_store.dart';
import 'package:garagerunner_mobile/features/invoices/invoices_screen.dart';
import 'package:garagerunner_mobile/features/invoices/invoices_store.dart';
import 'package:garagerunner_mobile/features/invoices/receipt_view_store.dart';
import 'package:garagerunner_mobile/garage/invoices/garage_invoices.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'support/garage_data.dart';

ProviderContainer _container() => ProviderContainer(
  overrides: [
    garageDataOverride,
    invoicesSeedProvider.overrideWith((ref) => ref.watch(garageInvoicesSeed)),
    invoiceViewSeedProvider.overrideWith(
      (ref) => ref.watch(garageInvoiceViewSeed),
    ),
    receiptViewSeedProvider.overrideWith(
      (ref) => ref.watch(garageReceiptViewSeed),
    ),
  ],
);

void main() {
  test('nullifying a bill refunds it and leaves it read-only', () async {
    final c = _container();
    addTearDown(c.dispose);
    final store = c.read(invoicesStore.notifier);
    final preview = await store.nullifyPreview(1045);
    expect(preview.paymentsToSettle, closeTo(3787.2, 0.01));
    expect(preview.dueToClear, 0);
    expect(preview.entities, hasLength(2));
    expect(preview.receipts, ['RC-1045']);

    final err = await store.nullify(
      1045,
      preview,
      remarks: 'Billed to the wrong customer',
      disposition: 'CASH_REFUND',
      refund: 'mode:Cash',
    );
    expect(err, isNull);

    final b = c.read(garageBillsProvider).firstWhere((b) => b.id == 1045);
    expect(b.status, 'Nullified');
    expect(b.balance, 0);
    expect(b.nullified!.refundNo, isNotNull);
    final row = c
        .read(garageInvoicesSeed)
        .invoices
        .firstWhere((r) => r.id == 1045);
    expect(row.readOnly, isTrue);
    expect(row.canNullify, isFalse);
    expect(
      receiptRowsOf(
        c.read(garageBillsProvider),
      ).firstWhere((r) => r.number == 'RC-1045').voided,
      isTrue,
    );
    final view = c.read(garageInvoiceViewSeed)(1045)!;
    expect(view.nullified, isTrue);
    expect(view.nullifyReason, 'Billed to the wrong customer');

    // A due bill owes nothing once nullified, with no refund.
    final due = await store.nullifyPreview(1040);
    expect(due.dueToClear, closeTo(500, 0.01));
    expect(
      await store.nullify(1040, due, remarks: 'x', disposition: 'NO_REFUND'),
      isNull,
    );
    expect(
      c.read(garageBillsProvider).firstWhere((b) => b.id == 1040).balance,
      0,
    );
  });

  test('sample invoices add up as on the dashboard', () {
    final c = _container();
    addTearDown(c.dispose);
    final bills = c.read(garageBillsProvider);
    expect(bills, hasLength(13));
    expect(bills.first.at.isAfter(bills.last.at), isTrue);

    // CO-1048: four GST lines, paid in full by UPI.
    final paid = bills.firstWhere((b) => b.no == 'CO-1048');
    expect(paid.grand, 6041.6);
    expect(paid.status, 'Paid');

    // CO-1045: ₹300 off over both ledgers, paid by card.
    final discounted = bills.firstWhere((b) => b.no == 'CO-1045');
    expect(discounted.paid, 3787.2);
    expect(discounted.grand, closeTo(3787.2, 0.01));
    expect(discounted.status, 'Paid');

    // CO-1040: ₹500 left due.
    final due = bills.firstWhere((b) => b.no == 'CO-1040');
    expect(due.balance, closeTo(500, 0.01));
    expect(due.status, 'Partially Paid');

    expect(bills.firstWhere((b) => b.no == 'CO-1046').status, 'Draft');

    // Receipts: one per payment.
    final payments = bills
        .where((b) => !b.draft)
        .fold(0, (a, b) => a + b.payments.length);
    expect(receiptRowsOf(bills), hasLength(payments));

    // The view splits a bill over the ledgers that billed something.
    final view = c.read(garageInvoiceViewSeed)(1045)!;
    expect(view.entities.map((e) => e.name), [
      'Auto Procure',
      'Auto Procure Services',
    ]);
    expect(view.grandTotal, closeTo(3787.2, 0.01));
  });

  testWidgets('Invoices lists the workshop bills and opens one', (
    tester,
  ) async {
    await initializeDateFormatting('en_IN');
    tester.view.physicalSize = const Size(1084, 2412);
    tester.view.devicePixelRatio = 2.8;
    addTearDown(tester.view.reset);
    final c = _container();
    addTearDown(c.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
          theme: AppTheme.light,
          home: const InvoicesScreen(pushed: true),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('#CO-1048'), findsWidgets);
    await tester.tap(find.text('#CO-1048').first);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('Connect to the internet'), findsNothing);
    expect(find.text('Auto Procure'), findsWidgets);
  });
}
