import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_dropdown.dart';
import '../../core/widgets/app_input.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/pinned_bar.dart';
import '../../features/clients/clients_widgets.dart';
import '../data/garage_data.dart';
import '../data/garage_models.dart';
import '../data/garage_stores.dart';
import '../data/garage_api.dart';
import '../data/job_board_store.dart';
import '../vehicles/new_vehicle_screen.dart' show openNewVehicle;
import '../widgets/garage_widgets.dart';

// New Job Card and Edit Job Card (the dashboard's `JobCardForm`): pick the
// owner, pick (or add) the vehicle, then the check-in details, what the
// customer reported, the work to do and who does it.

/// Opens New Job Card, or Edit Job Card for [editing] (a card on the Job
/// Cards list) or [boardJob] (a job on Today's board).
Future<void> openJobCardForm(
  BuildContext context, {
  JobCard? editing,
  WorkshopJob? boardJob,
  JobStage boardStage = JobStage.received,
  int? customerId,
  int? vehicleId,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    builder: (_) => JobCardFormScreen(
      editing:
          editing ??
          (boardJob == null ? null : jobCardFromBoard(boardJob, boardStage)),
      boardJob: boardJob,
      customerId: customerId,
      vehicleId: vehicleId,
    ),
  ),
);

/// A board job as a job card, for editing (`EditJobCard`'s `resolve`).
JobCard jobCardFromBoard(WorkshopJob w, JobStage stage) => JobCard(
  id: w.jobNo,
  vehicle: w.vehicle,
  plate: w.plate,
  customer: w.customer,
  service: w.service,
  manager: w.manager ?? 'Unassigned',
  estimatedCost: '-',
  createdAt: '${w.inStage} ago',
  priority: w.urgent ? JobPriority.high : JobPriority.medium,
  status: JobCardStatus.fromStage(stage),
);

const customerConcerns = [
  'Regular Service Due',
  'Brake Noise',
  'AC Not Cooling',
  'Warning Light On',
  'Engine Noise',
  'Pulling to One Side',
  'Battery / Starting Issue',
  'Oil Leak',
  'Clutch / Gear Issue',
  'Accident Repair',
];

/// Words in a job's service line that point at a catalogue service.
final _serviceHints = <(RegExp, String)>[
  (
    RegExp(r'general|full service|periodic|oil change', caseSensitive: false),
    'General service',
  ),
  (RegExp(r'brake', caseSensitive: false), 'Brake service'),
  (RegExp(r'\bac\b', caseSensitive: false), 'AC service'),
  (RegExp(r'alignment|balancing', caseSensitive: false), 'Wheel alignment'),
  (RegExp(r'clutch', caseSensitive: false), 'Clutch overhaul'),
  (RegExp(r'diagnos', caseSensitive: false), 'Diagnostics'),
  (RegExp(r'wash|cleaning', caseSensitive: false), 'Car wash'),
];

String _plateKey(String p) =>
    p.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '').toUpperCase();

class JobCardFormScreen extends ConsumerStatefulWidget {
  const JobCardFormScreen({
    super.key,
    this.editing,
    this.boardJob,
    this.customerId,
    this.vehicleId,
  });

  final JobCard? editing;

  /// Set when [editing] came from Today's board: changes go back there.
  final WorkshopJob? boardJob;

  /// Opens New Job Card with this owner picked.
  final int? customerId;

  /// With [customerId]: this vehicle picked too.
  final int? vehicleId;

  @override
  ConsumerState<JobCardFormScreen> createState() => _JobCardFormState();
}

class _JobCardFormState extends ConsumerState<JobCardFormScreen> {
  int? _ownerId;
  int? _vehicleId;

  String _odometer = '';
  String _channel = 'Walk-in';
  DateTime? _deliveryDate;
  TimeOfDay? _deliveryTime;

  /// Fuel level in %, null until set.
  int? _fuel;

  final _concerns = <String>[];
  String _concernNote = '';
  final _services = <String>[];
  String _manager = '';
  bool _urgent = false;
  JobCardStatus _status = JobCardStatus.received;
  bool _showErrors = false;

  /// What the card started with, to tell whether the work was changed.
  String _seedNote = '';
  List<String> _seedServices = const [];

  final _keys = {
    for (final s in ['Owner', 'Vehicle', 'Customer Concerns']) s: GlobalKey(),
  };

  JobCard? get _editing => widget.editing;

  @override
  void initState() {
    super.initState();
    final job = _editing;
    if (job != null) {
      _seed(job);
    } else if (widget.customerId case final id?) {
      _pickOwner(id);
      _vehicleId = widget.vehicleId ?? _vehicleId;
    }
  }

  /// The card's owner or vehicle when not on file: a one-off option on this
  /// form only (`seedFromJob`'s extras), so the card can be saved as it is.
  Customer? _extraOwner;
  Vehicle? _extraVehicle;

  /// Fill the form from a card on file (`seedFromJob`).
  void _seed(JobCard job) {
    final people = ref.read(customersStore);
    final owner =
        people.customerNamed(job.customer) ??
        (_extraOwner = Customer(id: -1, name: job.customer, phone: ''));
    var vehicle = people
        .vehiclesOf(owner.id)
        .where((v) => _plateKey(v.plate) == _plateKey(job.plate))
        .firstOrNull;
    if (vehicle == null) {
      final parts = job.vehicle.split(' ');
      vehicle = _extraVehicle = Vehicle(
        id: -1,
        customerId: owner.id,
        plate: _plateKey(job.plate),
        make: parts.first,
        model: parts.skip(1).join(' '),
        type: 'Car',
      );
    }
    final services = ref.read(garageDataProvider).services;
    _ownerId = owner.id;
    _vehicleId = vehicle.id;
    _services.addAll([
      for (final (re, name) in _serviceHints)
        if (re.hasMatch(job.service))
          ?services
              .where((s) => s.name.toLowerCase().startsWith(name.toLowerCase()))
              .firstOrNull
              ?.id,
    ]);
    // The card's own wording stays in Details, so nothing is lost when a
    // catalogue service is matched.
    _concernNote = job.service;
    _manager = job.unassigned ? '' : job.manager;
    _urgent = job.priority == JobPriority.high;
    _status = job.status;
    _seedNote = _concernNote;
    _seedServices = [..._services];
  }

  /// With a single vehicle on file there's nothing to choose, so it's
  /// picked for you.
  void _pickOwner(int id) {
    final list = _vehiclesOf(ref.read(customersStore), id);
    _ownerId = id;
    _vehicleId = list.length == 1 ? list.first.id : null;
  }

  List<Customer> _customers(CustomersState people) => [
    ?_extraOwner,
    ...people.customers,
  ];

  List<Vehicle> _vehiclesOf(CustomersState people, int customerId) => [
    ...people.vehiclesOf(customerId),
    if (_extraVehicle?.customerId == customerId) _extraVehicle!,
  ];

  void _toggle(List<String> list, String v) =>
      setState(() => list.contains(v) ? list.remove(v) : list.add(v));

  @override
  Widget build(BuildContext context) {
    final people = ref.watch(customersStore);
    final data = ref.watch(garageDataProvider);
    final services = data.services;
    final owner = _customers(people).where((c) => c.id == _ownerId).firstOrNull;
    final vehicles = owner == null
        ? <Vehicle>[]
        : _vehiclesOf(people, owner.id);
    final vehicle = vehicles.where((v) => v.id == _vehicleId).firstOrNull;
    final picked = [
      for (final id in _services)
        ?services.where((s) => s.id == id).firstOrNull,
    ];
    final estimate = picked.fold<num>(0, (sum, s) => sum + s.rate);
    final hasWork =
        _concerns.isNotEmpty ||
        _concernNote.trim().isNotEmpty ||
        _services.isNotEmpty;
    final odo = int.tryParse(_odometer);
    final odoBelowLast =
        odo != null && vehicle?.odometer != null && odo < vehicle!.odometer!;
    final missing = [
      if (owner == null) 'owner',
      if (vehicle == null) 'vehicle',
      if (!hasWork) 'a concern or service',
    ];
    final editing = _editing;
    final km = NumberFormat.decimalPattern('en_IN');

    return PinnedBarLayout(
      background: Tone.canvas,
      body: Column(
        children: [
          PageHeader(
            showBack: true,
            title: editing == null ? 'New Job Card' : 'Edit ${editing.id}',
            subtitle: editing == null
                ? 'Check a vehicle in for service'
                : '${editing.vehicle} · ${editing.plate} · opened '
                      '${editing.createdAt}',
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
                // ── Owner ──
                FormCard(
                  key: _keys['Owner'],
                  title: 'Owner',
                  icon: LucideIcons.user,
                  children: [
                    _Subtitle('Who brought the vehicle in?'),
                    AppDropdown<int>(
                      label: 'Customer',
                      required: true,
                      icon: LucideIcons.user,
                      hint: 'Select customer',
                      searchable: true,
                      value: _ownerId,
                      options: [
                        for (final c in _customers(people))
                          DropOption(
                            c.id,
                            c.name,
                            subtitle: c.phone.isEmpty ? null : c.phone,
                          ),
                      ],
                      onChanged: (id) => setState(() => _pickOwner(id)),
                    ),
                    const SizedBox(height: 12),
                    if (owner != null)
                      _OwnerStrip(owner: owner, vehicles: vehicles.length)
                    else
                      _DashedButton(
                        icon: LucideIcons.userPlus,
                        label: 'Add New Customer',
                        onTap: _addCustomer,
                      ),
                    if (_showErrors && owner == null)
                      const _FieldError('Pick the owner'),
                  ],
                ),

                // ── Vehicle ──
                FormCard(
                  key: _keys['Vehicle'],
                  title: 'Vehicle',
                  icon: LucideIcons.car,
                  children: [
                    _Subtitle('Which vehicle is being checked in?'),
                    if (owner == null)
                      const _EmptyBox('Pick the owner to see their vehicles')
                    else ...[
                      for (final v in vehicles) ...[
                        _VehicleOption(
                          vehicle: v,
                          selected: v.id == _vehicleId,
                          onTap: () => setState(() => _vehicleId = v.id),
                        ),
                        const SizedBox(height: 8),
                      ],
                      _DashedButton(
                        icon: LucideIcons.plus,
                        label: 'Add New Vehicle',
                        onTap: () => _addVehicle(owner),
                      ),
                    ],
                    if (_showErrors && owner != null && vehicle == null)
                      const _FieldError('Pick the vehicle'),
                  ],
                ),

                // ── Check-in ──
                FormCard(
                  title: 'Check-in',
                  icon: LucideIcons.clipboardCheck,
                  children: [
                    _Subtitle(
                      "How the vehicle came in, and when it's promised back",
                    ),
                    _OdometerField(
                      key: ValueKey(vehicle?.id),
                      hint: vehicle?.odometer != null
                          ? 'Last: ${km.format(vehicle!.odometer)}'
                          : 'Enter reading',
                      error: odoBelowLast
                          ? 'Lower than the last reading '
                                '(${km.format(vehicle.odometer)} km)'
                          : null,
                      onChanged: (v) => setState(() => _odometer = v),
                    ),
                    const SizedBox(height: 14),
                    AppDropdown<String>(
                      label: 'Came In Via',
                      icon: LucideIcons.mapPin,
                      value: _channel,
                      options: [
                        for (final c in data.channels) DropOption(c, c),
                      ],
                      onChanged: (v) => setState(() => _channel = v),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: _PickField(
                            label: 'Promised Delivery',
                            icon: LucideIcons.calendar,
                            value: _deliveryDate == null
                                ? null
                                : DateFormat(
                                    'd MMM yyyy',
                                  ).format(_deliveryDate!),
                            hint: 'Pick date',
                            onTap: _pickDate,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _PickField(
                            label: 'Delivery Time',
                            icon: LucideIcons.clock,
                            value: _deliveryTime?.format(context),
                            hint: 'Pick time',
                            onTap: _pickTime,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    FuelSlider(
                      value: _fuel,
                      onChanged: (v) => setState(() => _fuel = v),
                    ),
                  ],
                ),

                // ── Customer Concerns ──
                FormCard(
                  key: _keys['Customer Concerns'],
                  title: 'Customer Concerns',
                  icon: LucideIcons.messageSquareWarning,
                  children: [
                    _Subtitle(
                      'What did the customer report? Pick any that apply, '
                      'or describe it.',
                    ),
                    _ConcernGrid(
                      selected: _concerns,
                      onTap: (c) => _toggle(_concerns, c),
                    ),
                    const SizedBox(height: 14),
                    AppInput(
                      label: 'Details',
                      maxLines: 3,
                      initialValue: _concernNote,
                      hint:
                          'Eg. Squeaking from the front left wheel when '
                          'braking at low speed',
                      onChanged: (v) => setState(() => _concernNote = v),
                    ),
                    if (_showErrors && !hasWork)
                      const _FieldError(
                        'Add a concern here or pick a service below',
                      ),
                  ],
                ),

                // ── Services ──
                FormCard(
                  title: 'Services',
                  icon: LucideIcons.wrench,
                  children: [
                    _Subtitle(
                      'The work to be done. Parts can be added when billing.',
                    ),
                    // Only the picked services here; the full list is in
                    // a sheet, so the job card stays short.
                    for (final s in picked) ...[
                      _ServiceRow(
                        service: s,
                        selected: true,
                        onTap: () => _toggle(_services, s.id),
                      ),
                      const SizedBox(height: 8),
                    ],
                    if (picked.isNotEmpty) ...[
                      _EstimateBar(count: picked.length, total: estimate),
                      const SizedBox(height: 12),
                    ],
                    _DashedButton(
                      icon: picked.isEmpty
                          ? LucideIcons.plus
                          : LucideIcons.listChecks,
                      label: picked.isEmpty
                          ? 'Add Services'
                          : 'Change Services',
                      onTap: () async {
                        final ids = await _pickServices(
                          context,
                          services,
                          _services,
                        );
                        if (ids == null || !mounted) return;
                        setState(
                          () => _services
                            ..clear()
                            ..addAll(ids),
                        );
                      },
                    ),
                  ],
                ),

                // ── Assignment ──
                FormCard(
                  title: 'Assignment',
                  icon: LucideIcons.userCog,
                  children: [
                    _Subtitle('Which manager handles it and how urgent it is'),
                    if (editing != null) ...[
                      AppDropdown<JobCardStatus>(
                        label: 'Status',
                        icon: LucideIcons.activity,
                        value: _status,
                        options: [
                          for (final s in JobCardStatus.values)
                            DropOption(s, s.formLabel),
                        ],
                        onChanged: (v) => setState(() => _status = v),
                      ),
                      const SizedBox(height: 14),
                    ],
                    AppDropdown<String>(
                      label: 'Manager',
                      icon: LucideIcons.userCheck,
                      hint: 'Assign Later',
                      value: _manager.isEmpty ? null : _manager,
                      options: [
                        for (final m in {
                          ...data.jobManagers,
                          if (_manager.isNotEmpty) _manager,
                        })
                          DropOption(m, m),
                      ],
                      onChanged: (v) => setState(() => _manager = v),
                    ),
                    const SizedBox(height: 14),
                    const AppFieldLabel('Priority'),
                    EvenChoices(
                      options: const [
                        ('Normal', LucideIcons.circleDot),
                        ('Urgent', LucideIcons.flame),
                      ],
                      selected: _urgent ? 'Urgent' : 'Normal',
                      danger: 'Urgent',
                      onTap: (v) => setState(() => _urgent = v == 'Urgent'),
                    ),
                    const SizedBox(height: 14),
                    AppInput(
                      label: 'Notes for the Manager',
                      maxLines: 3,
                      hint: 'Eg. Customer wants the old parts back',
                      // Not stored yet, as on the web.
                      onChanged: (_) {},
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
                if (editing != null) ...[
                  Expanded(
                    child: AppButton.negative(
                      label: 'Cancel',
                      expand: true,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: AppButton.positive(
                    label: editing == null ? 'Create Job Card' : 'Save',
                    icon: editing == null
                        ? LucideIcons.plus
                        : LucideIcons.check,
                    expand: true,
                    onPressed: () => _submit(
                      owner: owner,
                      vehicle: vehicle,
                      picked: picked,
                      estimate: estimate,
                      missing: missing,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _deliveryDate ?? now,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (d != null) setState(() => _deliveryDate = d);
  }

  Future<void> _pickTime() async {
    final t = await showTimePicker(
      context: context,
      initialTime: _deliveryTime ?? const TimeOfDay(hour: 18, minute: 0),
    );
    if (t != null) setState(() => _deliveryTime = t);
  }

  Future<void> _addCustomer() async {
    final c = await openQuickCustomer(context, ref);
    if (c != null) setState(() => _pickOwner(c.id));
  }

  Future<void> _addVehicle(Customer owner) async {
    final v = await openQuickVehicle(context, ref, owner);
    if (v != null) setState(() => _vehicleId = v.id);
  }

  bool _saving = false;

  Future<void> _submit({
    required Customer? owner,
    required Vehicle? vehicle,
    required List<CatalogItem> picked,
    required num estimate,
    required List<String> missing,
  }) async {
    setState(() => _showErrors = true);
    if (owner == null || vehicle == null || missing.isNotEmpty) {
      final key =
          _keys[owner == null
              ? 'Owner'
              : vehicle == null
              ? 'Vehicle'
              : 'Customer Concerns'];
      if (key?.currentContext case final c?) {
        Scrollable.ensureVisible(
          c,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
      return;
    }
    final editing = _editing;
    // Editing without touching the work keeps the card's own description
    // and estimate.
    final workChanged =
        editing == null ||
        _concerns.isNotEmpty ||
        _concernNote.trim() != _seedNote ||
        _services.join() != _seedServices.join();
    final service = editing != null && !workChanged
        ? editing.service
        : picked.isNotEmpty
        ? picked.map((s) => s.short).join(' + ')
        : _concerns.isNotEmpty
        ? _concerns.join(', ')
        : _concernNote.trim();
    final cost = editing != null && !workChanged
        ? editing.estimatedCost
        : estimate > 0
        ? formatInr(estimate)
        : (editing?.estimatedCost ?? '-');
    final priority = _urgent
        ? JobPriority.high
        : editing?.priority == JobPriority.low
        ? JobPriority.low
        : JobPriority.medium;
    final manager = _manager.isEmpty ? 'Unassigned' : _manager;
    final plate = formatPlate(vehicle.plate);
    final messenger = ScaffoldMessenger.of(context);

    // A real session saves on the server, which numbers new cards and names
    // the vehicle, plate and customer itself.
    if (ref.read(garageApiProvider) != null) {
      if (_saving) return;
      final day = _deliveryDate;
      final at = _deliveryTime ?? const TimeOfDay(hour: 18, minute: 0);
      final body = <String, dynamic>{
        if (workChanged) ...{
          'service': service,
          'concerns': _concerns,
          'concern_note': _concernNote.trim().isEmpty
              ? null
              : _concernNote.trim(),
          if (estimate > 0) 'estimated_cost': estimate,
        },
        'priority': priority.name,
        'odometer': ?int.tryParse(_odometer),
        if (day != null)
          'promised_at': DateTime(
            day.year,
            day.month,
            day.day,
            at.hour,
            at.minute,
          ).toUtc().toIso8601String(),
        if (editing != null) 'status': _status.stage.id,
        if (editing == null) 'vehicle_id': '${vehicle.id}',
      };
      setState(() => _saving = true);
      final JobCard? card;
      try {
        card = await ref
            .read(jobCardsStore.notifier)
            .saveOnServer(body, id: editing?.id);
      } on Exception catch (e) {
        if (mounted) messenger.showSnackBar(SnackBar(content: Text('$e')));
        return;
      } finally {
        if (mounted) setState(() => _saving = false);
      }
      if (!mounted || card == null) return;
      Navigator.of(context).pop();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            editing == null
                ? '${card.id} opened for $plate'
                : '${card.id} updated',
          ),
        ),
      );
      return;
    }

    if (editing == null) {
      final card = ref
          .read(jobCardsStore.notifier)
          .create(
            vehicle: vehicle.name,
            plate: plate,
            customer: owner.name,
            service: service,
            manager: manager,
            estimatedCost: cost,
            priority: priority,
          );
      Navigator.of(context).pop();
      messenger.showSnackBar(
        SnackBar(content: Text('${card.id} opened for $plate')),
      );
      return;
    }

    final updated = editing.copyWith(
      vehicle: vehicle.name,
      plate: plate,
      customer: owner.name,
      service: service,
      manager: manager,
      estimatedCost: cost,
      priority: priority,
      status: _status,
    );
    if (widget.boardJob case final w?) {
      ref
          .read(jobBoardStore.notifier)
          .save(
            w.copyWith(
              service: service,
              manager: _manager.isEmpty ? null : _manager,
              clearManager: _manager.isEmpty,
              urgent: _urgent,
            ),
            _status.stage,
          );
    } else {
      ref.read(jobCardsStore.notifier).update(updated);
    }
    Navigator.of(context).pop();
    messenger.showSnackBar(SnackBar(content: Text('${editing.id} updated')));
  }
}

String _listOf(List<String> items) => switch (items.length) {
  0 => '',
  1 => items.first,
  2 => '${items[0]} and ${items[1]}',
  _ => '${items.sublist(0, items.length - 1).join(', ')} and ${items.last}',
};

/// Quick-add a customer without leaving the page (`NewCustomerDrawer`).
Future<Customer?> openQuickCustomer(BuildContext context, WidgetRef ref) {
  var name = '';
  var phone = '';
  var showErrors = false;
  StateSetter? refresh;
  return showFormSheet<Customer>(
    context,
    title: 'New Customer',
    subtitle: "They'll be set as the owner on this job card",
    icon: LucideIcons.userPlus,
    tall: false,
    primary: 'Save Customer',
    onSubmit: () async {
      final digits = phone.replaceAll(RegExp(r'\D'), '');
      if (name.trim().isEmpty || digits.length != 10) {
        refresh?.call(() => showErrors = true);
        return;
      }
      final Customer c;
      try {
        c = await ref
            .read(customersStore.notifier)
            .addCustomer(
              name: name.trim(),
              phone: '+91 ${digits.substring(0, 5)} ${digits.substring(5)}',
            );
      } on Exception catch (e) {
        if (context.mounted) toast(context, '$e');
        return;
      }
      if (!context.mounted) return;
      Navigator.of(context).pop(c);
      toast(context, '${c.name} added');
    },
    body: (sheet) => StatefulBuilder(
      builder: (_, set) {
        refresh = set;
        final digits = phone.replaceAll(RegExp(r'\D'), '');
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppInput(
                label: 'Contact Number',
                required: true,
                prefixText: '+91 ',
                hint: '10-digit mobile number',
                keyboardType: TextInputType.phone,
                maxLength: 10,
                error: showErrors && digits.length != 10
                    ? 'Enter a 10-digit number'
                    : null,
                onChanged: (v) => set(() => phone = v),
              ),
              const SizedBox(height: 14),
              AppInput(
                label: 'Customer Name',
                required: true,
                hint: 'Eg. Rajesh Kumar',
                error: showErrors && name.trim().isEmpty
                    ? 'Enter the name'
                    : null,
                onChanged: (v) => set(() => name = v),
              ),
            ],
          ),
        );
      },
    ),
  );
}

/// New Vehicle for [owner] (checkout, a customer, a job card): the New
/// Vehicle page with them filled in as the owner. Resolves to the saved
/// vehicle.
Future<Vehicle?> openQuickVehicle(
  BuildContext context,
  WidgetRef ref,
  Customer owner,
) => openNewVehicle(context, ownerId: owner.id);

/// A vehicle typed into [openVehicleSheet], not yet saved anywhere.
///
/// [details] holds the vehicle's other details (variant, fuel,
/// transmission, year, colour, odometer, vin, engineNo, insurer,
/// insuranceExpiry, pucExpiry), keyed as the vehicle record keeps them;
/// blank ones are empty. [coOwner] is name, phone, email and relation, or
/// null when there is none.
typedef VehicleDraft = ({
  String type,
  String plate,
  String make,
  String model,
  Map<String, String> details,
  Map<String, String>? coOwner,
});

/// Edit Vehicle (`EditVehicle`): the New Vehicle sheet filled in from [v],
/// with the vehicle's other details below; saves it back.
Future<Vehicle?> openEditVehicle(
  BuildContext context,
  WidgetRef ref,
  Vehicle v,
) async {
  final owner = ref.read(customersStore).customer(v.customerId);
  final d = await openVehicleSheet(
    context,
    ref,
    ownerName: owner?.name ?? '',
    editing: v,
  );
  if (d == null) return null;
  final Vehicle saved;
  try {
    saved = await ref
        .read(customersStore.notifier)
        .updateVehicle(
          v.id,
          plate: d.plate,
          make: d.make,
          model: d.model,
          type: d.type,
          details: d.details,
          coOwner: d.coOwner,
        );
  } on Exception catch (e) {
    if (context.mounted) toast(context, '$e');
    return null;
  }
  if (context.mounted) toast(context, '${formatPlate(saved.plate)} updated');
  return saved;
}

/// The body type to show for [v]: one whose model list has its model,
/// else the closest match for the stored type (`bodyOf`).
String? _bodyOf(GarageData data, Vehicle v) {
  if (bodyTypes.contains(v.type)) return v.type;
  for (final b in bodyTypes) {
    if (data.modelsFor(b, v.make).contains(v.model)) return b;
  }
  return switch (v.type) {
    'Car' => 'Sedan',
    'SUV' => 'SUV',
    'Bike' => 'Bike',
    'Scooter' => 'Scooter',
    _ => null,
  };
}

const _fuels = ['Petrol', 'Diesel', 'CNG', 'Electric'];
const _transmissions = ['Manual', 'Automatic'];
const _relations = [
  'Spouse',
  'Parent',
  'Child',
  'Sibling',
  'Driver',
  'Business partner',
  'Other',
];

/// What's typed into the vehicle fields (New / Edit Vehicle sheet and the
/// New Vehicle page), as one mutable draft. [from] fills it in from a
/// vehicle being edited.
class VehicleFormData {
  VehicleFormData._(this.editing);

  factory VehicleFormData.from(GarageData data, Vehicle? e) {
    final f = VehicleFormData._(e);
    if (e == null) return f;
    f.type = _bodyOf(data, e);
    f.make = e.make.isEmpty ? null : e.make;
    if (f.type != null && f.make != null) {
      data.modelsFor(f.type!, f.make!).contains(e.model)
          ? f.model = e.model
          : (f.model = 'Other', f.typedModel = e.model);
    }
    f.plate = e.plate;
    f.details.addAll({
      'variant': e.variant,
      'fuel': e.fuel,
      'transmission': e.transmission,
      'year': e.year,
      'colour': e.colour,
      'odometer': e.odometer == null ? '' : '${e.odometer}',
      'vin': e.vin,
      'engineNo': e.engineNo,
      'insurer': e.insurer,
      'insuranceExpiry': e.insuranceExpiry,
      'pucExpiry': e.pucExpiry,
    });
    // The co-owner, as the web's Co-Owner section; null until added.
    final oldCo = e.raw['coOwner'];
    if (oldCo is Map) {
      f.coOwner = {
        for (final k in const ['name', 'phone', 'email', 'relation'])
          k: '${oldCo[k] ?? ''}',
      };
    }
    return f;
  }

  final Vehicle? editing;
  String? type;
  String? make;
  String? model;
  String typedModel = '';
  String plate = '';
  final details = <String, String>{};
  Map<String, String>? coOwner;
  bool showErrors = false;

  String modelName() =>
      model == 'Other' || model == null ? typedModel.trim() : model!;

  bool get plateOk => _plateKey(plate).length >= 6;

  bool valid() =>
      type != null && plateOk && make != null && modelName().isNotEmpty;

  /// What's still needed, for the "Add … to continue" line.
  List<String> get missing => [
    if (type == null) 'vehicle type',
    if (!plateOk)
      plate.trim().isEmpty ? 'registration' : 'a valid registration',
    if (make == null) 'make',
    if (make != null && modelName().isEmpty) 'model',
  ];

  VehicleDraft draft() => (
    type: type!,
    plate: _plateKey(plate),
    make: make!,
    model: modelName(),
    details: {for (final x in details.entries) x.key: x.value.trim()},
    coOwner: coOwner == null || coOwner!['name']!.trim().isEmpty
        ? null
        : {for (final x in coOwner!.entries) x.key: x.value.trim()},
  );
}

/// A titled group of vehicle fields: the sheet shows a subtitle, the page
/// a card (the web's FormCard).
typedef VehicleFieldGroup =
    Widget Function(
      String title,
      IconData icon,
      String subtitle,
      List<Widget> children,
    );

/// The vehicle's fields, as the web's New Vehicle: Vehicle (type,
/// registration, make and model), Vehicle Information, Documents &
/// Renewals and Co-Owner, each wrapped by [group]. [set] rebuilds the host.
List<Widget> vehicleFieldGroups(
  BuildContext context,
  GarageData data,
  VehicleFormData f,
  StateSetter set,
  VehicleFieldGroup group,
) {
  Future<void> pickExpiry(String key) async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _parseDay(f.details[key]) ?? now,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 10),
    );
    if (d != null) {
      set(() => f.details[key] = DateFormat('d MMM yyyy').format(d));
    }
  }

  final e = f.editing;
  final details = f.details;
  final makes = f.type == null ? <String>[] : data.makesFor(f.type!);
  final models = f.type == null || f.make == null
      ? <String>[]
      : data.modelsFor(f.type!, f.make!);
  final co = f.coOwner;
  return [
    group('Vehicle', LucideIcons.car, 'Type, registration, make and model', [
      const AppFieldLabel('Vehicle Type', required: true),
      _TypeGrid(
        selected: f.type,
        onTap: (t) => set(() {
          if (f.type == t) return;
          f.type = t;
          f.make = null;
          f.model = null;
        }),
      ),
      if (f.showErrors && f.type == null)
        const _FieldError('Pick the vehicle type'),
      const SizedBox(height: 16),
      AppInput(
        label: 'Registration Number',
        required: true,
        initialValue: e == null ? null : formatPlate(e.plate),
        hint: 'Eg. MH12AB1234',
        maxLength: 13,
        error: f.showErrors && !f.plateOk
            ? 'Enter the registration number'
            : null,
        onChanged: (v) => set(() => f.plate = v),
      ),
      const SizedBox(height: 14),
      AppDropdown<String>(
        label: 'Make',
        required: true,
        icon: LucideIcons.factory,
        hint: f.type == null ? 'Pick the type first' : 'Select make',
        value: f.make,
        options: [
          for (final m in [
            ...makes,
            if (f.make != null && !makes.contains(f.make)) f.make!,
          ])
            DropOption(m, m),
        ],
        emptyText: 'Pick the type first',
        onChanged: (v) => set(() {
          f.make = v;
          f.model = null;
        }),
      ),
      if (f.showErrors && f.make == null) const _FieldError('Pick the make'),
      if (models.isNotEmpty) ...[
        const SizedBox(height: 14),
        AppDropdown<String>(
          label: 'Model',
          required: true,
          icon: LucideIcons.car,
          hint: 'Select model',
          value: f.model,
          options: [
            for (final m in [...models, 'Other']) DropOption(m, m),
          ],
          onChanged: (v) => set(() => f.model = v),
        ),
      ],
      if (f.make != null && (models.isEmpty || f.model == 'Other')) ...[
        const SizedBox(height: 14),
        AppInput(
          label: 'Model Name',
          required: true,
          initialValue: f.typedModel.isEmpty ? null : f.typedModel,
          hint: 'Eg. Swift',
          onChanged: (v) => set(() => f.typedModel = v),
        ),
      ],
      if (f.showErrors && f.make != null && f.modelName().isEmpty)
        const _FieldError('Add the model'),
    ]),
    // The rest, as the web's New Vehicle: optional, for the records.
    group(
      'Vehicle Information',
      LucideIcons.clipboardList,
      'Optional, for the records',
      [
        AppInput(
          label: 'Variant',
          hint: 'Eg. ZX CVT',
          initialValue: details['variant'],
          onChanged: (v) => details['variant'] = v,
        ),
        const SizedBox(height: 14),
        const AppFieldLabel('Fuel'),
        EvenChoices(
          options: [for (final x in _fuels) (x, null)],
          selected: details['fuel'] ?? '',
          onTap: (x) =>
              set(() => details['fuel'] = details['fuel'] == x ? '' : x),
        ),
        const SizedBox(height: 14),
        const AppFieldLabel('Transmission'),
        EvenChoices(
          options: [for (final t in _transmissions) (t, null)],
          selected: details['transmission'] ?? '',
          onTap: (t) => set(
            () =>
                details['transmission'] = details['transmission'] == t ? '' : t,
          ),
        ),
        const SizedBox(height: 14),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: AppDropdown<String>(
                label: 'Year',
                icon: LucideIcons.calendar,
                hint: 'Select year',
                value: (details['year'] ?? '').isEmpty ? null : details['year'],
                options: [
                  for (var y = DateTime.now().year; y >= 1990; y--)
                    DropOption('$y', '$y'),
                ],
                onChanged: (v) => set(() => details['year'] = v),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AppInput(
                label: 'Odometer (km)',
                hint: 'Reading',
                keyboardType: TextInputType.number,
                initialValue: details['odometer'],
                onChanged: (v) =>
                    details['odometer'] = v.replaceAll(RegExp(r'\D'), ''),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        AppInput(
          label: 'Colour',
          hint: 'Eg. Pearl White',
          initialValue: details['colour'],
          onChanged: (v) => details['colour'] = v,
        ),
      ],
    ),
    group(
      'Documents & Renewals',
      LucideIcons.fileText,
      'Chassis, engine, insurance and PUC',
      [
        AppInput(
          label: 'Chassis / VIN',
          hint: '17-character VIN',
          initialValue: details['vin'],
          onChanged: (v) => details['vin'] = v.toUpperCase(),
        ),
        const SizedBox(height: 14),
        AppInput(
          label: 'Engine Number',
          hint: 'Enter engine number',
          initialValue: details['engineNo'],
          onChanged: (v) => details['engineNo'] = v.toUpperCase(),
        ),
        const SizedBox(height: 14),
        AppInput(
          label: 'Insurer',
          hint: 'Eg. ICICI Lombard',
          initialValue: details['insurer'],
          onChanged: (v) => details['insurer'] = v,
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: _PickField(
                label: 'Insurance Expiry',
                icon: LucideIcons.shieldCheck,
                value: (details['insuranceExpiry'] ?? '').isEmpty
                    ? null
                    : details['insuranceExpiry'],
                hint: 'Pick date',
                onTap: () => pickExpiry('insuranceExpiry'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _PickField(
                label: 'PUC Expiry',
                icon: LucideIcons.leaf,
                value: (details['pucExpiry'] ?? '').isEmpty
                    ? null
                    : details['pucExpiry'],
                hint: 'Pick date',
                onTap: () => pickExpiry('pucExpiry'),
              ),
            ),
          ],
        ),
      ],
    ),
    group(
      'Co-Owner',
      LucideIcons.users,
      'Someone else who may drop off or collect the vehicle',
      [
        if (co == null)
          _DashedButton(
            icon: LucideIcons.plus,
            label: 'Add Co-Owner',
            onTap: () => set(
              () => f.coOwner = {
                'name': '',
                'phone': '',
                'email': '',
                'relation': '',
              },
            ),
          )
        else ...[
          AppInput(
            label: 'Co-Owner Name',
            hint: 'Enter name',
            initialValue: co['name'],
            onChanged: (v) => co['name'] = v,
          ),
          const SizedBox(height: 14),
          AppInput(
            label: 'Contact Number',
            hint: '98765 43210',
            prefixText: '+91 ',
            keyboardType: TextInputType.phone,
            maxLength: 10,
            initialValue: co['phone'],
            onChanged: (v) => co['phone'] = v.replaceAll(RegExp(r'\D'), ''),
          ),
          const SizedBox(height: 14),
          AppInput(
            label: 'Email ID',
            hint: 'Enter email ID',
            keyboardType: TextInputType.emailAddress,
            initialValue: co['email'],
            onChanged: (v) => co['email'] = v,
          ),
          const SizedBox(height: 14),
          AppDropdown<String>(
            label: 'Relation',
            icon: LucideIcons.users,
            hint: 'Select relation',
            value: (co['relation'] ?? '').isEmpty ? null : co['relation'],
            options: [for (final r in _relations) DropOption(r, r)],
            onChanged: (v) => set(() => co['relation'] = v),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => set(() => f.coOwner = null),
              icon: const Icon(LucideIcons.x, size: 16),
              label: const Text('Remove Co-Owner'),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.red600,
                padding: const EdgeInsets.symmetric(horizontal: 4),
              ),
            ),
          ),
        ],
      ],
    ),
  ];
}

/// New / Edit Vehicle (`NewVehicleDrawer` / `EditVehicle`) as a page, as
/// New Customer: type, registration, make and model, then the vehicle's
/// information, documents and an optional co-owner, as cards, with Cancel |
/// Save pinned below. Resolves to what was typed, or null on Cancel / back.
Future<VehicleDraft?> openVehicleSheet(
  BuildContext context,
  WidgetRef ref, {
  required String ownerName,
  Vehicle? editing,
}) => Navigator.of(context).push<VehicleDraft>(
  MaterialPageRoute(
    builder: (_) => VehicleFormScreen(ownerName: ownerName, editing: editing),
  ),
);

class VehicleFormScreen extends ConsumerStatefulWidget {
  const VehicleFormScreen({super.key, required this.ownerName, this.editing});

  final String ownerName;
  final Vehicle? editing;

  @override
  ConsumerState<VehicleFormScreen> createState() => _VehicleFormState();
}

class _VehicleFormState extends ConsumerState<VehicleFormScreen> {
  late final VehicleFormData _f = VehicleFormData.from(
    ref.read(garageDataProvider),
    widget.editing,
  );

  void _save() {
    if (!_f.valid()) {
      setState(() => _f.showErrors = true);
      return;
    }
    Navigator.of(context).pop(_f.draft());
  }

  @override
  Widget build(BuildContext context) {
    final e = widget.editing;
    final owner = widget.ownerName;
    final missing = _f.missing;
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
            title: e == null ? 'New Vehicle' : 'Edit Vehicle',
            subtitle: e == null
                ? (owner.isEmpty
                      ? 'Registration, make and model'
                      : 'For $owner')
                : [
                    formatPlate(e.plate),
                    if (owner.isNotEmpty) owner,
                  ].join(' · '),
          ),
          Expanded(
            // The body's own context knows the pinned bar's height.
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
                children: vehicleFieldGroups(
                  context,
                  ref.read(garageDataProvider),
                  _f,
                  setState,
                  card,
                ),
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
                    label: e == null ? 'Save Vehicle' : 'Save Changes',
                    icon: e == null ? LucideIcons.plus : LucideIcons.check,
                    expand: true,
                    onPressed: _save,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

const _typeIcons = {
  'Hatchback': LucideIcons.car,
  'Sedan': LucideIcons.car,
  'SUV': LucideIcons.carFront,
  'MUV': LucideIcons.busFront,
  'Pickup': LucideIcons.truck,
  'Van': LucideIcons.van,
  'Bike': LucideIcons.motorbike,
  'Scooter': LucideIcons.scooter,
};

/// Vehicle type as an even 4-across grid of icon tiles (the job card's
/// concern-tile style), so every row lines up edge to edge.
class _TypeGrid extends StatelessWidget {
  const _TypeGrid({required this.selected, required this.onTap});

  final String? selected;
  final ValueChanged<String> onTap;

  static const _perRow = 4;

  @override
  Widget build(BuildContext context) {
    final rows = [
      for (var i = 0; i < bodyTypes.length; i += _perRow)
        bodyTypes.sublist(i, (i + _perRow).clamp(0, bodyTypes.length)),
    ];
    return Column(
      children: [
        for (final (r, row) in rows.indexed) ...[
          if (r > 0) const SizedBox(height: 8),
          Row(
            children: [
              for (var i = 0; i < _perRow; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: i < row.length
                      ? _TypeTile(row[i], row[i] == selected, onTap)
                      : const SizedBox(),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

class _TypeTile extends StatelessWidget {
  const _TypeTile(this.label, this.on, this.onTap);

  final String label;
  final bool on;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    final fg = on ? Tone.accent : Tone.body;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      height: 66,
      decoration: pickDecoration(on),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => onTap(label),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(_typeIcons[label] ?? LucideIcons.car, size: 20, color: fg),
              const SizedBox(height: 6),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: AppText.xs.copyWith(
                      fontSize: 12,
                      fontWeight: on ? FontWeight.w700 : FontWeight.w500,
                      color: fg,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Subtitle extends StatelessWidget {
  const _Subtitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: Text(text, style: AppText.sm.copyWith(color: Tone.muted)),
  );
}

class _FieldError extends StatelessWidget {
  const _FieldError(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8, left: 4),
    child: Text(text, style: AppText.xs.copyWith(color: AppColors.red500)),
  );
}

class _EmptyBox extends StatelessWidget {
  const _EmptyBox(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 22),
    decoration: BoxDecoration(
      color: Tone.wash,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: Tone.hairline),
    ),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: AppText.sm.copyWith(color: Tone.muted),
    ),
  );
}

/// Dashed-look add button ("Add New Customer", "Add New Vehicle").
class _DashedButton extends StatelessWidget {
  const _DashedButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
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
            Icon(icon, size: 16, color: AppColors.primary),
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

class _OwnerStrip extends StatelessWidget {
  const _OwnerStrip({required this.owner, required this.vehicles});

  final Customer owner;
  final int vehicles;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: Tone.wash,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: Tone.hairline),
    ),
    child: Row(
      children: [
        InitialsAvatar(name: owner.name, size: 40, fontSize: 14),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                owner.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.sm.copyWith(
                  fontWeight: FontWeight.w600,
                  color: Tone.ink,
                ),
              ),
              Text(
                [
                  if (owner.phone.isNotEmpty) owner.phone,
                  '$vehicles vehicle${vehicles == 1 ? '' : 's'} on file',
                ].join(' · '),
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

class _VehicleOption extends StatelessWidget {
  const _VehicleOption({
    required this.vehicle,
    required this.selected,
    required this.onTap,
  });

  final Vehicle vehicle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => OptionTile(
    label: vehicle.name,
    subtitle: formatPlate(vehicle.plate),
    icon: vehicle.twoWheeler ? LucideIcons.bike : LucideIcons.car,
    selected: selected,
    onTap: onTap,
  );
}

class _OdometerField extends StatelessWidget {
  const _OdometerField({
    super.key,
    required this.hint,
    required this.error,
    required this.onChanged,
  });

  final String hint;
  final String? error;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const AppFieldLabel('Odometer'),
      TextFormField(
        onChanged: onChanged,
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(7),
        ],
        style: AppText.sm.copyWith(color: AppColors.textDark),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: AppText.sm.copyWith(color: AppColors.gray500),
          errorText: error,
          suffixText: 'km',
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 11,
          ),
        ),
      ),
    ],
  );
}

/// A field that opens a date or time picker, styled like [AppDropdown].
class _PickField extends StatelessWidget {
  const _PickField({
    required this.label,
    required this.icon,
    required this.value,
    required this.hint,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final String? value;
  final String hint;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      AppFieldLabel(label),
      Material(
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
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Icon(
                    icon,
                    size: 15,
                    color: value == null ? Tone.muted : Tone.navy,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      value ?? hint,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.sm.copyWith(
                        color: value == null ? AppColors.gray500 : Tone.ink,
                        fontWeight: value == null
                            ? FontWeight.w400
                            : FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ],
  );
}

/// A glyph for each customer concern.
IconData _concernIcon(String c) => switch (c) {
  'Regular Service Due' => LucideIcons.calendarClock,
  'Brake Noise' => LucideIcons.disc,
  'AC Not Cooling' => LucideIcons.snowflake,
  'Warning Light On' => LucideIcons.triangleAlert,
  'Engine Noise' => LucideIcons.volume2,
  'Pulling to One Side' => LucideIcons.moveHorizontal,
  'Battery / Starting Issue' => LucideIcons.batteryLow,
  'Oil Leak' => LucideIcons.droplet,
  'Clutch / Gear Issue' => LucideIcons.cog,
  'Accident Repair' => LucideIcons.carFront,
  _ => LucideIcons.circleHelp,
};

/// Customer concerns as an even two-column grid of equal tiles.
class _ConcernGrid extends StatelessWidget {
  const _ConcernGrid({required this.selected, required this.onTap});

  final List<String> selected;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) {
    final rows = <List<String>>[
      for (var i = 0; i < customerConcerns.length; i += 2)
        customerConcerns.sublist(i, (i + 2).clamp(0, customerConcerns.length)),
    ];
    return Column(
      children: [
        for (final (r, row) in rows.indexed) ...[
          if (r > 0) const SizedBox(height: 8),
          Row(
            children: [
              for (final (i, c) in row.indexed) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(child: _ConcernTile(c, selected.contains(c), onTap)),
              ],
              if (row.length == 1) ...[
                const SizedBox(width: 8),
                const Expanded(child: SizedBox()),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

class _ConcernTile extends StatelessWidget {
  const _ConcernTile(this.label, this.on, this.onTap);

  final String label;
  final bool on;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: const Duration(milliseconds: 160),
    height: 58,
    decoration: pickDecoration(on),
    child: Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => onTap(label),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: on ? Colors.white : Tone.wash,
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(
                  _concernIcon(label),
                  size: 15,
                  color: on ? Tone.accent : Tone.muted,
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.xs.copyWith(
                    fontSize: 12.5,
                    height: 1.25,
                    fontWeight: on ? FontWeight.w600 : FontWeight.w500,
                    color: on ? Tone.ink : Tone.body,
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

/// Every catalogue service, ticked to pick (the rows the job card used to
/// list), with the estimate and Add Service pinned below. Returns the
/// picked ids, or null when closed.
Future<List<String>?> _pickServices(
  BuildContext context,
  List<CatalogItem> services,
  List<String> current,
) {
  final picked = ValueNotifier<List<String>>([...current]);
  final query = ValueNotifier('');
  void toggle(String id) => picked.value = picked.value.contains(id)
      ? [
          for (final x in picked.value)
            if (x != id) x,
        ]
      : [...picked.value, id];
  return showFormSheet<List<String>>(
    context,
    title: 'Services',
    subtitle: 'Tick the work to be done',
    icon: LucideIcons.wrench,
    // A workshop can list a hundred services or more.
    pinned: AppSearchField(
      hint: 'Search services or category...',
      onChanged: (v) => query.value = v.trim().toLowerCase(),
    ),
    body: (_) => ListenableBuilder(
      listenable: Listenable.merge([picked, query]),
      builder: (_, _) {
        final ids = picked.value;
        final q = query.value;
        final shown = [
          for (final s in services)
            if (q.isEmpty ||
                s.name.toLowerCase().contains(q) ||
                s.category.toLowerCase().contains(q))
              s,
        ];
        if (shown.isEmpty) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 32),
            child: EmptyNote(
              icon: LucideIcons.searchX,
              text: 'No services match your search',
            ),
          );
        }
        return Column(
          children: [
            for (final s in shown) ...[
              _ServiceRow(
                service: s,
                selected: ids.contains(s.id),
                onTap: () => toggle(s.id),
              ),
              const SizedBox(height: 8),
            ],
          ],
        );
      },
    ),
    footer: (sheet) => ValueListenableBuilder(
      valueListenable: picked,
      builder: (_, ids, _) {
        final total = services
            .where((s) => ids.contains(s.id))
            .fold<num>(0, (sum, s) => sum + s.rate);
        return Row(
          children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    formatInr(total),
                    style: AppText.lg.copyWith(
                      fontWeight: FontWeight.w800,
                      color: Tone.navy,
                      fontFeatures: tabular,
                    ),
                  ),
                  Text(
                    ids.isEmpty
                        ? 'No services picked'
                        : '${ids.length} service${ids.length > 1 ? 's' : ''}'
                              ' · before parts and GST',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.xs.copyWith(color: Tone.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            AppButton.positive(
              label: 'Add Service',
              icon: LucideIcons.check,
              // Off until a service is ticked; the sheet can still close.
              onPressed: ids.isEmpty
                  ? null
                  : () => Navigator.of(sheet).pop(picked.value),
            ),
          ],
        );
      },
    ),
  );
}

/// One catalogue service as a full-width row: glyph, name and time,
/// the rate, and a check.
class _ServiceRow extends StatelessWidget {
  const _ServiceRow({
    required this.service,
    required this.selected,
    required this.onTap,
  });

  final CatalogItem service;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final sub = [
      service.category,
      service.duration,
    ].where((v) => v.isNotEmpty).join(' · ');
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      decoration: pickDecoration(selected),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 10, 12, 10),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: selected ? Colors.white : Tone.wash,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    LucideIcons.wrench,
                    size: 16,
                    color: selected ? Tone.accent : Tone.muted,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        service.short,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.sm.copyWith(
                          fontWeight: FontWeight.w600,
                          color: selected ? Tone.ink : Tone.body,
                        ),
                      ),
                      if (sub.isNotEmpty)
                        Text(
                          sub,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.xs.copyWith(color: Tone.muted),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  formatInr(service.rate),
                  style: AppText.sm.copyWith(
                    fontWeight: FontWeight.w700,
                    color: Tone.ink,
                    fontFeatures: tabular,
                  ),
                ),
                const SizedBox(width: 10),
                Icon(
                  selected ? LucideIcons.circleCheck : LucideIcons.circle,
                  size: 20,
                  color: selected ? Tone.accent : Tone.faint,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "Estimate for 2 services · before parts and GST   ₹2,300".
class _EstimateBar extends StatelessWidget {
  const _EstimateBar({required this.count, required this.total});

  final int count;
  final num total;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 4),
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
    decoration: BoxDecoration(
      color: Tone.selectedWash,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                count == 0
                    ? 'No services picked'
                    : 'Estimate for $count service${count > 1 ? 's' : ''}',
                style: AppText.sm.copyWith(
                  fontWeight: FontWeight.w700,
                  color: Tone.navySoft,
                ),
              ),
              Text(
                'Before parts and GST',
                style: AppText.xs.copyWith(color: Tone.muted),
              ),
            ],
          ),
        ),
        Text(
          formatInr(total),
          style: AppText.lg.copyWith(
            fontWeight: FontWeight.w800,
            color: Tone.navy,
            fontFeatures: tabular,
          ),
        ),
      ],
    ),
  );
}

/// "14 Mar 2027" (as vehicle records keep dates) as a date.
DateTime? _parseDay(String? s) {
  if (s == null || s.trim().isEmpty) return null;
  try {
    return DateFormat('d MMM yyyy').parseLoose(s.trim());
  } on FormatException {
    return null;
  }
}

/// The dashed "Add …" button (the web's DashedButton), for other forms.
Widget dashedAddButton({
  required IconData icon,
  required String label,
  required VoidCallback onTap,
}) => _DashedButton(icon: icon, label: label, onTap: onTap);
