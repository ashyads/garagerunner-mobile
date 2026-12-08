import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_input.dart';
import 'client_money.dart';
import 'client_sheets.dart' show ClientStrip;
import 'clients_store.dart';
import 'clients_widgets.dart';

/// Server-backed money sheets for a client: Add / Edit Advance, Advance
/// History and Clear Past Dues (`AddAdvanceDrawer`, `AdvanceHistoryDrawer`,
/// `ClearPastDuesDrawer`). Every choice is made inside the one sheet.

String _requestId() {
  final r = math.Random.secure();
  String hex(int n) =>
      List.generate(n, (_) => r.nextInt(16).toRadixString(16)).join();
  return '${hex(8)}-${hex(4)}-4${hex(3)}-a${hex(3)}-${hex(12)}';
}

/// Lets the sheet below finish closing before the next one opens.
const _settle = Duration(milliseconds: 260);

/// After money moves, the client's totals (due, advance) change.
void _refreshClient(WidgetRef ref, int clientId) =>
    ref.read(clientsStore.notifier).loadDetail(clientId);

// ── Add / Edit Advance ──────────────────────────────────────────────────

void openAdvanceForm(
  BuildContext context,
  WidgetRef ref,
  int clientId, {
  AdvanceRecord? existing,
}) {
  final id = 'advance-$clientId';
  final money = ref.read(clientMoneyStore(clientId).notifier);
  if (existing == null) money.loadPayments();
  final draft = ref.read(draftStore(id).notifier)
    ..reset({
      'amount': existing == null ? '' : existing.amount.toString(),
      'notes': existing?.notes ?? '',
      'ref': existing?.reference ?? '',
      'source': null,
      'balanceOut': false,
      'picked': <String, String>{},
      'sms': existing?.share['sms'] ?? false,
      'email': existing?.share['email'] ?? false,
      'whatsapp': existing?.share['whatsapp'] ?? false,
      'app': existing == null ? true : (existing.share['app'] ?? false),
      'requestId': _requestId(),
    });

  Map<String, bool> share(Map<String, Object?> d) => {
    for (final k in ['sms', 'email', 'whatsapp', 'app']) k: d[k] == true,
  };

  showFormSheet<void>(
    context,
    title: existing == null ? 'Add Advance Amount' : 'Edit Advance Amount',
    icon: LucideIcons.wallet,
    canvas: true,
    primary: 'Save Advance Amount',
    onSubmit: () async {
      final d = ref.read(draftStore(id));
      if (d['_busy'] == true) return;
      String? err;
      if (existing != null) {
        draft.setAll({'_busy': true, '_error': null});
        err = await money.updateAdvance(
          existing.id,
          notes: (d['notes'] as String).trim(),
          share: share(d),
        );
      } else {
        final m = ref.read(clientMoneyStore(clientId));
        final amount = d['amount'] as String;
        final received = moneyPaise(amount);
        final sourceId = d['source'] as int?;
        final source = m.options?.sources
            .where((s) => s.id == sourceId)
            .firstOrNull;
        final mode = m.modes.where((x) => x.id == sourceId).firstOrNull;
        List<Map<String, Object>> allocations = const [];
        if (received == null || received <= 0) {
          err =
              'Enter a positive advance amount with at most two decimal '
              'places';
        } else if (m.options == null || m.error != null || m.loading) {
          err = 'Load payment sources and invoices before saving';
        } else if (m.hasSources ? source == null : mode == null) {
          err = 'Please select a payment source';
        } else if (d['balanceOut'] == true) {
          try {
            allocations = advanceAllocations(
              d['picked'] as Map<String, String>,
              advanceDueOptions(m.bills),
              amount,
            );
          } on FormatException catch (e) {
            err = e.message;
          }
        }
        if (err == null) {
          draft.setAll({'_busy': true, '_error': null});
          final ref0 = (d['ref'] as String).trim();
          final notes = d['notes'] as String;
          err = await money.createAdvance({
            'amount': received! / 100,
            if (m.hasSources) 'paymentSourceId': source!.id,
            'paymentModeId': m.hasSources ? source!.modeId : mode!.id,
            'referenceId': ref0.isEmpty ? null : ref0,
            'notes': notes.isEmpty ? null : notes,
            'balanceOutDueAmount': d['balanceOut'] == true,
            // An explicit [] never falls back to automatic clearance.
            'dueAllocations': allocations,
            'requestId': d['requestId'],
            'shareMeta': share(d),
          });
        }
      }
      if (!context.mounted) return;
      if (err != null) {
        draft.setAll({'_busy': false, '_error': err});
        return;
      }
      _refreshClient(ref, clientId);
      Navigator.of(context).pop();
    },
    body: (_) =>
        _AdvanceBody(clientId: clientId, draftId: id, existing: existing),
  );
}

class _AdvanceBody extends ConsumerWidget {
  const _AdvanceBody({
    required this.clientId,
    required this.draftId,
    this.existing,
  });

  final int clientId;
  final String draftId;
  final AdvanceRecord? existing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(draftStore(draftId));
    final draft = ref.read(draftStore(draftId).notifier);
    final m = ref.watch(clientMoneyStore(clientId));
    final client = ref.watch(clientsStore.select((s) => s.byId(clientId)));
    final editing = existing != null;
    final busy = d['_busy'] == true || m.loading;
    final picked = d['picked'] as Map<String, String>;
    final options = advanceDueOptions(m.bills);
    final received = moneyPaise(d['amount'] as String) ?? 0;
    final allocated = d['balanceOut'] == true
        ? picked.values.fold<int>(0, (s, v) => s + (moneyPaise(v) ?? 0))
        : 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FormError(d['_error'] as String?),
        if (busy)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: LinearProgressIndicator(minHeight: 2),
          ),
        if (!editing && m.error != null)
          RetryNote(
            message: m.error!,
            onRetry: ref.read(clientMoneyStore(clientId).notifier).loadPayments,
          ),
        if (client != null) ...[ClientStrip(client: client), _gap],
        FormCard(
          title: 'Payment',
          icon: LucideIcons.wallet,
          children: [
            AppInput(
              label: 'Amount Value',
              required: true,
              numeric: true,
              prefixText: '₹ ',
              enabled: !editing && !busy,
              hint: 'Enter the advance amount value',
              initialValue: d['amount'] as String,
              onChanged: (v) => draft.setAll({'amount': v, '_error': null}),
            ),
            _gap,
            const AppFieldLabel('Payment Source', required: true),
            if (editing)
              Text(
                [
                  existing!.source,
                  existing!.entityName,
                ].where((s) => s.isNotEmpty).join(' · ').ifEmptyDash,
                style: AppText.sm.copyWith(color: Tone.body),
              )
            else
              _SourcePicker(
                money: m,
                selected: d['source'] as int?,
                onPick: (id) => draft.setAll({'source': id, '_error': null}),
              ),
            _gap,
            AppInput(
              label: 'Transaction Reference (optional)',
              maxLength: 100,
              enabled: !editing,
              hint: 'UTR / cheque no.',
              initialValue: d['ref'] as String,
              onChanged: (v) => draft.set('ref', v),
            ),
            _gap,
            AppInput(
              label: 'Internal Note',
              maxLines: 3,
              maxLength: 500,
              hint: 'Write a note...',
              initialValue: d['notes'] as String,
              onChanged: (v) => draft.set('notes', v),
            ),
          ],
        ),
        if (!editing) ...[
          _gap,
          FormCard(
            title: 'Present Due',
            icon: LucideIcons.receiptText,
            trailing: Text(
              money2(m.dueTotal),
              style: AppText.sm.copyWith(
                fontWeight: FontWeight.w700,
                color: m.dueTotal > 0 ? Tone.negative : Tone.muted,
              ),
            ),
            children: [
              if (options.isEmpty)
                Text(
                  m.loading ? 'Loading dues...' : 'No dues to clear.',
                  style: AppText.xs.copyWith(color: Tone.muted),
                )
              else
                CheckRow(
                  label:
                      'Balance out the advance amount value with respect to '
                      'present due amount',
                  value: d['balanceOut'] == true,
                  onChanged: (v) =>
                      draft.setAll({'balanceOut': v, '_error': null}),
                ),
              if (d['balanceOut'] == true)
                for (final o in options) ...[
                  const SizedBox(height: 8),
                  OptionTile(
                    label: o.label,
                    subtitle: 'Due ${money2(o.balanceDue)}',
                    selected: picked.containsKey(o.key),
                    onTap: () {
                      final next = {...picked};
                      if (next.remove(o.key) == null) {
                        final other = next.values.fold<int>(
                          0,
                          (s, v) => s + (moneyPaise(v) ?? 0),
                        );
                        final room = math.max(0, received - other);
                        next[o.key] =
                            (math.min(paiseOf(o.balanceDue), room) / 100)
                                .toString();
                      }
                      draft.setAll({'picked': next, '_error': null});
                    },
                  ),
                  if (picked.containsKey(o.key))
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: AppInput(
                        label: 'Clearance amount',
                        numeric: true,
                        prefixText: '₹ ',
                        initialValue: picked[o.key],
                        onChanged: (v) =>
                            draft.set('picked', {...picked, o.key: v}),
                      ),
                    ),
                ],
              const SizedBox(height: 12),
              _Totals(
                rows: [
                  ('Received', money2(received / 100), null),
                  ('Applied to dues', money2(allocated / 100), null),
                  (
                    'Remaining advance',
                    money2((received - allocated) / 100),
                    allocated > received ? Tone.negative : Tone.positive,
                  ),
                ],
              ),
            ],
          ),
        ],
        _gap,
        FormCard(
          title: 'Share With Client',
          icon: LucideIcons.send,
          children: [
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
                    selected: d[k] == true,
                    onTap: () => draft.set(k, d[k] != true),
                  ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}

/// Configured sources (nickname · mode · entity), else payment modes.
class _SourcePicker extends StatelessWidget {
  const _SourcePicker({
    required this.money,
    required this.selected,
    required this.onPick,
    this.entityId,
  });

  final ClientMoney money;
  final int? selected;
  final ValueChanged<int> onPick;

  /// Only this entity's sources, when it has any.
  final int? entityId;

  @override
  Widget build(BuildContext context) {
    if (money.loading && money.options == null) {
      return Text(
        'Loading payment sources...',
        style: AppText.xs.copyWith(color: Tone.muted),
      );
    }
    if (money.hasSources) {
      var sources = money.options!.sources;
      final own = sources.where((s) => s.entityId == entityId).toList();
      if (entityId != null && own.isNotEmpty) sources = own;
      if (sources.isEmpty) {
        return Text(
          'All payment sources are hidden or inactive. Enable a source in '
          'billing settings to continue.',
          style: AppText.xs.copyWith(color: AppColors.amber600),
        );
      }
      return Column(
        children: [
          for (final (i, s) in sources.indexed) ...[
            if (i > 0) const SizedBox(height: 8),
            OptionTile(
              label: s.nickname.isEmpty ? s.modeName : s.nickname,
              subtitle: [
                if (s.nickname.isNotEmpty) s.modeName,
                if (entityId == null) s.entityName,
              ].where((x) => x.isNotEmpty).join(' · '),
              icon: LucideIcons.landmark,
              selected: selected == s.id,
              onTap: () => onPick(s.id),
            ),
          ],
        ],
      );
    }
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final m in money.modes)
          ChoiceChipX(
            label: m.label,
            selected: selected == m.id,
            onTap: () => onPick(m.id),
          ),
      ],
    );
  }
}

// ── Advance History ─────────────────────────────────────────────────────

void openAdvanceHistoryRemote(
  BuildContext context,
  WidgetRef ref,
  int clientId,
) {
  ref.read(clientMoneyStore(clientId).notifier).loadHistory();
  showFormSheet<void>(
    context,
    title: 'Advance Payment History',
    icon: LucideIcons.history,
    canvas: true,
    body: (sheet) => Consumer(
      builder: (context, ref, _) {
        final m = ref.watch(clientMoneyStore(clientId));
        final store = ref.read(clientMoneyStore(clientId).notifier);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (m.loading)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: LinearProgressIndicator(minHeight: 2),
              ),
            if (m.error != null)
              RetryNote(message: m.error!, onRetry: store.loadHistory),
            _BalanceCard(balance: m.balance),
            _gap,
            if (!m.loading && m.history.isEmpty)
              const EmptyNote(
                icon: LucideIcons.wallet,
                text: 'No advance payments found',
              ),
            for (final a in m.history)
              _AdvanceCard(
                advance: a,
                onEdit: () async {
                  Navigator.of(sheet).pop();
                  await Future<void>.delayed(_settle);
                  if (context.mounted) {
                    openAdvanceForm(context, ref, clientId, existing: a);
                  }
                },
                onDelete: () async {
                  final ok = await confirmAction(
                    context,
                    title: 'Delete Advance Payment',
                    message:
                        'Remove the ${money2(a.amount)} advance? This cannot '
                        'be undone.',
                    confirm: 'Yes, Delete',
                  );
                  if (!ok) return;
                  final err = await store.deleteAdvance(a.id);
                  if (!context.mounted) return;
                  if (err != null) return showFailure(context, err);
                  _refreshClient(ref, clientId);
                },
              ),
          ],
        );
      },
    ),
  );
}

class _BalanceCard extends StatelessWidget {
  const _BalanceCard({required this.balance});
  final double balance;

  @override
  Widget build(BuildContext context) => Container(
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
          money2(balance),
          style: AppText.xl.copyWith(
            fontWeight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
      ],
    ),
  );
}

class _AdvanceCard extends StatelessWidget {
  const _AdvanceCard({
    required this.advance,
    required this.onEdit,
    required this.onDelete,
  });

  final AdvanceRecord advance;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final a = advance;
    final (bg, fg) = switch (a.status) {
      'Unused' => (AppColors.green50, AppColors.green600),
      'PartiallyUsed' => (const Color(0xFFFEF9C3), const Color(0xFFA16207)),
      _ => (Tone.wash, Tone.body),
    };
    final source = [
      a.source,
      a.entityName,
    ].where((s) => s.isNotEmpty).join(' · ');
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Tone.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                money2(a.amount),
                style: AppText.lg.copyWith(
                  fontWeight: FontWeight.w800,
                  color: Tone.ink,
                ),
              ),
              const SizedBox(width: 8),
              if (a.status.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    a.statusLabel.toUpperCase(),
                    style: AppText.xs.copyWith(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: fg,
                    ),
                  ),
                ),
              const Spacer(),
              MiniIconButton(
                icon: LucideIcons.pencil,
                tooltip: 'Edit',
                onTap: onEdit,
              ),
              const SizedBox(width: 6),
              MiniIconButton(
                icon: LucideIcons.trash2,
                color: AppColors.red500,
                tooltip: 'Delete',
                onTap: onDelete,
              ),
            ],
          ),
          const SizedBox(height: 8),
          InfoGrid(
            gap: 10,
            tiles: [
              InfoTile(
                label: 'Date',
                value: a.date == null
                    ? '-'
                    : DateFormat('dd MMM yyyy').format(a.date!),
              ),
              InfoTile(
                label: 'Available Balance',
                value: money2(a.balance),
                valueColor: Tone.accent,
              ),
              if (source.isNotEmpty)
                InfoTile(
                  label: 'Payment Source',
                  value: a.reference.isEmpty
                      ? source
                      : '$source (${a.reference})',
                ),
            ],
          ),
          if (a.allocations.isNotEmpty) ...[
            const Divider(height: 20),
            Text(
              'ADVANCE ALLOCATIONS',
              style: AppText.xs.copyWith(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: Tone.faint,
              ),
            ),
            for (final x in a.allocations)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '#${x.number}${x.reversed ? ' (Reversed)' : ''}',
                        style: AppText.sm,
                      ),
                    ),
                    Text(money2(x.amount), style: AppText.sm),
                  ],
                ),
              ),
          ],
          if (a.clientReturn && a.reference.isNotEmpty)
            _NoteBox(
              title: 'Transaction Note',
              text: 'Refund issued against Invoice: ${a.reference}',
            ),
          if (a.notes.isNotEmpty) _NoteBox(title: 'Note', text: a.notes),
        ],
      ),
    );
  }
}

class _NoteBox extends StatelessWidget {
  const _NoteBox({required this.title, required this.text});
  final String title;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 10),
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: const Color(0xFFFAFAFA),
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: Tone.hairline),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title.toUpperCase(),
          style: AppText.xs.copyWith(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            color: Tone.faint,
          ),
        ),
        const SizedBox(height: 2),
        Text(text, style: AppText.sm.copyWith(color: Tone.ink)),
      ],
    ),
  );
}

// ── Clear Past Dues ─────────────────────────────────────────────────────

/// The selected parts, in the order the invoices are listed.
List<DueComponent> _selectedParts(ClientMoney m, Set<int> selected) => [
  for (final b in m.bills)
    for (final c in b.components)
      if (selected.contains(c.invoiceId)) c,
];

PastDueAdvance _advanceOf(ClientMoney m, Map<String, Object?> d) {
  final parts = _selectedParts(m, d['selected'] as Set<int>);
  final text = d['requested'] as String?;
  return pastDueAdvance(
    parts,
    m.balance,
    enabled: d['useCredit'] == true,
    requested: text == null ? null : (double.tryParse(text) ?? -1),
    target: d['target'] as String?,
  );
}

Clearance _clearanceOf(ClientMoney m, Map<String, Object?> d) =>
    pastDueClearance(
      _selectedParts(m, d['selected'] as Set<int>),
      d['payments'] as Map<int, DuePayment>,
      _advanceOf(m, d).byInvoice,
      hasConfiguredSources: m.hasSources,
      sourceIds: {
        for (final s in m.options?.sources ?? const <MoneySource>[]) s.id,
      },
      modeIds: {for (final x in m.modes) x.id},
    );

void openClearDuesRemote(BuildContext context, WidgetRef ref, int clientId) {
  final id = 'clear-dues-$clientId';
  final money = ref.read(clientMoneyStore(clientId).notifier)..loadPayments();
  final draft = ref.read(draftStore(id).notifier)
    ..reset({
      'selected': <int>{},
      'payments': <int, DuePayment>{},
      'useCredit': false,
      'requested': null,
      'target': null,
      'date': DateTime.now(),
      'ref': '',
      'epoch': 0,
    });

  showFormSheet<void>(
    context,
    title: 'Clear Past Dues',
    icon: LucideIcons.receiptText,
    canvas: true,
    primary: 'Proceed to Pay',
    onSubmit: () async {
      final d = ref.read(draftStore(id));
      final m = ref.read(clientMoneyStore(clientId));
      if (d['_busy'] == true || m.loading) return;
      final advance = _advanceOf(m, d);
      final clearance = _clearanceOf(m, d);
      final reference = (d['ref'] as String).trim();
      final err = (d['selected'] as Set<int>).isEmpty
          ? 'Select outstanding invoices to clear.'
          : advance.error ??
                clearance.error ??
                (clearance.items.isEmpty ? 'Nothing to clear yet.' : null) ??
                (reference.length > 100
                    ? 'Keep the reference within 100 characters.'
                    : null);
      if (err != null) {
        draft.set('_error', err);
        return;
      }
      draft.setAll({'_busy': true, '_error': null});
      final fail = await money.clearDues(
        clearance.items,
        paymentDate: d['date'] as DateTime,
        reference: reference.isEmpty ? null : reference,
      );
      if (!context.mounted) return;
      if (fail != null) {
        draft.setAll({'_busy': false, '_error': fail});
        return;
      }
      _refreshClient(ref, clientId);
      Navigator.of(context).pop();
    },
    body: (_) => _ClearDuesBody(clientId: clientId, draftId: id),
  );
}

class _ClearDuesBody extends ConsumerWidget {
  const _ClearDuesBody({required this.clientId, required this.draftId});

  final int clientId;
  final String draftId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(draftStore(draftId));
    final draft = ref.read(draftStore(draftId).notifier);
    final m = ref.watch(clientMoneyStore(clientId));
    final selected = d['selected'] as Set<int>;
    final payments = d['payments'] as Map<int, DuePayment>;
    final epoch = d['epoch'] as int;
    final parts = _selectedParts(m, selected);
    final advance = _advanceOf(m, d);
    final clearance = _clearanceOf(m, d);
    final selectedTotal =
        parts.fold<int>(0, (s, p) => s + paiseOf(p.balanceDue)) / 100;
    final busy = d['_busy'] == true;

    // Advance settings change what each part still needs: start the new
    // money over (keeping the chosen sources).
    void setAdvance(Map<String, Object?> values) => draft.setAll({
      ...values,
      'epoch': epoch + 1,
      'payments': {
        for (final e in payments.entries)
          e.key: DuePayment(sourceId: e.value.sourceId, modeId: e.value.modeId),
      },
      '_error': null,
    });

    void setSelected(Set<int> next) => setAdvance({'selected': next});

    final groups = <String, double>{};
    for (final p in parts) {
      groups[p.entityKey] = (groups[p.entityKey] ?? 0) + p.balanceDue;
    }
    String entityName(String key) => key == 'legacy'
        ? 'Legacy Invoice'
        : (m.entities[int.tryParse(key)] ??
              parts.firstWhere((p) => p.entityKey == key).displayName);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FormError(d['_error'] as String?),
        if (busy || m.loading)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: LinearProgressIndicator(minHeight: 2),
          ),
        if (m.error != null)
          RetryNote(
            message: m.error!,
            onRetry: ref.read(clientMoneyStore(clientId).notifier).loadPayments,
          ),
        Container(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: const LinearGradient(
              colors: [Color(0xFF2049EF), Color(0xFF3D3296)],
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'GRAND TOTAL (TO PAY)',
                style: AppText.xs.copyWith(
                  fontSize: 10,
                  letterSpacing: 1,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFFDBEAFE),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                money2(clearance.externalTotal),
                style: AppText.xl.copyWith(
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
        _gap,
        FormCard(
          title: 'Due Invoices',
          icon: LucideIcons.receiptText,
          trailing: selected.isEmpty
              ? null
              : Text(
                  '${{for (final p in parts) p.parentInvoiceId}.length} '
                  'Selected',
                  style: AppText.xs.copyWith(
                    fontWeight: FontWeight.w700,
                    color: Tone.accent,
                  ),
                ),
          children: [
            if (!m.loading && m.bills.isEmpty)
              Text(
                'No pending dues found for this client.',
                style: AppText.sm.copyWith(color: Tone.muted),
              )
            else if (selected.isEmpty && m.bills.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  'Select outstanding invoices to calculate the amount to '
                  'pay.',
                  style: AppText.xs.copyWith(color: Tone.muted),
                ),
              ),
            for (final (i, b) in m.bills.indexed) ...[
              if (i > 0) const Divider(height: 24),
              _DueBillTile(
                bill: b,
                selected: selected,
                onToggleAll: () {
                  final ids = {for (final c in b.components) c.invoiceId};
                  final all = ids.every(selected.contains);
                  setSelected(
                    all ? selected.difference(ids) : selected.union(ids),
                  );
                },
                onToggle: (c) => setSelected(
                  selected.contains(c.invoiceId)
                      ? ({...selected}..remove(c.invoiceId))
                      : {...selected, c.invoiceId},
                ),
              ),
            ],
          ],
        ),
        if (parts.isNotEmpty) ...[
          _gap,
          FormCard(
            title: 'Payment Details',
            icon: LucideIcons.calendar,
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: busy
                    ? null
                    : () async {
                        final now = DateTime.now();
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: d['date'] as DateTime,
                          firstDate: DateTime(now.year - 5),
                          lastDate: now,
                        );
                        if (picked != null) draft.set('date', picked);
                      },
                child: InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Payment Date',
                    suffixIcon: Icon(LucideIcons.calendar, size: 18),
                  ),
                  child: Text(
                    DateFormat('dd MMM yyyy').format(d['date'] as DateTime),
                    style: AppText.sm.copyWith(color: Tone.ink),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'This date will be used for the receipt and transaction '
                'report.',
                style: AppText.xs.copyWith(color: Tone.muted),
              ),
            ],
          ),
          if (m.balance > 0) ...[
            _gap,
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.emerald50,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFA7F3D0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  CheckRow(
                    label: 'Apply Credit / Advance',
                    subtitle: '${money2(m.balance)} available',
                    value: d['useCredit'] == true,
                    onChanged: (v) =>
                        setAdvance({'useCredit': v, 'requested': null}),
                  ),
                  if (d['useCredit'] == true) ...[
                    if (groups.length > 1) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final k in groups.keys)
                            ChoiceChipX(
                              label: 'Apply - ${entityName(k)}',
                              selected: advance.target == k,
                              onTap: () =>
                                  setAdvance({'target': k, 'requested': null}),
                            ),
                          ChoiceChipX(
                            label: groups.length == 2
                                ? 'Apply - Both Entities'
                                : 'Apply - All Entities',
                            selected: advance.target == 'both',
                            onTap: () => setAdvance({
                              'target': 'both',
                              'requested': null,
                            }),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 10),
                    AppInput(
                      key: ValueKey('adv-$epoch'),
                      label: 'Advance amount',
                      numeric: true,
                      prefixText: '₹ ',
                      enabled: advance.target != null && !busy,
                      initialValue:
                          (d['requested'] as String?) ??
                          advance.maximum.toString(),
                      onChanged: (v) => draft.setAll({
                        'requested': v,
                        'payments': {
                          for (final e in payments.entries)
                            e.key: DuePayment(
                              sourceId: e.value.sourceId,
                              modeId: e.value.modeId,
                            ),
                        },
                        '_error': null,
                      }),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      advance.error ??
                          '${money2(advance.amount)} will be used from '
                              'advance balance.',
                      style: AppText.xs.copyWith(
                        color: advance.error != null
                            ? Tone.negative
                            : AppColors.emerald700,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
          _gap,
          FormCard(
            title: 'Payments',
            icon: LucideIcons.banknote,
            children: [
              for (final (i, row) in clearance.rows.indexed) ...[
                if (i > 0) const Divider(height: 24),
                _PaymentRow(
                  row: row,
                  bill: m.bills.firstWhere(
                    (b) => b.id == row.part.parentInvoiceId,
                    orElse: () => m.bills.first,
                  ),
                  money: m,
                  inputKey: 'pay-${row.part.invoiceId}-$epoch',
                  enabled: !busy,
                  onPick: (sid) => draft.setAll({
                    'payments': {
                      ...payments,
                      row.part.invoiceId: m.hasSources
                          ? row.payment.copyWith(sourceId: sid)
                          : row.payment.copyWith(modeId: sid),
                    },
                    '_error': null,
                  }),
                  onAmount: (v) => draft.setAll({
                    'payments': {
                      ...payments,
                      row.part.invoiceId: row.payment.copyWith(amount: v),
                    },
                    '_error': null,
                  }),
                ),
              ],
              _gap,
              AppInput(
                label: 'Transaction Reference (optional)',
                hint: 'One reference for these payments',
                maxLength: 100,
                initialValue: d['ref'] as String,
                onChanged: (v) => draft.set('ref', v),
              ),
            ],
          ),
          _gap,
          _Totals(
            rows: [
              (
                'Selected outstanding due',
                '+${money2(selectedTotal)}',
                AppColors.amber600,
              ),
              if (advance.amount > 0)
                (
                  'Advance Applied',
                  '−${money2(advance.amount)}',
                  AppColors.emerald700,
                ),
              (
                'Clearing ${money2(clearance.totalClearing)}',
                'Remaining due ${money2(clearance.remainingDue)}',
                Tone.muted,
              ),
              (
                'Grand total (to pay)',
                money2(clearance.externalTotal),
                Tone.ink,
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _DueBillTile extends StatelessWidget {
  const _DueBillTile({
    required this.bill,
    required this.selected,
    required this.onToggleAll,
    required this.onToggle,
  });

  final DueBill bill;
  final Set<int> selected;
  final VoidCallback onToggleAll;
  final ValueChanged<DueComponent> onToggle;

  @override
  Widget build(BuildContext context) {
    final parts = bill.components;
    final count = parts.where((c) => selected.contains(c.invoiceId)).length;
    final all = parts.isNotEmpty && count == parts.length;
    final many = parts.length > 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    money2(bill.balanceDue),
                    style: AppText.base.copyWith(
                      fontWeight: FontWeight.w800,
                      color: Tone.ink,
                    ),
                  ),
                  if (count > 0)
                    Text(
                      '$count of ${parts.length} selected',
                      style: AppText.xs.copyWith(color: Tone.muted),
                    ),
                  const SizedBox(height: 2),
                  Text(
                    [
                      if (bill.createdAt != null)
                        DateFormat('dd MMM yyyy').format(bill.createdAt!),
                      bill.numbers,
                    ].join(' · '),
                    style: AppText.xs.copyWith(color: Tone.accent),
                  ),
                  if (bill.bookingNumber != null)
                    Text(
                      'Appointment ID : #${bill.bookingNumber}',
                      style: AppText.xs.copyWith(color: Tone.accent),
                    ),
                  if (bill.petName != null)
                    Text(
                      'Pet(s) : ${bill.petName}',
                      style: AppText.xs.copyWith(color: Tone.body),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            all
                ? AppButton.negative(
                    label: many ? 'Remove All' : 'Remove',
                    size: AppButtonSize.small,
                    icon: LucideIcons.x,
                    onPressed: onToggleAll,
                  )
                : AppButton.positive(
                    label: many ? 'Apply All' : 'Apply',
                    size: AppButtonSize.small,
                    icon: LucideIcons.check,
                    onPressed: onToggleAll,
                  ),
          ],
        ),
        if (many)
          for (final c in parts)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: OptionTile(
                label: c.displayName,
                subtitle: [
                  if ((c.invoiceNumber ?? '').isNotEmpty) '#${c.invoiceNumber}',
                  money2(c.balanceDue),
                ].join(' · '),
                icon: LucideIcons.building2,
                selected: selected.contains(c.invoiceId),
                onTap: () => onToggle(c),
              ),
            ),
      ],
    );
  }
}

class _PaymentRow extends StatelessWidget {
  const _PaymentRow({
    required this.row,
    required this.bill,
    required this.money,
    required this.inputKey,
    required this.enabled,
    required this.onPick,
    required this.onAmount,
  });

  final ClearanceRow row;
  final DueBill bill;
  final ClientMoney money;
  final String inputKey;
  final bool enabled;
  final ValueChanged<int> onPick;
  final ValueChanged<String> onAmount;

  @override
  Widget build(BuildContext context) {
    final c = row.part;
    final number = (c.invoiceNumber ?? bill.invoiceNumber).replaceFirst(
      '#',
      '',
    );
    final advanceOnly = row.capacity == 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '#$number',
                    style: AppText.sm.copyWith(
                      fontWeight: FontWeight.w700,
                      color: Tone.ink,
                    ),
                  ),
                  Text(
                    [
                      if (bill.createdAt != null)
                        DateFormat('dd MMM yyyy').format(bill.createdAt!),
                      c.displayName,
                    ].join(' · '),
                    style: AppText.xs.copyWith(color: Tone.muted),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text('Due', style: AppText.xs.copyWith(color: Tone.muted)),
                Text(
                  money2(c.balanceDue),
                  style: AppText.sm.copyWith(
                    fontWeight: FontWeight.w700,
                    color: Tone.negative,
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (advanceOnly)
          Text(
            'Settled from the advance balance.',
            style: AppText.xs.copyWith(color: AppColors.emerald700),
          )
        else ...[
          _SourcePicker(
            money: money,
            selected: money.hasSources
                ? row.payment.sourceId
                : row.payment.modeId,
            entityId: c.billingEntityId,
            onPick: onPick,
          ),
          const SizedBox(height: 8),
          AppInput(
            key: ValueKey(inputKey),
            label: 'Payment amount for #$number',
            numeric: true,
            prefixText: '₹ ',
            enabled: enabled,
            initialValue: row.input,
            onChanged: onAmount,
          ),
        ],
        const SizedBox(height: 6),
        Row(
          children: [
            if (row.advance > 0)
              Expanded(
                child: Text(
                  'Advance applied ${money2(row.advance)}',
                  style: AppText.xs.copyWith(
                    fontWeight: FontWeight.w600,
                    color: AppColors.emerald700,
                  ),
                ),
              )
            else
              const Spacer(),
            Text(
              'Remaining due ${money2(row.remainingDue)}',
              style: AppText.xs.copyWith(color: Tone.muted),
            ),
          ],
        ),
        if (row.error != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              row.error!,
              style: AppText.xs.copyWith(color: Tone.negative),
            ),
          ),
      ],
    );
  }
}

// ── Shared bits ─────────────────────────────────────────────────────────

const _gap = SizedBox(height: 16);

class _Totals extends StatelessWidget {
  const _Totals({required this.rows});
  final List<(String, String, Color?)> rows;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: Tone.hairline),
    ),
    child: Column(
      children: [
        for (final (i, (label, value, color)) in rows.indexed)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: AppText.sm.copyWith(color: color ?? Tone.body),
                  ),
                ),
                Text(
                  value,
                  style: AppText.sm.copyWith(
                    fontWeight: i == rows.length - 1
                        ? FontWeight.w800
                        : FontWeight.w600,
                    color: color ?? Tone.ink,
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}

class RetryNote extends StatelessWidget {
  const RetryNote({super.key, required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 16),
    padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
    decoration: BoxDecoration(
      color: AppColors.red50,
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: const Color(0xFFFECACA)),
    ),
    child: Row(
      children: [
        Expanded(
          child: Text(
            message,
            style: AppText.sm.copyWith(color: const Color(0xFFB91C1C)),
          ),
        ),
        AppButton.negative(label: 'Retry', onPressed: onRetry),
      ],
    ),
  );
}

extension on String {
  String get ifEmptyDash => isEmpty ? '-' : this;
}
