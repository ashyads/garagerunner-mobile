import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garagerunner_mobile/core/theme/app_theme.dart';
import 'package:garagerunner_mobile/garage/data/garage_stores.dart';
import 'package:garagerunner_mobile/garage/invoices/garage_invoices.dart';
import 'package:garagerunner_mobile/garage/payments/garage_payments.dart';
import 'package:garagerunner_mobile/garage/payments/payments_screen.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'support/garage_data.dart';

double _owed(ProviderContainer c, int customerId) => openBills(
  c.read(garageBillsProvider),
  customerId: customerId,
).fold(0.0, (a, b) => a + b.outstanding);

void main() {
  setUpAll(() => initializeDateFormatting('en_IN'));

  test('a payment settles bills oldest first; the rest is an advance', () {
    final c = ProviderContainer(overrides: [garageDataOverride]);
    addTearDown(c.dispose);
    final dues = customerDues(
      c.read(garageBillsProvider),
      c.read(paymentsStore),
      c.read(customersStore),
    );
    expect(dues, isNotEmpty);
    final d = dues.firstWhere((x) => x.customerId != null);
    final id = d.customerId!;
    final owed = _owed(c, id);
    expect(owed, closeTo(d.total, 0.01));

    final before = c.read(moneyRowsProvider).length;
    final bills = openBills(c.read(garageBillsProvider), customerId: id);
    final res = c
        .read(paymentsStore.notifier)
        .recordPayment(
          bills: c.read(garageBillsProvider),
          customerId: id,
          amount: owed + 1000,
          mode: 'UPI',
          at: DateTime.now(),
          allocations: {for (final b in bills) b.bill.id: b.outstanding},
        );
    expect(res.receiptNo, startsWith('RCT-'));
    expect(res.advance?.amount, closeTo(1000, 0.01));
    expect(_owed(c, id), closeTo(0, 0.01));
    expect(c.read(paymentsStore).advanceOf(id), greaterThanOrEqualTo(1000));
    final rows = c.read(moneyRowsProvider);
    expect(rows.length, greaterThan(before));
    expect(rows.where((r) => r.no == res.receiptNo), isNotEmpty);
  });

  test('advances refund only what is left, and cash days add up', () {
    final c = ProviderContainer(overrides: [garageDataOverride]);
    addTearDown(c.dispose);
    final store = c.read(paymentsStore.notifier);
    final id = c.read(customersStore).customers.first.id;
    final a = store.takeAdvance(customerId: id, amount: 2000, mode: 'Cash');
    expect(a.no, startsWith('ADV-'));
    final r = store.refundAdvance(a, 500, 'Cash', 'Job cancelled');
    expect(r.no, startsWith('RFD-'));
    final now = c.read(paymentsStore).advances.firstWhere((x) => x.no == a.no);
    expect(now.left, closeTo(1500, 0.01));

    store.addCashOut(DateTime.now(), 120, 'Tea');
    final day = cashDay(
      DateTime.now(),
      c.read(moneyRowsProvider),
      c.read(paymentsStore),
    );
    expect(
      day.expected,
      closeTo(
        day.opening + day.cashIn - day.refunds.abs() - day.spent.abs(),
        0.01,
      ),
    );
    expect(day.outs.single.purpose, 'Tea');
  });

  testWidgets('payments opens on every tab', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [garageDataOverride],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const PaymentsScreen(pushed: true),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Collected Today'), findsOneWidget);
    expect(find.text('Record Payment'), findsOneWidget);
    for (final t in ['Dues', 'Advances', 'Cash Closing']) {
      await tester.ensureVisible(find.text(t).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text(t).first);
      await tester.pumpAndSettle();
    }
    expect(find.text('Expected in drawer'), findsOneWidget);
    await tester.tap(find.text('Record Payment'));
    await tester.pumpAndSettle();
    expect(find.text('Add the customer and amount'), findsOneWidget);
  });
}
