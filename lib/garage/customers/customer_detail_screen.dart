import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/widgets/app_refresh.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_input.dart';
import '../../core/widgets/status_bar.dart';
import '../../features/calendar/calendar_screen.dart'
    show CreateFab, openCreateSheet;
import '../../features/clients/clients_widgets.dart';
import '../checkout/garage_checkout.dart';
import '../data/garage_data.dart';
import '../data/garage_models.dart';
import '../data/garage_stores.dart';
import '../job_cards/job_card_form.dart';
import '../job_cards/job_cards_screen.dart' show JobCardTile, VehicleAvatar;
import '../widgets/garage_widgets.dart';
import '../vehicles/vehicle_detail_screen.dart';
import 'customer_actions.dart';

void openCustomer(BuildContext context, int id) => Navigator.of(context).push(
  MaterialPageRoute<void>(builder: (_) => CustomerDetailScreen(customerId: id)),
);

/// Customer profile (the dashboard's `CustomerProfile`, built like the app's
/// client profile): hero with contact actions and money, then Overview /
/// Customer Activity / Vehicles.
class CustomerDetailScreen extends ConsumerStatefulWidget {
  const CustomerDetailScreen({super.key, required this.customerId});

  final int customerId;

  @override
  ConsumerState<CustomerDetailScreen> createState() => _CustomerDetailState();
}

class _CustomerDetailState extends ConsumerState<CustomerDetailScreen> {
  final _scroll = ScrollController();
  final _heroKey = GlobalKey();
  int _tab = 0;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Switch tabs without the page springing back (as on the client page).
  void _setTab(int i) {
    final hero = _heroKey.currentContext?.size?.height;
    if (_scroll.hasClients && hero != null && _scroll.offset > hero) {
      _scroll.jumpTo(hero);
    }
    setState(() => _tab = i);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      final p = _scroll.position;
      if (p.pixels > p.maxScrollExtent) {
        _scroll.animateTo(
          p.maxScrollExtent,
          duration: const Duration(milliseconds: 320),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final people = ref.watch(customersStore);
    final c = people.customer(widget.customerId);
    if (c == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Customer not found')),
      );
    }
    final vehicles = people.vehiclesOf(c.id);
    final money = ref.watch(garageUserProvider).canSeeMoney;

    return Scaffold(
      backgroundColor: const Color(0xFFF3F5FA),
      floatingActionButton: CreateFab(
        onTap: () => openCreateSheet(
          context,
          ref,
          subtitle: 'For ${c.name}',
          actions: [
            MenuAction(
              'New Job Card',
              LucideIcons.clipboardPlus,
              () => openJobCardForm(context, customerId: c.id),
              hint: 'Check a vehicle in for service',
            ),
            MenuAction(
              'Add New Vehicle',
              LucideIcons.car,
              () => openQuickVehicle(context, ref, c),
              hint: 'A car, bike or scooter they bring in',
            ),
            MenuAction(
              'Checkout',
              LucideIcons.shoppingCart,
              () => openGarageCheckout(context, ref, customerId: c.id),
              hint: 'Bill parts and services',
            ),
          ],
        ),
      ),
      body: AppRefresh(
        onRefresh: mockRefresh,
        topInset: MediaQuery.paddingOf(context).top,
        child: CustomScrollView(
          controller: _scroll,
          slivers: [
            // White status icons over the navy hero.
            SliverToBoxAdapter(
              child: StatusBarStyle(
                light: true,
                child: KeyedSubtree(
                  key: _heroKey,
                  child: _Hero(customer: c, money: money),
                ),
              ),
            ),
            SliverLayoutBuilder(
              builder: (context, sc) {
                final statusBar = MediaQuery.paddingOf(context).top;
                final y = sc.scrollOffset > 0
                    ? -sc.scrollOffset
                    : sc.viewportMainAxisExtent - sc.remainingPaintExtent;
                return SliverPersistentHeader(
                  pinned: true,
                  delegate: _TabBarDelegate(
                    tabs: [
                      'Overview',
                      'Activity',
                      'Vehicles (${vehicles.length})',
                    ],
                    index: _tab,
                    onTap: _setTab,
                    inset: (statusBar - y).clamp(0, statusBar).toDouble(),
                  ),
                );
              },
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 100),
              sliver: SliverToBoxAdapter(
                child: switch (_tab) {
                  0 => _Overview(customer: c, money: money),
                  1 => _Activity(customer: c, money: money),
                  _ => _Vehicles(customer: c, vehicles: vehicles),
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Hero ─────────────────────────────────────────────────────────────────

class _Hero extends ConsumerWidget {
  const _Hero({required this.customer, required this.money});

  final Customer customer;
  final bool money;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = customer;
    final top = MediaQuery.paddingOf(context).top;
    return Container(
      padding: EdgeInsets.fromLTRB(16, top + 8, 16, 20),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF2433E0), AppColors.darkBlue, AppColors.sidebar],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: Stack(
        children: [
          const Positioned(right: -40, top: -30, child: _Ring(size: 160)),
          const Positioned(right: 40, top: 70, child: _Ring(size: 90)),
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  _GlassIcon(
                    icon: LucideIcons.arrowLeft,
                    onTap: () => Navigator.of(context).maybePop(),
                  ),
                  const Spacer(),
                  _GlassIcon(
                    icon: LucideIcons.ellipsisVertical,
                    onTap: () => customerActions(
                      context,
                      ref,
                      c,
                      onDeleted: () => Navigator.of(context).maybePop(),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(24),
                      color: Colors.white.withValues(alpha: 0.18),
                    ),
                    child: ClientAvatar(name: c.name, size: 66),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Customer #${c.id}',
                          style: AppText.xs.copyWith(
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.4,
                            color: Colors.white60,
                          ),
                        ),
                        Text(
                          c.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.xxl.copyWith(
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            if (c.highPaying) highPayingPill,
                            if (c.gender.isNotEmpty)
                              Pill(
                                c.gender,
                                fg: Colors.white,
                                bg: Colors.white.withValues(alpha: 0.16),
                              ),
                            for (final g in c.groups)
                              Pill(
                                g,
                                fg: Colors.white,
                                bg: AppColors.primary.withValues(alpha: 0.55),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  _QuickAction(
                    icon: LucideIcons.phone,
                    label: 'Call',
                    onTap: c.phone.isEmpty
                        ? null
                        : () => notConnected(context, 'Calling'),
                  ),
                  _QuickAction(
                    icon: LucideIcons.messageCircle,
                    label: 'WhatsApp',
                    onTap: c.phone.isEmpty
                        ? null
                        : () => notConnected(context, 'WhatsApp'),
                  ),
                  _QuickAction(
                    icon: LucideIcons.mail,
                    label: 'Email',
                    onTap: c.email.isEmpty
                        ? null
                        : () => notConnected(context, 'Email'),
                  ),
                  _QuickAction(
                    icon: LucideIcons.clipboardPlus,
                    label: 'Job Card',
                    onTap: () => openJobCardForm(context, customerId: c.id),
                  ),
                ],
              ),
              if (money) ...[
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: _MoneyTile(
                        label: 'Due',
                        value: formatInr(c.stats.due),
                        accent: c.stats.due > 0
                            ? const Color(0xFFFDA4AF)
                            : null,
                        icon: LucideIcons.receiptText,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _MoneyTile(
                        label: 'Advance',
                        value: formatInr(c.stats.advance),
                        accent: c.stats.advance > 0
                            ? const Color(0xFF6EE7B7)
                            : null,
                        icon: LucideIcons.history,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _MoneyTile(
                        label: 'Revenue',
                        value: formatInr(c.stats.revenue),
                        icon: LucideIcons.trendingUp,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _Ring extends StatelessWidget {
  const _Ring({required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      border: Border.all(
        color: Colors.white.withValues(alpha: 0.07),
        width: 18,
      ),
    ),
  );
}

class _GlassIcon extends StatelessWidget {
  const _GlassIcon({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white.withValues(alpha: 0.12),
    shape: const CircleBorder(),
    child: InkWell(
      customBorder: const CircleBorder(),
      onTap: onTap,
      child: SizedBox(
        width: 40,
        height: 40,
        child: Icon(icon, size: 19, color: Colors.white),
      ),
    ),
  );
}

class _QuickAction extends StatelessWidget {
  const _QuickAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Opacity(
      opacity: onTap == null ? 0.4 : 1,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(15),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.2),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Icon(icon, size: 20, color: AppColors.darkBlue),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                style: AppText.xs.copyWith(
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _MoneyTile extends StatelessWidget {
  const _MoneyTile({
    required this.label,
    required this.value,
    required this.icon,
    this.accent,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color? accent;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: AppText.xs.copyWith(color: Colors.white70),
              ),
            ),
            Icon(icon, size: 13, color: Colors.white54),
          ],
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            style: AppText.base.copyWith(
              fontWeight: FontWeight.w800,
              color: accent ?? Colors.white,
            ),
          ),
        ),
      ],
    ),
  );
}

/// Pinned segmented tab bar (the client page's).
class _TabBarDelegate extends SliverPersistentHeaderDelegate {
  _TabBarDelegate({
    required this.tabs,
    required this.index,
    required this.onTap,
    this.inset = 0,
  });

  final List<String> tabs;
  final int index;
  final ValueChanged<int> onTap;
  final double inset;

  @override
  double get minExtent => 64 + inset;
  @override
  double get maxExtent => 64 + inset;

  @override
  Widget build(BuildContext context, double shrink, bool overlaps) => Container(
    color: const Color(0xFFF3F5FA),
    padding: EdgeInsets.fromLTRB(16, 12 + inset, 16, 4),
    child: Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFFE4E8F1),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          for (var i = 0; i < tabs.length; i++)
            Expanded(
              child: GestureDetector(
                onTap: () => onTap(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: i == index ? Colors.white : Colors.transparent,
                    borderRadius: BorderRadius.circular(11),
                    boxShadow: i == index
                        ? [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.08),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ]
                        : null,
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      tabs[i],
                      style: AppText.sm.copyWith(
                        fontWeight: i == index
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: i == index
                            ? AppColors.primary
                            : AppColors.slate500,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );

  @override
  bool shouldRebuild(_TabBarDelegate old) =>
      old.index != index ||
      old.inset != inset ||
      old.tabs.join() != tabs.join();
}

// ── Overview ─────────────────────────────────────────────────────────────

class _Overview extends ConsumerWidget {
  const _Overview({required this.customer, required this.money});

  final Customer customer;
  final bool money;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = customer;
    final s = c.stats;
    String or(String v) => v.isEmpty ? '-' : v;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionCard(
          title: 'Contact Details',
          icon: LucideIcons.contact,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InfoGrid(
                tiles: [
                  InfoTile(label: 'Phone Number', value: or(c.phone)),
                  InfoTile(
                    label: 'Secondary Contact',
                    value: or(c.secondaryPhone),
                  ),
                  InfoTile(label: 'Email ID', value: or(c.email)),
                  InfoTile(label: 'Gender', value: or(c.gender)),
                  InfoTile(label: 'Created On', value: or(c.createdOn)),
                  InfoTile(
                    label: 'Last Visit',
                    value: c.lastVisit?.toString() ?? '-',
                  ),
                  InfoTile(
                    label: 'Next Scheduled',
                    value: c.nextVisit?.toString() ?? '-',
                    valueColor: c.nextVisit == null ? null : AppColors.primary,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                'Customer Group',
                style: AppText.xs.copyWith(color: AppColors.slate500),
              ),
              const SizedBox(height: 6),
              c.groups.isEmpty
                  ? Text('-', style: AppText.sm)
                  : Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [for (final g in c.groups) Pill.group(g)],
                    ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _NoteCard(customer: c),
        const SizedBox(height: 16),
        SectionCard(
          title: 'Jobs Summary',
          icon: LucideIcons.chartColumn,
          child: Column(
            children: [
              Row(
                children: [
                  _CountTile('Completed', s.completed, const Color(0xFF059669)),
                  _CountTile('Upcoming', s.upcoming, AppColors.primary),
                  _CountTile('Cancelled', s.cancelled, AppColors.slate500),
                  _CountTile('No-Shows', s.noShows, const Color(0xFFDC2626)),
                ],
              ),
              if (money) ...[
                const SizedBox(height: 16),
                const Divider(height: 1, color: AppColors.slate100),
                const SizedBox(height: 16),
                InfoGrid(
                  tiles: [
                    InfoTile(
                      label: 'Total Revenue',
                      value: formatInr(s.revenue),
                    ),
                    InfoTile(
                      label: 'Due Amount',
                      value: formatInr(s.due),
                      valueColor: s.due > 0 ? AppColors.red500 : null,
                    ),
                    InfoTile(
                      label: 'Min Revenue',
                      value: formatInr(s.minRevenue),
                    ),
                    InfoTile(
                      label: 'Max Revenue',
                      value: formatInr(s.maxRevenue),
                    ),
                    InfoTile(
                      label: 'Advance Amount',
                      value: formatInr(s.advance),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: 'Customer Address',
          icon: LucideIcons.mapPin,
          child: c.addresses.isEmpty
              ? const EmptyNote(
                  icon: LucideIcons.mapPinOff,
                  text: 'No address added yet',
                )
              : Column(
                  children: [
                    for (final (i, a) in c.addresses.indexed)
                      Container(
                        margin: EdgeInsets.only(top: i == 0 ? 0 : 10),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: a.primary
                              ? const Color(0xFFF5F6FF)
                              : AppColors.slate50,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: a.primary
                                ? const Color(0xFFC7CCFD)
                                : AppColors.slate200,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Text(
                                  'Address ${i + 1}',
                                  style: AppText.xs.copyWith(
                                    color: AppColors.slate500,
                                  ),
                                ),
                                if (a.primary) ...[
                                  const SizedBox(width: 6),
                                  const Pill(
                                    'Primary',
                                    fg: AppColors.primary,
                                    bg: Color(0xFFE0E4FF),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              a.line,
                              style: AppText.sm.copyWith(
                                color: AppColors.slate900,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _CountTile extends StatelessWidget {
  const _CountTile(this.label, this.value, this.color);

  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      children: [
        Text(
          '$value',
          style: AppText.xxl.copyWith(
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            style: AppText.xs.copyWith(color: AppColors.slate500),
          ),
        ),
      ],
    ),
  );
}

/// Internal note: editable, saved on demand (the client page's).
class _NoteCard extends ConsumerStatefulWidget {
  const _NoteCard({required this.customer});

  final Customer customer;

  @override
  ConsumerState<_NoteCard> createState() => _NoteCardState();
}

class _NoteCardState extends ConsumerState<_NoteCard> {
  bool _editing = false;
  String _text = '';

  void _edit() => setState(() {
    _editing = true;
    _text = widget.customer.note;
  });

  @override
  Widget build(BuildContext context) {
    final c = widget.customer;
    return SectionCard(
      title: 'Internal Note',
      icon: LucideIcons.stickyNote,
      action: _editing
          ? null
          : MiniIconButton(
              icon: LucideIcons.pencil,
              tooltip: 'Edit note',
              onTap: _edit,
            ),
      child: _editing
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppInput(
                  label: 'Note',
                  hideLabel: true,
                  maxLines: 4,
                  maxLength: 1000,
                  hint: 'Write a note...',
                  initialValue: c.note,
                  onChanged: (v) => _text = v,
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: AppButton.negative(
                        label: 'Cancel',
                        expand: true,
                        onPressed: () => setState(() => _editing = false),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: AppButton.positive(
                        label: 'Save Note',
                        expand: true,
                        onPressed: () async {
                          try {
                            await ref
                                .read(customersStore.notifier)
                                .updateCustomer(c.copyWith(note: _text.trim()));
                          } on Exception catch (e) {
                            if (context.mounted) toast(context, '$e');
                            return;
                          }
                          if (mounted) setState(() => _editing = false);
                        },
                      ),
                    ),
                  ],
                ),
              ],
            )
          : c.note.isEmpty
          ? InkWell(
              onTap: _edit,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  'Write a note...',
                  style: AppText.sm.copyWith(color: AppColors.slate400),
                ),
              ),
            )
          : Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFBEB),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                c.note,
                style: AppText.sm.copyWith(color: AppColors.slate700),
              ),
            ),
    );
  }
}

// ── Activity ─────────────────────────────────────────────────────────────

/// The customer's job cards, then a timeline of what happened.
class _Activity extends ConsumerWidget {
  const _Activity({required this.customer, required this.money});

  final Customer customer;
  final bool money;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = customer;
    final jobs = [
      for (final j in ref.watch(jobCardsStore))
        if (j.customer.toLowerCase() == c.name.toLowerCase()) j,
    ];
    final events = <(String, String)>[
      if (c.nextVisit != null) ('Appointment booked', '${c.nextVisit}'),
      if (c.lastVisit != null) ('Vehicle delivered', '${c.lastVisit}'),
      if (c.stats.due > 0 && money)
        ('Invoice partially paid', '${formatInr(c.stats.due)} still due'),
      ('Customer created', c.createdOn.isEmpty ? 'Today' : c.createdOn),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Job Cards',
          style: AppText.lg.copyWith(
            fontWeight: FontWeight.w700,
            color: AppColors.slate900,
          ),
        ),
        const SizedBox(height: 12),
        if (jobs.isEmpty)
          const SectionCard(
            child: EmptyNote(
              icon: LucideIcons.clipboardList,
              text: 'No job cards yet',
            ),
          ),
        for (final j in jobs)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: JobCardTile(card: j, money: money),
          ),
        if (jobs.isEmpty) const SizedBox(height: 16),
        SectionCard(
          title: 'Customer Activity',
          icon: LucideIcons.history,
          child: Column(
            children: [
              for (final (i, (title, detail)) in events.indexed)
                Padding(
                  padding: EdgeInsets.only(top: i == 0 ? 0 : 16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        margin: const EdgeInsets.only(top: 5),
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: i == 0
                              ? AppColors.primary
                              : AppColors.slate300,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: AppText.sm.copyWith(
                                fontWeight: FontWeight.w600,
                                color: AppColors.slate900,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              detail,
                              style: AppText.xs.copyWith(
                                color: AppColors.slate500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

// ── Vehicles ─────────────────────────────────────────────────────────────

class _Vehicles extends ConsumerWidget {
  const _Vehicles({required this.customer, required this.vehicles});

  final Customer customer;
  final List<Vehicle> vehicles;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              'Vehicle(s)',
              style: AppText.lg.copyWith(
                fontWeight: FontWeight.w700,
                color: AppColors.slate900,
              ),
            ),
          ),
          AppButton.negative(
            label: 'Add New',
            icon: LucideIcons.plus,
            size: AppButtonSize.small,
            onPressed: () => openQuickVehicle(context, ref, customer),
          ),
        ],
      ),
      const SizedBox(height: 12),
      if (vehicles.isEmpty)
        const SectionCard(
          child: EmptyNote(icon: LucideIcons.car, text: 'No vehicles yet'),
        ),
      for (final v in vehicles)
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: _VehicleCard(customer: customer, vehicle: v),
        ),
    ],
  );
}

class _VehicleCard extends StatelessWidget {
  const _VehicleCard({required this.customer, required this.vehicle});

  final Customer customer;
  final Vehicle vehicle;

  @override
  Widget build(BuildContext context) {
    final v = vehicle;
    final service = v.record('lastService');
    return SectionCard(
      padding: EdgeInsets.zero,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => openVehicle(context, v.id, fromCustomer: true),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    VehicleAvatar(vehicle: v.name, size: 58),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            v.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.lg.copyWith(
                              fontWeight: FontWeight.w800,
                              color: AppColors.slate900,
                            ),
                          ),
                          const SizedBox(height: 4),
                          NumberPlate(v.plate),
                        ],
                      ),
                    ),
                    const Icon(
                      LucideIcons.chevronRight,
                      color: AppColors.slate400,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    _Fact(LucideIcons.fuel, v.fuel.isEmpty ? '-' : v.fuel),
                    _Fact(
                      LucideIcons.cog,
                      v.transmission.isEmpty ? v.type : v.transmission,
                    ),
                    _Fact(LucideIcons.calendar, v.year.isEmpty ? '-' : v.year),
                  ],
                ),
                if (service != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFECFDF5),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          LucideIcons.wrench,
                          size: 14,
                          color: Color(0xFF047857),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            'Last service ${service.$1}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.xs.copyWith(
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF047857),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Fact extends StatelessWidget {
  const _Fact(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Container(
      margin: const EdgeInsets.only(right: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.slate50,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(icon, size: 14, color: AppColors.slate500),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.xs.copyWith(
                fontWeight: FontWeight.w600,
                color: AppColors.slate700,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
