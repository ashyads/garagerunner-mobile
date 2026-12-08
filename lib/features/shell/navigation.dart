import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../clients/pets_screen.dart';
import '../invoices/invoices_screen.dart';
import '../placeholder/placeholder_screen.dart';
import '../returns/returns_screen.dart';
import '../settings/settings_screen.dart';
import 'nav_config.dart';
import 'shell_store.dart';

/// Key of the root scaffold, so any screen can open the menu drawer.
final shellScaffoldKey = GlobalKey<ScaffoldState>();

void openMenu() => shellScaffoldKey.currentState?.openDrawer();

/// Go to [destination]: switch bottom tab if it has one, else push a page.
void openDestination(
  BuildContext context,
  WidgetRef ref,
  AppDestination destination,
) {
  final store = ref.read(shellStore.notifier);
  final scaffold = shellScaffoldKey.currentState;
  if (scaffold?.isDrawerOpen ?? false) {
    scaffold!.closeDrawer();
    // Fold the menu's open groups once the drawer has slid away, so the
    // next time it opens it starts tidy (not visibly while closing).
    Future.delayed(const Duration(milliseconds: 350), store.collapseGroups);
  } else {
    store.collapseGroups();
  }

  final tab = store.tabFor(destination);
  if (tab >= 0) {
    store.selectTab(tab);
    return;
  }
  final nav = Navigator.of(context, rootNavigator: true);
  if (destination == AppDestination.invoices) {
    nav.push(invoicesRoute());
    return;
  }
  nav.push(
    MaterialPageRoute<void>(
      builder: (_) => switch (destination) {
        AppDestination.settings => const SettingsScreen(),
        AppDestination.pets => const PetsScreen(),
        AppDestination.returns => const ReturnsScreen(),
        _ => PlaceholderScreen(destination: destination, pushed: true),
      },
    ),
  );
}
