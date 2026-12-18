import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderProxyBox;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_refresh.dart';
import '../../core/widgets/common.dart' show InitialsAvatar;
import '../../core/widgets/pinned_bar.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/status_bar.dart';
import '../../features/clients/clients_store.dart' show avatarColors;
import '../../features/clients/clients_widgets.dart';
import '../checkout/garage_checkout.dart';
import '../customers/customer_detail_screen.dart' show openCustomer;
import '../data/garage_data.dart';
import '../data/garage_models.dart';
import '../data/garage_stores.dart';
import '../job_cards/job_card_detail_screen.dart' show openJobCard;
import '../job_cards/job_card_form.dart';

/// Opens vehicle [id]. [fromCustomer]: opened from its owner's profile, so
/// the owner link goes back there instead of opening it again.
void openVehicle(BuildContext context, int id, {bool fromCustomer = false}) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            VehicleDetailScreen(vehicleId: id, fromCustomer: fromCustomer),
      ),
    );

/// A vehicle's ⋮ menu: Edit Vehicle, New Job Card, Checkout, View Owner,
/// Delete Vehicle.
/// [onDeleted] runs after a delete (the vehicle page closes itself).
void vehicleActions(
  BuildContext context,
  WidgetRef ref,
  Vehicle v, {
  VoidCallback? onDeleted,
}) => showActionMenu(
  context,
  title: v.name,
  subtitle: formatPlate(v.plate),
  actions: [
    MenuAction(
      'Edit Vehicle',
      LucideIcons.squarePen,
      () => openEditVehicle(context, ref, v),
      hint: 'Number plate, model, fuel, insurance and more',
    ),
    MenuAction(
      'New Job Card',
      LucideIcons.clipboardPlus,
      () => openJobCardForm(context, customerId: v.customerId, vehicleId: v.id),
    ),
    MenuAction(
      'Checkout',
      LucideIcons.shoppingCart,
      () => openGarageCheckout(
        context,
        ref,
        customerId: v.customerId,
        vehicleId: v.id,
      ),
    ),
    MenuAction(
      'View Owner',
      LucideIcons.user,
      () => openCustomer(context, v.customerId),
    ),
    MenuAction('Delete Vehicle', LucideIcons.trash2, () async {
      final ok = await confirmAction(
        context,
        title: 'Delete Vehicle',
        message: '${formatPlate(v.plate)} will be removed from its owner.',
      );
      if (!ok || !context.mounted) return;
      try {
        await ref.read(customersStore.notifier).deleteVehicle(v.id);
      } on Exception catch (e) {
        if (context.mounted) toast(context, '$e');
        return;
      }
      if (!context.mounted) return;
      toast(context, '${formatPlate(v.plate)} deleted');
      onDeleted?.call();
    }, danger: true),
  ],
);

/// A vehicle, built as the app's pet page: a hero in the vehicle's own
/// colour (back, New Job Card, ⋮; the vehicle, its owner and four facts),
/// then its details and records on the page canvas. No tabs: a vehicle has
/// little enough to show on one page.
class VehicleDetailScreen extends ConsumerWidget {
  const VehicleDetailScreen({
    super.key,
    required this.vehicleId,
    this.fromCustomer = false,
  });

  final int vehicleId;
  final bool fromCustomer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final people = ref.watch(customersStore);
    final v = people.vehicles.where((v) => v.id == vehicleId).firstOrNull;
    if (v == null) {
      return Scaffold(
        backgroundColor: const Color(0xFFF3F5FA),
        appBar: const PageHeader(title: 'Vehicle Profile', showBack: true),
        body: Center(
          child: Text(
            'Vehicle not found',
            style: AppText.sm.copyWith(color: Tone.muted),
          ),
        ),
      );
    }
    final owner = people.customer(v.customerId);
    final money = ref.watch(garageUserProvider).canSeeMoney;
    String key(String p) =>
        p.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();
    final jobs = [
      for (final j in ref.watch(jobCardsStore))
        if (key(j.plate) == key(v.plate)) j,
    ];
    final coOwner = v.raw['coOwner'];

    return Scaffold(
      backgroundColor: const Color(0xFFF3F5FA),
      extendBody: true,
      bottomNavigationBar: PinnedActionBar(
        child: Row(
          children: [
            Expanded(
              child: AppButton.negative(
                label: 'New Job Card',
                icon: LucideIcons.clipboardPlus,
                size: AppButtonSize.cta,
                expand: true,
                onPressed: () => openJobCardForm(
                  context,
                  customerId: v.customerId,
                  vehicleId: v.id,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AppButton.positive(
                label: 'Checkout',
                icon: LucideIcons.shoppingCart,
                size: AppButtonSize.cta,
                expand: true,
                onPressed: () => openGarageCheckout(
                  context,
                  ref,
                  customerId: v.customerId,
                  vehicleId: v.id,
                ),
              ),
            ),
          ],
        ),
      ),
      // The body's own context knows the bar's height (for the padding).
      body: Builder(
        builder: (inner) => AppRefresh(
          onRefresh: mockRefresh,
          topInset: MediaQuery.paddingOf(context).top,
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: StatusBarStyle(
                  light: true,
                  child: _VehicleHero(
                    vehicle: v,
                    owner: owner,
                    fromCustomer: fromCustomer,
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
                sliver: SliverToBoxAdapter(
                  child:
                      // The owner and co-owner (opens the owner's profile).
                      Container(
                        decoration: raisedSurface(radius: 16),
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          children: [
                            _PersonRow(
                              label: 'Owner',
                              name: owner?.name ?? '-',
                              detail: owner?.phone ?? '',
                              tint: const Color(0xFFDCFCE7),
                              ink: const Color(0xFF008236),
                              onTap: owner == null
                                  ? null
                                  : fromCustomer
                                  ? () => Navigator.of(context).maybePop()
                                  : () => openCustomer(context, owner.id),
                            ),
                            if (coOwner is Map) ...[
                              const Divider(
                                height: 1,
                                indent: 70,
                                color: Tone.hairline,
                              ),
                              _PersonRow(
                                label:
                                    'Co-owner · ${coOwner['relation'] ?? ''}',
                                name: '${coOwner['name'] ?? '-'}',
                                detail: '${coOwner['phone'] ?? ''}',
                                tint: const Color(0xFFE0E7FF),
                                ink: AppColors.primary,
                              ),
                            ],
                          ],
                        ),
                      ),
                ),
              ),
              // At a glance: chips (pinned on scroll, as the profile's
              // tabs) over swipeable cards, then the history.
              _Overview(
                vehicle: v,
                below: [
                  // Everything done on the vehicle, newest first.
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      20,
                      16,
                      pinnedBarInset(inner, 32),
                    ),
                    sliver: SliverToBoxAdapter(
                      child: _Timeline(
                        entries: _historyOf(v, jobs),
                        money: money,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _VehicleHero extends ConsumerWidget {
  const _VehicleHero({
    required this.vehicle,
    required this.owner,
    required this.fromCustomer,
  });

  final Vehicle vehicle;
  final Customer? owner;
  final bool fromCustomer;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = vehicle;
    final top = MediaQuery.paddingOf(context).top;
    // Each vehicle keeps its own colour, as each pet does.
    final base = avatarColors[v.id.abs() % avatarColors.length];
    final dark = Color.lerp(base, AppColors.sidebar, 0.55)!;
    final o = owner;

    return Container(
      padding: EdgeInsets.fromLTRB(16, top + 8, 16, 22),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [base, dark],
        ),
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _Glass(
                icon: LucideIcons.arrowLeft,
                onTap: () => Navigator.of(context).maybePop(),
              ),
              const Spacer(),
              Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => openJobCardForm(
                    context,
                    customerId: v.customerId,
                    vehicleId: v.id,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    child: Row(
                      children: [
                        Icon(LucideIcons.clipboardPlus, size: 16, color: dark),
                        const SizedBox(width: 6),
                        Text(
                          'New Job Card',
                          style: AppText.xs.copyWith(
                            fontWeight: FontWeight.w700,
                            color: dark,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _Glass(
                icon: LucideIcons.ellipsisVertical,
                onTap: () => vehicleActions(
                  context,
                  ref,
                  v,
                  onDeleted: () => Navigator.of(context).maybePop(),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.25),
                ),
                child: Container(
                  width: 72,
                  height: 72,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    v.twoWheeler ? LucideIcons.bike : LucideIcons.car,
                    size: 36,
                    color: base,
                  ),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      v.name,
                      style: AppText.xxl.copyWith(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      '${v.type} · ${formatPlate(v.plate)}',
                      style: AppText.sm.copyWith(color: Colors.white70),
                    ),
                    if (o != null) ...[
                      const SizedBox(height: 8),
                      _OwnerLink(
                        name: o.name,
                        onTap: fromCustomer
                            ? () => Navigator.of(context).maybePop()
                            : () => openCustomer(context, o.id),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              _HeroFact(label: 'Year', value: v.year.isEmpty ? '-' : v.year),
              _HeroFact(label: 'Fuel', value: v.fuel.isEmpty ? '-' : v.fuel),
              _HeroFact(
                label: 'Odometer',
                value: v.odometer == null ? '-' : '${v.odometer} km',
              ),
              _HeroFact(label: 'Visits', value: '${v.totalVisits}'),
            ],
          ),
        ],
      ),
    );
  }
}

/// The owner, on frosted glass: opens their profile (or, when the vehicle
/// was opened from it, goes back there).
class _OwnerLink extends StatelessWidget {
  const _OwnerLink({required this.name, required this.onTap});

  final String name;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white.withValues(alpha: 0.16),
    shape: StadiumBorder(
      side: BorderSide(color: Colors.white.withValues(alpha: 0.22)),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 5, 8, 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(LucideIcons.user, size: 13, color: Colors.white),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.xs.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 2),
            const Icon(
              LucideIcons.chevronRight,
              size: 14,
              color: Colors.white70,
            ),
          ],
        ),
      ),
    ),
  );
}

class _Glass extends StatelessWidget {
  const _Glass({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white.withValues(alpha: 0.18),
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

class _HeroFact extends StatelessWidget {
  const _HeroFact({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Container(
      margin: const EdgeInsets.symmetric(horizontal: 3),
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: AppText.sm.copyWith(
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
          ),
          Text(
            label,
            style: AppText.xs.copyWith(fontSize: 11, color: Colors.white70),
          ),
        ],
      ),
    ),
  );
}

/// Owner / co-owner row: initials, role, name and phone.
class _PersonRow extends StatelessWidget {
  const _PersonRow({
    required this.label,
    required this.name,
    required this.tint,
    required this.ink,
    this.detail = '',
    this.onTap,
  });

  final String label;
  final String name;
  final String detail;
  final Color tint;
  final Color ink;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: tint, shape: BoxShape.circle),
              child: Text(
                InitialsAvatar.initials(name),
                style: AppText.sm.copyWith(
                  fontWeight: FontWeight.w700,
                  color: ink,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label.toUpperCase(),
                    style: AppText.xs.copyWith(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                      color: Tone.muted,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.base.copyWith(
                      fontWeight: FontWeight.w700,
                      color: Tone.ink,
                    ),
                  ),
                  if (detail.isNotEmpty)
                    Text(
                      detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.xs.copyWith(color: Tone.body),
                    ),
                ],
              ),
            ),
            if (onTap != null)
              const Icon(LucideIcons.chevronRight, size: 18, color: Tone.faint),
          ],
        ),
      ),
    ),
  );
}

// ── At a glance ──────────────────────────────────────────────────────────

const _green = Color(0xFF059669);
const _amber = Color(0xFFD97706);
const _violet = Color(0xFF7C3AED);
const _blue = Color(0xFF2563EB);
const _red = Color(0xFFDC2626);

/// "14 Mar 2027" (as vehicle records keep dates) as a date.
DateTime? _day(String s) {
  if (s.trim().isEmpty) return null;
  try {
    return DateFormat('d MMM yyyy').parseLoose(s.trim());
  } on FormatException {
    return null;
  }
}

/// Where a renewal stands: label and colour ("Valid", "Due in 12 days",
/// "Expired", "Not on file").
(String, Color) _renewal(String date) {
  final d = _day(date);
  if (d == null) return ('Not on file', Tone.faint);
  final now = DateTime.now();
  final days = d.difference(DateTime(now.year, now.month, now.day)).inDays;
  if (days < 0) return ('Expired', _red);
  if (days <= 30) return ('Due in $days day${days == 1 ? '' : 's'}', _amber);
  return ('Valid', _green);
}

/// The vehicle at a glance: chips (Details, Renewals, Service, Inspection,
/// Parts) over full-width cards that swipe in step with them.
class _Overview extends ConsumerStatefulWidget {
  const _Overview({required this.vehicle, this.below = const []});

  final Vehicle vehicle;

  /// Slivers under the cards, which the pinned chips stay over.
  final List<Widget> below;

  @override
  ConsumerState<_Overview> createState() => _OverviewState();
}

class _OverviewState extends ConsumerState<_Overview> {
  final _pages = PageController();
  final _chips = <int, GlobalKey>{};
  final _heights = <int, double>{};
  int _page = 0;

  /// Selects page [i]: its chip scrolls into view.
  void _select(int i) {
    setState(() => _page = i);
    final chip = _chips[i]?.currentContext;
    if (chip != null) {
      Scrollable.ensureVisible(
        chip,
        alignment: 0.5,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  final _pager = GlobalKey();

  void _go(int i) {
    _select(i);
    // Pinned over content further down: bring the cards back up under
    // the chips.
    final box = _pager.currentContext?.findRenderObject() as RenderBox?;
    final scroll = Scrollable.maybeOf(context)?.position;
    if (box != null && scroll != null) {
      final under = MediaQuery.paddingOf(context).top + _ChipsDelegate.height;
      final gap = box.localToGlobal(Offset.zero).dy - under;
      if (gap < 0) {
        scroll.animateTo(
          (scroll.pixels + gap).clamp(0, scroll.maxScrollExtent),
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
        );
      }
    }
    _pages.animateToPage(
      i,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.vehicle;
    final tabs = <(String, IconData, Widget)>[
      ('Details', LucideIcons.car, _DetailsCard(vehicle: v)),
      (
        'Renewals',
        LucideIcons.shieldCheck,
        _RenewalsCard(
          vehicle: v,
          onEdit: () => openEditVehicle(context, ref, v),
        ),
      ),
      for (final (key, label, title, icon, color) in [
        ('lastService', 'Service', 'Last Service', LucideIcons.wrench, _green),
        (
          'lastInspection',
          'Inspection',
          'Last Inspection',
          LucideIcons.clipboardCheck,
          _amber,
        ),
        ('lastParts', 'Parts', 'Parts Replaced', LucideIcons.package, _violet),
      ])
        (
          label,
          icon,
          _RecordCard(
            title: title,
            icon: icon,
            color: color,
            record: v.record(key),
          ),
        ),
    ];
    return SliverMainAxisGroup(
      slivers: [
        // Sticky chips that stop just below the status bar (as the pet
        // page's tabs).
        SliverLayoutBuilder(
          builder: (context, sc) {
            final statusBar = MediaQuery.paddingOf(context).top;
            final y = sc.scrollOffset > 0
                ? -sc.scrollOffset
                : sc.viewportMainAxisExtent - sc.remainingPaintExtent;
            return SliverPersistentHeader(
              pinned: true,
              delegate: _ChipsDelegate(
                inset: (statusBar - y).clamp(0, statusBar).toDouble(),
                page: _page,
                chips: Row(
                  children: [
                    for (final (i, t) in tabs.indexed) ...[
                      if (i > 0) const SizedBox(width: 8),
                      ChoiceChipX(
                        key: _chips.putIfAbsent(i, GlobalKey.new),
                        label: t.$1,
                        icon: t.$2,
                        selected: _page == i,
                        onTap: () => _go(i),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        ),
        SliverToBoxAdapter(
          child: Padding(
            key: _pager,
            padding: const EdgeInsets.only(top: 6),
            child: // As tall as the card on show (each card keeps its own height).
            AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: SizedBox(
                height: _heights[_page] ?? 200,
                child: PageView(
                  controller: _pages,
                  onPageChanged: _select,
                  children: [
                    for (final (i, t) in tabs.indexed)
                      OverflowBox(
                        alignment: Alignment.topCenter,
                        minHeight: 0,
                        maxHeight: double.infinity,
                        child: _Measured(
                          onHeight: (h) {
                            if (_heights[i] != h) {
                              setState(() => _heights[i] = h);
                            }
                          },
                          child: Padding(
                            // Room for the card's shadow below.
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                            child: t.$3,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        ...widget.below,
      ],
    );
  }
}

/// The overview's chips, pinned on the page canvas.
class _ChipsDelegate extends SliverPersistentHeaderDelegate {
  _ChipsDelegate({required this.chips, required this.page, this.inset = 0});

  static const height = 58.0;

  final Widget chips;
  final int page;

  /// Extra top space that keeps the chips clear of the status bar.
  final double inset;

  @override
  double get minExtent => height + inset;
  @override
  double get maxExtent => height + inset;

  @override
  Widget build(BuildContext context, double shrink, bool overlaps) => Container(
    padding: EdgeInsets.only(top: inset),
    decoration: BoxDecoration(
      color: const Color(0xFFF3F5FA),
      // A hairline once content scrolls underneath.
      border: Border(
        bottom: BorderSide(
          color: shrink > 0 ? Tone.hairline : Colors.transparent,
        ),
      ),
    ),
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
      child: chips,
    ),
  );

  @override
  bool shouldRebuild(_ChipsDelegate old) =>
      old.page != page || old.inset != inset || old.chips != chips;
}

/// Reports its child's height after each layout.
class _Measured extends SingleChildRenderObjectWidget {
  const _Measured({required this.onHeight, super.child});

  final ValueChanged<double> onHeight;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMeasured(onHeight);

  @override
  void updateRenderObject(BuildContext context, _RenderMeasured r) =>
      r.onHeight = onHeight;
}

class _RenderMeasured extends RenderProxyBox {
  _RenderMeasured(this.onHeight);

  ValueChanged<double> onHeight;
  double? _last;

  @override
  void performLayout() {
    super.performLayout();
    final h = size.height;
    if (h != _last) {
      _last = h;
      WidgetsBinding.instance.addPostFrameCallback((_) => onHeight(h));
    }
  }
}

/// "View all" (or any) link for a card's header.
class _CardLink extends StatelessWidget {
  const _CardLink(this.label, this.onTap);

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: onTap,
    behavior: HitTestBehavior.opaque,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Text(
        label,
        style: AppText.sm.copyWith(
          fontWeight: FontWeight.w700,
          color: AppColors.primary,
        ),
      ),
    ),
  );
}

class _DetailsCard extends StatelessWidget {
  const _DetailsCard({required this.vehicle});

  final Vehicle vehicle;

  @override
  Widget build(BuildContext context) {
    final v = vehicle;
    String or(String s) => s.isEmpty ? '-' : s;
    return SectionCard(
      title: 'Vehicle Details',
      icon: LucideIcons.car,
      action: _CardLink('View all', () => _openDetails(context, v)),
      child: InfoGrid(
        tiles: [
          InfoTile(label: 'Variant', value: or(v.variant)),
          InfoTile(label: 'Transmission', value: or(v.transmission)),
          InfoTile(label: 'Colour', value: or(v.colour)),
          InfoTile(label: 'Vehicle ID', value: or(v.customId)),
          InfoTile(label: 'Chassis / VIN', value: or(v.vin)),
          InfoTile(label: 'Engine Number', value: or(v.engineNo)),
        ],
      ),
    );
  }
}

/// Insurance and PUC: each a date whose status is what matters, with a
/// bar for the time left in the year.
class _RenewalsCard extends StatelessWidget {
  const _RenewalsCard({required this.vehicle, required this.onEdit});

  final Vehicle vehicle;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final v = vehicle;
    return SectionCard(
      title: 'Insurance & PUC',
      icon: LucideIcons.shieldCheck,
      action: _CardLink('Update', onEdit),
      child: Column(
        children: [
          _Renewal(
            name: 'Insurance',
            detail: v.insurer,
            date: v.insuranceExpiry,
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Divider(height: 1, color: Tone.hairline),
          ),
          _Renewal(name: 'PUC', date: v.pucExpiry),
        ],
      ),
    );
  }
}

class _Renewal extends StatelessWidget {
  const _Renewal({required this.name, required this.date, this.detail = ''});

  final String name;
  final String detail;
  final String date;

  @override
  Widget build(BuildContext context) {
    final (status, color) = _renewal(date);
    final d = _day(date);
    final now = DateTime.now();
    final left = d == null
        ? 0
        : d.difference(DateTime(now.year, now.month, now.day)).inDays;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: AppText.base.copyWith(
                      fontWeight: FontWeight.w700,
                      color: Tone.ink,
                    ),
                  ),
                  Text(
                    [
                      if (detail.isNotEmpty) detail,
                      date.isEmpty ? 'Expiry not on file' : 'Till $date',
                    ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.xs.copyWith(color: Tone.body),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Pill(status, fg: color, bg: color.withValues(alpha: 0.1)),
          ],
        ),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: LinearProgressIndicator(
            value: d == null ? 0 : (left / 365).clamp(0.0, 1.0),
            minHeight: 6,
            color: color,
            backgroundColor: const Color(0xFFEEF0F4),
          ),
        ),
      ],
    );
  }
}

/// The latest service, inspection or parts record: its date and items.
class _RecordCard extends StatelessWidget {
  const _RecordCard({
    required this.title,
    required this.icon,
    required this.color,
    required this.record,
  });

  static const _shown = 4;

  final String title;
  final IconData icon;
  final Color color;
  final (String, List<String>)? record;

  @override
  Widget build(BuildContext context) {
    final r = record;
    final items = r?.$2 ?? const <String>[];
    return SectionCard(
      title: title,
      icon: icon,
      action: r == null
          ? null
          : Pill(
              r.$1,
              fg: color,
              bg: color.withValues(alpha: 0.1),
              icon: LucideIcons.calendar,
            ),
      child: r == null
          ? EmptyNote(icon: icon, text: 'No ${title.toLowerCase()} yet')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final item in items.take(_shown)) _Item(item, color),
                if (items.length > _shown)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: _CardLink(
                      '+${items.length - _shown} more',
                      () => _openRecord(context, title, icon, color, r),
                    ),
                  ),
              ],
            ),
    );
  }
}

/// Every detail on file for the vehicle, in a sheet.
void _openDetails(BuildContext context, Vehicle v) {
  String or(String s) => s.isEmpty ? '-' : s;
  showFormSheet<void>(
    context,
    title: 'Vehicle Details',
    subtitle: '${v.name} · ${formatPlate(v.plate)}',
    icon: LucideIcons.car,
    canvas: true,
    tall: false,
    body: (_) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionCard(
          title: 'Vehicle',
          icon: LucideIcons.car,
          child: InfoGrid(
            tiles: [
              InfoTile(label: 'Vehicle ID', value: or(v.customId)),
              InfoTile(label: 'Type', value: or(v.type)),
              InfoTile(label: 'Make', value: or(v.make)),
              InfoTile(label: 'Model', value: or(v.model)),
              InfoTile(label: 'Variant', value: or(v.variant)),
              InfoTile(label: 'Fuel', value: or(v.fuel)),
              InfoTile(label: 'Transmission', value: or(v.transmission)),
              InfoTile(label: 'Year', value: or(v.year)),
              InfoTile(label: 'Colour', value: or(v.colour)),
              InfoTile(
                label: 'Odometer',
                value: v.odometer == null ? '-' : '${v.odometer} km',
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: 'Documents & Renewals',
          icon: LucideIcons.fileText,
          child: InfoGrid(
            tiles: [
              InfoTile(label: 'Registration', value: formatPlate(v.plate)),
              InfoTile(label: 'Chassis / VIN', value: or(v.vin)),
              InfoTile(label: 'Engine Number', value: or(v.engineNo)),
              InfoTile(label: 'Insurer', value: or(v.insurer)),
              InfoTile(label: 'Insurance Expiry', value: or(v.insuranceExpiry)),
              InfoTile(label: 'PUC Expiry', value: or(v.pucExpiry)),
            ],
          ),
        ),
      ],
    ),
  );
}

/// One dated record's items, in a sheet.
void _openRecord(
  BuildContext context,
  String title,
  IconData icon,
  Color color,
  (String, List<String>) r,
) => showFormSheet<void>(
  context,
  title: title,
  subtitle: r.$1,
  icon: icon,
  canvas: true,
  tall: false,
  body: (_) => SectionCard(
    child: Column(children: [for (final item in r.$2) _Item(item, color)]),
  ),
);

class _Item extends StatelessWidget {
  const _Item(this.text, this.color);

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 3),
          child: Icon(LucideIcons.check, size: 14, color: color),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: AppText.sm.copyWith(color: AppColors.slate700),
          ),
        ),
      ],
    ),
  );
}

// ── History ──────────────────────────────────────────────────────────────

/// One dated thing done on the vehicle.
class _Entry {
  const _Entry({
    required this.when,
    required this.date,
    required this.kind,
    required this.icon,
    required this.color,
    required this.items,
    this.job,
  });

  final DateTime when;
  final String date;
  final String kind;
  final IconData icon;
  final Color color;
  final List<String> items;
  final JobCard? job;
}

/// A job card's "Today, 9:15 AM" / "Yesterday, ..." / "03 Dec 2026" as a
/// day (today when it can't be read).
DateTime _jobDay(String s) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final head = s.split(',').first.trim().toLowerCase();
  if (head == 'today') return today;
  if (head == 'yesterday') return today.subtract(const Duration(days: 1));
  return _day(s.split(',').first) ?? today;
}

/// The service, inspection and parts records and the job cards, newest
/// first (job cards first on the same day: they're the newest work).
List<_Entry> _historyOf(Vehicle v, List<JobCard> jobs) {
  final out = <_Entry>[
    for (final j in jobs)
      _Entry(
        when: _jobDay(j.createdAt),
        date: j.createdAt,
        kind: 'Job Card',
        icon: LucideIcons.clipboardList,
        color: _blue,
        items: [j.service],
        job: j,
      ),
    for (final (key, kind, icon, color) in [
      ('lastService', 'Service', LucideIcons.wrench, _green),
      ('lastInspection', 'Inspection', LucideIcons.clipboardCheck, _amber),
      ('lastParts', 'Parts Replaced', LucideIcons.package, _violet),
    ])
      if (v.record(key) case final r?)
        _Entry(
          when: _day(r.$1) ?? DateTime(2000),
          date: r.$1,
          kind: kind,
          icon: icon,
          color: color,
          items: r.$2,
        ),
  ];
  out.sort((a, b) {
    final c = b.when.compareTo(a.when);
    if (c != 0) return c;
    return (b.job != null ? 1 : 0) - (a.job != null ? 1 : 0);
  });
  return out;
}

/// Service history, as the app's pet history: a rail of dots (the newest
/// filled) beside a card per entry.
class _Timeline extends StatelessWidget {
  const _Timeline({required this.entries, required this.money});

  final List<_Entry> entries;
  final bool money;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        'Service History',
        style: AppText.lg.copyWith(
          fontWeight: FontWeight.w700,
          color: AppColors.slate900,
        ),
      ),
      const SizedBox(height: 12),
      if (entries.isEmpty)
        const SectionCard(
          child: EmptyNote(
            icon: LucideIcons.history,
            text: 'No service history yet',
          ),
        )
      else
        for (final (i, e) in entries.indexed)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 22,
                  child: Column(
                    children: [
                      Container(
                        width: 14,
                        height: 14,
                        margin: const EdgeInsets.only(top: 18),
                        decoration: BoxDecoration(
                          color: i == 0 ? AppColors.primary : Colors.white,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.primary,
                            width: 3,
                          ),
                        ),
                      ),
                      if (i < entries.length - 1)
                        Expanded(
                          child: Container(
                            width: 2,
                            color: const Color(0xFFC7CCFD),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                      bottom: i < entries.length - 1 ? 16 : 0,
                    ),
                    child: _HistoryCard(entry: e, money: money),
                  ),
                ),
              ],
            ),
          ),
    ],
  );
}

class _HistoryCard extends StatelessWidget {
  const _HistoryCard({required this.entry, required this.money});

  final _Entry entry;
  final bool money;

  @override
  Widget build(BuildContext context) {
    final e = entry;
    final j = e.job;
    final card = SectionCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  e.date,
                  style: AppText.sm.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.slate900,
                  ),
                ),
              ),
              Pill(
                e.kind,
                fg: e.color,
                bg: e.color.withValues(alpha: 0.1),
                icon: e.icon,
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (j == null)
            for (final item in e.items) _Item(item, e.color)
          else ...[
            Text(
              j.service,
              style: AppText.sm.copyWith(
                fontWeight: FontWeight.w600,
                color: AppColors.slate700,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Text(
                  '${j.id} · ${j.status.label}',
                  style: AppText.xs.copyWith(color: Tone.body),
                ),
                const Spacer(),
                if (money && j.estimatedCost.isNotEmpty)
                  Text(
                    j.estimatedCost,
                    style: AppText.sm.copyWith(
                      fontWeight: FontWeight.w700,
                      color: Tone.ink,
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
    if (j == null) return card;
    return GestureDetector(
      onTap: () => openJobCard(context, j.id),
      behavior: HitTestBehavior.opaque,
      child: card,
    );
  }
}
