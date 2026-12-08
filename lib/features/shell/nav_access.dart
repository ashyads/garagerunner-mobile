import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../auth/auth_store.dart';
import '../auth/auth_user.dart';
import 'nav_config.dart';

/// IPD is behind a build flag on the web too (`NEXT_PUBLIC_ENABLE_IPD`).
const _ipdEnabled = bool.fromEnvironment('ENABLE_IPD');

/// While the remaining pages are being built, the menu lists every entry
/// of the web sidebar, whatever the plan or role. Set to false to filter
/// it like the web again ([visibleMainNav]).
const showEveryMenuEntry = true;

/// Who may open each screen: any one of these permissions
/// (`AppSidebar.tsx`). Screens not listed are open to everyone.
const destinationPermissions = <AppDestination, List<String>>{
  AppDestination.calendar: ['calendar.view.all', 'calendar.view.assigned'],
  AppDestination.clients: ['clients.manage.all', 'clients.view.all.readonly'],
  AppDestination.pets: ['clients.manage.all', 'clients.view.all.readonly'],
  AppDestination.checkout: [
    'checkout.invoice.generate',
    'checkout.client.select',
  ],
  AppDestination.invoices: ['invoices.view'],
  AppDestination.returns: ['inventory.stock.view'],
  AppDestination.posInventory: [
    'inventory.stock.view',
    'inventory.category.view',
    'inventory.productusage.view',
    'inventory.supplier.view',
  ],
  AppDestination.masterInventory: ['inventory.stock.view'],
  AppDestination.inventoryReport: ['inventory.stock.view'],
  AppDestination.batchLedger: ['inventory.stock.view'],
  AppDestination.suppliers: ['inventory.supplier.view'],
  AppDestination.purchaseOrders: ['inventory.stock.view', 'invoices.view'],
  AppDestination.grn: ['inventory.stock.view', 'invoices.view'],
  AppDestination.enquiries: ['enquiries.view'],
  AppDestination.workspaceDashboard: ['dashboard.view'],
  AppDestination.staff: ['staff.view.list'],
  AppDestination.services: ['service.view.all'],
  AppDestination.treatmentPlans: ['treatmentplan.view'],
  AppDestination.reports: [
    'reports.clinical.view',
    'reports.financial.view',
    'reports.sales.view',
    'reports.enquiry.view',
    'reports.service.view',
  ],
  AppDestination.labRequests: [
    'labs.reports.view',
    'labs.tests.view',
    'labs.request.create',
  ],
  AppDestination.reportTemplates: [
    'labs.reports.view',
    'labs.services.setup',
    'labs.pricing.view',
  ],
  AppDestination.furrcrew: ['furrcrew.clinic.view'],
  AppDestination.settings: ['settings.view'],
};

/// Section-level permissions, checked on top of the children's.
const _sectionPermissions = <String, List<String>>{
  'Clients': ['clients.manage.all', 'clients.view.all.readonly'],
  'Inventory': [
    'inventory.stock.view',
    'inventory.category.view',
    'inventory.productusage.view',
    'inventory.supplier.view',
    'invoices.view',
  ],
  'Workspace': [
    'dashboard.view',
    'staff.view.list',
    'service.view.all',
    'treatmentplan.view',
    'reports.clinical.view',
  ],
  'Labs & Reports': [
    'labs.reports.view',
    'labs.tests.view',
    'labs.request.create',
    'labs.services.setup',
    'labs.pricing.view',
  ],
};

/// The menu as the web sidebar shows it for [user]: permission checks plus
/// the plan's features (inventory mode, labs, treatment plans, IPD).
List<NavEntry> visibleMainNav(AuthUser user) {
  final inventory = user.feature('inventoryManagement');
  bool on(String key) => user.feature(key) == true;

  bool sectionShown(NavEntry e) => switch (e.title) {
    'IPD' => _ipdEnabled && on('ipdManagement'),
    'Enquiries' => user.feature('enquiriesManagement') != false,
    'Inventory' => inventory == 2,
    'Labs & Reports' => on('inHouseLabSupport') || on('partnerLabSupport'),
    _ => true,
  };

  bool childShown(NavEntry e, AppDestination d) {
    if (d == AppDestination.treatmentPlans && !on('treatmentPlans')) {
      return false;
    }
    if (d == AppDestination.posInventory && inventory == 2) return false;
    if (e.title == 'Point of Sale' &&
        d == AppDestination.returns &&
        inventory != 1 &&
        inventory != 2) {
      return false;
    }
    return user.canAny(destinationPermissions[d] ?? const []);
  }

  NavEntry? keep(NavEntry e) {
    if (!sectionShown(e)) return null;
    if (!e.hasDropdown) {
      return user.canAny(destinationPermissions[e.destination] ?? const [])
          ? e
          : null;
    }
    if (!user.canAny(_sectionPermissions[e.title] ?? const [])) return null;
    return _withChildren(e, [
      for (final d in e.children)
        if (childShown(e, d)) d,
    ]);
  }

  return [for (final e in mainNav) ?keep(e)];
}

NavEntry? _withChildren(NavEntry e, List<AppDestination> children) =>
    children.isEmpty
    ? null
    : NavEntry(
        title: e.title,
        icon: e.icon,
        destination: e.destination,
        children: children,
      );

List<NavEntry> visibleOthersNav(AuthUser user) => [
  for (final e in othersNav)
    if (user.canAny(destinationPermissions[e.destination] ?? const [])) e,
];

/// Main menu for the signed-in user. Without an API client (widget tests)
/// everything shows.
final mainNavProvider = Provider<List<NavEntry>>((ref) {
  final user = ref.watch(authStore.select((s) => s.user));
  if (showEveryMenuEntry ||
      ref.watch(apiClientProvider) == null ||
      user == null) {
    return mainNav;
  }
  return visibleMainNav(user);
});

final othersNavProvider = Provider<List<NavEntry>>((ref) {
  final user = ref.watch(authStore.select((s) => s.user));
  if (showEveryMenuEntry ||
      ref.watch(apiClientProvider) == null ||
      user == null) {
    return othersNav;
  }
  return visibleOthersNav(user);
});
