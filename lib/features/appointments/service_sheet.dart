import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_tone.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_dropdown.dart';
import '../../core/widgets/app_input.dart';
import '../../core/widgets/pinned_bar.dart';
import 'appointments_api.dart';
import 'new_appointment_store.dart';
import '../../core/names.dart';

const _durations = [5, 15, 30, 60];
const _pauses = [0, 5, 15, 30];
const _qtyWords = [
  'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine', //
  'ten', 'eleven', 'twelve', 'thirteen', 'fourteen', 'fifteen', 'sixteen',
  'seventeen', 'eighteen', 'nineteen', 'twenty',
];

/// The service being filled in (`SelectServices.tsx` state).
class ServiceDraft {
  const ServiceDraft({
    this.petId,
    this.service,
    this.price = '',
    this.quantity = 1,
    this.duration = '',
    this.customDuration = false,
    this.pause = '',
    this.customPause = false,
    this.memberId,
    this.addressId,
    this.sendConsent = false,
    this.consentIds = const {},
    this.members = const [],
    this.membersLoading = false,
    this.errors = const {},
  });

  final int? petId;
  final ServiceItem? service;

  /// Unit price, as typed.
  final String price;
  final int quantity;

  /// Unit duration in minutes, as typed.
  final String duration;
  final bool customDuration;
  final String pause;
  final bool customPause;
  final int? memberId;
  final int? addressId;
  final bool sendConsent;
  final Set<int> consentIds;

  /// Who can be assigned: `/members?serviceId=` for the chosen service.
  final List<TeamMember> members;
  final bool membersLoading;
  final Map<String, String> errors;

  ServiceDraft copyWith({
    int? petId,
    ServiceItem? service,
    String? price,
    int? quantity,
    String? duration,
    bool? customDuration,
    String? pause,
    bool? customPause,
    int? Function()? memberId,
    int? Function()? addressId,
    bool? sendConsent,
    Set<int>? consentIds,
    List<TeamMember>? members,
    bool? membersLoading,
    Map<String, String>? errors,
  }) => ServiceDraft(
    petId: petId ?? this.petId,
    service: service ?? this.service,
    price: price ?? this.price,
    quantity: quantity ?? this.quantity,
    duration: duration ?? this.duration,
    customDuration: customDuration ?? this.customDuration,
    pause: pause ?? this.pause,
    customPause: customPause ?? this.customPause,
    memberId: memberId == null ? this.memberId : memberId(),
    addressId: addressId == null ? this.addressId : addressId(),
    sendConsent: sendConsent ?? this.sendConsent,
    consentIds: consentIds ?? this.consentIds,
    members: members ?? this.members,
    membersLoading: membersLoading ?? this.membersLoading,
    errors: errors ?? this.errors,
  );
}

class ServiceDraftStore extends Notifier<ServiceDraft> {
  @override
  ServiceDraft build() => const ServiceDraft();

  NewAppointmentStore get _form => ref.read(newAppointmentStore.notifier);

  /// Starts empty (one pet preselected when there is only one), or from
  /// [line] when editing.
  void start({ServiceLine? line}) {
    final form = ref.read(newAppointmentStore);
    if (line == null) {
      final pets = form.pets;
      state = ServiceDraft(
        petId: pets.length == 1 ? pets.first.id : null,
        members: form.members,
      );
      return;
    }
    state = ServiceDraft(
      petId: line.petId,
      service: line.service,
      price: _plain(line.unitPrice),
      quantity: line.quantity,
      duration: '${line.unitDuration}',
      customDuration: !_durations.contains(line.unitDuration),
      pause: '${line.pause}',
      customPause: !_pauses.contains(line.pause),
      memberId: line.memberId,
      addressId: line.addressId,
      sendConsent: line.consentForms.isNotEmpty,
      consentIds: {for (final f in line.consentForms) f.id},
      members: form.members,
    );
    _loadMembers(line.service, keep: line.memberId);
  }

  void setPet(int id) => state = state.copyWith(
    petId: id,
    errors: {...state.errors}..remove('pet'),
  );

  void setService(ServiceItem s) {
    state = state.copyWith(
      service: s,
      quantity: s.isBasic ? 1 : null,
      duration: '${s.duration}',
      customDuration: !_durations.contains(s.duration),
      pause: '${s.pauseDuration}',
      customPause: !_pauses.contains(s.pauseDuration),
      memberId: () => null,
      addressId: () => null,
      price: _plain(s.price),
      errors: {...state.errors}..remove('service'),
    );
    _loadMembers(s);
  }

  Future<void> _loadMembers(ServiceItem s, {int? keep}) async {
    state = state.copyWith(membersLoading: true);
    final members = await _form.fetchMembers(s.id);
    if (!ref.mounted || state.service?.id != s.id) return;
    final assignable = _form.membersFor(s, members);
    final kept = keep != null && assignable.any((m) => m.id == keep);
    // One person can do it: pick them, at their price.
    final auto = kept
        ? keep
        : (assignable.length == 1 ? assignable.first.id : null);
    state = state.copyWith(members: members, membersLoading: false);
    if (!kept) setMember(auto);
  }

  List<TeamMember> get assignable => state.service == null
      ? const []
      : _form.membersFor(state.service!, state.members);

  void setMember(int? id) {
    final s = state.service;
    final member = assignable.where((m) => m.id == id).firstOrNull;
    state = state.copyWith(
      memberId: () => id,
      price: s == null
          ? null
          : _plain(member?.priceFor(s.id, s.price) ?? s.price),
      errors: {...state.errors}..remove('member'),
    );
  }

  void setPrice(String v) => state = state.copyWith(price: v);
  void setQuantity(int q) => state = state.copyWith(quantity: q);

  void setDurationChoice(int? minutes) => minutes == null
      ? state = state.copyWith(customDuration: true)
      : state = state.copyWith(customDuration: false, duration: '$minutes');

  void setDuration(String v) => state = state.copyWith(
    duration: v,
    errors: {...state.errors}..remove('duration'),
  );

  void setPauseChoice(int? minutes) => minutes == null
      ? state = state.copyWith(customPause: true)
      : state = state.copyWith(customPause: false, pause: '$minutes');

  void setPause(String v) => state = state.copyWith(
    pause: v,
    errors: {...state.errors}..remove('pause'),
  );

  void setAddress(int id) => state = state.copyWith(
    addressId: () => id,
    errors: {...state.errors}..remove('address'),
  );

  void setSendConsent(bool v) =>
      state = state.copyWith(sendConsent: v, consentIds: v ? null : const {});

  void toggleConsent(int id) {
    final ids = {...state.consentIds};
    if (!ids.remove(id)) ids.add(id);
    state = state.copyWith(consentIds: ids);
  }

  /// The finished line, or null with [ServiceDraft.errors] filled in.
  ServiceLine? finish({String? key}) {
    final d = state;
    final form = ref.read(newAppointmentStore);
    final errors = <String, String>{};
    final pet = form.pets.where((p) => p.id == d.petId).firstOrNull;
    if (pet == null) errors['pet'] = 'Please select your pet';
    if (d.service == null) errors['service'] = 'Please select a service';
    final member = assignable.where((m) => m.id == d.memberId).firstOrNull;
    if (member == null) errors['member'] = 'Please select a member';
    final duration = int.tryParse(d.duration.trim());
    if (duration == null || duration <= 0 || duration % 5 != 0) {
      errors['duration'] = 'Enter minutes in steps of 5';
    }
    final pause = int.tryParse(d.pause.trim().isEmpty ? '0' : d.pause.trim());
    if (pause == null || pause < 0 || pause > 30 || pause % 5 != 0) {
      errors['pause'] = 'Enter 0–30 minutes in steps of 5';
    }
    if ((d.service?.addressNeeded ?? false) && d.addressId == null) {
      errors['address'] = 'Please select an address';
    }
    if (d.sendConsent && d.consentIds.isEmpty) {
      errors['consent'] = 'Please select at least one consent form.';
    }
    if (errors.isNotEmpty) {
      state = state.copyWith(errors: errors);
      return null;
    }
    return ServiceLine(
      key: key ?? _form.newKey(),
      petId: pet!.id,
      petName: pet.name,
      service: d.service!,
      memberId: member!.id,
      memberName: member.name,
      unitPrice: double.tryParse(d.price.trim()) ?? 0,
      unitDuration: duration!,
      pause: pause!,
      quantity: d.quantity,
      addressId: d.service!.addressNeeded ? d.addressId : null,
      consentForms: [
        for (final f in form.consentForms)
          if (d.sendConsent && d.consentIds.contains(f.id)) f,
      ],
    );
  }

  static String _plain(double v) =>
      v == v.roundToDouble() ? '${v.toInt()}' : v.toStringAsFixed(2);
}

final serviceDraftStore =
    NotifierProvider.autoDispose<ServiceDraftStore, ServiceDraft>(
      ServiceDraftStore.new,
    );

/// Add Services / Edit Service sheet. Resolves when closed.
Future<void> openServiceSheet(
  BuildContext context,
  WidgetRef ref, {
  ServiceLine? editing,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.white,
    barrierColor: Tone.navy.withValues(alpha: 0.45),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _ServiceSheet(editing: editing),
  );
}

class _ServiceSheet extends ConsumerStatefulWidget {
  const _ServiceSheet({this.editing});
  final ServiceLine? editing;

  @override
  ConsumerState<_ServiceSheet> createState() => _ServiceSheetState();
}

class _ServiceSheetState extends ConsumerState<_ServiceSheet> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(serviceDraftStore.notifier).start(line: widget.editing);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final d = ref.watch(serviceDraftStore);
    final draft = ref.read(serviceDraftStore.notifier);
    final form = ref.watch(newAppointmentStore);
    final service = d.service;
    final assignable = draft.assignable;
    final addresses = form.client?.sortedAddresses ?? const [];

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.9,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        builder: (_, scroll) => Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.gray300,
                borderRadius: BorderRadius.circular(99),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.editing == null ? 'Add Services' : 'Edit Service',
                      style: AppText.lg.copyWith(
                        fontWeight: FontWeight.w700,
                        color: Tone.ink,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(LucideIcons.x, size: 20),
                  ),
                ],
              ),
            ),
            Expanded(
              // The form scrolls behind the pinned Cancel / Add bar.
              child: PinnedBarLayout(
                background: AppColors.white,
                bar: PinnedActionBar(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: AppButton.negative(
                          label: 'Cancel',
                          expand: true,
                          onPressed: () => Navigator.of(context).pop(),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: AppButton.positive(
                          label: widget.editing == null
                              ? 'Add Service'
                              : 'Update Service',
                          icon: widget.editing == null
                              ? LucideIcons.plus
                              : LucideIcons.check,
                          expand: true,
                          onPressed: _save,
                        ),
                      ),
                    ],
                  ),
                ),
                body: Builder(
                  builder: (inner) => ListView(
                    controller: scroll,
                    padding: EdgeInsets.fromLTRB(
                      20,
                      8,
                      20,
                      pinnedBarInset(inner),
                    ),
                    children: [
                      AppDropdown<int>(
                        label: 'Service For',
                        required: true,
                        hint: 'Select pet',
                        icon: LucideIcons.pawPrint,
                        value: d.petId,
                        options: [
                          for (final p in form.pets)
                            DropOption(
                              p.id,
                              p.name,
                              subtitle: [
                                titleName(p.species),
                                titleName(p.breed),
                              ].where((v) => v.isNotEmpty).join(' · '),
                            ),
                        ],
                        onChanged: draft.setPet,
                      ),
                      _Error(d.errors['pet']),
                      const SizedBox(height: 14),
                      AppDropdown<int>(
                        label: 'Service',
                        required: true,
                        hint: 'Start typing...',
                        icon: LucideIcons.stethoscope,
                        searchable: true,
                        value: service?.id,
                        options: [
                          for (final s in form.services)
                            DropOption(
                              s.id,
                              s.name,
                              subtitle:
                                  '₹${_plainPrice(s.price)} · ${s.duration} min',
                            ),
                        ],
                        onChanged: (id) => draft.setService(
                          form.services.firstWhere((s) => s.id == id),
                        ),
                      ),
                      _Error(d.errors['service']),
                      if (service != null) ...[
                        if (service.addressNeeded) ...[
                          const SizedBox(height: 14),
                          AppDropdown<int>(
                            label: 'Select Address',
                            required: true,
                            hint: addresses.isEmpty
                                ? 'No address on file'
                                : 'Select address',
                            icon: LucideIcons.mapPin,
                            value: d.addressId,
                            options: [
                              for (final a in addresses)
                                DropOption(
                                  a.id,
                                  a.full,
                                  subtitle: a.primary ? 'Primary' : null,
                                ),
                            ],
                            onChanged: draft.setAddress,
                          ),
                          _Error(d.errors['address']),
                        ],
                        const SizedBox(height: 14),
                        AppInput(
                          key: ValueKey('price-${service.id}-${d.memberId}'),
                          label: 'Price',
                          initialValue: d.price,
                          prefixText: '₹ ',
                          numeric: true,
                          onChanged: draft.setPrice,
                        ),
                        const SizedBox(height: 14),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: AppDropdown<int>(
                                label: 'Quantity',
                                value: d.quantity,
                                enabled: !service.isBasic,
                                searchable: false,
                                options: [
                                  for (var q = 1; q <= 20; q++)
                                    DropOption(q, '$q (${_qtyWords[q - 1]})'),
                                ],
                                onChanged: draft.setQuantity,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: AppDropdown<int>(
                                label: 'Duration',
                                value: d.customDuration
                                    ? -1
                                    : int.tryParse(d.duration),
                                searchable: false,
                                options: [
                                  for (final m in _durations)
                                    DropOption(m, '$m minutes'),
                                  const DropOption(-1, 'Custom'),
                                ],
                                onChanged: (v) =>
                                    draft.setDurationChoice(v < 0 ? null : v),
                              ),
                            ),
                          ],
                        ),
                        if (d.customDuration) ...[
                          const SizedBox(height: 14),
                          AppInput(
                            key: const ValueKey('custom-duration'),
                            label: 'Custom Duration (minutes)',
                            hint: 'Enter duration (multiple of 5)',
                            initialValue: d.duration,
                            keyboardType: TextInputType.number,
                            error: d.errors['duration'],
                            onChanged: draft.setDuration,
                          ),
                        ] else
                          _Error(d.errors['duration']),
                        const SizedBox(height: 14),
                        AppDropdown<int>(
                          label: 'Pause/Buffer Time',
                          value: d.customPause ? -1 : int.tryParse(d.pause),
                          searchable: false,
                          options: [
                            for (final m in _pauses)
                              DropOption(m, m == 0 ? 'None' : '$m minutes'),
                            const DropOption(-1, 'Custom'),
                          ],
                          onChanged: (v) =>
                              draft.setPauseChoice(v < 0 ? null : v),
                        ),
                        if (d.customPause) ...[
                          const SizedBox(height: 14),
                          AppInput(
                            key: const ValueKey('custom-pause'),
                            label: 'Custom Pause (minutes)',
                            hint: 'Enter pause (0-30, multiple of 5)',
                            initialValue: d.pause,
                            keyboardType: TextInputType.number,
                            error: d.errors['pause'],
                            onChanged: draft.setPause,
                          ),
                        ] else
                          _Error(d.errors['pause']),
                        const SizedBox(height: 14),
                        AppDropdown<int>(
                          label: 'Assigned To',
                          required: true,
                          hint: d.membersLoading
                              ? 'Loading team...'
                              : 'Select team member',
                          icon: LucideIcons.userCheck,
                          value: d.memberId,
                          emptyText: d.membersLoading
                              ? 'Loading team...'
                              : 'No team member for this service',
                          options: [
                            for (final m in assignable)
                              DropOption(m.id, m.name),
                          ],
                          onChanged: draft.setMember,
                        ),
                        _Error(d.errors['member']),
                        if (form.consentForms.isNotEmpty) ...[
                          const SizedBox(height: 14),
                          _CheckRow(
                            label: 'Send consent form to Client',
                            value: d.sendConsent,
                            onChanged: draft.setSendConsent,
                          ),
                          if (d.sendConsent)
                            Container(
                              margin: const EdgeInsets.only(top: 6),
                              decoration: BoxDecoration(
                                color: AppColors.gray50,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: AppColors.gray200),
                              ),
                              child: Column(
                                children: [
                                  for (final f in form.consentForms)
                                    _CheckRow(
                                      label: f.name,
                                      value: d.consentIds.contains(f.id),
                                      onChanged: (_) =>
                                          draft.toggleConsent(f.id),
                                    ),
                                ],
                              ),
                            ),
                          _Error(d.errors['consent']),
                        ],
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _save() {
    final line = ref
        .read(serviceDraftStore.notifier)
        .finish(key: widget.editing?.key);
    if (line == null) return;
    final err = ref
        .read(newAppointmentStore.notifier)
        .saveLine(line, replaceKey: widget.editing?.key);
    if (err != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(err)));
      return;
    }
    Navigator.of(context).pop();
  }

  static String _plainPrice(double v) =>
      v == v.roundToDouble() ? '${v.toInt()}' : v.toStringAsFixed(2);
}

class _Error extends StatelessWidget {
  const _Error(this.text);
  final String? text;

  @override
  Widget build(BuildContext context) => text == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            text!,
            style: AppText.xs.copyWith(color: AppColors.red500),
          ),
        );
}

class _CheckRow extends StatelessWidget {
  const _CheckRow({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () => onChanged(!value),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Row(
        children: [
          Checkbox(
            value: value,
            activeColor: AppColors.action,
            onChanged: (v) => onChanged(v ?? false),
          ),
          Expanded(
            child: Text(
              label,
              style: AppText.sm.copyWith(color: AppColors.gray700),
            ),
          ),
        ],
      ),
    ),
  );
}
