import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_dropdown.dart';
import '../../core/widgets/app_input.dart';
import '../../core/widgets/common.dart' show AppSearchField;
import '../settings/settings_widgets.dart' show Segmented;
import 'client_detail_screen.dart';
import 'client_money_sheets.dart' show RetryNote;
import 'clients_store.dart';
import 'clients_widgets.dart';
import 'pet_actions.dart';
import 'pet_transfer.dart';

/// Server-backed Transfer Ownership and Merge Pet sheets
/// (`TransferOwnershipDrawer`, `CustomerPetMergeDrawer`). Each runs as one
/// sheet whose content steps along in place.

const _gap = SizedBox(height: 16);

String _shown(String field, String v) {
  if (v.trim().isEmpty) return '—';
  if (field == 'dob') {
    final d = DateTime.tryParse(v);
    if (d != null) return DateFormat('dd MMM yyyy').format(d);
  }
  return v;
}

bool _differs(String a, String b) =>
    a.trim().toLowerCase() != b.trim().toLowerCase();

// ── Transfer Ownership ──────────────────────────────────────────────────

void openTransferRemote(
  BuildContext context,
  WidgetRef ref,
  int clientId,
  Pet pet,
) {
  final key = (clientId, pet.id);
  final formId = 'transfer-new-${pet.id}';
  ref.read(transferStore(key).notifier).open();
  ref.read(draftStore(formId).notifier).reset({
    'name': '',
    'phone': '',
    'email': '',
    'gender': '',
    '_busy': false,
  });
  final nav = Navigator.of(context);
  final clients = ref.read(clientsStore.notifier);
  showFormSheet<void>(
    context,
    title: 'Transfer Ownership',
    subtitle: pet.name,
    icon: LucideIcons.arrowRightLeft,
    canvas: true,
    body: (_) => _TransferBody(clientKey: key, pet: pet, formId: formId),
    footer: (sheet) => Consumer(
      builder: (context, ref, _) {
        final s = ref.watch(transferStore(key));
        final store = ref.read(transferStore(key).notifier);
        final busy = ref.watch(draftStore(formId))['_busy'] == true;
        Widget pair(
          String left,
          VoidCallback? onLeft,
          String right,
          VoidCallback? onRight,
        ) => Row(
          children: [
            Expanded(
              child: AppButton.negative(
                label: left,
                expand: true,
                onPressed: onLeft,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: AppButton.positive(
                label: right,
                expand: true,
                onPressed: onRight,
              ),
            ),
          ],
        );
        void cancel() => Navigator.of(sheet).pop();
        switch (s.step) {
          case TransferStep.gate:
            final open = s.review?.appointments.isNotEmpty ?? false;
            return pair(
              'Cancel',
              cancel,
              s.resolving ? 'Resolving…' : 'Resolve Appointments',
              open && !s.checking && !s.resolving
                  ? store.resolveAppointments
                  : null,
            );
          case TransferStep.select:
            return pair(
              'Cancel',
              cancel,
              busy ? 'Creating Client…' : 'Continue',
              s.selectBlocked || busy
                  ? null
                  : () => _continue(context, ref, key, formId),
            );
          case TransferStep.confirm:
            return pair(
              'Back',
              s.transferring ? null : store.back,
              s.transferring ? 'Transferring…' : s.confirmLabel,
              s.canConfirm
                  ? () async {
                      final r = await store.confirm();
                      if (r == null || !sheet.mounted) return;
                      Navigator.of(sheet).pop();
                      // The pet left this client: show its new owner.
                      await nav.maybePop();
                      clients.reload();
                      clients.loadDetail(clientId);
                      nav.push(
                        MaterialPageRoute<void>(
                          builder: (_) => ClientDetailScreen(
                            clientId: r.destinationId == 0
                                ? s.target!.id
                                : r.destinationId,
                          ),
                        ),
                      );
                    }
                  : null,
            );
        }
      },
    ),
  );
}

/// Continue from picking the owner: an existing client, or a new one
/// created first (the web's `createCustomer` then `selectCustomer`).
Future<void> _continue(
  BuildContext context,
  WidgetRef ref,
  (int, int) key,
  String formId,
) async {
  final s = ref.read(transferStore(key));
  final store = ref.read(transferStore(key).notifier);
  if (!s.newClient) {
    final c = s.selected;
    if (c == null) {
      store.setError('Select the new owner.');
      return;
    }
    await store.prepare(
      TransferTarget(id: c.id, name: c.name, phone: c.phoneDisplay),
    );
    return;
  }
  final draft = ref.read(draftStore(formId).notifier);
  final d = ref.read(draftStore(formId));
  final name = '${d['name'] ?? ''}'.trim();
  final phone = '${d['phone'] ?? ''}'.replaceAll(' ', '');
  final email = '${d['email'] ?? ''}'.trim();
  final gender = '${d['gender'] ?? ''}';
  String? error;
  if (name.isEmpty) {
    error = 'Client name is required.';
  } else if (phone.length < 10) {
    error = 'Enter a valid 10 digit phone number.';
  } else if (email.isNotEmpty &&
      !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
    error = 'Enter a valid email address.';
  } else if (gender.isEmpty) {
    error = 'Gender is required.';
  }
  if (error != null) {
    store.setError(error);
    return;
  }
  draft.set('_busy', true);
  store.setError(null);
  final (id, err) = await saveClientRemote(
    ref,
    name: name,
    countryCode: '+91',
    phone: phone,
    email: email,
    gender: gender,
  );
  if (!context.mounted) return;
  draft.set('_busy', false);
  if (err != null || id == null) {
    store.setError(err ?? 'Could not create the client.');
    return;
  }
  await store.prepare(
    TransferTarget(id: id, name: name, phone: phone, isNew: true),
  );
}

class _TransferBody extends ConsumerWidget {
  const _TransferBody({
    required this.clientKey,
    required this.pet,
    required this.formId,
  });

  final (int, int) clientKey;
  final Pet pet;
  final String formId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(transferStore(clientKey));
    final store = ref.read(transferStore(clientKey).notifier);
    final source = ref.watch(clientsStore).byId(clientKey.$1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (s.step != TransferStep.confirm) ...[
          _PetLine(
            pet: pet,
            text: source == null
                ? 'Move ${pet.name} and all records to another client.'
                : 'Move ${pet.name} and all records from ${source.name} '
                      'to another client.',
          ),
          _gap,
        ],
        if (s.gateError != null)
          RetryNote(message: s.gateError!, onRetry: store.checkEligibility),
        if (s.checking && s.review == null)
          const _Loading('Checking appointments…')
        else
          switch (s.step) {
            TransferStep.gate => _gate(s),
            TransferStep.select => _select(context, ref, s, store),
            TransferStep.confirm => _confirm(s, store),
          },
      ],
    );
  }

  Widget _gate(TransferState s) {
    final list = s.review?.appointments ?? const <TransferAppointment>[];
    if (list.isEmpty) return const SizedBox.shrink();
    return FormCard(
      title: 'Open Appointments',
      icon: LucideIcons.calendarClock,
      children: [
        Text(
          '${pet.name} has appointments that are not finished. Resolve them '
          'before the transfer: started ones are marked Completed and the '
          'rest are Cancelled.',
          style: AppText.sm.copyWith(color: AppColors.slate600),
        ),
        const SizedBox(height: 12),
        for (final a in list)
          _InfoRow(
            title: a.bookingNumber.isEmpty ? '#${a.id}' : a.bookingNumber,
            subtitle: [
              if (a.start != null)
                DateFormat('dd MMM yyyy, h:mm a').format(a.start!),
              a.status,
            ].join(' · '),
            badge: a.completes ? 'Will Complete' : 'Will Cancel',
            warn: !a.completes,
          ),
      ],
    );
  }

  Widget _select(
    BuildContext context,
    WidgetRef ref,
    TransferState s,
    TransferStore store,
  ) {
    final d = ref.watch(draftStore(formId));
    final draft = ref.read(draftStore(formId).notifier);
    final served = ref.watch(petMastersStore).clientGenders;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (s.blockers.isNotEmpty) ...[
          _Alert(
            title: 'This pet cannot be transferred yet',
            lines: [for (final b in s.blockers) b.message],
          ),
          _gap,
        ],
        FormError(s.error),
        Segmented(
          options: const ['Existing Client', 'New Client'],
          index: s.newClient ? 1 : 0,
          onChanged: (i) => store.setNewClient(i == 1),
        ),
        _gap,
        if (!s.newClient)
          FormCard(
            title: 'New Owner',
            icon: LucideIcons.userSearch,
            children: [
              AppSearchField(
                hint: 'Search by name or phone',
                onChanged: store.setQuery,
              ),
              const SizedBox(height: 12),
              if (s.searching)
                const _Loading('Searching…')
              else if (s.query.trim().isEmpty)
                Text(
                  'Type a name or phone number to find the client.',
                  style: AppText.sm.copyWith(color: AppColors.slate500),
                )
              else if (s.results.isEmpty)
                Text(
                  'No other client matches "${s.query.trim()}".',
                  style: AppText.sm.copyWith(color: AppColors.slate500),
                )
              else
                for (final c in s.results)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: OptionTile(
                      label: c.name,
                      subtitle: c.phoneDisplay,
                      leading: ClientAvatar(name: c.name, size: 36),
                      selected: s.selected?.id == c.id,
                      onTap: () => store.select(c),
                    ),
                  ),
            ],
          )
        else
          FormCard(
            title: 'New Client',
            icon: LucideIcons.userPlus,
            children: [
              AppInput(
                label: 'Client Name',
                required: true,
                initialValue: '${d['name'] ?? ''}',
                onChanged: (v) => draft.set('name', v),
              ),
              _gap,
              AppInput(
                label: 'Phone Number',
                required: true,
                numeric: true,
                maxLength: 10,
                prefixText: '+91 ',
                initialValue: '${d['phone'] ?? ''}',
                onChanged: (v) => draft.set('phone', v),
              ),
              _gap,
              AppInput(
                label: 'Email ID',
                keyboardType: TextInputType.emailAddress,
                hint: 'name@example.com',
                initialValue: '${d['email'] ?? ''}',
                onChanged: (v) => draft.set('email', v),
              ),
              _gap,
              AppDropdown<String>(
                label: 'Gender',
                required: true,
                icon: LucideIcons.user,
                hint: 'Select gender',
                value: '${d['gender'] ?? ''}'.isEmpty ? null : '${d['gender']}',
                options: [
                  for (final g in served.isEmpty ? genders : served)
                    DropOption(g, g),
                ],
                onChanged: (v) => draft.set('gender', v),
              ),
            ],
          ),
      ],
    );
  }

  Widget _confirm(TransferState s, TransferStore store) {
    final target = s.target;
    final p = s.preview;
    final source = p?.sourceProfile;
    final merge = s.mergeTarget;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (target != null)
          FormCard(
            title: 'Transfer',
            icon: LucideIcons.arrowRightLeft,
            children: [
              _PetLine(pet: pet, text: pet.name),
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Icon(
                  LucideIcons.arrowDown,
                  size: 18,
                  color: AppColors.slate400,
                ),
              ),
              Row(
                children: [
                  ClientAvatar(name: target.name, size: 36),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          target.name,
                          style: AppText.sm.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (target.phone.isNotEmpty)
                          Text(
                            target.phone,
                            style: AppText.xs.copyWith(
                              color: AppColors.slate500,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (target.isNew)
                    const Pill(
                      'New Client',
                      fg: AppColors.primary,
                      bg: Color(0xFFE8EAFE),
                    ),
                ],
              ),
            ],
          ),
        _gap,
        FormError(s.error),
        if (s.loadingPreview)
          const _Loading('Preparing the transfer…')
        else if (p == null)
          RetryNote(
            message: s.error ?? 'Could not preview the pet transfer',
            onRetry: () => store.prepare(target!),
          )
        else ...[
          if (p.hardBlockers.isNotEmpty) ...[
            _Alert(
              title: 'This pet cannot be transferred',
              lines: [for (final b in p.hardBlockers) b.message],
            ),
            _gap,
          ],
          if (s.matching.isNotEmpty) ...[
            FormCard(
              title: 'Matching Pet Found',
              icon: LucideIcons.pawPrint,
              children: [
                Text(
                  '${target?.name ?? 'The new owner'} already has a pet '
                  'like ${p.petName}. Merge them into one profile, or keep '
                  'them apart.',
                  style: AppText.sm.copyWith(color: AppColors.slate600),
                ),
                const SizedBox(height: 12),
                if (s.matching.length > 1)
                  for (final m in s.matching)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: OptionTile(
                        label: m.name,
                        subtitle: _profileLine(m),
                        icon: LucideIcons.pawPrint,
                        selected: s.mergeTargetId == m.petId,
                        onTap: () => store.chooseMergeTarget(m.petId),
                      ),
                    ),
                if (merge != null) ...[
                  OptionTile(
                    label: 'Merge Into ${merge.name}',
                    subtitle: merge.canMerge
                        ? 'One profile with the records of both'
                        : merge.mergeBlockers.map((b) => b.message).join(' '),
                    icon: LucideIcons.merge,
                    selected: s.action == TransferAction.merge,
                    onTap: () => store.chooseAction(TransferAction.merge),
                  ),
                  const SizedBox(height: 8),
                ],
                OptionTile(
                  label: 'Transfer as New Pet',
                  subtitle: 'Keep it as a separate profile',
                  icon: LucideIcons.copyPlus,
                  selected: s.action == TransferAction.transferNew,
                  onTap: () => store.chooseAction(TransferAction.transferNew),
                ),
              ],
            ),
            _gap,
          ],
          if (s.action == TransferAction.merge &&
              merge != null &&
              source != null) ...[
            _Compare(
              left: '${source.name} (Moving)',
              right: '${merge.name} (Existing)',
              rows: [
                for (final (f, label) in [
                  ('name', 'Name'),
                  ...petCompareFields,
                ])
                  if (source.value(f).trim().isNotEmpty ||
                      merge.value(f).trim().isNotEmpty)
                    (
                      field: f,
                      label: label,
                      a: source.value(f),
                      b: merge.value(f),
                      pick: _differs(source.value(f), merge.value(f))
                          ? s.choices[f] ?? 'destination'
                          : null,
                    ),
              ],
              onPick: store.chooseField,
            ),
            _gap,
          ],
          if (s.action == TransferAction.transferNew &&
              s.matching.isNotEmpty) ...[
            FormCard(
              title: 'Pet Name',
              icon: LucideIcons.tag,
              children: [
                AppInput(
                  label: 'Name With New Owner',
                  required: true,
                  maxLength: 255,
                  initialValue: s.newName,
                  error: s.duplicateNewName
                      ? 'The new owner already has a pet with this name.'
                      : null,
                  onChanged: store.setNewName,
                ),
              ],
            ),
            _gap,
          ],
          _Counts(p.counts),
          if (p.warnings.isNotEmpty || p.removesFurrcrewLink) ...[
            _gap,
            _Alert(
              title: 'Please Note',
              warn: true,
              lines: [
                ...p.warnings,
                if (p.removesFurrcrewLink)
                  'The pet is unlinked from the current owner\'s FurrCrew '
                      'app.',
              ],
            ),
          ],
        ],
      ],
    );
  }
}

String _profileLine(PetProfile p) => [
  if ((p.fields['breed'] ?? '').isNotEmpty) p.fields['breed']!,
  '${p.recordCount} ${p.recordCount == 1 ? 'record' : 'records'}',
].join(' · ');

// ── Merge Pet ───────────────────────────────────────────────────────────

void openMergeRemote(
  BuildContext context,
  WidgetRef ref,
  Client client,
  Pet pet,
) {
  final key = (client.id, pet.id);
  ref.read(mergeStore(key).notifier).open();
  final clients = ref.read(clientsStore.notifier);
  showFormSheet<void>(
    context,
    title: 'Merge Pet',
    subtitle: pet.name,
    icon: LucideIcons.merge,
    canvas: true,
    body: (_) => _MergeBody(clientKey: key, client: client),
    footer: (sheet) => Consumer(
      builder: (context, ref, _) {
        final s = ref.watch(mergeStore(key));
        final store = ref.read(mergeStore(key).notifier);
        final other = s.other;
        final ok =
            other != null &&
            other.canMerge &&
            !s.merging &&
            s.activityBlockers.isEmpty;
        return Row(
          children: [
            Expanded(
              child: AppButton.negative(
                label: s.step == 1 ? 'Cancel' : 'Back',
                expand: true,
                onPressed: s.merging
                    ? null
                    : s.step == 1
                    ? () => Navigator.of(sheet).pop()
                    : store.back,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: AppButton.positive(
                label: s.step == 1
                    ? 'Continue'
                    : s.merging
                    ? 'Merging…'
                    : 'Merge Pets',
                expand: true,
                onPressed: !ok
                    ? null
                    : s.step == 1
                    ? store.next
                    : () async {
                        final r = await store.confirm();
                        if (r == null || !sheet.mounted) return;
                        Navigator.of(sheet).pop();
                        clients.loadDetail(client.id);
                      },
              ),
            ),
          ],
        );
      },
    ),
  );
}

class _MergeBody extends ConsumerWidget {
  const _MergeBody({required this.clientKey, required this.client});

  final (int, int) clientKey;
  final Client client;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(mergeStore(clientKey));
    final store = ref.read(mergeStore(clientKey).notifier);
    final p = s.preview;
    if (s.loading) return const _Loading('Loading pets…');
    if (p == null) {
      return RetryNote(
        message: s.error ?? 'Could not load pets for merging',
        onRetry: store.open,
      );
    }
    final me = p.survivor, other = s.other;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FormError(s.error),
        if (s.step == 1) ...[
          Text(
            'Combine ${me.name} with another profile under ${client.name}, '
            'for example a duplicate created with a different spelling. The '
            'records of both profiles are merged into one.',
            style: AppText.sm.copyWith(color: AppColors.slate600),
          ),
          _gap,
          FormCard(
            title: 'Merge With',
            icon: LucideIcons.pawPrint,
            children: [
              if (s.candidates.isEmpty)
                Text(
                  'No other pet profile can be merged with ${me.name}.',
                  style: AppText.sm.copyWith(color: AppColors.slate500),
                ),
              for (final c in s.candidates)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Opacity(
                    opacity: c.canMerge ? 1 : 0.55,
                    child: OptionTile(
                      label: c.name,
                      subtitle: !c.canMerge
                          ? c.mergeBlockers.map((b) => b.message).join(' ')
                          : similarPetName(me.name, c.name)
                          ? '${_profileLine(c)} · Similar Name'
                          : _profileLine(c),
                      icon: LucideIcons.pawPrint,
                      selected: s.selectedId == c.petId,
                      onTap: () => store.select(c.petId),
                    ),
                  ),
                ),
            ],
          ),
        ] else if (other != null) ...[
          _Compare(
            left: '${me.name} (This Profile)',
            right: '${other.name} (Merge With)',
            rows: [
              for (final (f, label) in [('name', 'Name'), ...petCompareFields])
                if (me.value(f).trim().isNotEmpty ||
                    other.value(f).trim().isNotEmpty)
                  (
                    field: f,
                    label: label,
                    a: me.value(f),
                    b: other.value(f),
                    pick:
                        _differs(me.value(f), other.value(f)) &&
                            f != 'species' &&
                            f != 'status'
                        ? s.sideOf(f)
                        : null,
                  ),
              (
                field: '',
                label: 'Records',
                a: '${me.recordCount}',
                b: '${other.recordCount}',
                pick: null,
              ),
            ],
            onPick: store.choose,
          ),
          _gap,
          _Alert(
            title: 'What Happens',
            info: true,
            lines: [
              'One profile remains: ${me.name} (this profile), with the '
                  'details you chose above.',
              '${me.recordCount} + ${other.recordCount} records are combined: '
                  'appointments, vaccinations, labs, prescriptions, vitals, '
                  'invoices and uploaded files.',
              'The duplicate is hidden everywhere, and the merge is noted in '
                  'ownership history.',
            ],
          ),
        ],
        if (s.activityBlockers.isNotEmpty) ...[
          _gap,
          _Alert(
            title: 'Resolve these items before merging',
            lines: [
              for (final (name, b) in s.activityBlockers) '$name: ${b.message}',
            ],
          ),
        ],
      ],
    );
  }
}

// ── Shared pieces ───────────────────────────────────────────────────────

class _PetLine extends StatelessWidget {
  const _PetLine({required this.pet, required this.text});
  final Pet pet;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      PetAvatar(pet: pet, size: 40),
      const SizedBox(width: 12),
      Expanded(
        child: Text(
          text,
          style: AppText.sm.copyWith(color: AppColors.slate600),
        ),
      ),
    ],
  );
}

class _Loading extends StatelessWidget {
  const _Loading(this.label);
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 24),
    child: Column(
      children: [
        const SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2.4),
        ),
        const SizedBox(height: 10),
        Text(label, style: AppText.sm.copyWith(color: AppColors.slate500)),
      ],
    ),
  );
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.title,
    required this.subtitle,
    required this.badge,
    this.warn = false,
  });
  final String title;
  final String subtitle;
  final String badge;
  final bool warn;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: AppText.sm.copyWith(fontWeight: FontWeight.w600),
              ),
              Text(
                subtitle,
                style: AppText.xs.copyWith(color: AppColors.slate500),
              ),
            ],
          ),
        ),
        Pill(
          badge,
          fg: warn ? const Color(0xFFB91C1C) : const Color(0xFF047857),
          bg: warn ? AppColors.red50 : const Color(0xFFECFDF5),
        ),
      ],
    ),
  );
}

/// A red (blocking), amber ([warn]) or grey ([info]) list of points.
class _Alert extends StatelessWidget {
  const _Alert({
    required this.title,
    required this.lines,
    this.warn = false,
    this.info = false,
  });
  final String title;
  final List<String> lines;
  final bool warn;
  final bool info;

  @override
  Widget build(BuildContext context) {
    final (fg, bg, border) = info
        ? (AppColors.slate600, const Color(0xFFF8FAFC), const Color(0xFFE2E8F0))
        : warn
        ? (
            const Color(0xFFB45309),
            const Color(0xFFFFFBEB),
            const Color(0xFFFDE68A),
          )
        : (const Color(0xFFB91C1C), AppColors.red50, const Color(0xFFFECACA));
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: AppText.sm.copyWith(color: fg, fontWeight: FontWeight.w600),
          ),
          for (final l in lines)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('•  $l', style: AppText.sm.copyWith(color: fg)),
            ),
        ],
      ),
    );
  }
}

typedef _CompareRow = ({
  String field,
  String label,
  String a,
  String b,
  String? pick,
});

/// Side-by-side details; where they differ, tap the value to keep
/// ("source" is the left column, "destination" the right).
class _Compare extends StatelessWidget {
  const _Compare({
    required this.left,
    required this.right,
    required this.rows,
    required this.onPick,
  });
  final String left;
  final String right;
  final List<_CompareRow> rows;
  final void Function(String field, String side) onPick;

  @override
  Widget build(BuildContext context) => FormCard(
    title: 'Choose Details To Keep',
    icon: LucideIcons.listChecks,
    children: [
      Row(
        children: [
          for (final h in [left, right])
            Expanded(
              child: Text(
                h,
                style: AppText.xs.copyWith(
                  color: AppColors.slate500,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
      for (final r in rows) ...[
        const SizedBox(height: 12),
        Text(r.label, style: AppText.xs.copyWith(color: AppColors.slate500)),
        const SizedBox(height: 4),
        Row(
          children: [
            for (final (side, v) in [('source', r.a), ('destination', r.b)])
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: side == 'source' ? 8 : 0),
                  child: r.pick == null
                      ? Text(_shown(r.field, v), style: AppText.sm)
                      : ChoiceChipX(
                          label: _shown(r.field, v),
                          selected: r.pick == side,
                          onTap: () => onPick(r.field, side),
                        ),
                ),
              ),
          ],
        ),
      ],
    ],
  );
}

class _Counts extends StatelessWidget {
  const _Counts(this.counts);
  final Map<String, int> counts;

  @override
  Widget build(BuildContext context) {
    final moving = [
      for (final (k, label) in transferCountLabels)
        if ((counts[k] ?? 0) > 0) (label, counts[k]!),
    ];
    return FormCard(
      title: 'What Moves',
      icon: LucideIcons.folderInput,
      children: [
        if (moving.isEmpty)
          Text(
            'Only the pet profile moves; it has no records yet.',
            style: AppText.sm.copyWith(color: AppColors.slate500),
          ),
        for (final (label, n) in moving)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                Expanded(child: Text(label, style: AppText.sm)),
                Text(
                  '$n',
                  style: AppText.sm.copyWith(fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
