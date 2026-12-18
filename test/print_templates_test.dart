import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garagerunner_mobile/core/theme/app_theme.dart';
import 'package:garagerunner_mobile/garage/settings/print_templates.dart';
import 'package:garagerunner_mobile/garage/settings/print_templates_screen.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'support/garage_data.dart';

void main() {
  late ProviderContainer container;

  Future<void> boot(WidgetTester tester) async {
    await initializeDateFormatting('en_IN');
    tester.view.physicalSize = const Size(1084, 2412);
    tester.view.devicePixelRatio = 2.8;
    addTearDown(tester.view.reset);
    container = ProviderContainer(overrides: [garageDataOverride]);
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light,
          home: const PrintTemplatesScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('every document draws in every layout', (tester) async {
    await boot(tester);
    for (final k in DocKind.values) {
      await tester.ensureVisible(find.text(k.label));
      await tester.pumpAndSettle();
      await tester.tap(find.text(k.label));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: k.label);
      for (final l in PrintLayout.values) {
        expect(find.text(l.label), findsWidgets);
      }
    }
  });

  testWidgets('a hex code sets the colour; a Premium layout asks to unlock', (
    tester,
  ) async {
    await boot(tester);
    await tester.drag(find.byType(ListView).last, const Offset(0, -700));
    await tester.pumpAndSettle();
    final hex = find.byWidgetPredicate(
      (w) => w is TextField && w.controller?.text == '2563EB',
    );
    expect(hex, findsOneWidget);
    await tester.enterText(hex, 'e11d48');
    await tester.pumpAndSettle();
    expect(find.text('Save Changes'), findsOneWidget);

    await tester.drag(find.byType(ListView).last, const Offset(0, 700));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bold'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save Changes'));
    await tester.pumpAndSettle();
    expect(find.text('Unlock Premium'), findsOneWidget);
    await tester.tap(find.text('Save with Classic'));
    await tester.pumpAndSettle();
    final saved = container.read(printTemplatesStore)[DocKind.jobcard]!;
    expect(saved.layout, PrintLayout.classic);
    expect(saved.accent.toARGB32(), 0xFFE11D48);
  });
}
