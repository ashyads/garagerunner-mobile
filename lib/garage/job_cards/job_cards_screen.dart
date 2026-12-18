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
import '../staff/staff_data.dart' show shortInr;
import '../data/garage_stores.dart';
import '../widgets/garage_widgets.dart';
import 'job_card_detail_screen.dart';
import 'job_card_form.dart';

/// Job Cards (the dashboard's `/job-cards`, mobile view): search, four
/// key numbers, status tabs with counts and a card per job. Tap a card to
/// edit it; New Job Card checks a vehicle in.
class JobCardsScreen extends ConsumerStatefulWidget {
  const JobCardsScreen({super.key, this.pushed = false});

  final bool pushed;

  @override
  ConsumerState<JobCardsScreen> createState() => _JobCardsScreenState();
}

class _JobCardsScreenState extends ConsumerState<JobCardsScreen> {
  String _query = '';

  /// null is All.
  JobCardStatus? _tab;

  bool _matches(JobCard j) {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return true;
    final plate = j.plate.replaceAll(RegExp(r'\s'), '').toLowerCase();
    return j.id.toLowerCase().contains(q) ||
        j.customer.toLowerCase().contains(q) ||
        j.vehicle.toLowerCase().contains(q) ||
        j.plate.toLowerCase().contains(q) ||
        plate.contains(q.replaceAll(RegExp(r'\s'), ''));
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(jobCardsStore);
    final searched = all.where(_matches).toList();
    final visible = [
      for (final j in searched)
        if (_tab == null || j.status == _tab) j,
    ];
    final money = ref.watch(garageUserProvider).canSeeMoney;

    return ColoredBox(
      color: Tone.canvas,
      child: Column(
        children: [
          PageHeader(
            title: 'Job Board',
            showBack: widget.pushed,
            actions: [
              AppButton.positive(
                label: 'New Job Card',
                icon: LucideIcons.plus,
                size: AppButtonSize.small,
                onPressed: () => openJobCardForm(context),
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
                        hint: 'Search by job no, customer or vehicle number',
                        onChanged: (v) => setState(() => _query = v),
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: _Stats(all: all, money: money),
                  ),
                  SliverToBoxAdapter(
                    child: _StatusTabs(
                      cards: searched,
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
                            icon: LucideIcons.clipboardList,
                            text:
                                'No job cards match. Try a different '
                                'registration number or clear the filter.',
                          ),
                        ),
                      ),
                    ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                    sliver: SliverList.separated(
                      itemCount: visible.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 16),
                      itemBuilder: (_, i) =>
                          JobCardTile(card: visible[i], money: money),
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

/// Open Job Cards, In the Bay, Ready for Pickup, Avg. Job Value.
/// The average estimate of the job cards that have one ("₹8.9K"), or "-".
String _average(List<JobCard> cards) {
  final values = cards
      .map(
        (c) =>
            num.tryParse(c.estimatedCost.replaceAll(RegExp(r'[^0-9.]'), '')) ??
            0,
      )
      .where((v) => v > 0)
      .toList();
  if (values.isEmpty) return '-';
  return shortInr(values.reduce((a, b) => a + b) / values.length);
}

class _Stats extends StatelessWidget {
  const _Stats({required this.all, required this.money});

  final List<JobCard> all;
  final bool money;

  @override
  Widget build(BuildContext context) {
    int count(JobCardStatus s) => all.where((j) => j.status == s).length;
    final tiles = [
      (
        'Open Job Cards',
        LucideIcons.clipboardList,
        '${all.length - count(JobCardStatus.delivered)}',
        'Across all stages',
        null as double?,
      ),
      (
        'In the Bay',
        LucideIcons.wrench,
        '${count(JobCardStatus.inProgress)}',
        'Being worked on now',
        null,
      ),
      (
        'Ready for Pickup',
        LucideIcons.circleCheck,
        '${count(JobCardStatus.ready)}',
        'Waiting for the customer',
        null,
      ),
      if (money)
        (
          'Avg. Job Value',
          LucideIcons.indianRupee,
          _average(all),
          'Average estimate',
          null,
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
          final (title, icon, value, note, growth) = tiles[i];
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

class _StatusTabs extends StatelessWidget {
  const _StatusTabs({
    required this.cards,
    required this.active,
    required this.onTap,
  });

  final List<JobCard> cards;
  final JobCardStatus? active;
  final ValueChanged<JobCardStatus?> onTap;

  @override
  Widget build(BuildContext context) {
    Widget tab(String label, int n, bool on, VoidCallback tap) => Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: on ? Tone.navy : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(99),
          side: BorderSide(color: on ? Tone.navy : Tone.hairline),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: tap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 7, 8, 7),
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
            ),
          ),
        ),
      ),
    );

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          tab('All', cards.length, active == null, () => onTap(null)),
          for (final s in JobCardStatus.values)
            tab(
              s.label,
              cards.where((j) => j.status == s).length,
              active == s,
              () => onTap(s),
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
    child: Row(
      children: [
        Text(
          '$count job card${count == 1 ? '' : 's'}'.toUpperCase(),
          style: AppText.xs.copyWith(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.8,
            color: Tone.muted,
          ),
        ),
        const Spacer(),
        Text(
          'Tap a card to edit',
          style: AppText.xs.copyWith(fontSize: 11, color: Tone.faint),
        ),
      ],
    ),
  );
}

/// Status pill in the stage's colours.
class JobStatusPill extends StatelessWidget {
  const JobStatusPill(this.status, {super.key});

  final JobCardStatus status;

  @override
  Widget build(BuildContext context) {
    final st = StageStyle.of(status.stage);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: st.soft,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: st.bar, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            status.label,
            style: AppText.xs.copyWith(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: st.text,
            ),
          ),
        ],
      ),
    );
  }
}

/// One job card, built like the app's client card: vehicle tile, vehicle
/// and plate, a ⋮ menu; then the status and the work; then a grey strip of
/// card stats (job no, manager, estimate).
class JobCardTile extends ConsumerWidget {
  const JobCardTile({super.key, required this.card, this.money = true});

  final JobCard card;
  final bool money;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = card;
    final meta = AppText.xs.copyWith(color: Tone.muted);
    final urgent = c.priority == JobPriority.high;

    return DecoratedBox(
      decoration: raisedSurface(),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          splashColor: Tone.wash,
          highlightColor: Tone.wash,
          onTap: () => openJobCard(context, c.id),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── Vehicle ──
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 4, 0),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    VehicleAvatar(vehicle: c.vehicle, size: 44),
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
                                    c.vehicle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppText.base.copyWith(
                                      fontWeight: FontWeight.w700,
                                      color: Tone.ink,
                                    ),
                                  ),
                                ),
                                if (urgent) ...[
                                  const SizedBox(width: 6),
                                  const Tooltip(
                                    message: 'Urgent',
                                    child: Icon(
                                      LucideIcons.flag,
                                      size: 13,
                                      color: Tone.negative,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                const Icon(
                                  LucideIcons.user,
                                  size: 12,
                                  color: Tone.faint,
                                ),
                                const SizedBox(width: 5),
                                Flexible(
                                  child: Text(
                                    c.customer,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: meta,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Actions for ${c.id}',
                      onPressed: () => _actions(context, ref),
                      icon: const Icon(
                        LucideIcons.ellipsisVertical,
                        size: 18,
                        color: Tone.body,
                      ),
                    ),
                  ],
                ),
              ),

              // ── Plate, status and the work ──
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        NumberPlate(c.plate),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: JobStatusPill(c.status),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        const Icon(
                          LucideIcons.wrench,
                          size: 13,
                          color: Tone.faint,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            c.service,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: meta.copyWith(color: Tone.body),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // ── Job no, manager, estimate ──
              Container(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                decoration: const BoxDecoration(
                  color: Color(0xFFF8F9FB),
                  border: Border(top: BorderSide(color: Tone.hairline)),
                ),
                child: Row(
                  children: [
                    CardStat(label: 'Job No', value: c.id),
                    const CardStatDivider(),
                    CardStat(
                      label: 'Manager',
                      value: c.unassigned ? 'Unassigned' : c.manager,
                      color: c.unassigned ? Tone.faint : null,
                    ),
                    const CardStatDivider(),
                    money
                        ? CardStat(
                            label: 'Estimate',
                            value: c.estimatedCost,
                            color: Tone.accent,
                          )
                        : CardStat(label: 'Opened', value: c.createdAt),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _actions(BuildContext context, WidgetRef ref) => showActionMenu(
    context,
    title: card.id,
    subtitle: '${card.vehicle} · ${card.plate}',
    actions: [
      MenuAction(
        'Edit Job Card',
        LucideIcons.squarePen,
        () => openJobCardForm(context, editing: card),
      ),
      for (final s in JobCardStatus.values)
        if (s != card.status)
          MenuAction(
            'Move to ${s.label}',
            LucideIcons.arrowRight,
            () => ref
                .read(jobCardsStore.notifier)
                .update(card.copyWith(status: s)),
          ),
    ],
  );
}

/// Vehicle tile in the client avatar's style: white-to-wash square with a
/// navy car (or bike) glyph.
class VehicleAvatar extends StatelessWidget {
  const VehicleAvatar({super.key, required this.vehicle, this.size = 48});

  /// "Royal Enfield Classic 350": two-wheelers get the bike glyph.
  final String vehicle;
  final double size;

  static final _twoWheeler = RegExp(
    r'activa|pulsar|classic|splendor|apache|jupiter|scooter|bike|enfield',
    caseSensitive: false,
  );

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(size * 0.32),
      gradient: const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Colors.white, Tone.wash],
      ),
      border: Border.all(color: Tone.hairline),
    ),
    child: Icon(
      _twoWheeler.hasMatch(vehicle) ? LucideIcons.bike : LucideIcons.car,
      size: size * 0.42,
      color: Tone.navy,
    ),
  );
}
