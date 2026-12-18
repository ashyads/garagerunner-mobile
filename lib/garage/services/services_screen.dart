import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_refresh.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/page_header.dart';
import '../../features/clients/clients_screen.dart' show StatTile;
import '../../features/clients/clients_widgets.dart';
import '../inventory/inventory_screen.dart' show CountTabs, ResultLine;
import 'service_form.dart';
import '../data/garage_models.dart' show formatInr;
import 'services_data.dart';

/// Service Management (the dashboard's `/services`, phone view): the
/// labour and service rate card. Total, active, average rate and
/// categories up top; All · each category in use · Inactive; search by
/// name, category, SAC or description; a card per service that opens
/// Edit, with Mark As Active / Inactive. Changes show up in checkout and
/// estimates.
class ServicesScreen extends ConsumerStatefulWidget {
  const ServicesScreen({super.key, this.pushed = false});

  final bool pushed;

  @override
  ConsumerState<ServicesScreen> createState() => _ServicesState();
}

const _all = '__all';
const _inactive = '__inactive';

bool _on(Map<String, dynamic> c) => c['active'] != false;
num _rate(Map<String, dynamic> c) => (c['rate'] as num?) ?? 0;

/// Active ⇄ Inactive, with the web's toast.
Future<void> toggleService(BuildContext context, WidgetRef ref, Map c) async {
  final err = await ref.read(servicesStore.notifier).toggle('${c['id']}');
  if (!context.mounted) return;
  if (err != null) return toast(context, err);
  final now = c['active'] == false;
  toast(
    context,
    '${c['name']} is now ${now ? 'active' : 'inactive'} · '
    '${now ? 'Available in checkout and job cards' : 'Hidden from checkout and job cards'}',
  );
}

class _ServicesState extends ConsumerState<ServicesScreen> {
  String _query = '';
  String _tab = _all;

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(labourProvider);
    final opts = ref.watch(serviceOptionsProvider);
    final q = _query.trim().toLowerCase();
    final shown = [
      for (final c in all)
        if ((_tab == _all ||
                (_tab == _inactive ? !_on(c) : c['category'] == _tab)) &&
            (q.isEmpty ||
                [
                  c['name'],
                  c['category'] ?? '',
                  c['code'] ?? '',
                  c['description'] ?? '',
                ].join(' ').toLowerCase().contains(q)))
          c,
    ];
    final active = all.where(_on).toList();
    final avg = active.isEmpty
        ? 0
        : (active.fold<num>(0, (s, c) => s + _rate(c)) / active.length).round();
    final used = [
      for (final cat in opts.categories)
        if (all.any((c) => c['category'] == cat)) cat,
    ];
    final tiles = [
      (
        'Total Services',
        LucideIcons.wrench,
        '${all.length}',
        'On your rate card',
      ),
      (
        'Active',
        LucideIcons.circleCheck,
        '${active.length}',
        'Shown in checkout',
      ),
      (
        'Average Rate',
        LucideIcons.indianRupee,
        formatInr(avg),
        'Before GST, active only',
      ),
      (
        'Categories',
        LucideIcons.clock,
        '${used.length}',
        'Brakes, AC, diagnostics…',
      ),
    ];

    final body = ColoredBox(
      color: Tone.canvas,
      child: Column(
        children: [
          PageHeader(
            title: 'Service Management',
            showBack: widget.pushed,
            actions: [
              AppButton.positive(
                label: 'New Service',
                icon: LucideIcons.plus,
                size: AppButtonSize.small,
                onPressed: () => openServiceForm(context),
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
                        hint: 'Search by service name, category or SAC code',
                        onChanged: (v) => setState(() => _query = v),
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: 148,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
                        itemCount: tiles.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 12),
                        itemBuilder: (_, i) {
                          final (title, icon, v, note) = tiles[i];
                          return StatTile(
                            title: title,
                            icon: icon,
                            value: v,
                            growth: null,
                            hero: i == 0,
                            note: note,
                          );
                        },
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: CountTabs<String>(
                      active: _tab,
                      tabs: [
                        (_all, 'All', LucideIcons.layoutGrid, all.length),
                        for (final cat in used)
                          (
                            cat,
                            cat,
                            null,
                            all.where((c) => c['category'] == cat).length,
                          ),
                        (
                          _inactive,
                          'Inactive',
                          null,
                          all.length - active.length,
                        ),
                      ],
                      onTap: (t) => setState(() => _tab = t),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: ResultLine(
                      '${shown.length} service${shown.length == 1 ? '' : 's'}',
                    ),
                  ),
                  if (shown.isEmpty)
                    const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: 16),
                        child: SectionCard(
                          child: EmptyNote(
                            icon: LucideIcons.wrench,
                            text: 'No services match.',
                          ),
                        ),
                      ),
                    ),
                  SliverPadding(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      0,
                      16,
                      32 +
                          (widget.pushed
                              ? MediaQuery.paddingOf(context).bottom
                              : 0),
                    ),
                    sliver: SliverList.separated(
                      itemCount: shown.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (_, i) => _ServiceCard(shown[i]),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
    return widget.pushed ? Scaffold(body: body) : body;
  }
}

/// Active green, Inactive grey.
class ServiceStatusPill extends StatelessWidget {
  const ServiceStatusPill(this.active, {super.key});
  final bool active;

  @override
  Widget build(BuildContext context) => active
      ? const Pill('Active', fg: Color(0xFF047857), bg: Color(0xFFECFDF5))
      : const Pill('Inactive', fg: Tone.muted, bg: Tone.wash);
}

/// The web's phone card: name, category · time · SAC, the menu; status and
/// the rate with its GST.
class _ServiceCard extends ConsumerWidget {
  const _ServiceCard(this.c);
  final Map<String, dynamic> c;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final on = _on(c);
    final gst = (c['gst'] as num?) ?? 0;
    final meta = [
      if ('${c['category'] ?? ''}'.isNotEmpty) c['category'],
      if ('${c['duration'] ?? ''}'.isNotEmpty) c['duration'],
      'SAC ${c['code'] ?? ''}',
    ].join(' · ');
    return DecoratedBox(
      decoration: raisedSurface(),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          splashColor: Tone.wash,
          highlightColor: Tone.wash,
          onTap: () => openServiceForm(context, id: '${c['id']}'),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 6, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${c['name']}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.base.copyWith(
                              fontWeight: FontWeight.w700,
                              color: on ? Tone.ink : Tone.faint,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            meta,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.xs.copyWith(color: Tone.muted),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Service options',
                      icon: const Icon(
                        LucideIcons.ellipsisVertical,
                        size: 18,
                        color: Tone.muted,
                      ),
                      onPressed: () => showActionMenu(
                        context,
                        title: '${c['name']}',
                        actions: [
                          MenuAction(
                            'Edit Service',
                            LucideIcons.pencil,
                            () => openServiceForm(context, id: '${c['id']}'),
                          ),
                          MenuAction(
                            on ? 'Mark As Inactive' : 'Mark As Active',
                            LucideIcons.power,
                            () => toggleService(context, ref, c),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: Row(
                    children: [
                      ServiceStatusPill(on),
                      const Spacer(),
                      Text(
                        formatInr(_rate(c)),
                        style: AppText.sm.copyWith(
                          fontWeight: FontWeight.w700,
                          color: Tone.ink,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        gst > 0 ? '+$gst% GST' : 'No GST',
                        style: AppText.xs.copyWith(color: Tone.muted),
                      ),
                    ],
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
