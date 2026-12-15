import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../garage/data/garage_data.dart';
import 'nav_config.dart';

const _all = GarageRole.values;
const _frontDesk = [
  GarageRole.admin,
  GarageRole.manager,
  GarageRole.receptionist,
];
const _management = [GarageRole.admin, GarageRole.manager];

/// Who sees each screen in the menu (`roles` on the dashboard's nav items).
const destinationRoles = <AppDestination, List<GarageRole>>{
  AppDestination.today: _all,
  AppDestination.jobCards: _all,
  AppDestination.appointments: _frontDesk,
  AppDestination.customers: _frontDesk,
  AppDestination.vehicles: _frontDesk,
  AppDestination.checkout: _frontDesk,
  AppDestination.invoices: _frontDesk,
  AppDestination.returns: _frontDesk,
  AppDestination.payments: _management,
  AppDestination.masterInventory: _management,
  AppDestination.inventoryReport: _management,
  AppDestination.batchLedger: _management,
  AppDestination.suppliers: _management,
  AppDestination.purchaseOrders: _management,
  AppDestination.grn: _management,
  AppDestination.reports: _management,
  AppDestination.staff: _management,
  AppDestination.services: _management,
  AppDestination.refer: _management,
  AppDestination.settings: _management,
  AppDestination.helpCenter: _all,
};

bool canSee(AppDestination d, GarageRole role) =>
    (destinationRoles[d] ?? _all).contains(role);

/// The menu for [role]: groups keep the children the role may open and
/// disappear when none are left (`canSee` in `navigation.ts`).
List<NavEntry> visibleMainNav(GarageRole role) => [
  for (final e in mainNav)
    if (!e.hasDropdown && canSee(e.destination!, role))
      e
    else if (e.hasDropdown && e.children.any((d) => canSee(d, role)))
      NavEntry(
        title: e.title,
        icon: e.icon,
        children: [
          for (final d in e.children)
            if (canSee(d, role)) d,
        ],
      ),
];

List<NavEntry> visibleOthersNav(GarageRole role) => [
  for (final e in othersNav)
    if (canSee(e.destination!, role)) e,
];

final mainNavProvider = Provider<List<NavEntry>>(
  (ref) => visibleMainNav(ref.watch(garageUserProvider).role),
);

final othersNavProvider = Provider<List<NavEntry>>(
  (ref) => visibleOthersNav(ref.watch(garageUserProvider).role),
);
