import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_dropdown.dart';
import '../../core/widgets/app_input.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/pinned_bar.dart';
import '../../features/clients/clients_widgets.dart';
import '../../features/settings/settings_widgets.dart' show Segmented;
import '../data/garage_models.dart' show formatInr;
import 'services_data.dart';

/// New Service, or Edit Service for [id] (the dashboard's `ServiceForm`):
/// Service (name, category, usual time, description), Pricing (rate, SAC,
/// Bill From when there are two entities, GST, what the customer pays),
/// Applies To (vehicle types) and Status.
Future<void> openServiceForm(BuildContext context, {String? id}) =>
    Navigator.of(
      context,
    ).push<void>(MaterialPageRoute(builder: (_) => ServiceFormScreen(id: id)));

const _gstRates = ['0', '5', '12', '18', '28'];

String _title(String v) => v.replaceAllMapped(
  RegExp(r'(^|\s)(\S)'),
  (m) => '${m[1]}${m[2]!.toUpperCase()}',
);

String _num(num v) => v == v.roundToDouble() ? '${v.round()}' : '$v';

class ServiceFormScreen extends ConsumerStatefulWidget {
  const ServiceFormScreen({super.key, this.id});

  final String? id;

  @override
  ConsumerState<ServiceFormScreen> createState() => _ServiceFormState();
}

class _ServiceFormState extends ConsumerState<ServiceFormScreen> {
  Map<String, dynamic>? _existing;
  String _name = '';
  String? _category;
  String? _duration;
  String _code = '998714';
  String _description = '';
  String _rate = '';
  String _gst = '18';
  String _ledger = 'gst';
  List<String> _vehicleTypes = [];
  bool _active = true;
  bool _tried = false;

  @override
  void initState() {
    super.initState();
    final c = widget.id == null
        ? null
        : ref
              .read(labourProvider)
              .where((x) => x['id'] == widget.id)
              .firstOrNull;
    _existing = c;
    final entities = ref.read(serviceOptionsProvider).entities;
    _ledger = entities.firstOrNull?.slot ?? 'gst';
    if (c == null) return;
    String s(String k) => '${c[k] ?? ''}';
    _name = s('name');
    _category = s('category').isEmpty ? null : s('category');
    // Saved as "1.5 Hrs" by older data; the options read "1.5 hrs".
    final saved = s('duration').toLowerCase();
    _duration = saved.isEmpty
        ? null
        : ref
              .read(serviceOptionsProvider)
              .durations
              .where((d) => d.toLowerCase() == saved)
              .firstOrNull;
    _code = s('code').isEmpty ? '998714' : s('code');
    _description = s('description');
    _rate = _num((c['rate'] as num?) ?? 0);
    _gst = _num((c['gst'] as num?) ?? 18);
    _ledger = s('ledger').isEmpty ? _ledger : s('ledger');
    _vehicleTypes = [for (final v in c['vehicleTypes'] as List? ?? []) '$v'];
    _active = c['active'] != false;
  }

  @override
  Widget build(BuildContext context) {
    final opts = ref.watch(serviceOptionsProvider);
    final all = ref.watch(labourProvider);
    final existing = _existing;
    if (widget.id != null && existing == null) {
      return Scaffold(
        body: Column(
          children: [
            const PageHeader(showBack: true, title: 'Service Not Found'),
            Expanded(
              child: Center(
                child: Text(
                  'This service may have been removed.',
                  style: AppText.sm.copyWith(color: Tone.muted),
                ),
              ),
            ),
          ],
        ),
      );
    }
    final entity = opts.entities.where((e) => e.slot == _ledger).firstOrNull;
    final noGst = entity != null && !entity.gst;
    final gst = noGst ? 0.0 : double.parse(_gst);
    final rate = double.tryParse(_rate) ?? 0;
    final clash = all.any(
      (c) =>
          c['id'] != existing?['id'] &&
          '${c['name']}'.trim().toLowerCase() == _name.trim().toLowerCase(),
    );
    final errors = {
      if (_name.trim().isEmpty)
        'name': 'Enter the service name'
      else if (clash)
        'name': 'A service with this name already exists',
      if (_rate.isEmpty)
        'rate': 'Enter the rate'
      else if (rate <= 0)
        'rate': 'Must be more than ₹0',
      if (_code.isNotEmpty && !RegExp(r'^\d{4,8}$').hasMatch(_code))
        'code': '4 to 8 digits',
    };
    String? show(String k) =>
        _tried || (k == 'name' && clash) ? errors[k] : null;
    final missing = [
      if (_name.trim().isEmpty) 'service name',
      if (_rate.isEmpty) 'rate',
    ];
    const gap = SizedBox(height: 14);

    return PinnedBarLayout(
      background: Tone.canvas,
      body: Column(
        children: [
          PageHeader(
            showBack: true,
            title: existing != null ? 'Edit Service' : 'New Service',
            subtitle: existing != null
                ? '${existing['name']}'
                : 'Add a labour or service charge to your rate card',
          ),
          Expanded(
            child: ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: EdgeInsets.fromLTRB(
                16,
                16,
                16,
                pinnedBarInset(context, 96),
              ),
              children: [
                FormCard(
                  title: 'Service',
                  icon: LucideIcons.wrench,
                  children: [
                    Text(
                      'What shows on the job card and the bill',
                      style: AppText.xs.copyWith(color: Tone.muted),
                    ),
                    gap,
                    AppInput(
                      label: 'Service Name',
                      required: true,
                      hint: 'e.g. Full Car Service',
                      initialValue: _name,
                      error: show('name'),
                      onChanged: (v) => setState(() => _name = _title(v)),
                    ),
                    gap,
                    AppDropdown<String>(
                      label: 'Category',
                      icon: LucideIcons.layoutGrid,
                      hint: 'Select Category',
                      value: _category,
                      options: [
                        for (final c in opts.categories) DropOption(c, c),
                      ],
                      onChanged: (v) => setState(() => _category = v),
                    ),
                    gap,
                    AppDropdown<String>(
                      label: 'Usual Time',
                      icon: LucideIcons.clock,
                      hint: 'Select Time',
                      value: _duration,
                      options: [
                        for (final d in opts.durations) DropOption(d, d),
                      ],
                      onChanged: (v) => setState(() => _duration = v),
                    ),
                    gap,
                    AppInput(
                      label: 'Description',
                      hint:
                          "What's included, e.g. oil and filter change, "
                          '40-point check',
                      maxLines: 3,
                      initialValue: _description,
                      onChanged: (v) => _description = v,
                    ),
                  ],
                ),
                FormCard(
                  title: 'Pricing',
                  icon: LucideIcons.indianRupee,
                  children: [
                    Text(
                      'Rate before GST. Advisors can still change it on a '
                      'bill.',
                      style: AppText.xs.copyWith(color: Tone.muted),
                    ),
                    gap,
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: AppInput(
                            label: 'Rate',
                            required: true,
                            hint: '0',
                            prefixText: '₹ ',
                            numeric: true,
                            initialValue: _rate,
                            error: show('rate'),
                            onChanged: (v) => setState(() => _rate = v.trim()),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: AppInput(
                            label: 'SAC Code',
                            hint: '998714',
                            keyboardType: TextInputType.number,
                            maxLength: 8,
                            initialValue: _code,
                            error: show('code'),
                            onChanged: (v) => setState(
                              () => _code = v.replaceAll(RegExp(r'\D'), ''),
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (opts.entities.length > 1) ...[
                      gap,
                      AppDropdown<String>(
                        label: 'Bill From',
                        icon: LucideIcons.building2,
                        hint: 'Select Entity',
                        value: _ledger,
                        options: [
                          for (final e in opts.entities)
                            DropOption(
                              e.slot,
                              e.name,
                              subtitle: e.gst ? 'GST' : 'No GST',
                            ),
                        ],
                        onChanged: (v) => setState(() => _ledger = v),
                      ),
                    ],
                    gap,
                    AppFieldLabel(
                      noGst ? 'GST (entity not GST registered)' : 'GST Rate',
                    ),
                    Opacity(
                      opacity: noGst ? 0.5 : 1,
                      child: Segmented(
                        options: [for (final g in _gstRates) '$g%'],
                        index: noGst ? 0 : _gstRates.indexOf(_gst),
                        onChanged: (i) {
                          if (!noGst) setState(() => _gst = _gstRates[i]);
                        },
                      ),
                    ),
                    if (rate > 0) ...[
                      gap,
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: Tone.wash,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Customer pays',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppText.sm.copyWith(color: Tone.body),
                              ),
                            ),
                            Text(
                              formatInr(rate * (1 + gst / 100)),
                              style: AppText.sm.copyWith(
                                fontWeight: FontWeight.w700,
                                color: Tone.ink,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                gst > 0 ? 'incl. ${_num(gst)}% GST' : 'no GST',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppText.xs.copyWith(color: Tone.muted),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
                FormCard(
                  title: 'Applies To',
                  icon: LucideIcons.car,
                  children: [
                    Text(
                      'Leave all unpicked if it applies to every vehicle',
                      style: AppText.xs.copyWith(color: Tone.muted),
                    ),
                    gap,
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final t in opts.vehicleTypes)
                          ChoiceChipX(
                            label: t,
                            selected: _vehicleTypes.contains(t),
                            onTap: () => setState(
                              () => _vehicleTypes = _vehicleTypes.contains(t)
                                  ? [
                                      for (final x in _vehicleTypes)
                                        if (x != t) x,
                                    ]
                                  : [..._vehicleTypes, t],
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
                FormCard(
                  title: 'Status',
                  icon: LucideIcons.power,
                  children: [
                    const AppFieldLabel('Show In Checkout'),
                    Segmented(
                      options: const ['Active', 'Inactive'],
                      index: _active ? 0 : 1,
                      onChanged: (i) => setState(() => _active = i == 0),
                    ),
                    if (!_active) ...[
                      const SizedBox(height: 8),
                      Text(
                        "Inactive services stay on past bills but can't be "
                        'added to new ones.',
                        style: AppText.xs.copyWith(color: Tone.muted),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
      bar: PinnedActionBar(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              missing.isNotEmpty
                  ? 'Add the ${missing.join(' and ')}'
                  : clash
                  ? 'Pick a different name'
                  : 'Ready to save',
              style: AppText.xs.copyWith(
                color: missing.isEmpty && !clash ? Tone.positive : Tone.muted,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: AppButton.negative(
                    label: 'Cancel',
                    expand: true,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: AppButton.positive(
                    label: existing != null ? 'Save Changes' : 'Add Service',
                    icon: LucideIcons.check,
                    expand: true,
                    onPressed: () => _submit(errors, gst, rate),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submit(
    Map<String, String> errors,
    double gst,
    double rate,
  ) async {
    setState(() => _tried = true);
    if (errors.isNotEmpty) {
      toast(context, errors.values.first);
      return;
    }
    final store = ref.read(servicesStore.notifier);
    final old = _existing;
    final item = <String, dynamic>{
      ...?old,
      'id': old?['id'] ?? store.nextId(),
      'kind': 'labour',
      'name': _name.trim(),
      'code': _code.isEmpty ? '998714' : _code,
      'mrp': rate,
      'rate': rate,
      'gst': gst,
      'ledger': _ledger,
      'category': _category,
      'duration': _duration,
      'description': _description.trim().isEmpty ? null : _description.trim(),
      'vehicleTypes': _vehicleTypes.isEmpty ? null : _vehicleTypes,
      'active': _active,
    }..removeWhere((_, v) => v == null);
    final err = await store.save(item, isNew: old == null);
    if (!mounted) return;
    if (err != null) return toast(context, err);
    toast(
      context,
      '${item['name']} ${old != null ? 'saved' : 'added'} · '
      '${_active ? 'Available in checkout and job cards' : 'Inactive: hidden from checkout'}',
    );
    Navigator.of(context).pop();
  }
}
