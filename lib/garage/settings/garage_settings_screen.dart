import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/media/image_pick.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_dropdown.dart';
import '../../core/widgets/app_input.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/pinned_bar.dart';
import '../../features/clients/clients_widgets.dart';
import '../../features/documents/pdf_store.dart' show pdfToolsProvider;
import '../data/garage_models.dart' show formatInr, indianStates;
import '../services/service_form.dart';
import '../services/services_data.dart';
import 'business_data.dart';
import 'logo_image.dart';
import 'settings_api.dart' show settingsServer;
import 'entity_form.dart';

/// Garage Settings (the dashboard's `/settings/garage`): Business Profile,
/// Billing Entities, Services, Vehicle Types and Working Hours as a pill
/// strip of tabs. Forms show Save / Discard only once something changed.
enum GarageTab {
  business(
    'Business Profile',
    LucideIcons.building2,
    'How your garage appears to customers and on the app',
  ),
  entities(
    'Billing Entities',
    LucideIcons.receiptText,
    'The businesses you raise bills from',
  ),
  services(
    'Services',
    LucideIcons.wrench,
    'Labour and services you charge for, used in checkout and job cards',
  ),
  vehicles('Vehicle Types', LucideIcons.car, 'Body types you service'),
  hours(
    'Working Hours',
    LucideIcons.clock,
    'When customers can drop off and collect vehicles',
  );

  const GarageTab(this.label, this.icon, this.subtitle);
  final String label;
  final IconData icon;
  final String subtitle;
}

void openGarageSettings(BuildContext context, GarageTab tab) => Navigator.of(
  context,
).push(MaterialPageRoute<void>(builder: (_) => GarageSettingsScreen(tab: tab)));

class GarageSettingsScreen extends StatefulWidget {
  const GarageSettingsScreen({super.key, this.tab = GarageTab.business});

  final GarageTab tab;

  @override
  State<GarageSettingsScreen> createState() => _GarageSettingsState();
}

class _GarageSettingsState extends State<GarageSettingsScreen> {
  late GarageTab _tab = widget.tab;

  /// The tab's Save / Discard bar, set by the tab while it has changes.
  final _bar = ValueNotifier<Widget?>(null);

  @override
  void dispose() {
    _bar.dispose();
    super.dispose();
  }

  void _pick(GarageTab t) => setState(() {
    _tab = t;
    _bar.value = null;
  });

  @override
  Widget build(BuildContext context) {
    final tab = switch (_tab) {
      GarageTab.business => _BusinessTab(
        bar: _bar,
        onEntities: () => _pick(GarageTab.entities),
      ),
      GarageTab.entities => const _EntitiesTab(),
      GarageTab.services => const _ServicesTab(),
      GarageTab.vehicles => const _VehiclesTab(),
      GarageTab.hours => _HoursTab(bar: _bar),
    };

    final content = Column(
      children: [
        PageHeader(
          showBack: true,
          title: 'Garage Settings',
          subtitle: _tab.subtitle,
        ),
        SizedBox(
          height: 58,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            itemCount: GarageTab.values.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (_, i) {
              final t = GarageTab.values[i];
              return ChoiceChipX(
                label: t.label,
                icon: t.icon,
                selected: t == _tab,
                onTap: () => _pick(t),
              );
            },
          ),
        ),
        Expanded(
          child: ListView(
            key: PageStorageKey(_tab),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: EdgeInsets.fromLTRB(
              16,
              12,
              16,
              pinnedBarInset(context, 96),
            ),
            children: [tab],
          ),
        ),
      ],
    );
    return ValueListenableBuilder<Widget?>(
      valueListenable: _bar,
      child: content,
      builder: (_, bar, content) =>
          PinnedBarLayout(background: Tone.canvas, body: content!, bar: bar),
    );
  }
}

/// Lets a tab show its Save / Discard bar on the screen, updating it only
/// when whether it has changes, or what's wrong, changes.
mixin _PublishesBar<T extends StatefulWidget> on State<T> {
  ValueNotifier<Widget?> get barNotifier;
  String? _barKey;

  void publishBar(bool dirty, String? hint, Widget Function() build) {
    final key = dirty ? 'dirty|$hint' : null;
    if (key == _barKey) return;
    _barKey = key;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      barNotifier.value = dirty ? build() : null;
    });
  }

  @override
  void dispose() {
    final n = barNotifier;
    if (_barKey != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        try {
          n.value = null;
        } catch (_) {}
      });
    }
    super.dispose();
  }
}

/// Save / Discard, shown once a form has changes (the web's `SaveBar`).
Widget saveBar({
  required VoidCallback onSave,
  required VoidCallback onDiscard,
  String? hint,
}) => PinnedActionBar(
  child: Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Builder(
        builder: (_) => Text(
          hint ?? 'You have unsaved changes',
          style: AppText.xs.copyWith(
            color: hint != null ? Tone.negative : Tone.muted,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
      const SizedBox(height: 8),
      Row(
        children: [
          Expanded(
            child: AppButton.negative(
              label: 'Discard',
              expand: true,
              onPressed: onDiscard,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: AppButton.positive(
              label: 'Save Changes',
              icon: LucideIcons.check,
              expand: true,
              onPressed: onSave,
            ),
          ),
        ],
      ),
    ],
  ),
);

Widget _note(String t) => Padding(
  padding: const EdgeInsets.only(bottom: 14),
  child: Text(t, style: AppText.xs.copyWith(color: Tone.muted)),
);

const _gap = SizedBox(height: 14);

/* ───────────── business profile ───────────── */

class _BusinessTab extends ConsumerStatefulWidget {
  const _BusinessTab({required this.bar, required this.onEntities});

  final ValueNotifier<Widget?> bar;
  final VoidCallback onEntities;

  @override
  ConsumerState<_BusinessTab> createState() => _BusinessState();
}

class _BusinessState extends ConsumerState<_BusinessTab> with _PublishesBar {
  @override
  ValueNotifier<Widget?> get barNotifier => widget.bar;

  late Map<String, String> _saved = _fromStore();
  late Map<String, String> _d = {..._saved};
  bool _tried = false;

  /// Bumped on Discard so the fields show the saved values again.
  int _round = 0;

  Map<String, String> _fromStore() {
    final g = ref.read(businessStore.notifier).garage;
    final a = g['address'] as Map? ?? const {};
    return {
      'name': '${g['name'] ?? ''}',
      'phone': phoneDigits('${g['phone'] ?? ''}'),
      'email': '${g['email'] ?? ''}',
      'line1': '${a['line1'] ?? ''}',
      'line2': '${a['line2'] ?? ''}',
      'city': '${a['city'] ?? ''}',
      'state': '${a['state'] ?? ''}',
      'pin': '${a['pin'] ?? ''}',
      'mapsUrl': '${g['mapsUrl'] ?? ''}',
      'logo': '${g['logo'] ?? ''}',
    };
  }

  void _set(String k, String v) => setState(() => _d = {..._d, k: v});

  @override
  Widget build(BuildContext context) {
    final d = _d;
    final err = _errors(d);
    String? show(String k) => _tried ? err[k] : null;
    final dirty = d.entries.any((e) => _saved[e.key] != e.value);
    final problems = err.length;
    return _form(d, err, show, dirty, problems);
  }

  Map<String, String> _errors(Map<String, String> d) => {
    if (d['name']!.trim().isEmpty) 'name': 'Enter the garage name',
    if (d['phone']!.length != 10) 'phone': 'Enter a 10-digit mobile number',
    if (d['email']!.isNotEmpty && !emailRe.hasMatch(d['email']!))
      'email': 'Enter a valid email',
    if (d['line1']!.trim().isEmpty) 'line1': 'Enter the address',
    if (d['city']!.isEmpty) 'city': 'Pick a city',
    if (d['state']!.isEmpty) 'state': 'Pick a state',
    if (!RegExp(r'^\d{6}$').hasMatch(d['pin']!)) 'pin': '6 digits',
    if (d['mapsUrl']!.isNotEmpty &&
        !RegExp(r'^https?://').hasMatch(d['mapsUrl']!))
      'mapsUrl': 'Starts with https://',
  };

  Widget _form(
    Map<String, String> d,
    Map<String, String> err,
    String? Function(String) show,
    bool dirty,
    int problems,
  ) {
    final hint = _tried && problems > 0
        ? 'Fix $problems ${problems == 1 ? 'field' : 'fields'} to save'
        : null;
    publishBar(
      dirty,
      hint,
      () => saveBar(
        onSave: () => _save(_errors(_d)),
        onDiscard: () => setState(() {
          _d = {..._saved};
          _tried = false;
          _round++;
        }),
        hint: hint,
      ),
    );
    final cities = d['city']!.isNotEmpty && !garageCities.contains(d['city'])
        ? [d['city']!, ...garageCities]
        : garageCities;
    final entities = activeEntities(ref.watch(businessStore));
    final logo = d['logo']!;

    return KeyedSubtree(
      key: ValueKey(_round),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FormCard(
            title: 'Garage Details',
            icon: LucideIcons.building2,
            children: [
              _note('Your brand, shown in the app and to customers'),
              Row(
                children: [
                  Container(
                    width: 68,
                    height: 68,
                    alignment: Alignment.center,
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: const Color(0xFFD0DDE8),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child:
                        logoImage(logo, size: 68) ??
                        Text(
                          garageInitials(d['name']!),
                          style: AppText.xl.copyWith(
                            color: const Color(0xFF1B2559),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          children: [
                            OutlinedButton.icon(
                              onPressed: () => ImagePick.choose(
                                context,
                                title: 'Garage Logo',
                                // Small enough to keep on the server.
                                maxSide: 256,
                                quality: 80,
                                onPicked: (p) => _set('logo', p),
                              ),
                              icon: const Icon(LucideIcons.imagePlus, size: 16),
                              label: Text(
                                logo.isEmpty ? 'Upload Logo' : 'Change Logo',
                              ),
                            ),
                            if (logo.isNotEmpty)
                              TextButton(
                                onPressed: () => _set('logo', ''),
                                style: TextButton.styleFrom(
                                  foregroundColor: Tone.negative,
                                ),
                                child: const Text('Remove'),
                              ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Square PNG or JPG, under 2 MB',
                          style: AppText.xs.copyWith(color: Tone.muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              _gap,
              AppInput(
                label: 'Garage Name',
                required: true,
                hint: 'e.g. Sharma Auto Works',
                initialValue: d['name'],
                error: show('name'),
                onChanged: (v) => _set('name', titleCase(v)),
              ),
              _gap,
              AppInput(
                label: 'Mobile Number',
                required: true,
                hint: '98765 43210',
                prefixText: '+91 ',
                keyboardType: TextInputType.phone,
                maxLength: 10,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                initialValue: d['phone'],
                error: show('phone'),
                onChanged: (v) => _set('phone', v),
              ),
              _gap,
              AppInput(
                label: 'Email',
                hint: 'garage@example.com',
                keyboardType: TextInputType.emailAddress,
                initialValue: d['email'],
                error: show('email'),
                onChanged: (v) => _set('email', v.trim()),
              ),
            ],
          ),
          FormCard(
            title: 'Address',
            icon: LucideIcons.mapPin,
            children: [
              _note('Where customers bring their vehicles'),
              AppInput(
                label: 'Address Line 1',
                required: true,
                hint: 'Shop number, building, street',
                initialValue: d['line1'],
                error: show('line1'),
                onChanged: (v) => _set('line1', v),
              ),
              _gap,
              AppInput(
                label: 'Address Line 2',
                hint: 'Area, landmark',
                initialValue: d['line2'],
                onChanged: (v) => _set('line2', v),
              ),
              _gap,
              AppDropdown<String>(
                label: 'City',
                icon: LucideIcons.building,
                hint: 'Select City',
                value: d['city']!.isEmpty ? null : d['city'],
                options: [for (final c in cities) DropOption(c, c)],
                onChanged: (v) => _set('city', v),
              ),
              if (show('city') != null) _error(show('city')!),
              _gap,
              AppDropdown<String>(
                label: 'State',
                icon: LucideIcons.map,
                hint: 'Select State',
                value: d['state']!.isEmpty ? null : d['state'],
                options: [for (final s in indianStates) DropOption(s, s)],
                onChanged: (v) => _set('state', v),
              ),
              if (show('state') != null) _error(show('state')!),
              _gap,
              AppInput(
                label: 'PIN Code',
                required: true,
                hint: '122101',
                keyboardType: TextInputType.number,
                maxLength: 6,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                initialValue: d['pin'],
                error: show('pin'),
                onChanged: (v) => _set('pin', v),
              ),
              _gap,
              AppInput(
                label: 'Google Maps Link',
                hint: 'https://maps.google.com/?q=...',
                keyboardType: TextInputType.url,
                initialValue: d['mapsUrl'],
                error: show('mapsUrl'),
                onChanged: (v) => _set('mapsUrl', v.trim()),
                suffix: d['mapsUrl']!.isNotEmpty && err['mapsUrl'] == null
                    ? TextButton(
                        onPressed: () =>
                            ref.read(pdfToolsProvider).openLink(d['mapsUrl']!),
                        child: const Text('Open'),
                      )
                    : null,
              ),
              const SizedBox(height: 8),
              Text(
                'Customers get the Maps link with their booking, for '
                'directions.',
                style: AppText.xs.copyWith(color: Tone.muted),
              ),
            ],
          ),
          // GST, PAN and bank details belong to each billing entity.
          Material(
            color: const Color(0x0A3244F9),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: Color(0x333244F9)),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: widget.onEntities,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: const Color(0x1A3244F9),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        LucideIcons.receiptText,
                        size: 20,
                        color: Color(0xFF3244F9),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'GST, PAN & Bank Details',
                            style: AppText.sm.copyWith(
                              color: Tone.ink,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            entities
                                .map(
                                  (e) =>
                                      '${e.name} (${e.gst ? 'GST' : 'No GST'})',
                                )
                                .join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.xs.copyWith(color: Tone.muted),
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      LucideIcons.arrowRight,
                      size: 16,
                      color: Color(0xFF3244F9),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _save(Map<String, String> err) async {
    setState(() => _tried = true);
    if (err.isNotEmpty) {
      toast(
        context,
        'Fix ${err.length} ${err.length == 1 ? 'field' : 'fields'} to save',
      );
      return;
    }
    final d = _d;
    var logo = d['logo'] ?? '';
    if (ref.read(settingsServer) != null &&
        logo.isNotEmpty &&
        !logo.startsWith('data:')) {
      final url = await logoDataUrl(logo);
      if (!mounted) return;
      if (url == null) {
        return toast(context, 'Pick a smaller logo (40 KB at most)');
      }
      logo = url;
    }
    final failed = await ref.read(businessStore.notifier).saveGarage({
      ...ref.read(businessStore.notifier).garage,
      'name': d['name']!.trim(),
      'phone': formatPhone(d['phone']!),
      'email': d['email']!.trim(),
      'address': {
        'line1': d['line1']!.trim(),
        'line2': d['line2']!.trim(),
        'city': d['city'],
        'state': d['state'],
        'pin': d['pin'],
      },
      'mapsUrl': d['mapsUrl']!.trim(),
      'logo': logo,
    });
    if (!mounted) return;
    if (failed != null) return toast(context, failed);
    setState(() {
      _saved = _fromStore();
      _d = {..._saved};
      _tried = false;
    });
    toast(context, 'Business profile saved');
  }
}

Widget _error(String t) => Padding(
  padding: const EdgeInsets.only(top: 6, left: 4),
  child: Text(t, style: AppText.xs.copyWith(color: Tone.negative)),
);

/* ───────────── billing entities ───────────── */

/// Colours match each entity's ledger header in checkout.
const _slotStyle = {
  'gst': (Color(0xFF0D945A), Color(0xFFECFDF5), Color(0xFF047857), 'Ledger 1'),
  'exempt': (
    Color(0xFF0074C7),
    Color(0xFFF0F9FF),
    Color(0xFF0369A1),
    'Ledger 2',
  ),
};

class _EntitiesTab extends ConsumerWidget {
  const _EntitiesTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final biz = ref.watch(businessStore);
    final all = entitiesOf(biz);
    final entities = all.where((e) => e.active).toList();
    final free =
        all.where((e) => !e.active).firstOrNull?.slot ??
        (all.length < maxEntities ? 'exempt' : null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'The businesses you raise bills from. Each one is a ledger in '
          'checkout, with its own GST status, bank account and invoice '
          'numbers. You can bill from up to $maxEntities.',
          style: AppText.sm.copyWith(color: Tone.muted),
        ),
        _gap,
        for (final e in entities) ...[
          _EntityCard(e),
          const SizedBox(height: 12),
        ],
        if (entities.length < maxEntities && free != null)
          Material(
            color: Colors.white.withValues(alpha: 0.6),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: Tone.hairline, width: 2),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () {
                final old = all.where((x) => x.slot == free).firstOrNull;
                openEntityForm(
                  context,
                  entity: old != null
                      ? {...old.m, 'active': true}
                      : blankEntity(free, biz),
                  isNew: true,
                );
              },
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: const BoxDecoration(
                        color: Color(0x1A3244F9),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        LucideIcons.plus,
                        color: Color(0xFF3244F9),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Add Second Entity',
                      style: AppText.base.copyWith(
                        fontWeight: FontWeight.w600,
                        color: Tone.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Bill some work from another business: a non-GST firm '
                      'for towing and pickup, or a second GST firm with its '
                      'own bank account.',
                      textAlign: TextAlign.center,
                      style: AppText.xs.copyWith(color: Tone.muted),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _EntityCard extends ConsumerWidget {
  const _EntityCard(this.e);
  final Entity e;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = _slotStyle[e.slot] ?? _slotStyle['gst']!;
    final biz = ref.watch(businessStore);
    final addr = e.sameAddress
        ? ((biz['GARAGE'] as Map?)?['address'] as Map? ?? const {})
        : e.address;
    final account = e.bankField('account');
    final rows = <(String, String?)>[
      (e.gst ? 'GSTIN' : 'PAN', (e.gst ? e.gstin : e.pan)),
      (
        'Bank',
        account.isEmpty
            ? null
            : '${e.bankField('bankName').isEmpty ? 'Account' : e.bankField('bankName')} '
                  '••••${account.substring(account.length < 4 ? 0 : account.length - 4)}'
                  '${e.bankField('ifsc').isEmpty ? '' : ' · ${e.bankField('ifsc')}'}',
      ),
      ('UPI', e.bankField('upi')),
      ('Invoices', '${e.invoicePrefix}0001'),
      (
        'Address',
        e.sameAddress ? 'Same as garage' : '${addr['city']}, ${addr['state']}',
      ),
      if (e.usedFor.isNotEmpty) ('Used for', e.usedFor),
    ];
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: raisedSurface(radius: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(height: 6, color: st.$1),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: st.$2,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        LucideIcons.building2,
                        size: 20,
                        color: st.$3,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                e.name,
                                style: AppText.base.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: Tone.ink,
                                ),
                              ),
                              if (e.slot == 'gst')
                                const Pill(
                                  'PRIMARY',
                                  fg: Color(0xFF3244F9),
                                  bg: Color(0x1A3244F9),
                                ),
                            ],
                          ),
                          Text(
                            '${e.legalName != e.name ? '${e.legalName} · ' : ''}'
                            '${st.$4} in checkout',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.xs.copyWith(color: Tone.muted),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    e.gst
                        ? const Pill(
                            'GST Registered',
                            fg: Color(0xFF047857),
                            bg: Color(0xFFECFDF5),
                          )
                        : const Pill('No GST', fg: Tone.body, bg: Tone.wash),
                  ],
                ),
                const SizedBox(height: 14),
                for (final (label, value) in rows)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 84,
                          child: Text(
                            label,
                            style: AppText.xs.copyWith(color: Tone.muted),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            value == null || value.isEmpty
                                ? (label == 'Bank' || label == 'UPI'
                                      ? 'Not added'
                                      : '—')
                                : value,
                            style: AppText.sm.copyWith(
                              color: value == null || value.isEmpty
                                  ? Tone.faint
                                  : Tone.ink,
                              fontWeight:
                                  label == 'Invoices' ||
                                      label == 'GSTIN' ||
                                      label == 'PAN'
                                  ? FontWeight.w600
                                  : FontWeight.w400,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                const Divider(height: 20, color: Tone.hairline),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () =>
                            openEntityForm(context, entity: e.m, isNew: false),
                        icon: const Icon(LucideIcons.pencil, size: 16),
                        label: const Text('Edit'),
                      ),
                    ),
                    if (e.slot != 'gst') ...[
                      const SizedBox(width: 8),
                      IconButton.outlined(
                        tooltip: 'Remove entity',
                        onPressed: () => _remove(context, ref),
                        icon: const Icon(LucideIcons.trash2, size: 16),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _remove(BuildContext context, WidgetRef ref) async {
    final ok = await showConfirmSheet(
      context,
      title: 'Remove ${e.name}?',
      message:
          "New bills won't have its ledger. Past invoices keep its details.",
      icon: LucideIcons.trash2,
      yes: 'Remove Entity',
      no: 'Keep It',
    );
    if (ok != true || !context.mounted) return;
    final err = await ref.read(businessStore.notifier).removeEntity(e.slot);
    if (!context.mounted) return;
    if (err != null) return toast(context, err);
    toast(
      context,
      '${e.name} removed · Checkout now bills from one entity. Past '
      'invoices keep its details.',
    );
  }
}

/* ───────────── services ───────────── */

class _ServicesTab extends ConsumerStatefulWidget {
  const _ServicesTab();

  @override
  ConsumerState<_ServicesTab> createState() => _ServicesTabState();
}

class _ServicesTabState extends ConsumerState<_ServicesTab> {
  String _query = '';
  String _filter = 'active';

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(labourProvider);
    bool on(Map c) => c['active'] != false;
    final counts = {
      'active': all.where(on).length,
      'inactive': all.where((c) => !on(c)).length,
      'all': all.length,
    };
    final q = _query.trim().toLowerCase();
    final rows = [
      for (final c in all)
        if ((_filter == 'all' || (_filter == 'active') == on(c)) &&
            (q.isEmpty ||
                '${c['name']} ${c['category'] ?? ''} ${c['code']}'
                    .toLowerCase()
                    .contains(q)))
          c,
    ];
    return SectionCard(
      title: 'Services & Labour',
      icon: LucideIcons.wrench,
      action: AppButton.positive(
        label: 'New',
        icon: LucideIcons.plus,
        size: AppButtonSize.small,
        onPressed: () => openServiceForm(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _note(
            'Rates are before GST. Checkout and job cards pick from this '
            'list.',
          ),
          AppSearchField(
            hint: 'Search services',
            onChanged: (v) => setState(() => _query = v),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            children: [
              for (final f in ['active', 'inactive', 'all'])
                ChoiceChipX(
                  label: '${f[0].toUpperCase()}${f.substring(1)} ${counts[f]}',
                  selected: _filter == f,
                  onTap: () => setState(() => _filter = f),
                ),
            ],
          ),
          const SizedBox(height: 6),
          for (final (i, c) in rows.indexed) ...[
            if (i > 0) const Divider(height: 1, color: Tone.hairline),
            InkWell(
              onTap: () => openServiceForm(context, id: '${c['id']}'),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                '${c['name']}',
                                style: AppText.sm.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: on(c) ? Tone.ink : Tone.faint,
                                ),
                              ),
                              if (!on(c))
                                const Pill(
                                  'Inactive',
                                  fg: Tone.muted,
                                  bg: Tone.wash,
                                ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            [c['category'], c['duration'], 'SAC ${c['code']}']
                                .where((x) => x != null && '$x'.isNotEmpty)
                                .join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.xs.copyWith(color: Tone.muted),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          formatInr((c['rate'] as num?) ?? 0),
                          style: AppText.sm.copyWith(
                            fontWeight: FontWeight.w600,
                            color: on(c) ? Tone.ink : Tone.faint,
                          ),
                        ),
                        Text(
                          '+${c['gst']}% GST',
                          style: AppText.xs.copyWith(color: Tone.faint),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28),
              child: Column(
                children: [
                  Text(
                    q.isNotEmpty
                        ? 'No services match "${_query.trim()}"'
                        : 'No $_filter services',
                    style: AppText.sm.copyWith(
                      color: Tone.ink,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (q.isEmpty && _filter != 'inactive')
                    TextButton(
                      onPressed: () => openServiceForm(context),
                      child: const Text('Add your first service'),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/* ───────────── vehicle types ───────────── */

class _VehiclesTab extends ConsumerStatefulWidget {
  const _VehiclesTab();

  @override
  ConsumerState<_VehiclesTab> createState() => _VehiclesState();
}

class _VehiclesState extends ConsumerState<_VehiclesTab> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _commit(List<String> next) async {
    final err = await ref.read(businessStore.notifier).setVehicleTypes(next);
    if (err != null && mounted) toast(context, err);
  }

  @override
  Widget build(BuildContext context) {
    final types = vehicleTypesOf(ref.watch(businessStore));
    final n = _name.text.trim();
    final clash = types.any((t) => t.toLowerCase() == n.toLowerCase());
    void add() {
      if (n.isEmpty || clash) return;
      _commit([...types, n]);
      _name.clear();
      setState(() {});
      toast(context, '$n added');
    }

    return FormCard(
      title: 'Vehicle Types',
      icon: LucideIcons.car,
      children: [
        _note(
          'Shown when you add a vehicle and when you set which services '
          'apply',
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: AppInput(
                label: 'New Vehicle Type',
                hint: 'e.g. Compact SUV',
                controller: _name,
                error: n.isNotEmpty && clash ? 'Already in the list' : null,
                onChanged: (v) {
                  final t = titleCase(v);
                  if (t != v) {
                    _name.value = _name.value.copyWith(text: t);
                  }
                  setState(() {});
                },
              ),
            ),
            const SizedBox(width: 8),
            Padding(
              padding: EdgeInsets.only(bottom: n.isNotEmpty && clash ? 22 : 0),
              child: AppButton.positive(
                label: 'Add',
                icon: LucideIcons.plus,
                onPressed: n.isEmpty || clash ? null : add,
              ),
            ),
          ],
        ),
        _gap,
        for (final t in types)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: Tone.hairline),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: const Color(0x0D3244F9),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    LucideIcons.car,
                    size: 16,
                    color: Color(0xFF3244F9),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    t,
                    style: AppText.sm.copyWith(
                      color: Tone.ink,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Remove $t',
                  icon: const Icon(LucideIcons.x, size: 16, color: Tone.faint),
                  onPressed: () {
                    _commit([
                      for (final x in types)
                        if (x != t) x,
                    ]);
                    final store = ref.read(businessStore.notifier);
                    ScaffoldMessenger.of(context)
                      ..hideCurrentSnackBar()
                      ..showSnackBar(
                        SnackBar(
                          content: Text('$t removed'),
                          action: SnackBarAction(
                            label: 'Undo',
                            onPressed: () => store.addVehicleType(t),
                          ),
                        ),
                      );
                  },
                ),
              ],
            ),
          ),
        if (types.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Text(
              'No vehicle types yet. Add one above.',
              textAlign: TextAlign.center,
              style: AppText.sm.copyWith(color: Tone.muted),
            ),
          ),
      ],
    );
  }
}

/* ───────────── working hours ───────────── */

class _HoursTab extends ConsumerStatefulWidget {
  const _HoursTab({required this.bar});

  final ValueNotifier<Widget?> bar;

  @override
  ConsumerState<_HoursTab> createState() => _HoursState();
}

class _HoursState extends ConsumerState<_HoursTab> with _PublishesBar {
  @override
  ValueNotifier<Widget?> get barNotifier => widget.bar;

  late List<DayHours> _saved = hoursOf(ref.read(businessStore));
  late List<DayHours> _rows = [..._saved];

  void _update(int i, DayHours h) => setState(
    () => _rows = [for (final (j, x) in _rows.indexed) j == i ? h : x],
  );

  Future<void> _time(int i, bool opening) async {
    final r = _rows[i];
    final cur = opening ? r.open : r.close;
    final p = cur.split(':');
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: int.tryParse(p[0]) ?? (opening ? 9 : 19),
        minute: p.length > 1 ? int.tryParse(p[1]) ?? 0 : 0,
      ),
    );
    if (t == null) return;
    final v = '${'${t.hour}'.padLeft(2, '0')}:${'${t.minute}'.padLeft(2, '0')}';
    _update(i, (
      day: r.day,
      isOpen: r.isOpen,
      open: opening ? v : r.open,
      close: opening ? r.close : v,
    ));
  }

  List<String> get _bad => [
    for (final r in _rows)
      if (r.isOpen &&
          (r.open.isEmpty || r.close.isEmpty || r.close.compareTo(r.open) <= 0))
        r.day,
  ];

  @override
  Widget build(BuildContext context) {
    final bad = [
      for (final r in _rows)
        if (r.isOpen &&
            (r.open.isEmpty ||
                r.close.isEmpty ||
                r.close.compareTo(r.open) <= 0))
          r.day,
    ];
    final dirty = [
      for (var i = 0; i < _rows.length; i++)
        if (i >= _saved.length || _rows[i] != _saved[i]) i,
    ].isNotEmpty;
    final hint = bad.isNotEmpty
        ? 'Check the hours for ${bad.join(', ')}'
        : null;
    publishBar(
      dirty,
      hint,
      () => saveBar(
        onSave: () async {
          if (_bad.isNotEmpty) return;
          final err = await ref.read(businessStore.notifier).saveHours([
            for (final r in _rows) hourMap(r),
          ]);
          if (!context.mounted) return;
          if (err != null) return toast(context, err);
          setState(() => _saved = [..._rows]);
          toast(context, 'Working hours saved');
        },
        onDiscard: () => setState(() => _rows = [..._saved]),
        hint: hint,
      ),
    );

    return SectionCard(
      title: 'Business Hours',
      icon: LucideIcons.clock,
      action: OutlinedButton.icon(
        onPressed: () {
          final m = _rows.first;
          setState(
            () => _rows = [
              for (final (i, x) in _rows.indexed)
                i > 0 && i < 5
                    ? (
                        day: x.day,
                        isOpen: m.isOpen,
                        open: m.open,
                        close: m.close,
                      )
                    : x,
            ],
          );
          toast(context, "Monday's hours copied to Tuesday – Friday");
        },
        icon: const Icon(LucideIcons.copy, size: 14),
        label: const Text('Copy Mon'),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _note('Bookings outside these hours are flagged'),
          for (final (i, r) in _rows.indexed) ...[
            if (i > 0) const Divider(height: 1, color: Tone.hairline),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          r.day,
                          style: AppText.sm.copyWith(
                            color: Tone.ink,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      Text(
                        r.isOpen ? 'Open' : 'Closed',
                        style: AppText.xs.copyWith(
                          fontWeight: FontWeight.w600,
                          color: r.isOpen
                              ? const Color(0xFF059669)
                              : Tone.faint,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Switch.adaptive(
                        value: r.isOpen,
                        activeTrackColor: const Color(0xFF10B981),
                        onChanged: (v) => _update(i, (
                          day: r.day,
                          isOpen: v,
                          open: r.open.isEmpty ? '09:00' : r.open,
                          close: r.close.isEmpty ? '19:00' : r.close,
                        )),
                      ),
                    ],
                  ),
                  if (r.isOpen) ...[
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: _timeBox(
                            r.open,
                            bad.contains(r.day),
                            () => _time(i, true),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          child: Text(
                            'to',
                            style: AppText.sm.copyWith(color: Tone.muted),
                          ),
                        ),
                        Expanded(
                          child: _timeBox(
                            r.close,
                            bad.contains(r.day),
                            () => _time(i, false),
                          ),
                        ),
                      ],
                    ),
                    if (bad.contains(r.day))
                      _error('Closing time must be after opening time'),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _timeBox(String t, bool wrong, VoidCallback onTap) => Material(
    color: Colors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(10),
      side: BorderSide(color: wrong ? Tone.negative : Tone.hairline),
    ),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: SizedBox(
        height: 42,
        child: Row(
          children: [
            const SizedBox(width: 12),
            const Icon(LucideIcons.clock, size: 14, color: Tone.muted),
            const SizedBox(width: 8),
            Text(
              t.isEmpty ? '--:--' : time12(t),
              style: AppText.sm.copyWith(color: Tone.ink),
            ),
          ],
        ),
      ),
    ),
  );
}
