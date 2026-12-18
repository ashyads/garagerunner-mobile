import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_dropdown.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/pinned_bar.dart';
import '../../features/clients/clients_widgets.dart';
import '../customers/customer_form.dart';
import '../data/garage_data.dart';
import '../data/garage_models.dart';
import '../data/garage_stores.dart';
import '../job_cards/job_card_form.dart'
    show VehicleDraft, VehicleFormData, dashedAddButton, vehicleFieldGroups;

/// New Vehicle as a page, as the web's phone view (`AddVehicle`): the
/// owner, then the vehicle's cards, with Cancel | Create Vehicle pinned
/// below. Every New Vehicle opens it. From the Vehicles list the owner is
/// picked here (or added); given [ownerId] (checkout, a customer, a job
/// card), it's filled in and fixed. Resolves to the saved vehicle.
Future<Vehicle?> openNewVehicle(BuildContext context, {int? ownerId}) =>
    Navigator.of(context)
        .push<Object>(
          MaterialPageRoute(builder: (_) => NewVehicleScreen(ownerId: ownerId)),
        )
        .then((v) => v as Vehicle?);

/// The same page for a customer still being typed into New Customer (not
/// saved yet): their name is shown as the owner, and the vehicle comes back
/// unsaved, to be saved with them.
Future<VehicleDraft?> openNewVehicleDraft(
  BuildContext context, {
  required String ownerName,
}) => Navigator.of(context)
    .push<Object>(
      MaterialPageRoute(
        builder: (_) => NewVehicleScreen(draftOwnerName: ownerName),
      ),
    )
    .then((v) => v as VehicleDraft?);

class NewVehicleScreen extends ConsumerStatefulWidget {
  const NewVehicleScreen({super.key, this.ownerId, this.draftOwnerName});

  final int? ownerId;

  /// Set for a customer not saved yet: no picker, and Create returns the
  /// draft without saving it.
  final String? draftOwnerName;

  @override
  ConsumerState<NewVehicleScreen> createState() => _NewVehicleState();
}

class _NewVehicleState extends ConsumerState<NewVehicleScreen> {
  late int? _ownerId = widget.ownerId;
  late final VehicleFormData _f = VehicleFormData.from(
    ref.read(garageDataProvider),
    null,
  );

  @override
  Widget build(BuildContext context) {
    final people = ref.watch(customersStore);
    final owner = _ownerId == null ? null : people.customer(_ownerId!);
    final draftFor = widget.draftOwnerName;
    // Opened for someone: the owner is set, not picked
    final fixed = widget.ownerId != null || draftFor != null;
    final missing = [
      if (owner == null && draftFor == null) 'owner',
      ..._f.missing,
    ];
    final data = ref.read(garageDataProvider);

    Widget card(
      String title,
      IconData icon,
      String subtitle,
      List<Widget> children,
    ) => FormCard(
      title: title,
      icon: icon,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Text(subtitle, style: AppText.sm.copyWith(color: Tone.muted)),
        ),
        ...children,
      ],
    );

    return PinnedBarLayout(
      background: Tone.canvas,
      body: Column(
        children: [
          PageHeader(
            showBack: true,
            title: 'New Vehicle',
            subtitle: switch ((draftFor, owner)) {
              (final String n, _) when n.trim().isNotEmpty => 'For ${n.trim()}',
              (_, final Customer c) when fixed => 'For ${c.name}',
              _ => 'Owner, registration, make and model, and documents',
            },
          ),
          Expanded(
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
                  card(
                    'Owner',
                    LucideIcons.user,
                    'Who does this vehicle belong to?',
                    fixed
                        ? [
                            if (draftFor != null)
                              _OwnerStrip(
                                name: draftFor.trim().isEmpty
                                    ? 'New customer'
                                    : draftFor.trim(),
                                detail: 'New customer · saved with them',
                              )
                            else if (owner != null)
                              _OwnerStrip.of(
                                owner,
                                people.vehiclesOf(owner.id).length,
                              ),
                          ]
                        : [
                            AppDropdown<int>(
                              label: 'Customer',
                              required: true,
                              icon: LucideIcons.user,
                              hint: 'Select customer',
                              sheetTitle: 'Whose vehicle is it?',
                              searchable: true,
                              value: owner?.id,
                              options: [
                                for (final c in people.customers)
                                  DropOption(
                                    c.id,
                                    c.name,
                                    icon: LucideIcons.user,
                                    subtitle: c.phone.isEmpty ? null : c.phone,
                                  ),
                              ],
                              onChanged: (id) => setState(() => _ownerId = id),
                            ),
                            const SizedBox(height: 12),
                            if (owner != null)
                              _OwnerStrip.of(
                                owner,
                                people.vehiclesOf(owner.id).length,
                              )
                            else
                              dashedAddButton(
                                icon: LucideIcons.userPlus,
                                label: 'Add New Customer',
                                onTap: () async {
                                  final c = await openCustomerForm(
                                    context,
                                    offerJobCard: false,
                                  );
                                  if (c != null) {
                                    setState(() => _ownerId = c.id);
                                  }
                                },
                              ),
                            if (_f.showErrors && owner == null)
                              Padding(
                                padding: const EdgeInsets.only(top: 8, left: 4),
                                child: Text(
                                  'Pick the owner',
                                  style: AppText.xs.copyWith(
                                    color: AppColors.red500,
                                  ),
                                ),
                              ),
                          ],
                  ),
                  ...vehicleFieldGroups(context, data, _f, setState, card),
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
                    label: 'Create Vehicle',
                    icon: LucideIcons.plus,
                    expand: true,
                    onPressed: () => _submit(owner, draftFor),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submit(Customer? owner, String? draftFor) async {
    setState(() => _f.showErrors = true);
    if (!_f.valid()) return;
    final d = _f.draft();
    // A customer not saved yet: hand the vehicle back, unsaved
    if (draftFor != null) {
      Navigator.of(context).pop(d);
      return;
    }
    if (owner == null) return;
    final Vehicle v;
    try {
      v = await ref
          .read(customersStore.notifier)
          .addVehicle(
            customerId: owner.id,
            plate: d.plate,
            make: d.make,
            model: d.model,
            type: d.type,
            details: d.details,
            coOwner: d.coOwner,
          );
    } on Exception catch (e) {
      if (mounted) toast(context, '$e');
      return;
    }
    if (!mounted) return;
    toast(context, '${formatPlate(v.plate)} added to ${owner.name}');
    Navigator.of(context).pop(v);
  }
}

String _listOf(List<String> items) => switch (items.length) {
  0 => '',
  1 => items.first,
  _ => '${items.sublist(0, items.length - 1).join(', ')} and ${items.last}',
};

/// The owner, as the web's OwnerStrip: initials, name, and a line under it
/// (phone and how many vehicles they have on file).
class _OwnerStrip extends StatelessWidget {
  const _OwnerStrip({required this.name, required this.detail});

  _OwnerStrip.of(Customer owner, int vehicles)
    : name = owner.name,
      detail = [
        if (owner.phone.isNotEmpty) owner.phone,
        '$vehicles vehicle${vehicles == 1 ? '' : 's'} on file',
      ].join(' · ');

  final String name;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final initials = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => w[0].toUpperCase())
        .join();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Tone.wash,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Tone.hairline),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: Color(0xFFE0E7FF),
              shape: BoxShape.circle,
            ),
            child: Text(
              initials,
              style: AppText.sm.copyWith(
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.sm.copyWith(
                    fontWeight: FontWeight.w600,
                    color: Tone.ink,
                  ),
                ),
                Text(
                  detail,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.xs.copyWith(color: Tone.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
