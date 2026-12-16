import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../garage/vehicles/vehicles_screen.dart';
import '../invoices/invoices_screen.dart' show InvoicesScreen;
import '../returns/returns_screen.dart' show ReturnsScreen;
import '../../garage/payments/payments_screen.dart' show PaymentsScreen;
import '../../garage/inventory/batch_ledger_screen.dart' show BatchLedgerScreen;
import '../../garage/inventory/inventory_screen.dart' show InventoryScreen;
import '../../garage/inventory/grns_screen.dart' show GrnsScreen;
import '../../garage/inventory/purchase_orders_screen.dart'
    show PurchaseOrdersScreen;
import '../../garage/inventory/suppliers_screen.dart' show SuppliersScreen;
import '../../garage/help/help_screen.dart' show HelpScreen;
import '../../garage/refer/refer_screen.dart' show ReferScreen;
import '../../garage/reports/reports_screen.dart' show ReportsScreen;
import '../../garage/services/services_screen.dart' show ServicesScreen;
import '../../garage/settings/garage_settings_home.dart'
    show GarageSettingsHome;
import '../../garage/staff/staff_screen.dart' show StaffScreen;
import '../placeholder/placeholder_screen.dart';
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
  if (destination.comingSoon) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text('${destination.title} is coming soon')),
      );
    return;
  }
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
  Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute<void>(
      builder: (_) => switch (destination) {
        AppDestination.vehicles => const Scaffold(
          body: VehiclesScreen(pushed: true),
        ),
        AppDestination.invoices => const InvoicesScreen(pushed: true),
        AppDestination.returns => const ReturnsScreen(),
        AppDestination.payments => const PaymentsScreen(pushed: true),
        AppDestination.masterInventory => const InventoryScreen(pushed: true),
        AppDestination.batchLedger => const BatchLedgerScreen(pushed: true),
        AppDestination.suppliers => const SuppliersScreen(pushed: true),
        AppDestination.purchaseOrders => const PurchaseOrdersScreen(
          pushed: true,
        ),
        AppDestination.grn => const GrnsScreen(pushed: true),
        AppDestination.inventoryReport => const BatchLedgerScreen(
          pushed: true,
          title: 'Inventory Report',
        ),
        AppDestination.reports => const ReportsScreen(pushed: true),
        AppDestination.staff => const StaffScreen(pushed: true),
        AppDestination.services => const ServicesScreen(pushed: true),
        AppDestination.settings => const GarageSettingsHome(pushed: true),
        AppDestination.refer => const ReferScreen(pushed: true),
        AppDestination.helpCenter => const HelpScreen(pushed: true),
        _ => PlaceholderScreen(destination: destination, pushed: true),
      },
    ),
  );
}
