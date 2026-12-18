import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import '../data/garage_models.dart' show indianStates;
import 'business_data.dart';

/// Add or edit a billing entity (the dashboard's `EntityEditor`): who the
/// bill is from, GST status with GSTIN or PAN, the billing address, the
/// bank account and UPI ID on its invoices, and its invoice prefix.
Future<void> openEntityForm(
  BuildContext context, {
  required Map<String, dynamic> entity,
  required bool isNew,
}) => Navigator.of(context).push<void>(
  MaterialPageRoute(
    builder: (_) => EntityFormScreen(entity: entity, isNew: isNew),
  ),
);

final _upperNoSpace = TextInputFormatter.withFunction(
  (_, v) => v.copyWith(text: v.text.toUpperCase().replaceAll(' ', '')),
);
final _upper = TextInputFormatter.withFunction(
  (_, v) => v.copyWith(text: v.text.toUpperCase()),
);

class EntityFormScreen extends ConsumerStatefulWidget {
  const EntityFormScreen({
    super.key,
    required this.entity,
    required this.isNew,
  });

  final Map<String, dynamic> entity;
  final bool isNew;

  @override
  ConsumerState<EntityFormScreen> createState() => _EntityFormState();
}

class _EntityFormState extends ConsumerState<EntityFormScreen> {
  late Map<String, dynamic> _d =
      jsonDecode(jsonEncode(widget.entity)) as Map<String, dynamic>;
  bool _tried = false;

  Entity get _e => Entity(_d);
  void _set(Map<String, dynamic> p) => setState(() => _d = {..._d, ...p});
  void _bank(String k, String v) => _set({
    'bank': {...Map<String, dynamic>.from(_e.bank), k: v},
  });
  void _addr(String k, String v) => _set({
    'address': {...Map<String, dynamic>.from(_e.address), k: v},
  });

  @override
  Widget build(BuildContext context) {
    final biz = ref.watch(businessStore);
    final d = _e;
    final other = activeEntities(
      biz,
    ).where((x) => x.slot != d.slot).firstOrNull;
    final state = gstState(biz, d.gstin);
    final a = d.address;
    final err = <String, String>{
      if (d.legalName.trim().isEmpty) 'legalName': 'Enter the registered name',
      if (d.gst)
        if (d.gstin.isEmpty)
          'gstin': 'Enter the GSTIN'
        else if (!gstinRe.hasMatch(d.gstin) || state == null)
          'gstin': '15 characters, e.g. 06ABCDE1234F1Z5'
        else if (other != null && other.gst && other.gstin == d.gstin)
          'gstin': 'Already used by the other entity',
      if (d.pan.isNotEmpty && !d.gst && !panRe.hasMatch(d.pan))
        'pan': '10 characters, e.g. ABCDE1234F',
      if (!d.sameAddress &&
          ('${a['line1'] ?? ''}'.trim().isEmpty ||
              '${a['city'] ?? ''}'.trim().isEmpty ||
              '${a['state'] ?? ''}'.isEmpty ||
              !RegExp(r'^\d{6}$').hasMatch('${a['pin'] ?? ''}')))
        'address': 'Fill the address, city, state and a 6-digit PIN',
      if (d.bankField('account').isNotEmpty &&
          !RegExp(r'^\d{9,18}$').hasMatch(d.bankField('account')))
        'account': '9 to 18 digits',
      if (d.bankField('ifsc').isNotEmpty &&
          !ifscRe.hasMatch(d.bankField('ifsc')))
        'ifsc': '11 characters, e.g. HDFC0001234',
      if (d.bankField('upi').isNotEmpty && !upiRe.hasMatch(d.bankField('upi')))
        'upi': 'Like name@bank',
      if (d.invoicePrefix.trim().isEmpty)
        'prefix': 'Enter a prefix'
      else if (other != null &&
          other.invoicePrefix.trim().toUpperCase() ==
              d.invoicePrefix.trim().toUpperCase())
        'prefix': "Must differ from the other entity's prefix",
    };
    String? show(String k) => _tried ? err[k] : null;
    final missing = [
      if (err.containsKey('legalName')) 'registered name',
      if (err.containsKey('gstin'))
        d.gstin.isNotEmpty ? 'a valid GSTIN' : 'GSTIN',
      if (err.containsKey('prefix')) 'invoice prefix',
    ];
    final garageAddr = (biz['GARAGE'] as Map?)?['address'] as Map? ?? const {};
    const gap = SizedBox(height: 14);
    Widget note(String t) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(t, style: AppText.xs.copyWith(color: Tone.muted)),
    );

    return PinnedBarLayout(
      background: Tone.canvas,
      body: Column(
        children: [
          PageHeader(
            showBack: true,
            title: widget.isNew
                ? 'Add Billing Entity'
                : 'Edit ${d.displayName.isNotEmpty
                      ? d.displayName
                      : d.legalName.isNotEmpty
                      ? d.legalName
                      : 'Entity'}',
            subtitle: d.slot == 'gst'
                ? 'Primary entity · first ledger in checkout'
                : 'Second entity · second ledger in checkout',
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
                  title: 'Business',
                  icon: LucideIcons.building2,
                  children: [
                    note("The name printed on this entity's invoices"),
                    AppInput(
                      label: 'Registered Name',
                      required: true,
                      hint: 'e.g. Auto Procure Services',
                      initialValue: d.legalName,
                      error: show('legalName'),
                      onChanged: (v) => _set({'legalName': titleCase(v)}),
                    ),
                    gap,
                    AppInput(
                      label: 'Short Name',
                      hint: d.legalName.isNotEmpty
                          ? d.legalName
                          : 'Shown in checkout',
                      initialValue: d.displayName,
                      onChanged: (v) => _set({'displayName': titleCase(v)}),
                    ),
                    gap,
                    AppInput(
                      label: 'Used For',
                      hint: 'e.g. Pickup, towing and other exempt charges',
                      initialValue: d.usedFor,
                      onChanged: (v) => _set({'usedFor': v}),
                    ),
                  ],
                ),
                FormCard(
                  title: 'GST',
                  icon: LucideIcons.receiptText,
                  children: [
                    note(
                      "A GST-registered entity charges GST on its ledger; a "
                      "non-GST one doesn't",
                    ),
                    const AppFieldLabel('GST Registration'),
                    Segmented(
                      options: const ['GST Registered', 'Not Registered'],
                      index: d.gst ? 0 : 1,
                      onChanged: (i) => _set({'gstRegistered': i == 0}),
                    ),
                    gap,
                    if (d.gst) ...[
                      AppInput(
                        key: const ValueKey('gstin'),
                        label: 'GSTIN',
                        required: true,
                        hint: '06ABCDE1234F1Z5',
                        maxLength: 15,
                        inputFormatters: [_upperNoSpace],
                        initialValue: d.gstin,
                        error: show('gstin'),
                        suffix: state == null
                            ? null
                            : Padding(
                                padding: const EdgeInsets.only(right: 12),
                                child: Center(
                                  widthFactor: 1,
                                  child: Text(
                                    state,
                                    style: AppText.xs.copyWith(
                                      color: Tone.faint,
                                    ),
                                  ),
                                ),
                              ),
                        onChanged: (v) => _set({'gstin': v}),
                      ),
                      if (gstinRe.hasMatch(d.gstin)) ...[
                        const SizedBox(height: 8),
                        Text.rich(
                          TextSpan(
                            children: [
                              const TextSpan(text: 'PAN '),
                              TextSpan(
                                text: d.gstin.substring(2, 12),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: Tone.body,
                                ),
                              ),
                              const TextSpan(text: ' is taken from the GSTIN'),
                            ],
                          ),
                          style: AppText.xs.copyWith(color: Tone.muted),
                        ),
                      ],
                    ] else
                      AppInput(
                        key: const ValueKey('pan'),
                        label: 'PAN',
                        hint: 'ABCDE1234F',
                        maxLength: 10,
                        inputFormatters: [_upperNoSpace],
                        initialValue: d.pan,
                        error: show('pan'),
                        onChanged: (v) => _set({'pan': v}),
                      ),
                  ],
                ),
                FormCard(
                  title: 'Billing Address',
                  icon: LucideIcons.mapPin,
                  children: [
                    note("Printed on this entity's invoices"),
                    const AppFieldLabel('Address'),
                    Segmented(
                      options: const ['Same as Garage', 'Different'],
                      index: d.sameAddress ? 0 : 1,
                      onChanged: (i) => _set({'sameAddress': i == 0}),
                    ),
                    const SizedBox(height: 10),
                    if (d.sameAddress)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(top: 2),
                            child: Icon(
                              LucideIcons.mapPin,
                              size: 14,
                              color: Tone.muted,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              [
                                garageAddr['line1'],
                                garageAddr['line2'],
                                garageAddr['city'],
                                '${garageAddr['state']} ${garageAddr['pin']}',
                              ].where((x) => '${x ?? ''}'.isNotEmpty).join(', '),
                              style: AppText.xs.copyWith(color: Tone.muted),
                            ),
                          ),
                        ],
                      )
                    else ...[
                      AppInput(
                        label: 'Address Line 1',
                        required: true,
                        initialValue: '${a['line1'] ?? ''}',
                        onChanged: (v) => _addr('line1', v),
                      ),
                      gap,
                      AppInput(
                        label: 'Address Line 2',
                        initialValue: '${a['line2'] ?? ''}',
                        onChanged: (v) => _addr('line2', v),
                      ),
                      gap,
                      AppInput(
                        label: 'City',
                        required: true,
                        initialValue: '${a['city'] ?? ''}',
                        onChanged: (v) => _addr('city', titleCase(v)),
                      ),
                      gap,
                      AppDropdown<String>(
                        label: 'State',
                        icon: LucideIcons.map,
                        hint: 'Select state',
                        value: '${a['state'] ?? ''}'.isEmpty
                            ? null
                            : '${a['state']}',
                        options: [
                          for (final s in indianStates) DropOption(s, s),
                        ],
                        onChanged: (v) => _addr('state', v),
                      ),
                      gap,
                      AppInput(
                        label: 'PIN Code',
                        required: true,
                        keyboardType: TextInputType.number,
                        maxLength: 6,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        initialValue: '${a['pin'] ?? ''}',
                        onChanged: (v) => _addr('pin', v),
                      ),
                    ],
                    if (show('address') != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          show('address')!,
                          style: AppText.xs.copyWith(color: Tone.negative),
                        ),
                      ),
                  ],
                ),
                FormCard(
                  title: 'Bank & UPI',
                  icon: LucideIcons.landmark,
                  children: [
                    note(
                      'Where customers pay this entity. Printed on its '
                      'invoices.',
                    ),
                    AppInput(
                      label: 'Account Holder',
                      hint: d.legalName,
                      initialValue: d.bankField('holder'),
                      onChanged: (v) => _bank('holder', titleCase(v)),
                    ),
                    gap,
                    AppInput(
                      label: 'Account Number',
                      keyboardType: TextInputType.number,
                      maxLength: 18,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      initialValue: d.bankField('account'),
                      error: show('account'),
                      onChanged: (v) => _bank('account', v),
                    ),
                    gap,
                    AppInput(
                      label: 'IFSC',
                      hint: 'HDFC0001234',
                      maxLength: 11,
                      inputFormatters: [_upperNoSpace],
                      initialValue: d.bankField('ifsc'),
                      error: show('ifsc'),
                      onChanged: (v) => _bank('ifsc', v),
                    ),
                    gap,
                    AppInput(
                      label: 'Bank Name',
                      hint: 'e.g. HDFC Bank',
                      initialValue: d.bankField('bankName'),
                      onChanged: (v) => _bank('bankName', titleCase(v)),
                    ),
                    gap,
                    AppInput(
                      label: 'UPI ID',
                      hint: 'name@bank',
                      keyboardType: TextInputType.emailAddress,
                      initialValue: d.bankField('upi'),
                      error: show('upi'),
                      onChanged: (v) => _bank('upi', v.trim()),
                    ),
                  ],
                ),
                FormCard(
                  title: 'Invoices',
                  icon: LucideIcons.fileText,
                  children: [
                    note('Each entity numbers its own invoices'),
                    AppInput(
                      label: 'Invoice Prefix',
                      required: true,
                      hint: 'e.g. APS/',
                      maxLength: 10,
                      inputFormatters: [_upper],
                      initialValue: d.invoicePrefix,
                      error: show('prefix'),
                      onChanged: (v) => _set({'invoicePrefix': v}),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: Tone.wash,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text.rich(
                        TextSpan(
                          children: [
                            const TextSpan(text: 'Invoice numbers look like '),
                            TextSpan(
                              text:
                                  '${d.invoicePrefix.trim().isEmpty ? '—' : d.invoicePrefix.trim()}0001',
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                color: Tone.body,
                              ),
                            ),
                          ],
                        ),
                        style: AppText.xs.copyWith(color: Tone.muted),
                      ),
                    ),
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
                  ? 'Add ${_listOf(missing)} to save'
                  : err.isNotEmpty
                  ? 'Fix the highlighted fields'
                  : 'Ready to save',
              style: AppText.xs.copyWith(
                color: err.isEmpty ? Tone.positive : Tone.muted,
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
                    label: widget.isNew ? 'Add Entity' : 'Save Entity',
                    icon: LucideIcons.check,
                    expand: true,
                    onPressed: () => _submit(err),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submit(Map<String, String> err) async {
    setState(() => _tried = true);
    if (err.isNotEmpty) return;
    final d = _e;
    final gstin = d.gst ? d.gstin : '';
    final saved = {
      ..._d,
      'legalName': d.legalName.trim(),
      'displayName': d.displayName.trim(),
      'usedFor': d.usedFor.trim(),
      'gstin': gstin,
      // A GSTIN carries the PAN (characters 3 to 12).
      'pan': d.gst && gstinRe.hasMatch(gstin) ? gstin.substring(2, 12) : d.pan,
      'invoicePrefix': d.invoicePrefix.trim(),
    };
    final failed = await ref.read(businessStore.notifier).saveEntity(saved);
    if (!mounted) return;
    if (failed != null) return toast(context, failed);
    final name = Entity(saved).name;
    toast(
      context,
      widget.isNew
          ? '$name added · Checkout now has a ledger for it'
          : '$name saved',
    );
    Navigator.of(context).pop();
  }
}

/// "a, b and c".
String _listOf(List<String> xs) => xs.length < 2
    ? xs.join()
    : '${xs.sublist(0, xs.length - 1).join(', ')} and ${xs.last}';
