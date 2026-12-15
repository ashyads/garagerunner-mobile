import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/widgets/app_refresh.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/page_header.dart';
import '../../features/clients/clients_screen.dart'
    show CardStat, CardStatDivider, StatTile;
import '../../features/clients/clients_widgets.dart';
import '../data/garage_data.dart';
import '../data/garage_models.dart';
import '../data/garage_stores.dart';
import 'customer_actions.dart';
import 'customer_detail_screen.dart';
import 'customer_form.dart';

/// Customers (the dashboard's `/customers`, mobile view, in the app's
/// Clients screen style): search, four key numbers, All / High Paying /
/// group tabs and a card per customer.
class CustomersScreen extends ConsumerStatefulWidget {
  const CustomersScreen({super.key, this.pushed = false});

  final bool pushed;

  @override
  ConsumerState<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends ConsumerState<CustomersScreen> {
  String _query = '';

  /// 'all', 'high-paying' or a group name.
  String _tab = 'all';

  @override
  Widget build(BuildContext context) {
    final people = ref.watch(customersStore);
    final all = people.customers;
    final groups = {for (final c in all) ...c.groups}.toList();
    final q = _query.trim().toLowerCase().replaceAll(RegExp(r'\s'), '');
    final visible = [
      for (final c in all)
        if ((_tab == 'all' ||
                (_tab == 'high-paying' && c.highPaying) ||
                c.groups.contains(_tab)) &&
            (q.isEmpty ||
                [
                      c.name,
                      c.email,
                      c.phone,
                      for (final v in people.vehiclesOf(c.id)) v.plate,
                    ]
                    .join('|')
                    .toLowerCase()
                    .replaceAll(RegExp(r'\s'), '')
                    .contains(q)))
          c,
    ];
    final money = ref.watch(garageUserProvider).canSeeMoney;

    return ColoredBox(
      color: Tone.canvas,
      child: Column(
        children: [
          PageHeader(
            title: 'Customers',
            showBack: widget.pushed,
            actions: [
              AppButton.positive(
                label: 'New Customer',
                icon: LucideIcons.plus,
                size: AppButtonSize.small,
                onPressed: () => createCustomer(context, ref),
              ),
            ],
          ),
          Expanded(
            child: AppRefresh(
              onRefresh: mockRefresh,
              child: CustomScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                slivers: [
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                      child: AppSearchField(
                        hint: 'Search by name, phone or vehicle number',
                        onChanged: (v) => setState(() => _query = v),
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(child: _Stats(all: all)),
                  SliverToBoxAdapter(
                    child: _Tabs(
                      groups: groups,
                      active: _tab,
                      onTap: (t) => setState(() => _tab = t),
                    ),
                  ),
                  SliverToBoxAdapter(child: _ResultLine(count: visible.length)),
                  if (visible.isEmpty)
                    const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
                        child: SectionCard(
                          child: EmptyNote(
                            icon: LucideIcons.userSearch,
                            text: 'No customers found',
                          ),
                        ),
                      ),
                    ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                    sliver: SliverList.separated(
                      itemCount: visible.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 16),
                      itemBuilder: (_, i) => CustomerCard(
                        customer: visible[i],
                        vehicles: people.vehiclesOf(visible[i].id),
                        money: money,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// New Customer from anywhere: the form, then the new customer's profile.
Future<void> createCustomer(BuildContext context, WidgetRef ref) async {
  final c = await openCustomerForm(context);
  if (c != null && context.mounted) openCustomer(context, c.id);
}

class _Stats extends StatelessWidget {
  const _Stats({required this.all});

  final List<Customer> all;

  @override
  Widget build(BuildContext context) {
    final active = all
        .where((c) => c.lastVisit != null || c.nextVisit != null)
        .length;
    final visits = all.isEmpty
        ? 0.0
        : all.fold<int>(0, (a, c) => a + c.totalVisits) / all.length;
    final tiles = [
      (
        'Total Customers',
        LucideIcons.users,
        '${all.length}',
        null as double?,
        'All on record',
      ),
      ('New Customers', LucideIcons.userPlus, '2', 100.0, 'This month'),
      ('Active Customers', LucideIcons.userCheck, '$active', 8.0, 'This month'),
      (
        'Avg. Visits / Customer',
        LucideIcons.repeat,
        visits.toStringAsFixed(1),
        null,
        'All vehicles',
      ),
    ];
    return SizedBox(
      height: 148,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
        itemCount: tiles.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (_, i) {
          final (title, icon, value, growth, note) = tiles[i];
          return StatTile(
            title: title,
            icon: icon,
            value: value,
            growth: growth,
            hero: i == 0,
            note: note,
          );
        },
      ),
    );
  }
}

/// All / High Paying / customer groups.
class _Tabs extends StatelessWidget {
  const _Tabs({
    required this.groups,
    required this.active,
    required this.onTap,
  });

  final List<String> groups;
  final String active;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    Widget tab(String id, String label, {IconData? icon}) {
      final on = active == id;
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: Material(
          color: on ? Tone.navy : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(99),
            side: BorderSide(color: on ? Tone.navy : Tone.hairline),
          ),
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: () => onTap(id),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (icon != null) ...[
                    Icon(
                      icon,
                      size: 13,
                      color: on
                          ? Colors.white.withValues(alpha: 0.85)
                          : Tone.muted,
                    ),
                    const SizedBox(width: 6),
                  ],
                  Text(
                    label,
                    style: AppText.sm.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: on ? Colors.white : Tone.body,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          tab('all', 'All'),
          tab('high-paying', 'High Paying', icon: LucideIcons.star),
          for (final g in groups) tab(g, g, icon: LucideIcons.folder),
        ],
      ),
    );
  }
}

class _ResultLine extends StatelessWidget {
  const _ResultLine({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 18, 16, 10),
    child: Text(
      '$count customer${count == 1 ? '' : 's'}'.toUpperCase(),
      style: AppText.xs.copyWith(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.8,
        color: Tone.muted,
      ),
    ),
  );
}

/// One customer, built like the app's client card: avatar, name and phone,
/// a ⋮ menu; their vehicles as chips; then visits and money.
class CustomerCard extends ConsumerWidget {
  const CustomerCard({
    super.key,
    required this.customer,
    required this.vehicles,
    this.money = true,
  });

  final Customer customer;
  final List<Vehicle> vehicles;
  final bool money;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = customer;
    const shown = 2;
    final meta = AppText.xs.copyWith(color: Tone.muted);

    return DecoratedBox(
      decoration: raisedSurface(),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          splashColor: Tone.wash,
          highlightColor: Tone.wash,
          onTap: () => openCustomer(context, c.id),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── Who ──
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 4, 0),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClientAvatar(name: c.name, size: 44),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    c.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppText.base.copyWith(
                                      fontWeight: FontWeight.w700,
                                      color: Tone.ink,
                                    ),
                                  ),
                                ),
                                if (c.highPaying) ...[
                                  const SizedBox(width: 6),
                                  const Tooltip(
                                    message: 'High paying',
                                    child: Icon(
                                      Icons.star_rounded,
                                      size: 15,
                                      color: Tone.gold,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                const Icon(
                                  LucideIcons.phone,
                                  size: 12,
                                  color: Tone.faint,
                                ),
                                const SizedBox(width: 5),
                                Flexible(
                                  child: Text(
                                    c.phone.isEmpty ? '-' : c.phone,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: meta.copyWith(fontFeatures: tabular),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Actions for ${c.name}',
                      onPressed: () => customerActions(context, ref, c),
                      icon: const Icon(
                        LucideIcons.ellipsisVertical,
                        size: 18,
                        color: Tone.body,
                      ),
                    ),
                  ],
                ),
              ),

              // ── Vehicles ──
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                child: vehicles.isEmpty
                    ? Row(
                        children: [
                          const Icon(
                            LucideIcons.car,
                            size: 13,
                            color: Tone.faint,
                          ),
                          const SizedBox(width: 6),
                          Text('No vehicles yet', style: meta),
                        ],
                      )
                    // One line, always: chips shrink so "+N more" sits
                    // beside them and every card keeps the same height.
                    : Row(
                        children: [
                          for (final (i, v)
                              in vehicles.take(shown).indexed) ...[
                            if (i > 0) const SizedBox(width: 6),
                            Flexible(child: VehicleChip(vehicle: v)),
                          ],
                          if (vehicles.length > shown) ...[
                            const SizedBox(width: 6),
                            Container(
                              height: 40,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: Tone.wash,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                '+${vehicles.length - shown} more',
                                style: AppText.xs.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: Tone.body,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
              ),

              // ── Visits and money ──
              Container(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                decoration: const BoxDecoration(
                  color: Color(0xFFF8F9FB),
                  border: Border(top: BorderSide(color: Tone.hairline)),
                ),
                child: Row(
                  children: [
                    CardStat(label: 'Visits', value: '${c.totalVisits}'),
                    const CardStatDivider(),
                    CardStat(
                      label: 'Last visit',
                      value: c.lastVisit?.date ?? '—',
                    ),
                    const CardStatDivider(),
                    if (!money)
                      CardStat(
                        label: 'Next visit',
                        value: c.nextVisit?.date ?? '—',
                        color: c.nextVisit == null ? null : Tone.accent,
                      )
                    else if (c.stats.due > 0)
                      CardStat(
                        label: 'Due',
                        value: formatInr(c.stats.due),
                        color: Tone.negative,
                      )
                    else
                      CardStat(
                        label: 'Lifetime value',
                        value: c.stats.revenue > 0
                            ? formatInr(c.stats.revenue)
                            : '—',
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A vehicle as a soft accent chip: glyph, make and model, plate (the
/// client card's pet chip).
class VehicleChip extends StatelessWidget {
  const VehicleChip({super.key, required this.vehicle, this.maxWidth = 160});

  final Vehicle vehicle;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(maxWidth: maxWidth),
    child: Container(
      padding: const EdgeInsets.fromLTRB(8, 6, 10, 6),
      decoration: BoxDecoration(
        color: Tone.selectedWash,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            vehicle.twoWheeler ? LucideIcons.bike : LucideIcons.car,
            size: 14,
            color: Tone.accent,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  vehicle.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.xs.copyWith(
                    fontWeight: FontWeight.w700,
                    color: Tone.ink,
                  ),
                ),
                Text(
                  formatPlate(vehicle.plate),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.xs.copyWith(
                    fontSize: 10.5,
                    color: Tone.muted,
                    letterSpacing: 0.3,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
