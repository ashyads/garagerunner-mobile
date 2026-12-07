import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../calendar/calendar_store.dart';
import '../shell/nav_config.dart';

/// A month tile (`DashboardMetric` on the web Workspace Dashboard).
class Metric {
  const Metric(this.label, this.value, this.changePercent, this.icon);
  final String label;
  final String value;
  final int changePercent;
  final IconData icon;
}

/// Something waiting on the clinic: enquiries, unpaid invoices, stock...
class AttentionItem {
  const AttentionItem(
    this.title,
    this.detail,
    this.count,
    this.icon,
    this.destination,
  );
  final String title;
  final String detail;
  final int count;
  final IconData icon;
  final AppDestination destination;
}

/// Today's numbers, worked out from the calendar bookings.
class TodaySummary {
  const TodaySummary({
    required this.total,
    required this.done,
    required this.inClinic,
    required this.left,
    required this.revenue,
    required this.upcoming,
  });

  final int total;
  final int done;
  final int inClinic;
  final int left;
  final int revenue;

  /// Open bookings today from now on, earliest first (checked-in first).
  final List<Booking> upcoming;

  Booking? get next => upcoming.isEmpty ? null : upcoming.first;
}

class HomeState {
  const HomeState({
    required this.notificationCount,
    required this.month,
    required this.attention,
  });

  final int notificationCount;
  final List<Metric> month;
  final List<AttentionItem> attention;
}

/// Home dashboard. Month tiles and attention items are mock data until
/// `fetchDashboardAnalytic` and the enquiry / invoice / stock APIs are
/// wired; today's numbers come from [calendarStore].
class HomeStore extends Notifier<HomeState> {
  @override
  HomeState build() => const HomeState(
    notificationCount: 3,
    month: [
      Metric('Revenue', '₹1.84L', 12, LucideIcons.indianRupee),
      Metric('Appointments', '212', 8, LucideIcons.calendarCheck),
      Metric('New Clients', '14', -3, LucideIcons.userPlus),
      Metric('Avg. Bill', '₹868', 5, LucideIcons.receipt),
    ],
    attention: [
      AttentionItem(
        'New enquiries',
        'Calls and walk-ins to follow up',
        5,
        LucideIcons.messageSquareText,
        AppDestination.enquiries,
      ),
      AttentionItem(
        'Unpaid invoices',
        '₹12,400 due from 3 clients',
        3,
        LucideIcons.receipt,
        AppDestination.invoices,
      ),
      AttentionItem(
        'Low stock',
        'Items below reorder level',
        4,
        LucideIcons.packageOpen,
        AppDestination.masterInventory,
      ),
      AttentionItem(
        'Lab reports ready',
        'Share results with pet parents',
        2,
        LucideIcons.flaskConical,
        AppDestination.labRequests,
      ),
    ],
  );
}

final homeStore = NotifierProvider<HomeStore, HomeState>(HomeStore.new);

/// The Up next card in view when today has more than one booking left.
class UpNextPageStore extends Notifier<int> {
  @override
  int build() => 0;

  void set(int page) => state = page;
}

final upNextPage = NotifierProvider<UpNextPageStore, int>(UpNextPageStore.new);

/// Today across all staff, whatever the calendar filter is.
final todaySummary = Provider<TodaySummary>((ref) {
  final bookings = ref.watch(calendarStore.select((s) => s.bookings));
  final now = DateTime.now();
  final today = bookings.where((b) => sameDay(b.start, now)).toList()
    ..sort((a, b) => a.start.compareTo(b.start));

  final upcoming =
      today
          .where(
            (b) => b.status.inClinic || (b.status.open && b.end.isAfter(now)),
          )
          .toList()
        ..sort((a, b) {
          final ai = a.status.inClinic ? 0 : 1;
          final bi = b.status.inClinic ? 0 : 1;
          return ai != bi ? ai - bi : a.start.compareTo(b.start);
        });

  return TodaySummary(
    total: today.length,
    done: today.where((b) => b.status == BookingStatus.completed).length,
    inClinic: today.where((b) => b.status.inClinic).length,
    left: today.where((b) => b.status.open).length,
    revenue: today
        .where((b) => b.status == BookingStatus.completed)
        .fold(0, (sum, b) => sum + b.price),
    upcoming: upcoming,
  );
});
