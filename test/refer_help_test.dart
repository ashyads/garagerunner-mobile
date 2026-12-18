import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:garagerunner_mobile/core/widgets/app_button.dart';
import 'package:garagerunner_mobile/core/theme/app_theme.dart';
import 'package:garagerunner_mobile/features/clients/clients_widgets.dart'
    show ChoiceChipX;
import 'package:garagerunner_mobile/garage/help/help_screen.dart';
import 'package:garagerunner_mobile/garage/refer/refer_screen.dart';

import 'support/garage_data.dart';

// Refer & Earn and Help & Support, as the dashboard has them.

Future<void> _pump(WidgetTester tester, Widget home) async {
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
}

Future<void> _scrollTo(WidgetTester tester, Finder f) => tester
    .scrollUntilVisible(f, 300, scrollable: find.byType(Scrollable).first);

void main() {
  test('code and link come from the garage name', () {
    expect(referralCode('Auto Procure', 15), 'AUTOPROCURE15');
    expect(
      referralLink('AUTOPROCURE15'),
      'https://garagerunner.com/join?ref=AUTOPROCURE15',
    );
  });

  testWidgets('Refer & Earn shows the link, numbers and referrals', (
    tester,
  ) async {
    await _pump(tester, const ReferScreen(pushed: true));
    expect(find.text('Give 15 days.'), findsOneWidget);
    expect(
      find.text('garagerunner.com/join?ref=AUTOPROCURE15'),
      findsOneWidget,
    );
    expect(find.text('AUTOPROCURE15'), findsOneWidget);

    await _scrollTo(tester, find.text('Free Days Earned'));
    // 2 of 4 garages gone live: 30 days earned.
    expect(find.text('30'), findsOneWidget);

    await _scrollTo(tester, find.text('1 more to 1 Month Bonus'));
    expect(find.text('Unlocked'), findsOneWidget);

    final chip = find.widgetWithText(ChoiceChipX, 'Gone Live');
    await _scrollTo(tester, chip);
    await tester.ensureVisible(chip);
    await tester.pumpAndSettle();
    await tester.tap(chip);
    await tester.pumpAndSettle();
    expect(find.text('Royal Car Care'), findsNothing);
    expect(find.text('Speedline Motors'), findsOneWidget);
  });

  testWidgets('Help filters articles and shows Contact Support', (
    tester,
  ) async {
    await _pump(tester, const HelpScreen(pushed: true));
    expect(find.text('Setting Up Your Garage Profile'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'print');
    await tester.pumpAndSettle();
    expect(find.text('Printing Issues'), findsOneWidget);
    expect(find.text('Setting Up Your Garage Profile'), findsNothing);
    // Searching opens the matching answers.
    expect(find.textContaining('Settings > Print Templates'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, '');
    await tester.pumpAndSettle();

    // Scrolled to the bottom, the categories are still on screen at the top.
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -3000));
    await tester.pumpAndSettle();
    expect(find.text('Video Tutorials').hitTestable(), findsNothing);
    expect(find.text('Features').hitTestable(), findsOneWidget);

    // A question opens to its answer.
    await tester.tap(find.text('Can I customise invoices?'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Settings > Print Templates'), findsOneWidget);

    // Switching category from down there brings its first article up.
    await tester.tap(find.text('Features'));
    await tester.pumpAndSettle();
    expect(find.text('Service Scheduling').hitTestable(), findsOneWidget);
    await tester.tap(find.text('Getting Started').first);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Contact Support'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Contact Support'));
    await tester.pumpAndSettle();
    expect(find.text('TALK TO US'), findsOneWidget);

    // Send waits for an email and a message, then says it's coming soon.
    final send = find.widgetWithText(AppButton, 'Send Message');
    expect(tester.widget<AppButton>(send).onPressed, isNull);
    await _scrollTo(tester, find.text('Message'));
    await tester.enterText(
      find.widgetWithText(TextField, 'you@example.com'),
      'ravi@example.com',
    );
    await tester.enterText(
      find.widgetWithText(
        TextField,
        "Tell us what happened, or what you'd like to know",
      ),
      'The printer cuts off the footer.',
    );
    await tester.pumpAndSettle();
    await tester.tap(send);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Sending messages is coming soon'), findsOneWidget);
  });
}
