import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/widgets/app_refresh.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_dropdown.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/page_header.dart';
import '../../features/clients/clients_screen.dart'
    show CardStat, CardStatDivider, StatTile;
import '../../features/clients/clients_widgets.dart';
import '../data/garage_data.dart';
import '../data/garage_models.dart';
import '../data/garage_stores.dart';
import '../job_cards/job_card_form.dart';
import '../job_cards/job_cards_screen.dart' show VehicleAvatar;
import '../widgets/garage_widgets.dart';
import 'vehicle_detail_screen.dart';

const _typeTabs = [
  ('all', 'All'),
  ('Car', 'Cars'),
  ('SUV', 'SUVs'),
  ('Bike', 'Bikes'),
  ('Scooter', 'Scooters'),
];

/// All Vehicles (the dashboard's `/vehicles`, mobile view, in the app's
/// list style): search, four key numbers, type tabs and a card per vehicle.
class VehiclesScreen extends ConsumerStatefulWidget {
  const VehiclesScreen({super.key, this.pushed = false});

  final bool pushed;

  @override
  ConsumerState<VehiclesScreen> createState() => _VehiclesScreenState();
}

class _VehiclesScreenState extends ConsumerState<VehiclesScreen> {
  String _query = '';
  String _tab = 'all';

  @override
  Widget build(BuildContext context) {
    final people = ref.watch(customersStore);
    final all = people.vehicles;
    final q = _query.trim().toLowerCase().replaceAll(RegExp(r'\s'), '');
    final visible = [
      for (final v in all)
        if ((_tab == 'all' || v.type == _tab) &&
            (q.isEmpty ||
                [
                      v.plate,
                      v.make,
                      v.model,
                      people.customer(v.customerId)?.name ?? '',
                      people.customer(v.customerId)?.phone ?? '',
                    ]
                    .join('|')
                    .toLowerCase()
                    .replaceAll(RegExp(r'\s'), '')
                    .contains(q)))
          v,
    ];

    return ColoredBox(
      color: Tone.canvas,
      child: Column(
        children: [
          PageHeader(
            title: 'All Vehicles',
            showBack: widget.pushed,
            actions: [
              AppButton.positive(
                label: 'New Vehicle',
                icon: LucideIcons.plus,
                size: AppButtonSize.small,
                onPressed: () => addVehicleForOwner(context, ref),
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
                        hint: 'Search by vehicle number, model or owner',
                        onChanged: (v) => setState(() => _query = v),
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: _Stats(vehicles: all, customers: people.customers),
                  ),
                  SliverToBoxAdapter(
                    child: _Tabs(
                      all: all,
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
                            icon: LucideIcons.car,
                            text: 'No vehicles found',
                          ),
                        ),
                      ),
                    ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                    sliver: SliverList.separated(
                      itemCount: visible.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 16),
                      itemBuilder: (_, i) => VehicleCard(
                        vehicle: visible[i],
                        owner: people.customer(visible[i].customerId),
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

/// New Vehicle from the list: pick the owner, then the New Vehicle sheet,
/// then the new vehicle's page.
Future<void> addVehicleForOwner(BuildContext context, WidgetRef ref) async {
  final people = ref.read(customersStore);
  final pick = await showAppPicker<int>(
    context,
    title: 'Whose vehicle is it?',
    searchable: true,
    options: [
      for (final c in people.customers)
        DropOption(
          c.id,
          c.name,
          icon: LucideIcons.user,
          subtitle: c.phone.isEmpty ? null : c.phone,
        ),
    ],
  );
  if (pick == null || !context.mounted) return;
  final owner = people.customer(pick.value);
  if (owner == null) return;
  final v = await openQuickVehicle(context, ref, owner);
  if (v != null && context.mounted) openVehicle(context, v.id);
}

class _Stats extends StatelessWidget {
  const _Stats({required this.vehicles, required this.customers});

  final List<Vehicle> vehicles;
  final List<Customer> customers;

  @override
  Widget build(BuildContext context) {
    final makes = <String, int>{};
    for (final v in vehicles) {
      makes[v.make] = (makes[v.make] ?? 0) + 1;
    }
    final top = makes.isEmpty
        ? '-'
        : (makes.entries.toList()..sort((a, b) => b.value - a.value)).first.key;
    final renewals = vehicles
        .where((v) => v.pucExpiry.isNotEmpty || v.insuranceExpiry.isNotEmpty)
        .length;
    final joined = customers.where((c) => c.createdOn.contains('2026')).length;
    final tiles = [
      ('Total Vehicles', LucideIcons.car, '${vehicles.length}', 'Registered'),
      ('Top Make', LucideIcons.award, top, 'Most serviced'),
      (
        'Renewals Coming Up',
        LucideIcons.calendarClock,
        '$renewals',
        'PUC & insurance',
      ),
      ('New Customers', LucideIcons.userPlus, '$joined', 'This year'),
    ];
    return SizedBox(
      height: 148,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
        itemCount: tiles.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (_, i) {
          final (title, icon, value, note) = tiles[i];
          return StatTile(
            title: title,
            icon: icon,
            value: value,
            growth: null,
            hero: i == 0,
            note: note,
          );
        },
      ),
    );
  }
}

/// All / Cars / SUVs / Bikes / Scooters, with counts.
class _Tabs extends StatelessWidget {
  const _Tabs({required this.all, required this.active, required this.onTap});

  final List<Vehicle> all;
  final String active;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    Widget tab(String id, String label, int? n) {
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
              padding: EdgeInsets.fromLTRB(14, 7, n == null ? 14 : 8, 7),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    style: AppText.sm.copyWith(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: on ? Colors.white : Tone.body,
                    ),
                  ),
                  if (n != null) ...[
                    const SizedBox(width: 6),
                    Container(
                      constraints: const BoxConstraints(minWidth: 20),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: on
                            ? Colors.white.withValues(alpha: 0.16)
                            : Tone.wash,
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        '$n',
                        textAlign: TextAlign.center,
                        style: AppText.xs.copyWith(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: on ? Colors.white : Tone.muted,
                        ),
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

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          for (final (id, label) in _typeTabs)
            tab(
              id,
              label,
              id == 'all' ? null : all.where((v) => v.type == id).length,
            ),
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
      '$count vehicle${count == 1 ? '' : 's'}'.toUpperCase(),
      style: AppText.xs.copyWith(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.8,
        color: Tone.muted,
      ),
    ),
  );
}

/// One vehicle, built like the app's client card: vehicle tile, model and
/// specs, a ⋮ menu; the plate and owner; then visits and renewals.
class VehicleCard extends ConsumerWidget {
  const VehicleCard({super.key, required this.vehicle, required this.owner});

  final Vehicle vehicle;
  final Customer? owner;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = vehicle;
    final meta = AppText.xs.copyWith(color: Tone.muted);
    final specs = [
      v.variant,
      v.fuel,
      v.year,
    ].where((s) => s.isNotEmpty).join(' · ');

    return DecoratedBox(
      decoration: raisedSurface(),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          splashColor: Tone.wash,
          highlightColor: Tone.wash,
          onTap: () => openVehicle(context, v.id),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── Vehicle ──
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 4, 0),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    VehicleAvatar(vehicle: v.name, size: 44),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              v.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppText.base.copyWith(
                                fontWeight: FontWeight.w700,
                                color: Tone.ink,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              specs.isEmpty ? v.type : specs,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: meta,
                            ),
                          ],
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Actions for ${formatPlate(v.plate)}',
                      onPressed: () => vehicleActions(context, ref, v),
                      icon: const Icon(
                        LucideIcons.ellipsisVertical,
                        size: 18,
                        color: Tone.body,
                      ),
                    ),
                  ],
                ),
              ),

              // ── Plate and owner ──
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                child: Row(
                  children: [
                    NumberPlate(v.plate),
                    const SizedBox(width: 10),
                    const Icon(LucideIcons.user, size: 12, color: Tone.faint),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        owner?.name ?? '-',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: meta.copyWith(color: Tone.body),
                      ),
                    ),
                  ],
                ),
              ),

              // ── Visits and renewals ──
              Container(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                decoration: const BoxDecoration(
                  color: Color(0xFFF8F9FB),
                  border: Border(top: BorderSide(color: Tone.hairline)),
                ),
                child: Row(
                  children: [
                    CardStat(label: 'Visits', value: '${v.totalVisits}'),
                    const CardStatDivider(),
                    CardStat(
                      label: 'Last visit',
                      value: v.lastVisit?.date ?? '—',
                    ),
                    const CardStatDivider(),
                    CardStat(
                      label: 'PUC expiry',
                      value: v.pucExpiry.isEmpty ? '—' : v.pucExpiry,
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
