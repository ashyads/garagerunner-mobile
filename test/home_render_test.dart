import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:crew_mobile/core/theme/app_theme.dart';
import 'package:crew_mobile/features/home/home_screen.dart';
import 'package:crew_mobile/features/calendar/calendar_screen.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

void main() {
  testWidgets('home renders without errors', (tester) async {
    await initializeDateFormatting('en_IN');
    tester.view.physicalSize = const Size(1084, 2412);
    tester.view.devicePixelRatio = 2.8;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: HomeScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Add Client opens the New Client form.
    await tester.tap(find.text('Add Client'));
    await tester.pumpAndSettle();
    expect(find.text('Add a pet parent to your clinic'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    // More → Create New → New Client opens the same form.
    await tester.tap(find.text('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('New Client'));
    await tester.pumpAndSettle();
    expect(find.text('Add a pet parent to your clinic'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();

    // Pull to refresh at the top of Home.
    final pull = await tester.startGesture(
      tester.getCenter(find.byType(ListView).first),
    );
    await pull.moveBy(const Offset(0, 60));
    await tester.pump();
    expect(find.text('Pull to refresh'), findsOneWidget);
    await pull.moveBy(const Offset(0, 260));
    await tester.pump();
    expect(find.text('Release to refresh'), findsOneWidget);
    await pull.up();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Refreshing…'), findsOneWidget);
    await tester.pumpAndSettle();

    await tester.drag(find.byType(ListView).first, const Offset(0, -2000));
    await tester.pumpAndSettle();
  });

  testWidgets('calendar renders in both views', (tester) async {
    await initializeDateFormatting('en_IN');
    tester.view.physicalSize = const Size(1084, 2412);
    tester.view.devicePixelRatio = 2.8;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light,
          home: const Scaffold(body: CalendarScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(LucideIcons.list));
    await tester.pumpAndSettle();
  });
}
