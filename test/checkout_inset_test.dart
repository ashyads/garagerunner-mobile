import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garagerunner_mobile/core/theme/app_theme.dart';
import 'package:garagerunner_mobile/features/checkout/checkout_entry.dart';
import 'package:garagerunner_mobile/features/checkout/checkout_store.dart';
import 'package:garagerunner_mobile/garage/checkout/garage_checkout.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'support/garage_data.dart';

void main() {
  for (final items in [false, true]) {
    testWidgets('pushed checkout clears the nav bar (items: $items)', (
      tester,
    ) async {
      await initializeDateFormatting('en_IN');
      tester.view.physicalSize = const Size(1084, 2412);
      tester.view.devicePixelRatio = 2.8;
      tester.view.padding = const FakeViewPadding(
        bottom: 48 * 2.8,
        top: 30 * 2.8,
      );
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
            home: Scaffold(
              body: Builder(
                builder: (ctx) => Center(
                  child: TextButton(
                    onPressed: () => openCheckout(ctx),
                    child: const Text('go'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      if (items) {
        final s = c.read(checkoutStore);
        c.read(checkoutStore.notifier).addItem(s.catalog.first, ledgerId: 1);
      }
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      final list = find.byType(Scrollable).first;
      await tester.fling(list, const Offset(0, -6000), 3000);
      await tester.pumpAndSettle();
      await tester.fling(list, const Offset(0, -6000), 3000);
      await tester.pumpAndSettle();
      final screenH = tester.view.physicalSize.height / 2.8;
      // The last thing in the list.
      final lv = tester.widget<ListView>(find.byType(ListView).first);
      final last = find.byWidget(
        (lv.childrenDelegate as SliverChildListDelegate).children.last,
      );
      final bottom = tester.getRect(last).bottom;
      // The bar is always there now: its top is just above "TO COLLECT".
      final barTop = tester.getRect(find.text('TO COLLECT')).top - 12;
      expect(find.text('Swipe to Generate Invoice'), findsOneWidget);
      expect(
        tester.getRect(find.text('Swipe to Generate Invoice')).bottom,
        lessThanOrEqualTo(screenH - 48),
      );
      // ignore: avoid_print
      print('last bottom $bottom, bar top $barTop, screen $screenH');
      expect(bottom <= barTop, isTrue);
    });
  }
}
