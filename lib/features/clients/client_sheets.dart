import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_dropdown.dart';
import '../../core/widgets/app_input.dart';
import 'clients_store.dart';
import '../../core/api/api_client.dart' show ApiException;
import 'clients_api.dart' show DeceasedImpact, petSpeciesApi;
import '../../core/widgets/common.dart' show AppSearchField;
import '../settings/settings_widgets.dart' show Segmented;
import 'client_money_sheets.dart';
import 'pet_actions.dart';
import 'pet_transfer_sheets.dart';
import 'clients_widgets.dart';
import '../../core/names.dart';

/// Every drawer and dialog of the clients pages, as bottom sheets.

typedef _Draft = Map<String, Object?>;

String _s(_Draft d, String k) => (d[k] as String?) ?? '';
double? _n(_Draft d, String k) => double.tryParse(_s(d, k));

const _gap = SizedBox(height: 16);

// ── Filters (`ClientFiltersDrawer`) ──────────────────────────────────────

/// The web's revenue slider runs from ₹0 to ₹10,000 in ₹100 steps.
const _revenueCap = 10000.0;

void openFiltersSheet(BuildContext context, WidgetRef ref) {
  final store = ref.read(clientsStore.notifier)..openFilters();
  if (ref.read(clientsStore).remote) {
    ref.read(petMastersStore.notifier).ensure();
  }
  showFormSheet<void>(
    context,
    title: 'Client Filters',
    subtitle: 'Narrow the list by client, pet and spend',
    icon: LucideIcons.slidersHorizontal,
    canvas: true,
    headerAction: TextButton(
      onPressed: () {
        store.resetFilters();
        Navigator.of(context).pop();
      },
      child: Text(
        'Reset',
        style: AppText.sm.copyWith(
          fontWeight: FontWeight.w600,
          color: Tone.body,
        ),
      ),
    ),
    primary: 'Apply Filters',
    onSubmit: () {
      store.applyFilters();
      Navigator.of(context).pop();
    },
    body: (_) => const _FiltersBody(),
  );
}

class _FiltersBody extends ConsumerWidget {
  const _FiltersBody();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(clientsStore);
    final store = ref.read(clientsStore.notifier);
    final f = s.draftFilters;
    final masters = ref.watch(petMastersStore);
    void edit(ClientFilters next) => store.editDraft(next);
    ClientFilters copy({
      Set<ClientType>? types,
      Set<String>? species,
      Set<String>? breeds,
      VisitBucket? visits,
      bool clearVisits = false,
      bool? followUp,
      bool clearFollowUp = false,
      double? minRevenue,
      double? maxRevenue,
      bool setRevenue = false,
    }) => ClientFilters(
      types: types ?? f.types,
      species: species ?? f.species,
      breeds: breeds ?? f.breeds,
      visits: clearVisits ? null : (visits ?? f.visits),
      followUp: clearFollowUp ? null : (followUp ?? f.followUp),
      minRevenue: setRevenue ? minRevenue : f.minRevenue,
      maxRevenue: setRevenue ? maxRevenue : f.maxRevenue,
    );
    Set<T> toggle<T>(Set<T> set, T v) =>
        set.contains(v) ? ({...set}..remove(v)) : {...set, v};

    // Signed in, species and breeds are the clinic's masters (like the
    // web); the demo derives them from its sample clients.
    final species = s.remote ? petSpeciesApi : s.allSpecies;
    List<String> breedsOf(String sp) =>
        s.remote ? masters.breeds(sp) : s.breedsFor({sp});

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FormCard(
          title: 'Client Type',
          icon: LucideIcons.users,
          children: [
            Row(
              children: [
                for (final (i, (t, label, icon)) in [
                  (ClientType.clinic, 'Clinic', LucideIcons.building2),
                  (ClientType.furrcrew, 'FurrCrew', LucideIcons.smartphone),
                ].indexed) ...[
                  if (i > 0) const SizedBox(width: 10),
                  Expanded(
                    child: OptionTile(
                      label: label,
                      icon: icon,
                      selected: f.types.contains(t),
                      onTap: () => edit(copy(types: toggle(f.types, t))),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
        FormCard(
          title: 'Pets',
          icon: LucideIcons.pawPrint,
          children: [
            const AppFieldLabel('Species'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final sp in species)
                  ChoiceChipX(
                    label: titleName(sp),
                    icon: speciesIcon(sp),
                    selected: f.species.contains(sp),
                    onTap: () {
                      final next = toggle(f.species, sp);
                      final valid = {for (final x in next) ...breedsOf(x)};
                      edit(
                        copy(
                          species: next,
                          breeds: f.breeds.where(valid.contains).toSet(),
                        ),
                      );
                    },
                  ),
              ],
            ),
            const SizedBox(height: 18),
            _BreedPicker(
              species: [
                for (final sp in species)
                  if (f.species.contains(sp)) sp,
              ],
              breedsOf: breedsOf,
              selected: f.breeds,
              loading: s.remote && masters.loading,
              onToggle: (b) => edit(copy(breeds: toggle(f.breeds, b))),
            ),
          ],
        ),
        FormCard(
          title: 'Visits',
          icon: LucideIcons.calendarCheck,
          children: [
            const AppFieldLabel('Total Visits'),
            Segmented(
              options: const ['Any', '<10', '10-20', '>20'],
              index: f.visits == null ? 0 : f.visits!.index + 1,
              onChanged: (i) => edit(
                i == 0
                    ? copy(clearVisits: true)
                    : copy(visits: VisitBucket.values[i - 1]),
              ),
            ),
            const SizedBox(height: 16),
            const AppFieldLabel('Follow-Up Scheduled?'),
            Segmented(
              options: const ['Any', 'Yes', 'No'],
              index: f.followUp == null ? 0 : (f.followUp! ? 1 : 2),
              onChanged: (i) => edit(
                i == 0 ? copy(clearFollowUp: true) : copy(followUp: i == 1),
              ),
            ),
          ],
        ),
        FormCard(
          title: 'Total Revenue',
          icon: LucideIcons.indianRupee,
          children: [
            _RevenueRange(
              min: f.minRevenue,
              max: f.maxRevenue,
              onChanged: (lo, hi) =>
                  edit(copy(setRevenue: true, minRevenue: lo, maxRevenue: hi)),
            ),
          ],
        ),
      ],
    );
  }
}

/// Pet Breed, inline (no sheet over the sheet): the chosen breeds as
/// removable chips, then a tab per chosen species, a search and a short
/// scrolling checklist — the web's breed multi-select.
class _BreedPicker extends ConsumerWidget {
  const _BreedPicker({
    required this.species,
    required this.breedsOf,
    required this.selected,
    required this.loading,
    required this.onToggle,
  });

  final List<String> species;
  final List<String> Function(String species) breedsOf;
  final Set<String> selected;
  final bool loading;
  final ValueChanged<String> onToggle;

  static const _view = 'client-filters-breeds';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final view = ref.watch(draftStore(_view));
    final draft = ref.read(draftStore(_view).notifier);
    final query = ((view['q'] as String?) ?? '').trim().toLowerCase();
    final tab = species.contains(view['tab']) ? view['tab'] as String : null;
    final active = tab ?? species.firstOrNull;
    final options = active == null
        ? const <String>[]
        : [
            for (final b in breedsOf(active))
              if (query.isEmpty || b.toLowerCase().contains(query)) b,
          ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(child: AppFieldLabel('Breed')),
            if (selected.isNotEmpty)
              Text(
                '${selected.length} selected',
                style: AppText.xs.copyWith(
                  color: Tone.accent,
                  fontWeight: FontWeight.w600,
                ),
              ),
          ],
        ),
        if (selected.isNotEmpty) ...[
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final b in selected)
                InputChip(
                  label: Text(titleName(b)),
                  labelStyle: AppText.xs.copyWith(
                    color: Tone.ink,
                    fontWeight: FontWeight.w600,
                  ),
                  backgroundColor: Tone.selectedWash,
                  side: const BorderSide(color: Color(0xFFD5D9F5)),
                  shape: const StadiumBorder(),
                  deleteIcon: const Icon(LucideIcons.x, size: 14),
                  onDeleted: () => onToggle(b),
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
          const SizedBox(height: 10),
        ],
        if (species.isEmpty)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Tone.wash,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(LucideIcons.info, size: 16, color: Tone.muted),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Pick a species above to choose breeds.',
                    style: AppText.xs.copyWith(color: Tone.muted),
                  ),
                ),
              ],
            ),
          )
        else
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Tone.hairline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (species.length > 1)
                  SizedBox(
                    height: 42,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      children: [
                        for (final sp in species)
                          _BreedTab(
                            label: titleName(sp),
                            active: sp == active,
                            onTap: () => draft.set('tab', sp),
                          ),
                      ],
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
                  child: AppSearchField(
                    hint: 'Search ${titleName(active!).toLowerCase()} breeds',
                    onChanged: (v) => draft.set('q', v),
                  ),
                ),
                if (loading)
                  const LinearProgressIndicator(minHeight: 2)
                else
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 220),
                    child: options.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.all(18),
                            child: Text(
                              'No breeds match',
                              textAlign: TextAlign.center,
                              style: AppText.xs.copyWith(color: Tone.muted),
                            ),
                          )
                        : ListView.builder(
                            shrinkWrap: true,
                            padding: const EdgeInsets.only(bottom: 6),
                            itemCount: options.length,
                            itemBuilder: (_, i) {
                              final b = options[i];
                              final on = selected.contains(b);
                              return InkWell(
                                onTap: () => onToggle(b),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 10,
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          titleName(b),
                                          style: AppText.sm.copyWith(
                                            color: on ? Tone.ink : Tone.body,
                                            fontWeight: on
                                                ? FontWeight.w600
                                                : FontWeight.w400,
                                          ),
                                        ),
                                      ),
                                      Icon(
                                        on
                                            ? LucideIcons.squareCheck
                                            : LucideIcons.square,
                                        size: 18,
                                        color: on ? Tone.accent : Tone.faint,
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _BreedTab extends StatelessWidget {
  const _BreedTab({
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: active ? Tone.accent : Colors.transparent,
            width: 2,
          ),
        ),
      ),
      child: Text(
        label,
        style: AppText.sm.copyWith(
          fontWeight: FontWeight.w600,
          color: active ? Tone.accent : Tone.muted,
        ),
      ),
    ),
  );
}

/// Total Revenue: a ₹0 – ₹10,000 range slider with the two ends typed in
/// beside it (the web's slider and boxes).
class _RevenueRange extends ConsumerWidget {
  const _RevenueRange({
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final double? min;
  final double? max;

  /// Null ends mean "no limit" (the full range).
  final void Function(double? min, double? max) onChanged;

  static const _view = 'client-filters-revenue';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // The boxes are rebuilt only when the slider moves, so typing in them
    // keeps the cursor.
    final epoch = (ref.watch(draftStore(_view))['epoch'] as int?) ?? 0;
    final lo = (min ?? 0).clamp(0, _revenueCap).toDouble();
    final hi = (max ?? _revenueCap).clamp(lo, _revenueCap).toDouble();
    void set(double a, double b) =>
        onChanged(a <= 0 ? null : a, b >= _revenueCap ? null : b);
    String label(double v) =>
        v >= _revenueCap ? '₹10,000+' : rupees(v).replaceAll('.00', '');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              label(lo),
              style: AppText.sm.copyWith(
                fontWeight: FontWeight.w700,
                color: Tone.ink,
              ),
            ),
            const Spacer(),
            Text(
              min == null && max == null ? 'Any amount' : 'Selected range',
              style: AppText.xs.copyWith(color: Tone.muted),
            ),
            const Spacer(),
            Text(
              label(hi),
              style: AppText.sm.copyWith(
                fontWeight: FontWeight.w700,
                color: Tone.ink,
              ),
            ),
          ],
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 4,
            activeTrackColor: Tone.accent,
            inactiveTrackColor: Tone.hairline,
            thumbColor: Tone.navy,
            overlayColor: Tone.accent.withValues(alpha: 0.12),
            showValueIndicator: ShowValueIndicator.never,
          ),
          child: RangeSlider(
            values: RangeValues(lo, hi),
            max: _revenueCap,
            divisions: (_revenueCap / 100).round(),
            onChanged: (r) {
              ref.read(draftStore(_view).notifier).set('epoch', epoch + 1);
              set(r.start, r.end);
            },
          ),
        ),
        Row(
          children: [
            Expanded(
              child: AppInput(
                key: ValueKey('min-$epoch'),
                label: 'Min',
                hint: '0',
                numeric: true,
                prefixText: '₹ ',
                initialValue: min?.toStringAsFixed(0),
                onChanged: (v) {
                  final n = double.tryParse(v) ?? 0;
                  set(n.clamp(0, hi).toDouble(), hi);
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: AppInput(
                key: ValueKey('max-$epoch'),
                label: 'Max',
                hint: '10000',
                numeric: true,
                prefixText: '₹ ',
                initialValue: max?.toStringAsFixed(0),
                onChanged: (v) {
                  final n = double.tryParse(v) ?? _revenueCap;
                  set(lo, n.clamp(lo, _revenueCap).toDouble());
                },
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// ── Add Advance (`AddAdvanceDrawer`) ─────────────────────────────────────

void openAdvanceSheet(BuildContext context, WidgetRef ref, int clientId) {
  if (ref.read(clientsStore).remote) {
    return openAdvanceForm(context, ref, clientId);
  }
  const id = 'advance';
  final draft = ref.read(draftStore(id).notifier)
    ..reset({'source': 'Cash', 'sms': true, 'whatsapp': true});
  showFormSheet<void>(
    context,
    title: 'Add Advance Amount',
    primary: 'Save',
    onSubmit: () {
      final d = ref.read(draftStore(id));
      final amount = _n(d, 'amount') ?? 0;
      if (amount <= 0) {
        draft.set('_error', 'Enter an advance amount above ₹0.');
        return;
      }
      final clear = (d['clear'] as Map<String, double>?) ?? {};
      final total = clear.values.fold<double>(0, (a, b) => a + b);
      if ((d['balanceOut'] as bool? ?? false) && total > amount + 0.009) {
        draft.set(
          '_error',
          'Clearances (${rupees(total)}) are more than the advance.',
        );
        return;
      }
      ref
          .read(clientsStore.notifier)
          .addAdvance(
            clientId,
            amount: amount,
            source: _s(d, 'source'),
            reference: _s(d, 'ref'),
            note: _s(d, 'note'),
            clearances: (d['balanceOut'] as bool? ?? false) ? clear : const {},
          );
      Navigator.of(context).pop();
    },
    body: (_) => Consumer(
      builder: (context, ref, _) {
        final d = ref.watch(draftStore(id));
        final c = ref.watch(clientsStore).byId(clientId);
        if (c == null) return const SizedBox.shrink();
        final balanceOut = d['balanceOut'] as bool? ?? false;
        final clear = (d['clear'] as Map<String, double>?) ?? {};
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FormError(d['_error'] as String?),
            ClientStrip(client: c),
            _gap,
            AppInput(
              label: 'Amount Value',
              required: true,
              numeric: true,
              prefixText: '₹ ',
              hint: 'Enter the advance amount value',
              onChanged: (v) => draft.setAll({'amount': v, '_error': null}),
            ),
            _gap,
            const AppFieldLabel('Payment Source', required: true),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final p in paymentSources)
                  ChoiceChipX(
                    label: p,
                    selected: _s(d, 'source') == p,
                    onTap: () => draft.set('source', p),
                  ),
              ],
            ),
            _gap,
            AppInput(
              label: 'Transaction Reference (optional)',
              maxLength: 100,
              hint: 'UTR / cheque no.',
              onChanged: (v) => draft.set('ref', v),
            ),
            _gap,
            AppInput(
              label: 'Internal Note',
              maxLines: 3,
              maxLength: 500,
              hint: 'Write a note...',
              onChanged: (v) => draft.set('note', v),
            ),
            if (c.dueInvoices.isNotEmpty) ...[
              _gap,
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.slate50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.slate200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    CheckRow(
                      label:
                          'Balance out the advance amount value with respect '
                          'to present due amount',
                      subtitle: 'Present due: ${rupees(c.due)}',
                      value: balanceOut,
                      onChanged: (v) => draft.setAll({
                        'balanceOut': v,
                        'clear': v
                            ? {
                                for (final i in c.dueInvoices)
                                  i.number: i.balance,
                              }
                            : <String, double>{},
                      }),
                    ),
                    if (balanceOut)
                      for (final inv in c.dueInvoices)
                        Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      inv.number,
                                      style: AppText.sm.copyWith(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    Text(
                                      'Due ${rupees(inv.balance)} · '
                                      '${dayLabel(inv.date)}',
                                      style: AppText.xs.copyWith(
                                        color: AppColors.slate500,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              SizedBox(
                                width: 120,
                                child: AppInput(
                                  key: ValueKey('clr-${inv.number}'),
                                  label: 'Clearance amount',
                                  hideLabel: true,
                                  numeric: true,
                                  prefixText: '₹ ',
                                  initialValue: (clear[inv.number] ?? 0)
                                      .toStringAsFixed(0),
                                  onChanged: (v) => draft.set('clear', {
                                    ...clear,
                                    inv.number: (double.tryParse(v) ?? 0).clamp(
                                      0,
                                      inv.balance,
                                    ),
                                  }),
                                ),
                              ),
                            ],
                          ),
                        ),
                  ],
                ),
              ),
            ],
            _gap,
            const AppFieldLabel('Share receipt via'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (k, label, icon) in [
                  ('sms', 'SMS', LucideIcons.messageSquare),
                  ('email', 'Email', LucideIcons.mail),
                  ('whatsapp', 'WhatsApp', LucideIcons.messageCircle),
                  ('app', 'FurrCrew App', LucideIcons.smartphone),
                ])
                  ChoiceChipX(
                    label: label,
                    icon: icon,
                    selected: d[k] as bool? ?? false,
                    onTap: () => draft.set(k, !(d[k] as bool? ?? false)),
                  ),
              ],
            ),
          ],
        );
      },
    ),
  );
}

/// Name + phone strip at the top of client-specific sheets.
class ClientStrip extends StatelessWidget {
  const ClientStrip({super.key, required this.client});

  final Client client;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF5F6FF),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          ClientAvatar(name: client.name, size: 38),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  client.name,
                  style: AppText.sm.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.slate900,
                  ),
                ),
                Text(
                  client.phoneDisplay,
                  style: AppText.xs.copyWith(color: AppColors.slate500),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                'Advance',
                style: AppText.xs.copyWith(color: AppColors.slate500),
              ),
              Text(
                rupees(client.advanceBalance),
                style: AppText.sm.copyWith(
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF047857),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Add to Group (`AddToGroupDialog`) ────────────────────────────────────

void openAddToGroupSheet(
  BuildContext context,
  WidgetRef ref,
  Set<int> clientIds,
) {
  const id = 'addToGroup';
  final draft = ref.read(draftStore(id).notifier)..reset({'groups': <int>{}});
  showFormSheet<void>(
    context,
    title: 'Add to Group',
    tall: false,
    primary: 'Add',
    onSubmit: () async {
      final d = ref.read(draftStore(id));
      final groups = d['groups'] as Set<int>;
      if (groups.isEmpty) {
        draft.set('_error', 'Pick at least one group.');
        return;
      }
      if (d['_busy'] == true) return;
      draft.setAll({'_busy': true, '_error': null});
      final err = await ref
          .read(clientsStore.notifier)
          .addToGroups(clientIds, groups);
      if (!context.mounted) return;
      if (err != null) {
        draft.setAll({'_busy': false, '_error': err});
        return;
      }
      Navigator.of(context).pop();
    },
    body: (sheet) => Consumer(
      builder: (context, ref, _) {
        final d = ref.watch(draftStore(id));
        final picked = d['groups'] as Set<int>;
        final groups = ref.watch(clientsStore).groups;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FormError(d['_error'] as String?),
            if (d['_busy'] == true)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: LinearProgressIndicator(minHeight: 2),
              ),
            Text(
              'Adding ${clientIds.length} client'
              '${clientIds.length == 1 ? '' : 's'} to:',
              style: AppText.sm.copyWith(color: AppColors.slate500),
            ),
            const SizedBox(height: 10),
            for (final g in groups)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: picked.contains(g.id)
                        ? AppColors.primary
                        : AppColors.slate200,
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: CheckRow(
                        label: g.name,
                        value: picked.contains(g.id),
                        onChanged: (v) => draft.setAll({
                          '_error': null,
                          'groups': v
                              ? {...picked, g.id}
                              : ({...picked}..remove(g.id)),
                        }),
                      ),
                    ),
                    MiniIconButton(
                      icon: LucideIcons.pencil,
                      tooltip: 'Edit group',
                      onTap: () {
                        Navigator.of(sheet).pop();
                        openGroupForm(context, ref, group: g);
                      },
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 4),
            OutlinedButton.icon(
              onPressed: () {
                Navigator.of(sheet).pop();
                openGroupForm(context, ref, initialMembers: clientIds);
              },
              icon: const Icon(LucideIcons.plus, size: 16),
              label: const Text('Create New Group'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.primary,
                side: const BorderSide(color: AppColors.slate200),
                minimumSize: const Size.fromHeight(44),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        );
      },
    ),
  );
}

// ── New / Update Client Group (`AddClientGroupForm`) ─────────────────────

void openGroupForm(
  BuildContext context,
  WidgetRef ref, {
  ClientGroup? group,
  Set<int> initialMembers = const {},
}) {
  final id = 'group-${group?.id ?? 'new'}';
  final s = ref.read(clientsStore);
  final draft = ref.read(draftStore(id).notifier)
    ..reset({
      'name': group?.name ?? '',
      'members': group == null
          ? {...initialMembers}
          : {
              // The server's member list when it has one, else whoever
              // in the list is tagged with the group.
              ...?group.members,
              if (group.members == null)
                for (final c in s.clients)
                  if (c.groupIds.contains(group.id)) c.id,
            },
      'q': '',
    });
  showFormSheet<void>(
    context,
    title: group == null ? 'New Client Group' : 'Update Client Group',
    headerAction: group == null
        ? null
        : IconButton(
            tooltip: 'Delete group',
            icon: const Icon(LucideIcons.trash2, color: AppColors.red500),
            onPressed: () async {
              final ok = await confirmAction(
                context,
                title: 'Delete group?',
                message:
                    '"${group.name}" will be removed. Clients stay in your '
                    'list.',
              );
              if (!ok || !context.mounted) return;
              draft.setAll({'_busy': true, '_error': null});
              final err = await ref
                  .read(clientsStore.notifier)
                  .deleteGroup(group.id);
              if (!context.mounted) return;
              if (err != null) {
                draft.setAll({'_busy': false, '_error': err});
                return;
              }
              Navigator.of(context).pop();
            },
          ),
    primary: group == null ? 'Create Group' : 'Save',
    onSubmit: () async {
      final d = ref.read(draftStore(id));
      final name = _s(d, 'name').trim();
      if (name.isEmpty) {
        draft.set('_error', 'Group name is required.');
        return;
      }
      if (d['_busy'] == true) return;
      draft.setAll({'_busy': true, '_error': null});
      final (gid, err) = await ref
          .read(clientsStore.notifier)
          .saveGroup(
            id: group?.id,
            name: name,
            members: d['members'] as Set<int>,
          );
      if (!context.mounted) return;
      if (err != null) {
        draft.setAll({'_busy': false, '_error': err});
        return;
      }
      if (gid != null) ref.read(clientsStore.notifier).setGroupTab(gid);
      Navigator.of(context).pop();
    },
    body: (_) => Consumer(
      builder: (context, ref, _) {
        final d = ref.watch(draftStore(id));
        final members = d['members'] as Set<int>;
        final q = _s(d, 'q').toLowerCase();
        final clients = ref
            .watch(clientsStore)
            .clients
            .where(
              (c) =>
                  q.isEmpty ||
                  c.name.toLowerCase().contains(q) ||
                  c.phone.contains(q),
            )
            .toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FormError(d['_error'] as String?),
            if (d['_busy'] == true)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: LinearProgressIndicator(minHeight: 2),
              ),
            AppInput(
              label: 'Group Name',
              required: true,
              hint: 'Group Name',
              initialValue: _s(d, 'name'),
              onChanged: (v) => draft.setAll({'name': v, '_error': null}),
            ),
            const SizedBox(height: 20),
            FormSection(
              'Members',
              trailing: Pill(
                '${members.length} selected',
                fg: AppColors.primary,
                bg: const Color(0xFFEEF0FF),
              ),
            ),
            AppInput(
              label: 'Search',
              hideLabel: true,
              hint: 'Search...',
              onChanged: (v) => draft.set('q', v),
            ),
            const SizedBox(height: 8),
            for (final c in clients)
              CheckRow(
                label: c.name,
                subtitle: c.phoneDisplay,
                value: members.contains(c.id),
                onChanged: (v) => draft.set(
                  'members',
                  v ? {...members, c.id} : ({...members}..remove(c.id)),
                ),
              ),
          ],
        );
      },
    ),
  );
}

// ── New / Edit Client (`/customers/create`, `/customers/[id]/edit`) ──────

Future<int?> openClientForm(
  BuildContext context,
  WidgetRef ref, {
  Client? client,
}) async {
  final id = 'client-${client?.id ?? 'new'}';
  int? saved;
  final draft = ref.read(draftStore(id).notifier)
    ..reset({
      'name': client?.name ?? '',
      'cc': client?.countryCode ?? '+91',
      'phone': client?.phone ?? '',
      'alt': client?.altPhone ?? '',
      'email': client?.email ?? '',
      'gender': client?.gender ?? '',
      'groups': {...?client?.groupIds},
    });
  ref.read(petMastersStore.notifier).ensure();
  await showFormSheet<void>(
    context,
    title: client == null ? 'New Client' : 'Edit Client',
    subtitle: client == null
        ? 'Add a pet parent to your clinic'
        : 'Client #${client.id}',
    icon: client == null ? LucideIcons.userPlus : LucideIcons.userPen,
    canvas: true,
    primary: client == null ? 'Create Client' : 'Save',
    onSubmit: () async {
      final d = ref.read(draftStore(id));
      final name = _s(d, 'name').trim();
      final phone = _s(d, 'phone').replaceAll(' ', '');
      final email = _s(d, 'email').trim();
      String? error;
      if (name.isEmpty) {
        error = 'Client name is required.';
      } else if (phone.length < 10) {
        error = 'Enter a valid 10 digit phone number.';
      } else if (email.isNotEmpty &&
          !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
        error = 'Enter a valid email address.';
      }
      if (error == null &&
          ref.read(clientsStore).remote &&
          _s(d, 'gender').isEmpty) {
        error = 'Gender is required.';
      }
      if (error != null) {
        draft.set('_error', error);
        return;
      }
      if (ref.read(clientsStore).remote) {
        if (d['_busy'] == true) return;
        draft.setAll({'_busy': true, '_error': null});
        final (newId, err) = await saveClientRemote(
          ref,
          existing: client,
          name: name,
          countryCode: _s(d, 'cc'),
          phone: phone,
          altPhone: _s(d, 'alt').replaceAll(' ', ''),
          email: email,
          gender: _s(d, 'gender'),
          groupIds: d['groups'] as Set<int>,
        );
        if (!context.mounted) return;
        if (err != null) {
          draft.setAll({'_busy': false, '_error': err});
          return;
        }
        saved = newId;
        Navigator.of(context).pop();
        return;
      }
      saved = ref
          .read(clientsStore.notifier)
          .saveClient(
            id: client?.id,
            name: name,
            countryCode: _s(d, 'cc'),
            phone: phone.length == 10
                ? '${phone.substring(0, 5)} ${phone.substring(5)}'
                : phone,
            altPhone: _s(d, 'alt'),
            email: email,
            gender: _s(d, 'gender'),
            groupIds: d['groups'] as Set<int>,
          );
      Navigator.of(context).pop();
    },
    body: (_) => Consumer(
      builder: (context, ref, _) {
        final d = ref.watch(draftStore(id));
        final groups = ref.watch(clientsStore).groups;
        final picked = d['groups'] as Set<int>;
        final served = ref.watch(petMastersStore).clientGenders;
        final name = _s(d, 'name').trim();
        final phone = _s(d, 'phone').trim();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FormError(d['_error'] as String?),
            if (d['_busy'] == true)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: LinearProgressIndicator(minHeight: 2),
              ),
            // Shown once a name is typed: on a blank form it would only
            // repeat the sheet's "New Client" title.
            if (name.isNotEmpty)
              _PreviewCard(
                avatar: ClientAvatar(name: name, size: 48),
                title: name,
                subtitle: phone.isEmpty
                    ? 'Name and phone are required'
                    : '${_s(d, 'cc')} $phone',
                tags: [
                  if (_s(d, 'gender').isNotEmpty) _s(d, 'gender'),
                  for (final g in groups)
                    if (picked.contains(g.id)) g.name,
                ],
              ),
            FormCard(
              title: 'Contact details',
              icon: LucideIcons.contact,
              children: [
                AppInput(
                  label: 'Client Name',
                  required: true,
                  hint: 'Full name',
                  initialValue: _s(d, 'name'),
                  onChanged: (v) => draft.setAll({'name': v, '_error': null}),
                ),
                _gap,
                const AppFieldLabel('Phone Number', required: true),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 104,
                      child: AppDropdown<String>(
                        label: 'Code',
                        hideLabel: true,
                        sheetTitle: 'Country code',
                        value: _s(d, 'cc'),
                        options: [
                          for (final (code, country) in _countryCodes)
                            DropOption(code, code, subtitle: country),
                        ],
                        onChanged: (v) => draft.set('cc', v),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: AppInput(
                        label: 'Phone',
                        hideLabel: true,
                        hint: '98765 43210',
                        keyboardType: TextInputType.phone,
                        initialValue: _s(d, 'phone'),
                        onChanged: (v) =>
                            draft.setAll({'phone': v, '_error': null}),
                      ),
                    ),
                  ],
                ),
                _gap,
                AppInput(
                  label: 'Alternate Phone',
                  keyboardType: TextInputType.phone,
                  initialValue: _s(d, 'alt'),
                  onChanged: (v) => draft.set('alt', v),
                ),
                _gap,
                AppInput(
                  label: 'Email ID',
                  keyboardType: TextInputType.emailAddress,
                  hint: 'name@example.com',
                  initialValue: _s(d, 'email'),
                  onChanged: (v) => draft.setAll({'email': v, '_error': null}),
                ),
              ],
            ),
            FormCard(
              title: 'Profile',
              icon: LucideIcons.idCard,
              children: [
                AppDropdown<String>(
                  label: 'Gender',
                  required: ref.watch(clientsStore).remote,
                  icon: LucideIcons.user,
                  hint: 'Select gender',
                  value: _s(d, 'gender').isEmpty ? null : _s(d, 'gender'),
                  options: [
                    for (final g in served.isEmpty ? genders : served)
                      DropOption(g, g),
                  ],
                  onChanged: (v) => draft.set('gender', v),
                ),
                _gap,
                const AppFieldLabel('Client Groups'),
                if (groups.isEmpty)
                  Text(
                    'No groups yet',
                    style: AppText.sm.copyWith(color: Tone.muted),
                  )
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final g in groups)
                        ChoiceChipX(
                          label: g.name,
                          selected: picked.contains(g.id),
                          onTap: () => draft.set(
                            'groups',
                            picked.contains(g.id)
                                ? ({...picked}..remove(g.id))
                                : {...picked, g.id},
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ],
        );
      },
    ),
  );
  return saved;
}

// ── Address (`AddressForm`) ──────────────────────────────────────────────

void openAddressForm(
  BuildContext context,
  WidgetRef ref,
  int clientId, {
  Address? address,
}) {
  final id = 'address-${address?.id ?? 'new'}';
  final draft = ref.read(draftStore(id).notifier)
    ..reset({
      'line1': address?.line1 ?? '',
      'line2': address?.line2 ?? '',
      'city': address?.city ?? '',
      'state': address?.state ?? '',
      'pincode': address?.pincode ?? '',
      'country': address?.country ?? 'India',
      'primary': address?.primary ?? false,
    });
  showFormSheet<void>(
    context,
    title: address == null ? 'New Address' : 'Update Address',
    primary: 'Save',
    onSubmit: () async {
      final d = ref.read(draftStore(id));
      if ([
        'line1',
        'city',
        'state',
        'pincode',
      ].any((k) => _s(d, k).trim().isEmpty)) {
        draft.set('_error', 'Fill in address line 1, city, state and pincode.');
        return;
      }
      if (d['_busy'] == true) return;
      draft.setAll({'_busy': true, '_error': null});
      final err = await ref
          .read(clientsStore.notifier)
          .saveAddress(
            clientId,
            Address(
              id: address?.id ?? 0,
              line1: _s(d, 'line1').trim(),
              line2: _s(d, 'line2').trim(),
              city: _s(d, 'city').trim(),
              state: _s(d, 'state').trim(),
              pincode: _s(d, 'pincode').trim(),
              country: _s(d, 'country').trim(),
              primary: d['primary'] as bool,
            ),
          );
      if (!context.mounted) return;
      if (err != null) {
        draft.setAll({'_busy': false, '_error': err});
        return;
      }
      Navigator.of(context).pop();
    },
    body: (_) => Consumer(
      builder: (context, ref, _) {
        final d = ref.watch(draftStore(id));
        Widget field(String k, String label, {bool req = false}) => Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: AppInput(
            label: label,
            required: req,
            initialValue: _s(d, k),
            keyboardType: k == 'pincode' ? TextInputType.number : null,
            onChanged: (v) => draft.setAll({k: v, '_error': null}),
          ),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FormError(d['_error'] as String?),
            field('line1', 'Address Line 1', req: true),
            field('line2', 'Address Line 2'),
            Row(
              children: [
                Expanded(child: field('city', 'City', req: true)),
                const SizedBox(width: 12),
                Expanded(child: field('pincode', 'Pincode', req: true)),
              ],
            ),
            Row(
              children: [
                Expanded(child: field('state', 'State', req: true)),
                const SizedBox(width: 12),
                Expanded(child: field('country', 'Country')),
              ],
            ),
            CheckRow(
              label: 'Set as Primary Address',
              value: d['primary'] as bool,
              onChanged: (v) => draft.set('primary', v),
            ),
          ],
        );
      },
    ),
  );
}

// ── Add New Pet (`PetForm`) ──────────────────────────────────────────────

/// Add a pet to [clientId], or edit [pet] when given (pre-filled, saved in
/// place with its records kept).
/// Closes once saved or dismissed.
Future<void> openPetForm(
  BuildContext context,
  WidgetRef ref,
  int clientId, {
  Pet? pet,
  String ownerName = '',
}) {
  final id = pet == null ? 'pet-new' : 'pet-edit-${pet.id}';
  final owner = ref.read(clientsStore).byId(clientId);
  final ownerLabel = owner?.name ?? ownerName;
  String num(double v) =>
      v == v.roundToDouble() ? '${v.toInt()}' : v.toStringAsFixed(1);
  final draft = ref.read(draftStore(id).notifier)
    ..reset(
      pet == null
          ? {
              'species': 'Dog',
              'breed': '',
              'sex': 'Male',
              'neutered': false,
              'dob': null,
            }
          : {
              'name': pet.name,
              'species': pet.species.isEmpty ? 'Dog' : pet.species,
              'breed': pet.breed,
              'sex': pet.sex.isEmpty ? 'Male' : pet.sex,
              'neutered': pet.neutered,
              'dob': pet.dobKnown ? pet.dob : null,
              'weight': pet.weightKg > 0 ? num(pet.weightKg) : '',
              'color': pet.color,
              'chip': pet.microchip,
            },
    );
  ref.read(petMastersStore.notifier).ensure();
  return showFormSheet<void>(
    context,
    title: pet == null ? 'Add New Pet' : 'Edit ${pet.name}',
    subtitle: ownerLabel.isEmpty ? null : 'For $ownerLabel',
    icon: pet == null ? LucideIcons.pawPrint : LucideIcons.squarePen,
    canvas: true,
    primary: pet == null ? 'Add Pet' : 'Save Changes',
    onSubmit: () async {
      final d = ref.read(draftStore(id));
      if (d['_busy'] == true) return;
      if (_s(d, 'name').trim().isEmpty) {
        draft.set('_error', 'Pet name is required.');
        return;
      }
      if (_s(d, 'breed').isEmpty) {
        draft.set('_error', 'Pick a breed.');
        return;
      }
      draft.setAll({'_busy': true, '_error': null});
      final err = await savePet(
        ref,
        clientId,
        PetFields(
          name: _s(d, 'name').trim(),
          species: _s(d, 'species'),
          breed: _s(d, 'breed'),
          sex: _s(d, 'sex'),
          dob: d['dob'] as DateTime?,
          weightKg: _n(d, 'weight'),
          color: _s(d, 'color').trim(),
          neutered: d['neutered'] as bool,
          microchip: _s(d, 'chip').trim(),
        ),
        existing: pet,
      );
      if (!context.mounted) return;
      if (err != null) {
        draft.setAll({'_busy': false, '_error': err});
        return;
      }
      Navigator.of(context).pop();
    },
    body: (_) => Consumer(
      builder: (context, ref, _) {
        final d = ref.watch(draftStore(id));
        // The API's lists when signed in; the app's own lists offline.
        final m = ref.watch(petMastersStore);
        final species = _s(d, 'species');
        final breed = _s(d, 'breed');
        final color = _s(d, 'color');
        final sex = _s(d, 'sex');
        final name = _s(d, 'name').trim();
        final dob = d['dob'] as DateTime?;
        final speciesList = m.ready ? petSpeciesApi : speciesOptions;
        final breedList = m.ready
            ? m.breeds(species)
            : breedOptions[species] ?? const <String>[];
        final sexList = m.ready && m.sexes.isNotEmpty
            ? m.sexes
            : const ['Male', 'Female'];
        final colorList = m.ready ? m.colors(species) : const <String>[];
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FormError(d['_error'] as String?),
            if (m.loading)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: LinearProgressIndicator(minHeight: 2),
              ),
            if (d['_busy'] == true)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: LinearProgressIndicator(minHeight: 2),
              ),
            if (name.isNotEmpty)
              _PreviewCard(
                avatar: _EmptyAvatar(speciesIcon(species), filled: true),
                title: name,
                subtitle: breed.isEmpty ? species : '$species · $breed',
                tags: [
                  _s(d, 'sex'),
                  if (dob != null) _ageOf(dob),
                  if (d['neutered'] as bool) 'Neutered',
                ],
              ),
            FormCard(
              title: 'Identity',
              icon: LucideIcons.pawPrint,
              children: [
                AppInput(
                  label: 'Pet Name',
                  required: true,
                  hint: 'e.g. Bruno',
                  initialValue: _s(d, 'name'),
                  onChanged: (v) => draft.setAll({'name': v, '_error': null}),
                ),
                _gap,
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: AppDropdown<String>(
                        label: 'Species',
                        required: true,
                        value: species,
                        options: [
                          for (final sp in speciesList)
                            DropOption(sp, sp, icon: speciesIcon(sp)),
                          // A species from the server the list lacks.
                          if (!speciesList.contains(species))
                            DropOption(
                              species,
                              species,
                              icon: speciesIcon(species),
                            ),
                        ],
                        onChanged: (v) {
                          if (v != species) {
                            // Breeds and coat colours are per species.
                            draft.setAll({
                              'species': v,
                              'breed': '',
                              'color': m.ready ? '' : color,
                            });
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: AppDropdown<String>(
                        label: 'Sex',
                        icon: LucideIcons.venusAndMars,
                        value: sex.isEmpty ? null : sex,
                        options: [
                          for (final x in sexList)
                            DropOption(
                              x,
                              x,
                              icon: x.toLowerCase().startsWith('f')
                                  ? LucideIcons.venus
                                  : LucideIcons.mars,
                            ),
                          if (sex.isNotEmpty && !sexList.contains(sex))
                            DropOption(sex, sex),
                        ],
                        onChanged: (v) => draft.set('sex', v),
                      ),
                    ),
                  ],
                ),
                _gap,
                AppDropdown<String>(
                  label: 'Breed',
                  required: true,
                  icon: LucideIcons.dna,
                  hint: 'Select $species breed',
                  sheetTitle: '$species breeds',
                  searchable: true,
                  emptyText: 'No breeds for $species',
                  value: breed.isEmpty ? null : breed,
                  options: [
                    for (final b in breedList) DropOption(b, b),
                    // An edited pet's breed the list lacks.
                    if (breed.isNotEmpty && !breedList.contains(breed))
                      DropOption(breed, breed),
                  ],
                  onChanged: (v) => draft.setAll({'breed': v, '_error': null}),
                ),
              ],
            ),
            FormCard(
              title: 'Birth & body',
              icon: LucideIcons.ruler,
              children: [
                const AppFieldLabel('Date of Birth'),
                _DateField(
                  value: dob,
                  onTap: () async {
                    final now = DateTime.now();
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: dob ?? DateTime(now.year - 1, now.month),
                      firstDate: DateTime(now.year - 30),
                      lastDate: now,
                    );
                    if (picked != null) draft.set('dob', picked);
                  },
                ),
                _gap,
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: AppInput(
                        label: 'Weight (kg)',
                        numeric: true,
                        hint: '0.0',
                        initialValue: _s(d, 'weight'),
                        onChanged: (v) => draft.set('weight', v),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      // The API's coat colours for the species; free text
                      // offline.
                      child: colorList.isEmpty
                          ? AppInput(
                              label: 'Color',
                              hint: 'e.g. Golden',
                              initialValue: color,
                              onChanged: (v) => draft.set('color', v),
                            )
                          : AppDropdown<String>(
                              label: 'Color',
                              hint: 'Select',
                              sheetTitle: '$species coat colours',
                              searchable: true,
                              value: color.isEmpty ? null : color,
                              options: [
                                for (final c in colorList) DropOption(c, c),
                                if (color.isNotEmpty &&
                                    !colorList.contains(color))
                                  DropOption(color, color),
                              ],
                              onChanged: (v) => draft.set('color', v),
                            ),
                    ),
                  ],
                ),
              ],
            ),
            FormCard(
              title: 'Health',
              icon: LucideIcons.heartPulse,
              children: [
                AppInput(
                  label: 'Microchip ID',
                  hint: '15-digit chip number',
                  initialValue: _s(d, 'chip'),
                  onChanged: (v) => draft.set('chip', v),
                ),
                const SizedBox(height: 8),
                CheckRow(
                  label: 'Neutered / Spayed',
                  value: d['neutered'] as bool,
                  onChanged: (v) => draft.set('neutered', v),
                ),
              ],
            ),
          ],
        );
      },
    ),
  );
}

String _ageOf(DateTime dob) {
  final now = DateTime.now();
  final months = (now.year - dob.year) * 12 + now.month - dob.month;
  if (months < 1) return 'Newborn';
  if (months < 12) return '$months mo';
  final y = months ~/ 12;
  return '$y yr${y == 1 ? '' : 's'}';
}

const _countryCodes = [
  ('+91', 'India'),
  ('+1', 'United States / Canada'),
  ('+44', 'United Kingdom'),
  ('+61', 'Australia'),
  ('+65', 'Singapore'),
  ('+971', 'United Arab Emirates'),
  ('+977', 'Nepal'),
  ('+94', 'Sri Lanka'),
  ('+880', 'Bangladesh'),
];

/// Live summary at the top of the create forms: avatar, title, subtitle
/// and the chosen tags.
class _PreviewCard extends StatelessWidget {
  const _PreviewCard({
    required this.avatar,
    required this.title,
    required this.subtitle,
    this.tags = const [],
  });

  final Widget avatar;
  final String title;
  final String subtitle;
  final List<String> tags;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: surface(radius: 16),
      child: Row(
        children: [
          avatar,
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.base.copyWith(
                    fontWeight: FontWeight.w700,
                    color: Tone.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.xs.copyWith(color: Tone.muted),
                ),
                if (tags.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final t in tags)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Tone.wash,
                            borderRadius: BorderRadius.circular(99),
                            border: Border.all(color: Tone.hairline),
                          ),
                          child: Text(
                            t,
                            style: AppText.xs.copyWith(
                              color: Tone.body,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyAvatar extends StatelessWidget {
  const _EmptyAvatar(this.icon, {this.filled = false});

  final IconData icon;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: filled
            ? const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Tone.navySoft, Tone.navy],
              )
            : null,
        color: filled ? null : Tone.wash,
        border: filled ? null : Border.all(color: Tone.hairline),
      ),
      child: Icon(icon, size: 20, color: filled ? Colors.white : Tone.faint),
    );
  }
}

/// Date picker trigger styled like [AppDropdown].
class _DateField extends StatelessWidget {
  const _DateField({required this.value, required this.onTap});

  final DateTime? value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final v = value;
    return Material(
      color: AppColors.bgLight,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        side: const BorderSide(color: AppColors.gray300),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 46,
          child: Padding(
            padding: const EdgeInsets.only(left: 12, right: 6),
            child: Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: v == null ? Tone.wash : Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Tone.hairline),
                  ),
                  child: Icon(
                    LucideIcons.calendar,
                    size: 14,
                    color: v == null ? Tone.muted : Tone.navy,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    v == null ? 'Select date' : dayLabel(v),
                    style: AppText.sm.copyWith(
                      color: v == null ? AppColors.gray500 : Tone.ink,
                      fontWeight: v == null ? FontWeight.w400 : FontWeight.w600,
                    ),
                  ),
                ),
                if (v != null)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Text(
                      _ageOf(v),
                      style: AppText.xs.copyWith(
                        color: Tone.muted,
                        fontWeight: FontWeight.w600,
                      ),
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

// ── Advance Payment History (`AdvanceHistoryDrawer`) ─────────────────────

void openAdvanceHistory(BuildContext context, WidgetRef ref, int clientId) {
  if (ref.read(clientsStore).remote) {
    return openAdvanceHistoryRemote(context, ref, clientId);
  }
  showFormSheet<void>(
    context,
    title: 'Advance Payment History',
    body: (_) => Consumer(
      builder: (context, ref, _) {
        final c = ref.watch(clientsStore).byId(clientId);
        if (c == null) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                gradient: const LinearGradient(
                  colors: [Color(0xFF14B371), Color(0xFF0D945A)],
                ),
              ),
              child: Row(
                children: [
                  const Icon(LucideIcons.wallet, color: Colors.white),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Available Balance',
                      style: AppText.sm.copyWith(color: Colors.white),
                    ),
                  ),
                  Text(
                    rupees(c.advanceBalance),
                    style: AppText.xl.copyWith(
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (c.advances.isEmpty)
              const EmptyNote(
                icon: LucideIcons.wallet,
                text: 'No advance payments found',
              ),
            for (final a in c.advances)
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.slate200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            rupees(a.amount),
                            style: AppText.lg.copyWith(
                              fontWeight: FontWeight.w800,
                              color: AppColors.slate900,
                            ),
                          ),
                        ),
                        MiniIconButton(
                          icon: LucideIcons.trash2,
                          color: AppColors.red500,
                          tooltip: 'Delete',
                          onTap: () async {
                            final ok = await confirmAction(
                              context,
                              title: 'Delete Advance Payment',
                              message:
                                  'Remove the ${rupees(a.amount)} advance '
                                  'from ${dayLabel(a.date)}?',
                            );
                            if (ok) {
                              ref
                                  .read(clientsStore.notifier)
                                  .deleteAdvance(clientId, a.id);
                            }
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    InfoGrid(
                      gap: 10,
                      tiles: [
                        InfoTile(label: 'Date', value: dayTimeLabel(a.date)),
                        InfoTile(label: 'Payment Source', value: a.source),
                        InfoTile(
                          label: 'Advance allocations',
                          value: rupees(a.allocated),
                        ),
                        InfoTile(
                          label: 'Transaction Note',
                          value: a.reference.isEmpty ? '-' : a.reference,
                        ),
                      ],
                    ),
                    if (a.note.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      InfoTile(label: 'Note', value: a.note),
                    ],
                  ],
                ),
              ),
          ],
        );
      },
    ),
  );
}

// ── Reminders (`PetAlertsDrawer`) ────────────────────────────────────────

void openReminders(BuildContext context, Client c) {
  showFormSheet<void>(
    context,
    title: 'Reminders',
    tall: false,
    body: (_) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (c.reminders.isEmpty)
          const EmptyNote(
            icon: LucideIcons.bellOff,
            text: 'No active reminders',
          ),
        for (final r in c.reminders)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFFFFBEB),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFFDE68A)),
            ),
            child: Row(
              children: [
                const Icon(LucideIcons.bellRing, color: Color(0xFFD97706)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        r.title,
                        style: AppText.sm.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.slate900,
                        ),
                      ),
                      Text(
                        r.petName,
                        style: AppText.xs.copyWith(color: AppColors.slate500),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      relativeDay(r.due),
                      style: AppText.xs.copyWith(
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFFB45309),
                      ),
                    ),
                    Text(
                      dayLabel(r.due),
                      style: AppText.xs.copyWith(color: AppColors.slate500),
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

// ── Clear Past Dues ──────────────────────────────────────────────────────

void openClearDuesSheet(BuildContext context, WidgetRef ref, int clientId) {
  if (ref.read(clientsStore).remote) {
    return openClearDuesRemote(context, ref, clientId);
  }
  const id = 'clearDues';
  final c = ref.read(clientsStore).byId(clientId);
  if (c == null) return;
  if (c.dueInvoices.isEmpty) {
    toast(context, 'No past dues for ${c.name}');
    return;
  }
  final draft = ref.read(draftStore(id).notifier)
    ..reset({
      'picked': {for (final d in c.dueInvoices) d.number},
      'mode': 'Cash',
    });
  showFormSheet<void>(
    context,
    title: 'Clear Past Dues',
    primary: 'Record Payment',
    onSubmit: () {
      final picked = ref.read(draftStore(id))['picked'] as Set<String>;
      if (picked.isEmpty) {
        draft.set('_error', 'Pick at least one invoice.');
        return;
      }
      ref.read(clientsStore.notifier).clearDues(clientId, picked);
      Navigator.of(context).pop();
    },
    body: (_) => Consumer(
      builder: (context, ref, _) {
        final d = ref.watch(draftStore(id));
        final picked = d['picked'] as Set<String>;
        final total = c.dueInvoices
            .where((i) => picked.contains(i.number))
            .fold<double>(0, (a, i) => a + i.balance);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FormError(d['_error'] as String?),
            for (final inv in c.dueInvoices)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: picked.contains(inv.number)
                        ? AppColors.primary
                        : AppColors.slate200,
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: CheckRow(
                        label: inv.number,
                        subtitle: dayLabel(inv.date),
                        value: picked.contains(inv.number),
                        onChanged: (v) => draft.setAll({
                          '_error': null,
                          'picked': v
                              ? {...picked, inv.number}
                              : ({...picked}..remove(inv.number)),
                        }),
                      ),
                    ),
                    Text(
                      rupees(inv.balance),
                      style: AppText.sm.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppColors.red500,
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 12),
            const AppFieldLabel('Payment Mode'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final p in paymentSources)
                  ChoiceChipX(
                    label: p,
                    selected: _s(d, 'mode') == p,
                    onTap: () => draft.set('mode', p),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.slate50,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Collecting',
                      style: AppText.sm.copyWith(color: AppColors.slate600),
                    ),
                  ),
                  Text(
                    rupees(total),
                    style: AppText.xl.copyWith(
                      fontWeight: FontWeight.w800,
                      color: AppColors.slate900,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    ),
  );
}

// ── Imports (`ImportCustomerModal`, `PetRecordImportDialog`,
//    `PetEventImportDialog`) ──────────────────────────────────────────────

void openImportSheet(BuildContext context, String title, String hint) {
  showFormSheet<void>(
    context,
    title: title,
    tall: false,
    body: (sheet) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(hint, style: AppText.sm.copyWith(color: AppColors.slate600)),
        const SizedBox(height: 16),
        InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => notConnected(sheet, 'File upload'),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 32),
            decoration: BoxDecoration(
              color: const Color(0xFFF5F6FF),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFC7CCFD), width: 1.4),
            ),
            child: Column(
              children: [
                const Icon(
                  LucideIcons.cloudUpload,
                  size: 34,
                  color: AppColors.primary,
                ),
                const SizedBox(height: 10),
                Text(
                  'Tap to choose a file',
                  style: AppText.sm.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'CSV, XLSX or ZIP · up to 25 MB',
                  style: AppText.xs.copyWith(color: AppColors.slate500),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        AppButton.negative(
          label: 'Download Sample Template',
          icon: LucideIcons.download,
          expand: true,
          onPressed: () => notConnected(sheet, 'Template download'),
        ),
      ],
    ),
  );
}

// ── Pet actions ──────────────────────────────────────────────────────────

void openDeceasedSheet(
  BuildContext context,
  WidgetRef ref,
  int clientId,
  Pet pet,
) {
  final id = 'deceased-${pet.id}';
  final draft = ref.read(draftStore(id).notifier)
    ..reset({'date': DateTime.now(), 'notes': ''});
  showFormSheet<void>(
    context,
    title: 'Mark ${pet.name} as Deceased',
    tall: false,
    primary: 'Mark as Deceased',
    onSubmit: () async {
      final d = ref.read(draftStore(id));
      if (d['_busy'] == true) return;
      draft.setAll({'_busy': true, '_error': null});
      // The web checks what this would cancel, then asks.
      DeceasedImpact? impact;
      try {
        impact = await deceasedImpact(ref, clientId, pet.id);
      } on ApiException catch (e) {
        draft.setAll({'_busy': false, '_error': e.message});
        return;
      }
      if (!context.mounted) return;
      if (impact != null) {
        if (!impact.canProceed) {
          draft.setAll({
            '_busy': false,
            '_error': impact.blockers.isEmpty
                ? 'Review affected appointments and draft invoices first.'
                : impact.blockers.join('. '),
          });
          return;
        }
        String list(String title, List<String> items) =>
            ['$title (${items.length})', ...items].join('\n');
        final ok = await showConfirmSheet(
          context,
          title: 'Mark ${pet.name} as deceased?',
          icon: LucideIcons.heartCrack,
          message: [
            'This blocks new appointments, walk-ins and medical records, '
                'and cancels:',
            list('Appointments', impact.appointments),
            list('Pending lab requests', impact.labRequests),
            list('Draft invoices to discard', impact.draftInvoices),
            'Mark as Living later restores the status only.',
          ].join('\n\n'),
          yes: 'Yes, Mark as Deceased',
        );
        if (!ok) {
          draft.set('_busy', false);
          return;
        }
      }
      final err = await setPetLifeStatus(
        ref,
        clientId,
        pet.id,
        deceased: true,
        on: d['date'] as DateTime,
        notes: _s(d, 'notes'),
        token: impact?.token,
      );
      if (!context.mounted) return;
      if (err != null) {
        draft.setAll({'_busy': false, '_error': err});
        return;
      }
      Navigator.of(context).pop();
    },
    body: (_) => Consumer(
      builder: (context, ref, _) {
        final d = ref.watch(draftStore(id));
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FormError(d['_error'] as String?),
            if (d['_busy'] == true)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: LinearProgressIndicator(minHeight: 2),
              ),
            Text(
              'Future bookings, reminders and walk-ins are turned off for '
              'deceased pets. Records stay available.',
              style: AppText.sm.copyWith(color: AppColors.slate600),
            ),
            _gap,
            const AppFieldLabel('Date of passing', required: true),
            OutlinedButton.icon(
              onPressed: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: d['date'] as DateTime,
                  firstDate: pet.dob,
                  lastDate: DateTime.now(),
                );
                if (picked != null) draft.set('date', picked);
              },
              icon: const Icon(LucideIcons.calendar, size: 16),
              label: Text(dayLabel(d['date'] as DateTime)),
              style: OutlinedButton.styleFrom(
                alignment: Alignment.centerLeft,
                foregroundColor: AppColors.slate900,
                minimumSize: const Size.fromHeight(44),
                side: const BorderSide(color: AppColors.gray300),
              ),
            ),
            _gap,
            AppInput(
              label: 'Notes',
              maxLines: 3,
              hint: 'Optional',
              onChanged: (v) => draft.set('notes', v),
            ),
          ],
        );
      },
    ),
  );
}

void openTransferSheet(
  BuildContext context,
  WidgetRef ref,
  int clientId,
  Pet pet,
) {
  if (ref.read(clientsStore).remote) {
    openTransferRemote(context, ref, clientId, pet);
    return;
  }
  final id = 'transfer-${pet.id}';
  final draft = ref.read(draftStore(id).notifier)..reset({'q': '', 'to': null});
  showFormSheet<void>(
    context,
    title: 'Transfer Ownership',
    primary: 'Transfer',
    onSubmit: () {
      final to = ref.read(draftStore(id))['to'] as int?;
      if (to == null) {
        draft.set('_error', 'Pick the new owner.');
        return;
      }
      ref.read(clientsStore.notifier).transferPet(clientId, pet.id, to);
      Navigator.of(context).pop();
      Navigator.of(context).maybePop();
    },
    body: (_) => Consumer(
      builder: (context, ref, _) {
        final d = ref.watch(draftStore(id));
        final q = _s(d, 'q').toLowerCase();
        final to = d['to'] as int?;
        final options = ref
            .watch(clientsStore)
            .clients
            .where(
              (c) =>
                  c.id != clientId &&
                  (q.isEmpty ||
                      c.name.toLowerCase().contains(q) ||
                      c.phone.contains(q)),
            )
            .take(30);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FormError(d['_error'] as String?),
            Row(
              children: [
                PetAvatar(pet: pet, size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Move ${pet.name} and all records to another client.',
                    style: AppText.sm.copyWith(color: AppColors.slate600),
                  ),
                ),
              ],
            ),
            _gap,
            AppInput(
              label: 'New owner',
              hint: 'Search by name or phone',
              onChanged: (v) => draft.set('q', v),
            ),
            const SizedBox(height: 8),
            for (final c in options)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: ClientAvatar(name: c.name, size: 36),
                title: Text(c.name, style: AppText.sm),
                subtitle: Text(c.phoneDisplay, style: AppText.xs),
                trailing: Icon(
                  to == c.id ? LucideIcons.circleCheck : LucideIcons.circle,
                  color: to == c.id ? AppColors.primary : AppColors.slate400,
                ),
                onTap: () => draft.setAll({'to': c.id, '_error': null}),
              ),
          ],
        );
      },
    ),
  );
}

void openMergeSheet(
  BuildContext context,
  WidgetRef ref,
  Client client,
  Pet pet,
) {
  if (ref.read(clientsStore).remote) {
    openMergeRemote(context, ref, client, pet);
    return;
  }
  final others = client.pets
      .where((p) => p.id != pet.id && !p.deceased && p.species == pet.species)
      .toList();
  if (others.isEmpty) {
    toast(context, 'No other ${pet.species.toLowerCase()} to merge with');
    return;
  }
  final id = 'merge-${pet.id}';
  final draft = ref.read(draftStore(id).notifier)..reset({'into': null});
  showFormSheet<void>(
    context,
    title: 'Merge Pet',
    tall: false,
    primary: 'Merge',
    onSubmit: () {
      final into = ref.read(draftStore(id))['into'] as int?;
      if (into == null) {
        draft.set('_error', 'Pick the profile to keep.');
        return;
      }
      ref.read(clientsStore.notifier).mergePet(client.id, pet.id, into);
      Navigator.of(context).pop();
      Navigator.of(context).maybePop();
    },
    body: (_) => Consumer(
      builder: (context, ref, _) {
        final d = ref.watch(draftStore(id));
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FormError(d['_error'] as String?),
            Text(
              '${pet.name}\'s records move into the profile you pick, and '
              'this duplicate is removed.',
              style: AppText.sm.copyWith(color: AppColors.slate600),
            ),
            _gap,
            for (final p in others)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: PetAvatar(pet: p, size: 38),
                title: Text(p.name, style: AppText.sm),
                subtitle: Text(
                  '${titleName(p.breed)} · ${p.age}',
                  style: AppText.xs,
                ),
                trailing: Icon(
                  d['into'] == p.id
                      ? LucideIcons.circleCheck
                      : LucideIcons.circle,
                  color: d['into'] == p.id
                      ? AppColors.primary
                      : AppColors.slate400,
                ),
                onTap: () => draft.setAll({'into': p.id, '_error': null}),
              ),
          ],
        );
      },
    ),
  );
}
