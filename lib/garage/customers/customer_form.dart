import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_dropdown.dart';
import '../../core/widgets/app_input.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/pinned_bar.dart';
import '../../core/widgets/swipe_button.dart';
import '../../features/clients/clients_widgets.dart';
import '../data/garage_data.dart';
import '../data/garage_models.dart';
import '../data/garage_stores.dart';
import '../job_cards/job_card_form.dart' show JobCardFormScreen, VehicleDraft;
import '../vehicles/new_vehicle_screen.dart' show openNewVehicleDraft;
import '../widgets/garage_widgets.dart';

/// New Customer, or Edit Customer for [editing] (the dashboard's
/// `AddCustomer` / `EditCustomer`): Basic Information, Customer Address and,
/// when new, the vehicles they bring in. Resolves to the saved customer
/// (null after Create & Start Job Card, which opens the job card instead).
/// [offerJobCard]: show Create & Start Job Card (new customers only; off
/// where the caller needs the customer back, as in checkout).
Future<Customer?> openCustomerForm(
  BuildContext context, {
  Customer? editing,
  bool offerJobCard = true,
}) => Navigator.of(context).push<Customer>(
  MaterialPageRoute(
    builder: (_) =>
        CustomerFormScreen(editing: editing, offerJobCard: offerJobCard),
  ),
);

class CustomerFormScreen extends ConsumerStatefulWidget {
  const CustomerFormScreen({super.key, this.editing, this.offerJobCard = true});

  final Customer? editing;
  final bool offerJobCard;

  @override
  ConsumerState<CustomerFormScreen> createState() => _CustomerFormState();
}

class _CustomerFormState extends ConsumerState<CustomerFormScreen> {
  late String _phone;
  late String _name;
  late String _gender;
  late String _secondary;
  late String _email;
  String? _group;

  String _line1 = '';
  String _line2 = '';
  String _pin = '';
  String _city = '';
  String? _state;

  final _vehicles = <VehicleDraft>[];
  bool _showErrors = false;

  static String _digits(String s) {
    final d = s.replaceAll(RegExp(r'\D'), '');
    return d.length > 10 ? d.substring(d.length - 10) : d;
  }

  @override
  void initState() {
    super.initState();
    final c = widget.editing;
    _phone = _digits(c?.phone ?? '');
    _name = c?.name ?? '';
    _gender = c?.gender ?? '';
    _secondary = _digits(c?.secondaryPhone ?? '');
    _email = c?.email ?? '';
    _group = (c?.groups.isNotEmpty ?? false) ? c!.groups.first : null;
    final a =
        c?.addresses.where((a) => a.primary).firstOrNull ??
        c?.addresses.firstOrNull;
    _line1 = a?.line ?? '';
  }

  bool get _emailOk =>
      _email.trim().isEmpty ||
      RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(_email.trim());

  List<String> get _missing => [
    if (_phone.length != 10) 'mobile number',
    if (_name.trim().isEmpty) 'name',
    if (_gender.isEmpty) 'gender',
  ];

  String _fmt(String d) =>
      d.length == 10 ? '+91 ${d.substring(0, 5)} ${d.substring(5)}' : d;

  @override
  Widget build(BuildContext context) {
    final editing = widget.editing;
    final missing = _missing;
    final err = _showErrors;

    return PinnedBarLayout(
      background: Tone.canvas,
      body: Column(
        children: [
          PageHeader(
            showBack: true,
            title: editing == null ? 'New Customer' : 'Edit Customer',
            subtitle: editing == null
                ? 'Contact details, address and their vehicles'
                : editing.name,
          ),
          Expanded(
            // The body's own context knows the pinned bar's height (it grows
            // with Create & Start Job Card), so the last card clears it.
            child: Builder(
              builder: (context) => ListView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: EdgeInsets.fromLTRB(
                  16,
                  16,
                  16,
                  pinnedBarInset(context, 32),
                ),
                children: [
                  FormCard(
                    title: 'Basic Information',
                    icon: LucideIcons.user,
                    children: [
                      AppInput(
                        label: 'Contact Number',
                        required: true,
                        prefixText: '+91 ',
                        hint: '10-digit mobile number',
                        keyboardType: TextInputType.phone,
                        maxLength: 10,
                        initialValue: _phone,
                        error: err && _phone.length != 10
                            ? 'Enter a 10-digit number'
                            : null,
                        onChanged: (v) => setState(() => _phone = _digits(v)),
                      ),
                      const SizedBox(height: 14),
                      AppInput(
                        label: 'Customer Name',
                        required: true,
                        hint: 'Enter full name',
                        initialValue: _name,
                        error: err && _name.trim().isEmpty
                            ? 'Name is required'
                            : null,
                        onChanged: (v) => setState(() => _name = v),
                      ),
                      const SizedBox(height: 14),
                      const AppFieldLabel('Gender', required: true),
                      EvenChoices(
                        options: const [
                          ('Male', null),
                          ('Female', null),
                          ('Other', null),
                        ],
                        selected: _gender,
                        onTap: (g) => setState(() => _gender = g),
                      ),
                      if (err && _gender.isEmpty) const _FieldError('Pick one'),
                      // Appears once a number is typed, as on the web.
                      if (_phone.isNotEmpty) ...[
                        const SizedBox(height: 14),
                        AppInput(
                          label: 'Secondary Contact',
                          prefixText: '+91 ',
                          hint: 'Optional',
                          keyboardType: TextInputType.phone,
                          maxLength: 10,
                          initialValue: _secondary,
                          onChanged: (v) => _secondary = _digits(v),
                        ),
                      ],
                      const SizedBox(height: 14),
                      AppInput(
                        label: 'Customer Email ID',
                        hint: 'Enter email ID',
                        keyboardType: TextInputType.emailAddress,
                        initialValue: _email,
                        error: err && !_emailOk ? 'Enter a valid email' : null,
                        onChanged: (v) => setState(() => _email = v),
                      ),
                      const SizedBox(height: 14),
                      AppDropdown<String>(
                        label: 'Customer Group',
                        icon: LucideIcons.folder,
                        hint: 'Select group',
                        value: _group,
                        options: [
                          for (final g in customerGroups) DropOption(g, g),
                        ],
                        onChanged: (v) => setState(() => _group = v),
                      ),
                    ],
                  ),
                  FormCard(
                    title: 'Customer Address',
                    icon: LucideIcons.mapPin,
                    children: [
                      AppInput(
                        label: 'Address Line 1',
                        hint: 'House / shop no., street, area',
                        initialValue: _line1,
                        onChanged: (v) => _line1 = v,
                      ),
                      const SizedBox(height: 14),
                      AppInput(
                        label: 'Address Line 2',
                        hint: 'Landmark, sector (optional)',
                        onChanged: (v) => _line2 = v,
                      ),
                      const SizedBox(height: 14),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: AppInput(
                              label: 'PIN Code',
                              hint: '6 digits',
                              keyboardType: TextInputType.number,
                              maxLength: 6,
                              error: err && _pin.isNotEmpty && _pin.length != 6
                                  ? 'Enter 6 digits'
                                  : null,
                              onChanged: (v) => setState(
                                () => _pin = v.replaceAll(RegExp(r'\D'), ''),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: AppInput(
                              label: 'City',
                              hint: 'Enter city',
                              onChanged: (v) => _city = v,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      AppDropdown<String>(
                        label: 'State',
                        icon: LucideIcons.map,
                        hint: 'Select state',
                        value: _state,
                        options: [
                          for (final s in indianStates) DropOption(s, s),
                        ],
                        onChanged: (v) => setState(() => _state = v),
                      ),
                      const SizedBox(height: 14),
                      const AppInput(
                        label: 'Country',
                        initialValue: 'India',
                        enabled: false,
                      ),
                    ],
                  ),
                  if (editing == null)
                    FormCard(
                      title: 'Vehicles',
                      icon: LucideIcons.car,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: Text(
                            'Optional. Add the cars, bikes or scooters this '
                            'customer brings in.',
                            style: AppText.sm.copyWith(color: Tone.muted),
                          ),
                        ),
                        for (final (i, v) in _vehicles.indexed) ...[
                          _DraftRow(
                            vehicle: v,
                            onRemove: () =>
                                setState(() => _vehicles.removeAt(i)),
                          ),
                          const SizedBox(height: 8),
                        ],
                        _AddButton(
                          label: 'Add New Vehicle',
                          onTap: () async {
                            final v = await openNewVehicleDraft(
                              context,
                              ownerName: _name.trim(),
                            );
                            if (v != null) setState(() => _vehicles.add(v));
                          },
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
      bar: PinnedActionBar(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              missing.isEmpty
                  ? 'Ready to save'
                  : 'Add ${_listOf(missing)} to continue',
              style: AppText.xs.copyWith(
                color: missing.isEmpty ? Tone.positive : Tone.muted,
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
                    label: editing == null ? 'Create Customer' : 'Save',
                    icon: editing == null
                        ? LucideIcons.plus
                        : LucideIcons.check,
                    expand: true,
                    onPressed: _submit,
                  ),
                ),
              ],
            ),
            // A second way to create: straight on to a job card for them
            // (the web's Create & Start Job Card), full width below.
            if (editing == null && widget.offerJobCard) ...[
              const SizedBox(height: 10),
              // A swipe, not a tap: it saves and moves on in one go.
              SwipeButton(
                label: 'Swipe to Create & Start Job Card',
                icon: LucideIcons.wrench,
                onSwiped: () => _submit(startJob: true),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _submit({bool startJob = false}) async {
    if (_saving) return;
    setState(() => _showErrors = true);
    if (_missing.isNotEmpty ||
        !_emailOk ||
        (_pin.isNotEmpty && _pin.length != 6)) {
      return;
    }
    final store = ref.read(customersStore.notifier);
    final line = [
      _line1.trim(),
      _line2.trim(),
      _city.trim(),
      ?_state,
      _pin,
    ].where((v) => v.isNotEmpty).join(', ');
    final addresses = line.isEmpty
        ? <CustomerAddress>[]
        : [CustomerAddress(id: 1, line: line, primary: true)];
    final messenger = ScaffoldMessenger.of(context);
    final editing = widget.editing;

    if (editing != null) {
      final updated = editing.copyWith(
        name: _name.trim(),
        phone: _fmt(_phone),
        gender: _gender,
        secondaryPhone: _secondary.isEmpty ? '' : _fmt(_secondary),
        email: _email.trim(),
        groups: [?_group],
        addresses: line.isEmpty
            ? editing.addresses
            : [
                CustomerAddress(id: 1, line: line, primary: true),
                ...editing.addresses.where((a) => !a.primary),
              ],
      );
      if (!await _save(() => store.updateCustomer(updated))) return;
      if (!mounted) return;
      Navigator.of(context).pop(updated);
      messenger.showSnackBar(
        SnackBar(content: Text('${updated.name} updated')),
      );
      return;
    }

    late Customer c;
    final ok = await _save(() async {
      c = await store.addCustomer(
        name: _name.trim(),
        phone: _fmt(_phone),
        gender: _gender,
        secondaryPhone: _secondary.isEmpty ? '' : _fmt(_secondary),
        email: _email.trim(),
        groups: [?_group],
        addresses: addresses,
      );
      for (final v in _vehicles) {
        await store.addVehicle(
          customerId: c.id,
          plate: v.plate,
          make: v.make,
          model: v.model,
          type: v.type,
          details: v.details,
          coOwner: v.coOwner,
        );
      }
    });
    if (!ok || !mounted) return;
    if (startJob) {
      // The job card takes this form's place (the caller gets no customer,
      // so it doesn't open the profile on top).
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => JobCardFormScreen(customerId: c.id),
        ),
      );
      messenger.showSnackBar(
        SnackBar(content: Text('${c.name} added. Starting a job card…')),
      );
      return;
    }
    Navigator.of(context).pop(c);
    messenger.showSnackBar(SnackBar(content: Text('${c.name} added')));
  }

  bool _saving = false;

  /// Runs a save (on the server, in a real session); says what went wrong
  /// and returns false when it fails.
  Future<bool> _save(Future<void> Function() run) async {
    setState(() => _saving = true);
    try {
      await run();
      return true;
    } on Exception catch (e) {
      if (mounted) toast(context, '$e');
      return false;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

String _listOf(List<String> items) => switch (items.length) {
  0 => '',
  1 => items.first,
  _ => '${items.sublist(0, items.length - 1).join(', ')} and ${items.last}',
};

class _FieldError extends StatelessWidget {
  const _FieldError(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8, left: 4),
    child: Text(text, style: AppText.xs.copyWith(color: AppColors.red500)),
  );
}

/// A vehicle added on this form, before it is saved.
class _DraftRow extends StatelessWidget {
  const _DraftRow({required this.vehicle, required this.onRemove});

  final VehicleDraft vehicle;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
    decoration: BoxDecoration(
      color: Tone.wash,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: Tone.hairline),
    ),
    child: Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            vehicle.type == 'Bike' || vehicle.type == 'Scooter'
                ? LucideIcons.bike
                : LucideIcons.car,
            size: 16,
            color: Tone.navy,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${vehicle.make} ${vehicle.model}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.sm.copyWith(
                  fontWeight: FontWeight.w600,
                  color: Tone.ink,
                ),
              ),
              Text(
                '${formatPlate(vehicle.plate)} · ${vehicle.type}',
                style: AppText.xs.copyWith(color: Tone.muted),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Remove',
          onPressed: onRemove,
          icon: const Icon(LucideIcons.trash2, size: 16, color: Tone.negative),
        ),
      ],
    ),
  );
}

class _AddButton extends StatelessWidget {
  const _AddButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.primary.withValues(alpha: 0.04),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: BorderSide(color: AppColors.primary.withValues(alpha: 0.35)),
    ),
    child: InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: SizedBox(
        height: 52,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(LucideIcons.plus, size: 16, color: AppColors.primary),
            const SizedBox(width: 8),
            Text(
              label,
              style: AppText.sm.copyWith(
                fontWeight: FontWeight.w600,
                color: AppColors.primary,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
