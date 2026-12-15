import 'package:garagerunner_mobile/core/theme/app_theme.dart';
import 'package:garagerunner_mobile/features/shell/app_shell.dart';
import 'package:garagerunner_mobile/features/shell/navigation.dart';
import 'package:garagerunner_mobile/features/shell/nav_config.dart';
import 'package:garagerunner_mobile/features/shell/shell_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'support/garage_data.dart';

void main() {
  testWidgets('bottom nav and full menu render without overflow', (
    tester,
  ) async {
    await initializeDateFormatting('en_IN');
    tester.view.physicalSize = const Size(1084, 2412);
    tester.view.devicePixelRatio = 2.8;
    final container = ProviderContainer(overrides: [garageDataOverride]);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(theme: AppTheme.light, home: const AppShell()),
      ),
    );
    await tester.pumpAndSettle();

    for (var i = 0; i < bottomTabs.length - 1; i++) {
      await tester.tap(find.text(bottomTabs[i].label).last);
      await tester.pumpAndSettle();
      expect(container.read(shellStore).tabIndex, i);
    }

    openMenu();
    await tester.pumpAndSettle();

    // Opening a group low in the menu scrolls its last item clear of the
    // pinned footer.
    final groups = mainNav.where((e) => e.hasDropdown).toList();
    final last = groups.last;
    await tester.ensureVisible(find.text(last.title));
    await tester.pumpAndSettle();
    await tester.tap(find.text(last.title));
    await tester.pumpAndSettle();
    final lastChild = find.text(last.children.last.title).last;
    final footerTop = tester.getTopLeft(find.text('Settings').last).dy;
    expect(tester.getBottomLeft(lastChild).dy, lessThanOrEqualTo(footerTop));
    container.read(shellStore.notifier).collapseGroups();
    await tester.pumpAndSettle();
    for (final e in mainNav.where((e) => e.hasDropdown)) {
      container.read(shellStore.notifier).toggleGroup(e.title);
      // Opening a group closes the one open before it.
      expect(container.read(shellStore).expanded, {e.title});
    }
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).last, const Offset(0, -3000));
    await tester.pumpAndSettle();
    expect(find.text('Logout'), findsOneWidget);

    // Logout asks first: Confirm on the left, Cancel on the right.
    await tester.tap(find.text('Logout'));
    await tester.pumpAndSettle();
    expect(find.text('Log out?'), findsOneWidget);
    final yes = tester.getCenter(find.text('Confirm'));
    final no = tester.getCenter(find.text('Cancel'));
    expect(yes.dx, lessThan(no.dx));
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Log out?'), findsNothing);
    expect(find.text('Logout'), findsOneWidget);

    // Back with the menu open only closes the menu.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(shellScaffoldKey.currentState!.isDrawerOpen, isFalse);
    expect(find.text('Tap Back Again To Exit'), findsNothing);

    // Back on a tab root then asks for a second press.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Tap Back Again To Exit'), findsOneWidget);
  });
}
