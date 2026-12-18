import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garagerunner_mobile/core/theme/app_theme.dart';
import 'package:garagerunner_mobile/core/widgets/swipe_button.dart';
import 'package:garagerunner_mobile/features/checkout/checkout_screen.dart';
import 'package:garagerunner_mobile/features/checkout/checkout_store.dart';
import 'package:garagerunner_mobile/garage/checkout/garage_checkout.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'support/garage_data.dart';

void main() {
  testWidgets('Checkout bar: Save Draft | Clear over a swipe to generate', (
    tester,
  ) async {
    await initializeDateFormatting('en_IN');
    tester.view.physicalSize = const Size(1084, 2412);
    tester.view.devicePixelRatio = 2.8;
    addTearDown(tester.view.reset);
    final c = ProviderContainer(
      overrides: [
        garageDataOverride,
        checkoutSeedProvider.overrideWith(
          (ref) => ref.watch(garageCheckoutSeed),
        ),
      ],
    );
    addTearDown(c.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: c,
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: CheckoutScreen(pushed: true)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // A card at the end of the form, even empty: the swipe is off until
    // there's a bill
    await tester.scrollUntilVisible(
      find.text('Swipe to Generate Invoice'),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    final draft = find.text('Save Draft');
    final clear = find.text('Clear');
    final swipe = find.text('Swipe to Generate Invoice');
    expect(draft, findsOneWidget);
    expect(clear, findsOneWidget);
    expect(swipe, findsOneWidget);
    expect(tester.widget<SwipeButton>(find.byType(SwipeButton)).enabled, false);
    // Save Draft | Clear side by side, the swipe below them
    expect(tester.getRect(draft).top, tester.getRect(clear).top);
    expect(
      tester.getRect(swipe).top,
      greaterThan(tester.getRect(clear).bottom),
    );

    // With an item but no vehicle picked: still off, and says why
    final s = c.read(checkoutStore);
    c.read(checkoutStore.notifier).addItem(s.catalog.first, ledgerId: 1);
    await tester.pumpAndSettle();
    if (c.read(checkoutStore).needsPet) {
      expect(
        find.text('Select the vehicle to generate the invoice.'),
        findsOneWidget,
      );
    }
    final on = c.read(checkoutStore).canGenerate;
    // The item card pushed the pay card down: scroll to it again
    await tester.scrollUntilVisible(
      find.byType(SwipeButton),
      400,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(tester.widget<SwipeButton>(find.byType(SwipeButton)).enabled, on);

    // Clear empties it again
    await tester.tap(clear);
    await tester.pumpAndSettle();
    expect(c.read(checkoutStore).items, isEmpty);
  });
}
