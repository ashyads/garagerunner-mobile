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
import 'procurement_data.dart';

/// Add Supplier, or Edit Supplier for [editing] (the dashboard's
/// `SupplierDrawer`): Contact Information, Legal & GST (GSTIN appears, and
/// is required, once the supplier is GST registered) and Payment Details,
/// then Cancel / Save Supplier. Resolves to the saved supplier.
Future<Supplier?> openSupplierForm(BuildContext context, {Supplier? editing}) =>
    Navigator.of(context).push<Supplier>(
      MaterialPageRoute(builder: (_) => SupplierFormScreen(editing: editing)),
    );

final _gstinRe = RegExp(r'^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z][1-9A-Z]Z[0-9A-Z]$');
final _emailRe = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');
final _ifscRe = RegExp(r'^[A-Z]{4}0[A-Z0-9]{6}$');

/// Capitals at the start of each word, as typed on the web.
String _title(String v) => v.replaceAllMapped(
  RegExp(r'(^|\s)(\S)'),
  (m) => '${m[1]}${m[2]!.toUpperCase()}',
);
String _digits(String v) => v.replaceAll(RegExp(r'\D'), '');
String _code(String v) => v.toUpperCase().replaceAll(RegExp(r'\s'), '');
String? _or(String v) => v.trim().isEmpty ? null : v.trim();

class SupplierFormScreen extends ConsumerStatefulWidget {
  const SupplierFormScreen({super.key, this.editing});

  final Supplier? editing;

  @override
  ConsumerState<SupplierFormScreen> createState() => _SupplierFormState();
}

class _SupplierFormState extends ConsumerState<SupplierFormScreen> {
  String _name = '';
  String _contact = '';
  String _phone = '';
  String _email = '';

  /// Null until picked.
  bool? _registered;
  String _gstin = '';
  String _state = '';
  String _legalName = '';
  String _address = '';
  String _city = '';
  String _pin = '';
  String? _terms;
  String _creditLimit = '';
  String _bank = '';
  String _account = '';
  String _ifsc = '';
  bool _submitted = false;

  @override
  void initState() {
    super.initState();
    final s = widget.editing;
    if (s == null) return;
    _name = s.name;
    _contact = s.contact ?? '';
    _phone = s.phone ?? '';
    _email = s.email ?? '';
    _registered = s.gstRegistered;
    _gstin = s.gstin ?? '';
    _state = s.state ?? '';
    _legalName = s.legalName ?? '';
    _address = s.address ?? '';
    _city = s.city ?? '';
    _pin = s.pin ?? '';
    _terms = s.terms;
    final c = s.creditLimit;
    _creditLimit = c == null || c == 0
        ? ''
        : (c == c.roundToDouble() ? '${c.round()}' : '$c');
    _bank = s.bank ?? '';
    _account = s.account ?? '';
    _ifsc = s.ifsc ?? '';
  }

  /// Every problem, in form order (the web's `errors`).
  Map<String, String> get _errors {
    final reg = _registered == true;
    final gstin = _code(_gstin);
    final ifsc = _code(_ifsc);
    final phone = _digits(_phone);
    final pin = _digits(_pin);
    return {
      if (_name.trim().length < 2) 'name': 'Supplier name is required',
      if (phone.isNotEmpty && phone.length != 10)
        'phone': 'Enter a 10-digit mobile number',
      if (_email.trim().isNotEmpty && !_emailRe.hasMatch(_email.trim()))
        'email': 'Invalid email address',
      if (reg && gstin.isEmpty)
        'gstin': 'GSTIN is required for Registered suppliers'
      else if (reg && !_gstinRe.hasMatch(gstin))
        'gstin': 'Enter a valid 15-character GSTIN',
      if (pin.isNotEmpty && pin.length != 6) 'pin': 'Enter a 6-digit PIN code',
      if (ifsc.isNotEmpty && !_ifscRe.hasMatch(ifsc))
        'ifsc': 'Enter a valid IFSC code',
    };
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.editing;
    final errors = _errors;
    String? err(String k) => _submitted ? errors[k] : null;
    final missing = [
      if (_name.trim().isEmpty) 'supplier name',
      if (_registered == true && _gstin.trim().isEmpty) 'GSTIN',
    ];
    final ready = missing.isEmpty && errors.isEmpty;
    const gap = SizedBox(height: 14);

    return PinnedBarLayout(
      background: Tone.canvas,
      body: Column(
        children: [
          PageHeader(
            showBack: true,
            title: editing == null ? 'New Supplier' : 'Edit Supplier',
            subtitle: editing == null
                ? 'Add a new supplier'
                : 'Edit supplier details',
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
                  title: 'Contact Information',
                  icon: LucideIcons.contact,
                  children: [
                    AppInput(
                      label: 'Supplier Name',
                      required: true,
                      hint: 'Enter supplier name',
                      initialValue: _name,
                      error: err('name'),
                      onChanged: (v) => setState(() => _name = v),
                    ),
                    gap,
                    AppInput(
                      label: 'Contact Person',
                      hint: 'Enter contact person name',
                      initialValue: _contact,
                      onChanged: (v) => setState(() => _contact = v),
                    ),
                    gap,
                    AppInput(
                      label: 'Mobile',
                      hint: '_ _ _ _ _  _ _ _ _ _',
                      prefixText: '+91 ',
                      keyboardType: TextInputType.phone,
                      maxLength: 10,
                      initialValue: _phone,
                      error: err('phone'),
                      onChanged: (v) => setState(() => _phone = v),
                    ),
                    gap,
                    AppInput(
                      label: 'Email ID',
                      hint: 'Enter email address',
                      keyboardType: TextInputType.emailAddress,
                      initialValue: _email,
                      error: err('email'),
                      onChanged: (v) => setState(() => _email = v),
                    ),
                  ],
                ),
                FormCard(
                  title: 'Legal & GST',
                  icon: LucideIcons.receiptText,
                  children: [
                    AppDropdown<bool>(
                      label: 'GST Status',
                      icon: LucideIcons.receiptText,
                      hint: 'Select GST status',
                      value: _registered,
                      options: const [
                        DropOption(true, 'Registered'),
                        DropOption(false, 'Unregistered'),
                      ],
                      onChanged: (v) => setState(() => _registered = v),
                    ),
                    if (_registered == true) ...[
                      gap,
                      AppInput(
                        label: 'GSTIN',
                        required: true,
                        hint: 'Enter GSTIN number',
                        maxLength: 15,
                        initialValue: _gstin,
                        error: err('gstin'),
                        onChanged: (v) => setState(() => _gstin = v),
                      ),
                    ],
                    gap,
                    AppInput(
                      label: 'Registered State',
                      hint: 'Enter registered state',
                      initialValue: _state,
                      onChanged: (v) => _state = v,
                    ),
                    gap,
                    AppInput(
                      label: 'Legal Company Name',
                      hint: 'Enter registered legal name',
                      initialValue: _legalName,
                      onChanged: (v) => _legalName = v,
                    ),
                    gap,
                    AppInput(
                      label: 'Supplier Address',
                      hint: 'Enter building, street, etc.',
                      initialValue: _address,
                      onChanged: (v) => _address = v,
                    ),
                    gap,
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: AppInput(
                            label: 'City',
                            hint: 'Enter city',
                            initialValue: _city,
                            onChanged: (v) => _city = v,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: AppInput(
                            label: 'PIN Code',
                            hint: 'Enter PIN code',
                            keyboardType: TextInputType.number,
                            maxLength: 6,
                            initialValue: _pin,
                            error: err('pin'),
                            onChanged: (v) => setState(() => _pin = v),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                FormCard(
                  title: 'Payment Details',
                  icon: LucideIcons.landmark,
                  children: [
                    AppDropdown<String>(
                      label: 'Payment Terms',
                      icon: LucideIcons.fileClock,
                      hint: 'Select payment terms',
                      value: _terms,
                      options: [for (final t in paymentTerms) DropOption(t, t)],
                      onChanged: (v) => setState(() => _terms = v),
                    ),
                    gap,
                    AppInput(
                      label: 'Credit Limit',
                      hint: 'Enter credit limit amount',
                      prefixText: '₹ ',
                      numeric: true,
                      initialValue: _creditLimit,
                      onChanged: (v) => _creditLimit = v,
                    ),
                    gap,
                    AppInput(
                      label: 'Bank Name',
                      hint: 'Enter bank name',
                      initialValue: _bank,
                      onChanged: (v) => _bank = v,
                    ),
                    gap,
                    AppInput(
                      label: 'Account Number',
                      hint: 'Enter account number',
                      keyboardType: TextInputType.number,
                      maxLength: 18,
                      initialValue: _account,
                      onChanged: (v) => _account = v,
                    ),
                    gap,
                    AppInput(
                      label: 'IFSC Code',
                      hint: 'Enter IFSC code',
                      maxLength: 11,
                      initialValue: _ifsc,
                      error: err('ifsc'),
                      onChanged: (v) => setState(() => _ifsc = v),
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
                  ? 'Add ${missing.join(' and ')} to save'
                  : errors.isNotEmpty
                  ? 'Fix the highlighted fields'
                  : 'Ready to save',
              style: AppText.xs.copyWith(
                color: ready ? Tone.positive : Tone.muted,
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
                    label: 'Save Supplier',
                    icon: LucideIcons.check,
                    expand: true,
                    onPressed: _submit,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _submit() {
    setState(() => _submitted = true);
    final errors = _errors;
    if (errors.isNotEmpty) {
      toast(context, errors.values.first);
      return;
    }
    final reg = _registered == true;
    final credit = double.tryParse(_creditLimit.trim());
    final old = widget.editing;
    final fields = Supplier(
      id: old?.id ?? 0,
      name: _title(_name.trim()),
      contact: _or(_title(_contact)),
      phone: _or(_digits(_phone)),
      email: _or(_email),
      gstRegistered: reg,
      gstin: reg ? _code(_gstin) : null,
      state: _or(_title(_state)),
      legalName: _or(_legalName),
      address: _or(_address),
      city: _or(_title(_city)),
      pin: _or(_digits(_pin)),
      terms: _terms,
      creditLimit: credit == null || credit <= 0 ? null : credit,
      bank: _or(_bank),
      account: _or(_digits(_account)),
      ifsc: _or(_code(_ifsc)),
      notes: old?.notes,
      createdOn: old?.createdOn ?? '',
    );
    final store = ref.read(procurementStore.notifier);
    final Supplier saved;
    if (old != null) {
      store.updateSupplier(fields);
      saved = fields.keeping(old);
      toast(context, 'Supplier updated successfully');
    } else {
      saved = store.addSupplier(fields);
      toast(context, 'Supplier added successfully');
    }
    Navigator.of(context).pop(saved);
  }
}
