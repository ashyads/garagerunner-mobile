import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Every screen the app can show. Titles and paths match the GarageRunner
/// dashboard's sidebar (`garagerunner-dashboard/src/config/navigation.ts`).
enum AppDestination {
  today('Today', '/'),
  jobCards('Job Board', '/job-cards'),
  appointments('Appointments', '/schedule', comingSoon: true),
  customers('All Customers', '/customers'),
  vehicles('All Vehicles', '/vehicles'),
  checkout('Checkout', '/checkout'),
  invoices('Invoices', '/billing'),
  returns('Returns', '/returns'),
  payments('Payments', '/payments'),
  masterInventory('Master Inventory', '/inventory'),
  inventoryReport('Inventory Report', '/inventory/batch-ledger'),
  batchLedger('Batch Ledger', '/inventory/batch-ledger'),
  suppliers('Suppliers', '/inventory/suppliers'),
  purchaseOrders('Purchase Orders', '/inventory/purchase-orders'),
  grn('GRN', '/inventory/grn'),
  reports('Reports', '/reports'),
  staff('Staff Management', '/settings/users'),
  services('Service Management', '/services'),
  refer('Refer & Earn', '/refer'),
  settings('Settings', '/settings'),
  helpCenter('Help Center', '/help'),
  notifications('Notifications', '/notifications');

  const AppDestination(this.title, this.webPath, {this.comingSoon = false});
  final String title;
  final String webPath;

  /// Not built on the web either: shown greyed out with a "Soon" tag.
  final bool comingSoon;
}

/// Icon for a nav entry: a Lucide glyph or a tinted SVG asset.
class NavIcon {
  const NavIcon.lucide(IconData this.icon) : asset = null;
  const NavIcon.svg(String this.asset) : icon = null;
  final IconData? icon;
  final String? asset;
}

class NavEntry {
  const NavEntry({
    required this.title,
    required this.icon,
    this.destination,
    this.children = const [],
  });

  final String title;
  final NavIcon icon;
  final AppDestination? destination;
  final List<AppDestination> children;

  bool get hasDropdown => children.isNotEmpty;
}

/// Sidebar sections, in the order of the dashboard's `NAV_SECTIONS`.
const mainNav = <NavEntry>[
  NavEntry(
    title: 'Today',
    icon: NavIcon.lucide(LucideIcons.layoutDashboard),
    destination: AppDestination.today,
  ),
  NavEntry(
    title: 'Workshop',
    icon: NavIcon.lucide(LucideIcons.wrench),
    children: [AppDestination.jobCards, AppDestination.appointments],
  ),
  NavEntry(
    title: 'Customers',
    icon: NavIcon.lucide(LucideIcons.users),
    children: [AppDestination.customers, AppDestination.vehicles],
  ),
  NavEntry(
    title: 'Point of Sale',
    icon: NavIcon.lucide(LucideIcons.shoppingCart),
    children: [
      AppDestination.checkout,
      AppDestination.invoices,
      AppDestination.returns,
      AppDestination.payments,
    ],
  ),
  NavEntry(
    title: 'Inventory',
    icon: NavIcon.lucide(LucideIcons.package),
    children: [
      AppDestination.masterInventory,
      AppDestination.inventoryReport,
      AppDestination.batchLedger,
      AppDestination.suppliers,
      AppDestination.purchaseOrders,
      AppDestination.grn,
    ],
  ),
  NavEntry(
    title: 'Workspace',
    icon: NavIcon.lucide(LucideIcons.building2),
    children: [
      AppDestination.reports,
      AppDestination.staff,
      AppDestination.services,
    ],
  ),
];

/// Pinned to the bottom of the menu (`NAV_FOOTER`).
const othersNav = <NavEntry>[
  NavEntry(
    title: 'Refer & Earn',
    icon: NavIcon.lucide(LucideIcons.gift),
    destination: AppDestination.refer,
  ),
  NavEntry(
    title: 'Settings',
    icon: NavIcon.lucide(LucideIcons.settings),
    destination: AppDestination.settings,
  ),
  NavEntry(
    title: 'Help Center',
    icon: NavIcon.lucide(LucideIcons.circleHelp),
    destination: AppDestination.helpCenter,
  ),
];

/// Bottom navigation tabs. The last tab opens the full menu (the web
/// sidebar) instead of switching pages.
class BottomTab {
  const BottomTab(this.label, this.icon, this.destination);
  final String label;
  final IconData icon;
  final AppDestination? destination;
}

const bottomTabs = <BottomTab>[
  BottomTab('Today', LucideIcons.layoutDashboard, AppDestination.today),
  BottomTab('Job Board', LucideIcons.clipboardList, AppDestination.jobCards),
  BottomTab('Customers', LucideIcons.users, AppDestination.customers),
  BottomTab('Checkout', LucideIcons.shoppingCart, AppDestination.checkout),
  BottomTab('Menu', LucideIcons.menu, null),
];
