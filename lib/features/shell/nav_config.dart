import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Every screen the app can show. Ids match the web routes under `/pr`.
enum AppDestination {
  home('Home', '/home'),
  calendar('Calendar', '/dashboard'),
  ipdWard('Ward', '/ipd/ward'),
  ipdPatients('All Patients', '/ipd/all-patients'),
  clients('All Clients', '/customers'),
  pets('All Pets', '/customers/pets'),
  checkout('Checkout', '/checkout'),
  invoices('Invoices', '/receipts'),
  returns('Returns', '/inventory-flow/returns'),
  posInventory('Inventory', '/inventory'),
  masterInventory('Master Inventory', '/inventory-flow/master'),
  inventoryReport('Inventory Report', '/inventory-flow/report'),
  batchLedger('Batch Ledger', '/inventory-flow/batch-ledger'),
  suppliers('Suppliers', '/inventory-flow/suppliers'),
  purchaseOrders('Purchase Orders', '/inventory-flow/purchase-orders'),
  grn('GRN', '/inventory-flow/grn'),
  enquiries('Enquiries', '/enquiries'),
  workspaceDashboard('Dashboard', '/workspace-dashboard'),
  staff('Staff Management', '/staff-management'),
  services('Service Management', '/service-management'),
  treatmentPlans('Treatment Plans', '/treatment-plans'),
  reports('Reports', '/reports'),
  labRequests('Lab Requests', '/labs-reports/requests'),
  reportTemplates('Report Templates', '/labs-reports'),
  furrcrew('FurrCrew', '/furrcrew'),
  settings('Settings', '/settings'),
  helpCenter('Help Center', '/help-center'),
  notifications('Notifications', '/notifications');

  const AppDestination(this.title, this.webPath);
  final String title;
  final String webPath;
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

/// Sidebar sections, in the order of `components/app/AppSidebar.tsx`.
/// `nav_access.dart` filters it by permission and plan.
const mainNav = <NavEntry>[
  NavEntry(
    title: 'Calendar',
    icon: NavIcon.lucide(LucideIcons.calendar),
    destination: AppDestination.calendar,
  ),
  NavEntry(
    title: 'IPD',
    icon: NavIcon.lucide(LucideIcons.hospital),
    children: [AppDestination.ipdWard, AppDestination.ipdPatients],
  ),
  NavEntry(
    title: 'Clients',
    icon: NavIcon.lucide(LucideIcons.users),
    children: [AppDestination.clients, AppDestination.pets],
  ),
  NavEntry(
    title: 'Point of Sale',
    icon: NavIcon.lucide(LucideIcons.shoppingCart),
    children: [
      AppDestination.checkout,
      AppDestination.invoices,
      AppDestination.returns,
      // The simple inventory; with full inventory management it moves to
      // its own Inventory section below.
      AppDestination.posInventory,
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
    title: 'Enquiries',
    icon: NavIcon.svg('assets/icons/enquiry.svg'),
    destination: AppDestination.enquiries,
  ),
  NavEntry(
    title: 'Workspace',
    icon: NavIcon.lucide(LucideIcons.building2),
    children: [
      AppDestination.workspaceDashboard,
      AppDestination.staff,
      AppDestination.services,
      AppDestination.treatmentPlans,
      AppDestination.reports,
    ],
  ),
  NavEntry(
    title: 'Labs & Reports',
    icon: NavIcon.svg('assets/icons/labs.svg'),
    children: [AppDestination.labRequests, AppDestination.reportTemplates],
  ),
];

const othersNav = <NavEntry>[
  NavEntry(
    title: 'FurrCrew',
    icon: NavIcon.lucide(LucideIcons.users),
    destination: AppDestination.furrcrew,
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
  BottomTab('Home', LucideIcons.house, AppDestination.home),
  BottomTab('Calendar', LucideIcons.calendar, AppDestination.calendar),
  BottomTab('Clients', LucideIcons.users, AppDestination.clients),
  BottomTab('Checkout', LucideIcons.shoppingCart, AppDestination.checkout),
  BottomTab('Menu', LucideIcons.layoutGrid, null),
];
