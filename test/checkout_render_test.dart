import 'package:garagerunner_mobile/core/theme/app_theme.dart';
import 'package:garagerunner_mobile/features/checkout/checkout_screen.dart';
import 'package:garagerunner_mobile/features/checkout/checkout_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  testWidgets('checkout renders with items, client and clinic mode', (
    tester,
  ) async {
    await initializeDateFormatting('en_IN');
    tester.view.physicalSize = const Size(1084, 2412);
    tester.view.devicePixelRatio = 2.8;
    final container = ProviderContainer();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: CheckoutScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // "New Client" creates the client and selects it for this bill.
    await tester.tap(find.text('New Customer'));
    await tester.pumpAndSettle();
    final fields = find.descendant(
      of: find.byType(BottomSheet),
      matching: find.byType(TextFormField),
    );
    await tester.enterText(fields.at(0), 'Meera Iyer');
    await tester.enterText(fields.at(1), '9876501234');
    await tester.tap(find.text('Create Client'));
    await tester.pumpAndSettle();
    expect(container.read(checkoutStore).customer?.name, 'Meera Iyer');

    final store = container.read(checkoutStore.notifier);
    final s = container.read(checkoutStore);
    store.selectCustomer('101');
    for (final c in s.catalog) {
      store.addItem(c);
    }
    store.setOverallDiscount(200);
    store.toggleBreakdown();
    store.selectPaymentMode(1, 1);
    await tester.pumpAndSettle();
    expect(container.read(checkoutStore).payments.length, 2);
    await tester.drag(find.byType(ListView).first, const Offset(0, -6000));
    await tester.pumpAndSettle();

    store.setBillingMode(BillingMode.clinic);
    store.addItem(s.catalog[4]);
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).first, const Offset(0, -6000));
    await tester.pumpAndSettle();
  });

  testWidgets('discount, due, past dues, lab and advance flows', (
    tester,
  ) async {
    await initializeDateFormatting('en_IN');
    tester.view.physicalSize = const Size(1084, 2412);
    tester.view.devicePixelRatio = 2.8;
    final container = ProviderContainer();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: CheckoutScreen()),
        ),
      ),
    );
    final store = container.read(checkoutStore.notifier);
    CheckoutState st() => container.read(checkoutStore);

    // Rohan: due invoices, lab request, FurrCrew prepaid.
    store.selectCustomer('101');
    for (final c in st().catalog) {
      store.addItem(c);
    }
    final gst = st().ledgers[0].id;
    final exempt = st().ledgers[1].id;

    // Split discount covers both entities and sums to the overall value.
    store.setOverallDiscount(300);
    final shares = st().discountShares;
    expect(shares.values.fold<double>(0, (a, b) => a + b), closeTo(300, 0.01));
    expect(shares[gst]! > 0 && shares[exempt]! > 0, isTrue);

    // Apply to one entity only.
    store.setDiscountTarget('$gst');
    expect(st().discountShares[exempt] ?? 0, 0);
    expect(st().discountShares[gst], closeTo(300, 0.01));

    // Custom per-entity split.
    store.setDiscountTarget(targetCustom);
    store.setCustomDiscount(gst, 50);
    store.setCustomDiscount(exempt, 25);
    expect(st().discountShares[gst], closeTo(50, 0.01));
    expect(st().discountShares[exempt], closeTo(25, 0.01));
    await tester.pumpAndSettle();

    // Leave part as due, then assign a past due invoice to one entity.
    store.setOverallDue(100);
    expect(st().totalDue, closeTo(100, 0.01));
    final inv = st().customer!.dueInvoices.first;
    store.assignPastDue(inv.id, exempt);
    expect(st().pastDueTotal, closeTo(inv.balanceDue, 0.01));

    // Lab request adds its services to the exempt ledger.
    final before = st().itemsOf(exempt).length;
    store.toggleLabRequest(st().customer!.labRequests.first);
    expect(st().itemsOf(exempt).length, greaterThan(before));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).first, const Offset(0, -8000));
    await tester.pumpAndSettle();

    // Ananya has advance credit.
    store.selectCustomer('102');
    store.addItem(st().catalog.first);
    store.setUseCredit(true);
    store.setRequestedAdvance(200);
    expect(st().appliedAdvance, closeTo(200, 0.01));
    expect(st().advanceError, isNull);
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).first, const Offset(0, -8000));
    await tester.pumpAndSettle();
  });

  testWidgets('more than three pets: pick from a searchable sheet', (
    tester,
  ) async {
    await initializeDateFormatting('en_IN');
    tester.view.physicalSize = const Size(1084, 2412);
    tester.view.devicePixelRatio = 2.8;
    addTearDown(tester.view.reset);
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: CheckoutScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final store = container.read(checkoutStore.notifier);

    // Three pets: cards, as before.
    store.selectCustomer('102');
    store.syncPets('102', const [
      Pet(3, 'Luna', 'Persian Cat', '2y'),
      Pet(30, 'Milo', 'Beagle', '1y'),
      Pet(31, 'Kiwi', 'Pug', '4y'),
    ]);
    await tester.pumpAndSettle();
    expect(find.text('Kiwi'), findsOneWidget);
    expect(find.text('Select Vehicle'), findsNothing);

    // Twenty pets: one row that opens the sheet.
    store.syncPets('102', [
      const Pet(3, 'Luna', 'Persian Cat', '2y'),
      for (var i = 0; i < 19; i++) Pet(40 + i, 'Pet $i', 'Indie', ''),
    ]);
    store.togglePet(container.read(checkoutStore).petId ?? -1);
    await tester.pumpAndSettle();
    expect(container.read(checkoutStore).petId, isNull);
    expect(find.text('Pet 12'), findsNothing);
    await tester.ensureVisible(find.text('Select Vehicle'));
    await tester.tap(find.text('Select Vehicle'));
    await tester.pumpAndSettle();
    expect(find.text('Select vehicle'), findsOneWidget);

    await tester.enterText(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(TextField),
      ),
      'pet 12',
    );
    await tester.pumpAndSettle();
    expect(find.text('Pet 13'), findsNothing);
    await tester.tap(find.text('Pet 12'));
    await tester.pumpAndSettle();

    expect(container.read(checkoutStore).petId, 52);
    expect(find.byType(BottomSheet), findsNothing);
    // The picked pet shows as its card; tapping it opens the list again.
    expect(find.text('Pet 12'), findsOneWidget);
    expect(find.text('Select Vehicle'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
