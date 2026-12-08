import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_input.dart';
import '../calendar/calendar_screen.dart' show CreateFab, openCreateSheet;
import '../appointments/new_appointment_screen.dart' show openNewAppointment;
import 'client_sheets.dart';
import 'clients_store.dart';
import 'clients_widgets.dart';
import 'pet_detail_screen.dart';
import '../../core/widgets/status_bar.dart';
import '../../core/widgets/app_refresh.dart';
import '../../core/names.dart';

/// Client profile (`app/pr/customers/[id]/page.tsx`): hero with contact
/// actions and money, then Overview / Client Activity / Pets.
class ClientDetailScreen extends ConsumerStatefulWidget {
  const ClientDetailScreen({super.key, required this.clientId});

  final int clientId;

  @override
  ConsumerState<ClientDetailScreen> createState() => _ClientDetailState();
}

class _ClientDetailState extends ConsumerState<ClientDetailScreen> {
  final _scroll = ScrollController();
  final _heroKey = GlobalKey();

  String get _view => 'client-view-${widget.clientId}';

  @override
  void initState() {
    super.initState();
    // Signed in: fill the list row with `/customers/{id}` on every open.
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadDetail());
  }

  Future<void> _loadDetail() async {
    if (!mounted || !ref.read(clientsStore).remote) return;
    final draft = ref.read(draftStore(_view).notifier);
    draft.set('loading', true);
    final error = await ref
        .read(clientsStore.notifier)
        .loadDetail(widget.clientId);
    if (!mounted) return;
    draft.setAll({'loading': false, 'error': error});
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Switch tabs without the page springing back.
  ///
  /// Scrolled past the tabs: the new tab opens at its top with the tabs
  /// still stuck. If it is too short to hold that position, the page eases
  /// down to its natural end instead of bouncing.
  void _setTab(int i) {
    final hero = _heroKey.currentContext?.size?.height;
    if (_scroll.hasClients && hero != null && _scroll.offset > hero) {
      _scroll.jumpTo(hero);
    }
    ref.read(draftStore(_view).notifier).set('tab', i);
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
    final c = ref.watch(clientsStore).byId(widget.clientId);
    final view = ref.watch(draftStore(_view));
    if (c == null) {
      final loading = view['loading'] != false;
      final remote = ref.watch(clientsStore.select((s) => s.remote));
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: remote && loading
              ? const CircularProgressIndicator(strokeWidth: 2.5)
              : Text('${view['error'] ?? 'Client not found'}'),
        ),
      );
    }
    final tab = (view['tab'] as int?) ?? 0;
    final setTab = _setTab;

    return Scaffold(
      backgroundColor: const Color(0xFFF3F5FA),
      floatingActionButton: _CreateNewButton(client: c),
      body: AppRefresh(
        onRefresh: _loadDetail,
        topInset: MediaQuery.paddingOf(context).top,
        child: CustomScrollView(
          controller: _scroll,
          slivers: [
            // White status icons over the navy hero; dark once it scrolls away.
            SliverToBoxAdapter(
              child: StatusBarStyle(
                light: true,
                child: KeyedSubtree(
                  key: _heroKey,
                  child: _Hero(client: c),
                ),
              ),
            ),
            // The tabs stick just below the status bar, not under it: once
            // the header's top passes the status bar it grows by the overlap.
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
                      'Client Activity',
                      'Pets (${c.pets.length})',
                    ],
                    index: tab,
                    onTap: setTab,
                    inset: (statusBar - y).clamp(0, statusBar).toDouble(),
                  ),
                );
              },
            ),
            // Detail on its way, or why it didn't arrive.
            if (view['loading'] == true)
              const SliverToBoxAdapter(
                child: LinearProgressIndicator(minHeight: 2),
              )
            else if (view['error'] != null)
              SliverToBoxAdapter(
                child: Material(
                  color: AppColors.red50,
                  child: InkWell(
                    onTap: _loadDetail,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      child: Text(
                        '${view['error']} · Tap to retry',
                        style: AppText.sm.copyWith(color: AppColors.red600),
                      ),
                    ),
                  ),
                ),
              ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 18, 16, 100),
              sliver: SliverToBoxAdapter(
                child: switch (tab) {
                  0 => _Overview(client: c, onDueTap: () => setTab(1)),
                  1 => _Activity(client: c),
                  _ => _Pets(client: c),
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
  const _Hero({required this.client});

  final Client client;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = client;
    final top = MediaQuery.paddingOf(context).top;
    final groups = ref.watch(clientsStore).groups;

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
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      _GlassIcon(
                        icon: LucideIcons.bell,
                        onTap: () => openReminders(context, c),
                      ),
                      if (c.reminders.isNotEmpty)
                        Positioned(
                          right: -2,
                          top: -2,
                          child: Container(
                            width: 18,
                            height: 18,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: const Color(0xFFF59E0B),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: AppColors.darkBlue,
                                width: 2,
                              ),
                            ),
                            child: Text(
                              '${c.reminders.length}',
                              style: const TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(width: 8),
                  _GlassIcon(
                    icon: LucideIcons.ellipsisVertical,
                    onTap: () => _moreActions(context, ref, c),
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
                          'Client #${c.id}',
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
                            if (c.isHighPaying) highPayingPill,
                            if (c.isAppUser) appUserPill,
                            if (c.isPriority) priorityPill,
                            if (c.gender.isNotEmpty)
                              Pill(
                                c.gender,
                                fg: Colors.white,
                                bg: Colors.white.withValues(alpha: 0.16),
                              ),
                            for (final g in groups.where(
                              (g) => c.groupIds.contains(g.id),
                            ))
                              Pill(
                                g.name,
                                fg: Colors.white,
                                bg: (g.color ?? AppColors.primary).withValues(
                                  alpha: 0.55,
                                ),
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
                    onTap: () => notConnected(context, 'Calling'),
                  ),
                  _QuickAction(
                    icon: LucideIcons.messageCircle,
                    label: 'WhatsApp',
                    onTap: () => notConnected(context, 'WhatsApp'),
                  ),
                  _QuickAction(
                    icon: LucideIcons.mail,
                    label: 'Email',
                    onTap: c.email.isEmpty
                        ? null
                        : () => notConnected(context, 'Email'),
                  ),
                  _QuickAction(
                    icon: LucideIcons.calendarPlus,
                    label: 'Book',
                    onTap: () =>
                        openNewAppointment(context, customerId: client.id),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _MoneyTile(
                      label: 'Due',
                      value: rupees(c.due),
                      accent: c.due > 0 ? const Color(0xFFFDA4AF) : null,
                      icon: LucideIcons.receiptText,
                      onTap: () => openClearDuesSheet(context, ref, c.id),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _MoneyTile(
                      label: 'Advance',
                      value: rupees(c.advanceBalance),
                      accent: c.advanceBalance > 0
                          ? const Color(0xFF6EE7B7)
                          : null,
                      icon: LucideIcons.history,
                      onTap: () => openAdvanceHistory(context, ref, c.id),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _MoneyTile(
                      label: 'Revenue',
                      value: rupees(c.revenue),
                      icon: LucideIcons.trendingUp,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The page's ⋮ menu (Edit Client, Add to a Group, Add Advance, Clear
/// Past Dues, Delete Client).
void _moreActions(BuildContext context, WidgetRef ref, Client c) {
  showActionMenu(
    context,
    title: c.name,
    actions: [
      MenuAction(
        'Edit Client',
        LucideIcons.pencil,
        () => openClientForm(context, ref, client: c),
      ),
      MenuAction(
        'Add to a Group',
        LucideIcons.folderPlus,
        () => openAddToGroupSheet(context, ref, {c.id}),
      ),
      MenuAction(
        'Add Advance Amount',
        LucideIcons.wallet,
        () => openAdvanceSheet(context, ref, c.id),
      ),
      MenuAction(
        'Clear Past Dues',
        LucideIcons.receiptText,
        () => openClearDuesSheet(context, ref, c.id),
        hint: c.due > 0 ? '${rupees(c.due)} outstanding' : 'Nothing due',
      ),
      MenuAction('Delete Client', LucideIcons.trash2, () async {
        final ok = await confirmAction(
          context,
          title: 'Delete Client',
          message: '${c.name} and their pets will be removed.',
        );
        if (!ok || !context.mounted) return;
        final err = await ref.read(clientsStore.notifier).deleteClients({c.id});
        if (!context.mounted) return;
        if (err != null) return showFailure(context, err);
        Navigator.of(context).pop();
      }, danger: true),
    ],
  );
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
  Widget build(BuildContext context) {
    return Material(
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
  Widget build(BuildContext context) {
    return Expanded(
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
}

class _MoneyTile extends StatelessWidget {
  const _MoneyTile({
    required this.label,
    required this.value,
    required this.icon,
    this.accent,
    this.onTap,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color? accent;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white.withValues(alpha: 0.1),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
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
        ),
      ),
    );
  }
}

/// Plus button opening "Create New" with this client's options.
class _CreateNewButton extends ConsumerWidget {
  const _CreateNewButton({required this.client});

  final Client client;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return CreateFab(
      onTap: () => openCreateSheet(
        context,
        ref,
        subtitle: 'For ${client.name}',
        actions: [
          MenuAction(
            'New Appointment',
            LucideIcons.calendarPlus,
            () => openNewAppointment(context, customerId: client.id),
            hint: 'Book a visit or service',
          ),
          MenuAction(
            'Add New Pet',
            LucideIcons.pawPrint,
            () => openPetForm(context, ref, client.id),
            hint: 'Register another pet for this client',
          ),
          MenuAction(
            'New Enquiry',
            LucideIcons.messageSquarePlus,
            () => notConnected(context, 'Enquiries'),
            hint: 'Log a call or walk-in',
          ),
          MenuAction(
            'New Lab Test',
            LucideIcons.flaskConical,
            () => notConnected(context, 'Lab tests'),
            hint: 'Order a lab request',
          ),
        ],
      ),
    );
  }
}

/// Pinned segmented tab bar.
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

  /// Extra top space that keeps the tabs clear of the status bar.
  final double inset;

  @override
  double get minExtent => 64 + inset;
  @override
  double get maxExtent => 64 + inset;

  @override
  Widget build(BuildContext context, double shrink, bool overlaps) {
    return Container(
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
  }

  @override
  bool shouldRebuild(_TabBarDelegate old) =>
      old.index != index ||
      old.inset != inset ||
      old.tabs.join() != tabs.join();
}

// ── Overview ─────────────────────────────────────────────────────────────

class _Overview extends ConsumerWidget {
  const _Overview({required this.client, required this.onDueTap});

  final Client client;
  final VoidCallback onDueTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = client;
    final groups = ref
        .watch(clientsStore)
        .groups
        .where((g) => c.groupIds.contains(g.id))
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionCard(
          title: 'Contact Details',
          icon: LucideIcons.contact,
          action: MiniIconButton(
            icon: LucideIcons.pencil,
            tooltip: 'Edit Client',
            onTap: () => openClientForm(context, ref, client: c),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InfoGrid(
                tiles: [
                  InfoTile(label: 'Phone Number', value: c.phoneDisplay),
                  InfoTile(
                    label: 'Alternate Phone',
                    value: c.altPhone.isEmpty ? '-' : c.altPhone,
                  ),
                  InfoTile(
                    label: 'Email ID',
                    value: c.email.isEmpty ? '-' : c.email,
                  ),
                  InfoTile(
                    label: 'Gender',
                    value: c.gender.isEmpty ? '-' : c.gender,
                  ),
                  InfoTile(label: 'Created On', value: dayLabel(c.createdAt)),
                  InfoTile(
                    label: 'Last Visit',
                    value: dayTimeLabel(c.lastVisit),
                  ),
                  InfoTile(
                    label: 'Next Scheduled',
                    value: dayTimeLabel(c.nextVisit),
                    valueColor: c.nextVisit == null ? null : AppColors.primary,
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                'Client Group',
                style: AppText.xs.copyWith(color: AppColors.slate500),
              ),
              const SizedBox(height: 6),
              groups.isEmpty
                  ? Text('-', style: AppText.sm)
                  : Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final g in groups) Pill.group(g.name, g.color),
                      ],
                    ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _NoteCard(client: c),
        const SizedBox(height: 16),
        SectionCard(
          title: 'Bookings Summary',
          icon: LucideIcons.chartColumn,
          child: Column(
            children: [
              Row(
                children: [
                  _CountTile('Completed', c.completed, const Color(0xFF059669)),
                  _CountTile('Upcoming', c.upcoming, AppColors.primary),
                  _CountTile('Cancelled', c.cancelled, AppColors.slate500),
                  _CountTile('No-Shows', c.noShows, const Color(0xFFDC2626)),
                ],
              ),
              const SizedBox(height: 16),
              const Divider(height: 1, color: AppColors.slate100),
              const SizedBox(height: 16),
              InfoGrid(
                tiles: [
                  InfoTile(label: 'Total Revenue', value: rupees(c.revenue)),
                  InfoTile(
                    label: 'Due Amount',
                    value: rupees(c.due),
                    valueColor: AppColors.red500,
                    icon: LucideIcons.externalLink,
                    onTap: onDueTap,
                  ),
                  InfoTile(label: 'Min Revenue', value: rupees(c.minRevenue)),
                  InfoTile(label: 'Max Revenue', value: rupees(c.maxRevenue)),
                  InfoTile(
                    label: 'Advance Amount',
                    value: rupees(c.advanceBalance),
                    icon: LucideIcons.history,
                    onTap: () => openAdvanceHistory(context, ref, c.id),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: 'Client Address',
          icon: LucideIcons.mapPin,
          action: TextButton(
            onPressed: () => openAddressForm(context, ref, c.id),
            child: Text(
              '+ New Address',
              style: AppText.sm.copyWith(
                fontWeight: FontWeight.w600,
                color: AppColors.primary,
              ),
            ),
          ),
          child: c.addresses.isEmpty
              ? const EmptyNote(
                  icon: LucideIcons.mapPinOff,
                  text: 'No addresses added yet',
                )
              : Column(
                  children: [
                    for (final (i, a) in c.sortedAddresses.indexed)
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
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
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
                                    a.full,
                                    style: AppText.sm.copyWith(
                                      color: AppColors.slate900,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            MiniIconButton(
                              icon: LucideIcons.pencil,
                              tooltip: 'Edit',
                              onTap: () => openAddressForm(
                                context,
                                ref,
                                c.id,
                                address: a,
                              ),
                            ),
                            const SizedBox(width: 6),
                            MiniIconButton(
                              icon: LucideIcons.trash2,
                              tooltip: 'Delete',
                              color: AppColors.red500,
                              onTap: () async {
                                final ok = await confirmAction(
                                  context,
                                  title: 'Delete Address',
                                  message:
                                      'Are you sure you want to delete this '
                                      'address?',
                                );
                                if (!ok) return;
                                final err = await ref
                                    .read(clientsStore.notifier)
                                    .deleteAddress(c.id, a.id);
                                if (context.mounted) {
                                  showFailure(context, err);
                                }
                              },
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
  Widget build(BuildContext context) {
    return Expanded(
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
}

/// Internal note (`ClientNoteEditor`): editable, saved on demand.
class _NoteCard extends ConsumerWidget {
  const _NoteCard({required this.client});

  final Client client;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = 'note-${client.id}';
    final d = ref.watch(draftStore(key));
    final editing = d['editing'] as bool? ?? false;
    final draft = ref.read(draftStore(key).notifier);
    return SectionCard(
      title: 'Internal Note',
      icon: LucideIcons.stickyNote,
      action: editing
          ? null
          : MiniIconButton(
              icon: LucideIcons.pencil,
              tooltip: 'Edit note',
              onTap: () => draft.reset({'editing': true, 'text': client.note}),
            ),
      child: editing
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AppInput(
                  label: 'Note',
                  hideLabel: true,
                  maxLines: 4,
                  maxLength: 1000,
                  hint: 'Write a note...',
                  initialValue: client.note,
                  onChanged: (v) => draft.set('text', v),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: AppButton.negative(
                        label: 'Cancel',
                        expand: true,
                        onPressed: () => draft.reset(),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: AppButton.positive(
                        label: 'Save Note',
                        expand: true,
                        onPressed: d['_busy'] == true
                            ? null
                            : () async {
                                draft.set('_busy', true);
                                final err = await ref
                                    .read(clientsStore.notifier)
                                    .setNote(
                                      client.id,
                                      (d['text'] as String?) ?? '',
                                    );
                                if (!context.mounted) return;
                                if (err != null) {
                                  draft.set('_busy', false);
                                  return showFailure(context, err);
                                }
                                draft.reset();
                              },
                      ),
                    ),
                  ],
                ),
              ],
            )
          : client.note.isEmpty
          ? InkWell(
              onTap: () => draft.reset({'editing': true, 'text': ''}),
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
                client.note,
                style: AppText.sm.copyWith(color: AppColors.slate700),
              ),
            ),
    );
  }
}

// ── Client Activity (`AppointmentHistoryView`) ───────────────────────────

class _Activity extends ConsumerWidget {
  const _Activity({required this.client});

  final Client client;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final key = 'client-view-${client.id}';
    final sub = (ref.watch(draftStore(key))['sub'] as int?) ?? 0;
    final c = client;
    const labels = ['Services', 'Products', 'Lab Tests', 'Consent Forms'];
    final rows = switch (sub) {
      0 => c.services,
      1 => c.products,
      2 => c.labActivity,
      _ => const <ActivityRow>[],
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (var i = 0; i < labels.length; i++)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChipX(
                    label: labels[i],
                    selected: sub == i,
                    onTap: () =>
                        ref.read(draftStore(key).notifier).set('sub', i),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (sub == 3) ...[
          if (c.consents.isEmpty)
            const SectionCard(
              child: EmptyNote(
                icon: LucideIcons.fileSignature,
                text: 'No consent forms yet',
              ),
            ),
          for (final f in c.consents)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: SectionCard(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: const Color(0xFFEEF0FF),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        LucideIcons.fileSignature,
                        size: 20,
                        color: AppColors.primary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            f.title,
                            style: AppText.sm.copyWith(
                              fontWeight: FontWeight.w700,
                              color: AppColors.slate900,
                            ),
                          ),
                          Text(
                            '${f.petName} · ${dayLabel(f.date)}',
                            style: AppText.xs.copyWith(
                              color: AppColors.slate500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    f.signed
                        ? const Pill(
                            'Signed',
                            fg: Color(0xFF047857),
                            bg: Color(0xFFD1FAE5),
                          )
                        : const Pill(
                            'Pending',
                            fg: Color(0xFFB45309),
                            bg: Color(0xFFFEF3C7),
                          ),
                  ],
                ),
              ),
            ),
        ] else ...[
          if (rows.isEmpty)
            SectionCard(
              child: EmptyNote(
                icon: LucideIcons.receipt,
                text: 'No ${labels[sub].toLowerCase()} yet',
              ),
            ),
          for (final r in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: ActivityCard(row: r),
            ),
        ],
      ],
    );
  }
}

/// One invoice line in activity / receipts.
class ActivityCard extends StatelessWidget {
  const ActivityCard({super.key, required this.row});

  final ActivityRow row;

  @override
  Widget build(BuildContext context) {
    final r = row;
    return SectionCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      r.invoiceNo,
                      style: AppText.sm.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppColors.primary,
                      ),
                    ),
                    Text(
                      '${dayTimeLabel(r.date)} · ${r.petName}',
                      style: AppText.xs.copyWith(color: AppColors.slate500),
                    ),
                  ],
                ),
              ),
              statusPill(r.status),
            ],
          ),
          const SizedBox(height: 12),
          for (final item in r.items)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  Container(
                    width: 5,
                    height: 5,
                    decoration: const BoxDecoration(
                      color: AppColors.slate400,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      item,
                      style: AppText.sm.copyWith(color: AppColors.slate700),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.only(top: 10),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: AppColors.slate100)),
            ),
            child: Row(
              children: [
                const Icon(
                  LucideIcons.user,
                  size: 13,
                  color: AppColors.slate400,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    r.by,
                    style: AppText.xs.copyWith(color: AppColors.slate500),
                  ),
                ),
                Text(
                  rupees(r.total),
                  style: AppText.base.copyWith(
                    fontWeight: FontWeight.w800,
                    color: AppColors.slate900,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ── Pets ─────────────────────────────────────────────────────────────────

class _Pets extends ConsumerWidget {
  const _Pets({required this.client});

  final Client client;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pets = client.sortedPets;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Pet(s)',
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
              onPressed: () => openPetForm(context, ref, client.id),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (pets.isEmpty)
          const SectionCard(
            child: EmptyNote(icon: LucideIcons.pawPrint, text: 'No pets yet'),
          ),
        for (final p in pets)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: _PetCard(clientId: client.id, pet: p),
          ),
      ],
    );
  }
}

class _PetCard extends StatelessWidget {
  const _PetCard({required this.clientId, required this.pet});

  final int clientId;
  final Pet pet;

  @override
  Widget build(BuildContext context) {
    final p = pet;
    final nextVaccine = p.vaccinations
        .where((v) => v.due != null)
        .map((v) => v.due!)
        .fold<DateTime?>(null, (a, b) => a == null || b.isBefore(a) ? b : a);
    return SectionCard(
      padding: EdgeInsets.zero,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => PetDetailScreen(
                clientId: clientId,
                petId: p.id,
                fromClient: true,
              ),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    PetAvatar(pet: p, size: 58),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  p.name,
                                  style: AppText.lg.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.slate900,
                                  ),
                                ),
                              ),
                              if (p.deceased) ...[
                                const SizedBox(width: 8),
                                deceasedPill,
                              ],
                            ],
                          ),
                          Text(
                            '${titleName(p.species)} · ${titleName(p.breed)}',
                            style: AppText.sm.copyWith(
                              color: AppColors.slate500,
                            ),
                          ),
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
                    _Fact(LucideIcons.cake, p.age),
                    _Fact(
                      p.sex == 'Male' ? LucideIcons.mars : LucideIcons.venus,
                      p.sex,
                    ),
                    _Fact(
                      LucideIcons.weight,
                      '${p.weightKg.toStringAsFixed(p.weightKg < 1 ? 2 : 1)} kg',
                    ),
                  ],
                ),
                if (!p.deceased && nextVaccine != null) ...[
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
                          LucideIcons.syringe,
                          size: 14,
                          color: Color(0xFF047857),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            'Next vaccine ${relativeDay(nextVaccine)}',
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
  Widget build(BuildContext context) {
    return Expanded(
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
}
