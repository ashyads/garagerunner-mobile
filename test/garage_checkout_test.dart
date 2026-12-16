import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garagerunner_mobile/core/theme/app_theme.dart';
import 'package:garagerunner_mobile/features/checkout/checkout_screen.dart';
import 'package:garagerunner_mobile/features/checkout/checkout_store.dart';
import 'package:garagerunner_mobile/garage/checkout/garage_checkout.dart';
import 'package:garagerunner_mobile/garage/data/garage_stores.dart';
import 'package:garagerunner_mobile/garage/invoices/garage_invoices.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'support/garage_data.dart';

ProviderContainer _container() => ProviderContainer(
  overrides: [
    garageDataOverride,
    checkoutSeedProvider.overrideWith((ref) => ref.watch(garageCheckoutSeed)),
  ],
);

void main() {
  test('checkout runs on the workshop records', () async {
    final c = _container();
    addTearDown(c.dispose);
    final s = c.read(checkoutStore);
    expect(s.seeded, isTrue);
    expect(s.ledgers.map((l) => l.name), [
      'Auto Procure',
      'Auto Procure Services',
    ]);
    expect(s.catalog.any((i) => i.product == 'Oil Filter'), isTrue);
    expect(s.staff.map((x) => x.name), contains('Manoj'));
    expect(s.customers.length, c.read(customersStore).customers.length);

    // From a vehicle: its owner and the vehicle are picked.
    final v = c.read(customersStore).vehicles.first;
    c
        .read(checkoutStore.notifier)
        .startFor(customerId: '${v.customerId}', vehicleId: v.id);
    expect(c.read(checkoutStore).customerId, '${v.customerId}');
    expect(c.read(checkoutStore).petId, v.id);

    // Bill an item and generate: kept on the phone as CO-<n>.
    final store = c.read(checkoutStore.notifier);
    final oil = c
        .read(checkoutStore)
        .catalog
        .firstWhere((i) => i.product == 'Oil Filter');
    store.addItem(oil, ledgerId: 1);
    expect(c.read(checkoutStore).items, hasLength(1));
    // Nothing is billed without a payment mode (or leaving it due).
    expect((await store.generate()).error, contains('payment mode'));
    store.selectPaymentMode(1, 1);
    final res = await store.generate();
    expect(res.error, isNull);
    final made = c.read(garageBillsStore);
    expect(made, hasLength(1));
    expect(made.first.no, startsWith('CO-'));
    expect(c.read(checkoutStore).items, isEmpty);
  });

  testWidgets('checkout screen shows the garage wording', (tester) async {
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
          home: const Scaffold(body: CheckoutScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Visit & Customer'), findsOneWidget);
    expect(find.text('Customer Bill'), findsOneWidget);
    expect(find.text('Workshop Use'), findsOneWidget);
    expect(find.text('New Customer'), findsOneWidget);
    expect(find.textContaining('Auto Procure'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
