import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../placeholder/placeholder_screen.dart';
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
  final scaffold = shellScaffoldKey.currentState;
  if (scaffold?.isDrawerOpen ?? false) scaffold!.closeDrawer();

  final store = ref.read(shellStore.notifier);
  final tab = store.tabFor(destination);
  if (tab >= 0) {
    store.selectTab(tab);
    return;
  }
  Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute<void>(
      builder: (_) => switch (destination) {
        AppDestination.settings => const SettingsScreen(),
        _ => PlaceholderScreen(destination: destination, pushed: true),
      },
    ),
  );
}
