import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_dropdown.dart';
import '../../core/widgets/app_input.dart';
import '../checkout/checkout_widgets.dart' show formatAmount;
import '../clients/clients_widgets.dart';
import '../session/session_store.dart';
import 'returns_api.dart';
import 'returns_screen.dart' show openClientReturn, openSupplierReturn;
import 'returns_store.dart';

/// New Sales Return (`CreateClientReturnDrawer`) and New Return to
/// Supplier (`CreateReturnToVendorDrawer`), each one sheet.

const _gap = SizedBox(height: 16);
final _date = DateFormat('dd MMM yyyy');
String _day(DateTime? d) => d == null ? '—' : _date.format(d.toLocal());
String _qty(double v) =>
    v == v.roundToDouble() ? '${v.toInt()}' : v.toStringAsFixed(3);

Future<DateTime?> _pickDate(
  BuildContext context,
  DateTime initial, {
  DateTime? first,
}) {
  final today = DateTime.now();
  final from = first ?? DateTime(today.year - 5);
  return showDatePicker(
    context: context,
    initialDate: initial.isBefore(from) ? from : initial,
    firstDate: from,
    lastDate: today,
  );
}

/// An outlined date field (the web's date button).
class _DateButton extends StatelessWidget {
  const _DateButton({
    required this.label,
    required this.text,
    required this.onTap,
    this.onClear,
  });
  final String label;
  final String text;
  final VoidCallback? onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(label, style: AppText.sm.copyWith(color: AppColors.slate600)),
      const SizedBox(height: 6),
      OutlinedButton.icon(
        onPressed: onTap,
        icon: const Icon(LucideIcons.calendarDays, size: 16),
        label: Row(
          children: [
            Expanded(child: Text(text)),
            if (onClear != null)
              GestureDetector(
                onTap: onClear,
                child: const Icon(
                  LucideIcons.x,
                  size: 16,
                  color: AppColors.slate400,
                ),
              ),
          ],
        ),
        style: OutlinedButton.styleFrom(
          alignment: Alignment.centerLeft,
          foregroundColor: AppColors.slate900,
          minimumSize: const Size.fromHeight(46),
          side: const BorderSide(color: AppColors.gray300),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    ],
  );
}

/// Small grey caption.
Text _note(String t) =>
    Text(t, style: AppText.sm.copyWith(color: AppColors.slate500));

/// Red message box with optional buttons.
class _Alert extends StatelessWidget {
  const _Alert(this.text, {this.actions = const []});
  final String text;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 16),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppColors.red50,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: const Color(0xFFFECACA)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(text, style: AppText.sm.copyWith(color: const Color(0xFFB91C1C))),
        if (actions.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: actions),
        ],
      ],
    ),
  );
}

Widget _spinner(String label) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 16),
  child: Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      const SizedBox(
        width: 18,
        height: 18,
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
      const SizedBox(width: 10),
      Text(label, style: AppText.sm.copyWith(color: AppColors.slate500)),
    ],
  ),
);

// ── New Sales Return ────────────────────────────────────────────────────

void openClientReturnSheet(BuildContext context, WidgetRef ref) {
  // Keep the form while the sheet is open: nothing watches it until
  // the sheet builds, and an unwatched form is cleared.
  final keep = ref.listenManual(clientReturnForm, (_, _) {});
  ref.read(clientReturnForm.notifier).open();
  final nav = Navigator.of(context);
  final list = ref.read(returnsStore.notifier);
  showFormSheet<void>(
    context,
    title: 'Customer Return',
    subtitle: 'Select an invoice, then tick what is being returned',
    icon: LucideIcons.cornerUpLeft,
    canvas: true,
    body: (_) => const _ClientReturnBody(),
    footer: (sheet) => Consumer(
      builder: (context, ref, _) {
        final f = ref.watch(clientReturnForm);
        final store = ref.read(clientReturnForm.notifier);
        final can = _canCreate(ref);
        final why = f.blocker;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (why.isNotEmpty && f.invoice != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  why,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.xs.copyWith(color: const Color(0xFFB91C1C)),
                ),
              ),
            Row(
              children: [
                Expanded(
                  child: AppButton.negative(
                    label: 'Cancel',
                    expand: true,
                    onPressed: f.locked
                        ? null
                        : () => Navigator.of(sheet).pop(),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: AppButton.positive(
                    label: f.submitting ? 'Processing…' : 'Process Return',
                    expand: true,
                    onPressed: !can || f.disabled || why.isNotEmpty
                        ? null
                        : () async {
                            final r = await store.submit();
                            if (r == null || !sheet.mounted) return;
                            Navigator.of(sheet).pop();
                            list.reload();
                            if (r.id > 0 && nav.mounted) {
                              openClientReturn(nav.context, r.id, r.number);
                            }
                          },
                  ),
                ),
              ],
            ),
          ],
        );
      },
    ),
  ).whenComplete(keep.close);
}

bool _canCreate(WidgetRef ref) {
  final s = ref.watch(sessionStore);
  return s.can('inventory.stock.view') && s.can('inventory.stock.adjust');
}

class _ClientReturnBody extends ConsumerWidget {
  const _ClientReturnBody();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final f = ref.watch(clientReturnForm);
    final store = ref.read(clientReturnForm.notifier);
    final inv = f.invoice;
    final picked = f.eligibility;
    final can = _canCreate(ref);
    final chosen = inv?.id ?? picked?.id;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!can)
          const _Alert(
            'You need inventory viewing and stock adjustment permissions to '
            'create a customer return.',
          ),
        FormCard(
          title: 'Original Invoice',
          icon: LucideIcons.receiptText,
          children: [
            AppDropdown<int>(
              label: 'Original Invoice',
              required: true,
              hint: 'Search invoice',
              icon: LucideIcons.receiptText,
              enabled: !f.disabled && can,
              value: chosen,
              options: [
                if (chosen != null) DropOption(chosen, _invoiceLabel(f)),
              ],
              picker: (context) => _pickInvoice(context, ref, chosen),
              onChanged: (id) {
                final o = ref
                    .read(clientReturnForm)
                    .options
                    .where((o) => o.id == id)
                    .firstOrNull;
                if (o != null && o.id != chosen) store.selectInvoice(o);
              },
            ),
            _gap,
            _DateButton(
              label: 'Return Date',
              text: _day(f.returnDate),
              onTap: f.disabled
                  ? null
                  : () async {
                      final d = await _pickDate(
                        context,
                        f.returnDate,
                        first: inv?.issueDate ?? picked?.issueDate,
                      );
                      if (d != null) store.setDate(d);
                    },
            ),
            const SizedBox(height: 12),
            _note(
              'All parts and labour on the invoice load automatically. '
              'Already-returned quantities and amounts are excluded.',
            ),
            if (inv != null) ...[_gap, _Facts(f: f)],
            if (picked != null &&
                !f.checking &&
                f.eligibilityError == null) ...[
              _gap,
              Row(
                children: [
                  Expanded(child: _note('Available For Refund/Credit Note')),
                  Text(
                    formatAmount(f.funding.totalAvailable),
                    style: AppText.sm.copyWith(
                      fontWeight: FontWeight.w700,
                      color: Tone.ink,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
        _gap,
        if ((f.error ?? f.eligibilityError) != null)
          _Alert(
            (f.error ?? f.eligibilityError)!,
            actions: [
              if (!f.recoveryRequired &&
                  f.eligibilityError != null &&
                  inv != null)
                AppButton.negative(
                  label: 'Recheck Eligibility',
                  size: AppButtonSize.small,
                  onPressed: f.checking ? null : store.checkEligibility,
                ),
              if (f.recoveryRequired)
                AppButton.negative(
                  label: f.recovering ? 'Refreshing…' : 'Refresh Invoice',
                  size: AppButtonSize.small,
                  onPressed: f.recovering ? null : store.recover,
                ),
            ],
          ),
        if (f.loadingInvoice) _spinner('Loading invoice items…'),
        if (inv != null && f.eligibleItems.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: _note(
              f.advanceOnly
                  ? 'All items have already been returned. You can refund '
                        'the remaining applied advance below; stock will not '
                        'change.'
                  : 'This invoice has no eligible returnable items.',
            ),
          ),
        for (final service in [false, true])
          if (f.eligibleItems.where((i) => i.service == service).toList()
              case final items when items.isNotEmpty) ...[
            _ItemGroup(f: f, service: service, items: items),
            _gap,
          ],
        _TotalCard(f: f),
        _gap,
        FormCard(
          title: 'Reason',
          icon: LucideIcons.messageSquareText,
          children: [
            AppDropdown<String>(
              label: 'Reason To Return',
              required: true,
              hint: 'Select the reason',
              enabled: !f.disabled,
              value: f.reason.isEmpty ? null : f.reason,
              options: [for (final r in clientReturnReasons) _reasonOption(r)],
              onChanged: store.setReason,
            ),
            _gap,
            AppInput(
              label: 'Notes',
              hint: 'Additional notes...',
              maxLines: 3,
              enabled: !f.disabled,
              initialValue: f.notes,
              onChanged: store.setNotes,
            ),
          ],
        ),
        _gap,
        _RefundMethod(f: f),
        if (f.action == ReturnAction.cashRefund &&
            f.funding.advanceAvailable > 0) ...[
          _gap,
          _AdvanceCard(f: f),
        ],
        if (f.action == ReturnAction.cashRefund) ...[_gap, _PayThrough(f: f)],
        if (f.hasProducts) ...[
          _gap,
          FormCard(
            title: 'Part Stock Handling',
            icon: LucideIcons.packageCheck,
            children: [
              OptionTile(
                label: 'Re-Add Stock To Original Batch',
                icon: LucideIcons.packagePlus,
                selected: f.restockSellable,
                onTap: () => store.setRestock(true),
              ),
              const SizedBox(height: 8),
              OptionTile(
                label: 'Mark Parts As Damaged',
                icon: LucideIcons.packageX,
                selected: !f.restockSellable,
                onTap: () => store.setRestock(false),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// "#INV-90 · Client" for the chosen invoice (`renderInvoice`).
String _invoiceLabel(ClientReturnForm f) {
  final inv = f.invoice, e = f.eligibility;
  final number = (inv?.number ?? e?.number ?? '').replaceFirst('#', '');
  final client = inv?.clientName.isNotEmpty == true
      ? inv!.clientName
      : e?.clientName ?? '';
  return ['#$number', if (client.isNotEmpty) client].join(' · ');
}

DropOption<int> _invoiceOption(EligibleInvoice o) => DropOption(
  o.id,
  [
    '#${o.number.replaceFirst('#', '')}',
    if (o.clientName.isNotEmpty) o.clientName,
  ].join(' · '),
  icon: LucideIcons.receiptText,
  subtitle: [
    if (o.bookingId.isNotEmpty) 'Appt #${o.bookingId}',
    _day(o.issueDate),
    if (o.total != null) formatAmount(o.total!),
  ].join(' · '),
);

/// The invoice picker: the shared picker sheet, fed by the server search.
Future<int?> _pickInvoice(
  BuildContext context,
  WidgetRef ref,
  int? chosen,
) async {
  final store = ref.read(clientReturnForm.notifier);
  PickerFeed<int> feedOf(ClientReturnForm f) => PickerFeed(
    options: [for (final o in f.options) _invoiceOption(o)],
    loading: f.searching || f.search.trim() != f.searched,
    error: f.searchError,
    hasMore: f.hasMoreOptions,
    loadingMore: f.loadingMore,
  );
  // Each open starts from the unfiltered list (the search box is empty).
  final now = ref.read(clientReturnForm);
  if (now.search.isNotEmpty) {
    store.setSearch('');
  } else if (now.searchError != null) {
    store.retrySearch();
  }
  final feed = ValueNotifier(feedOf(ref.read(clientReturnForm)));
  final sub = ref.listenManual(
    clientReturnForm,
    (_, f) => feed.value = feedOf(f),
  );
  try {
    final o = await showAppPicker<int>(
      context,
      title: 'Original Invoice',
      options: const [],
      selected: chosen,
      feed: feed,
      onQuery: store.setSearch,
      onLoadMore: store.loadMoreInvoices,
      onRetry: store.retrySearch,
      searchHint: 'Search invoice no., customer...',
      emptyText: 'No matching billing invoices',
    );
    return o?.value;
  } finally {
    sub.close();
    feed.dispose();
  }
}

/// How the invoice was paid (`paidViaDetails`).
String _paidVia(ClientReturnForm f) {
  const advanceNames = {
    'advance',
    'advance amount',
    'advance payment',
    'customer advance',
    'credit note',
    'credit',
    'advance / credit',
  };
  final advance =
      ((f.facts?.advanceApplied ?? f.eligibility?.creditApplied ?? 0) * 100)
          .round();
  final methods = <String, ({String label, int? amount})>{};
  for (final p
      in f.facts?.payments ?? const <({String method, double? amount})>[]) {
    final method = p.method.trim();
    final isAdvance = advanceNames.contains(method.toLowerCase());
    if (isAdvance && advance > 0) continue;
    final amount = p.amount == null ? null : (p.amount! * 100).round();
    if (amount != null && amount <= 0) continue;
    final label = isAdvance ? 'Advance' : method;
    final key = label.toLowerCase();
    final prev = methods[key];
    methods[key] = (
      label: prev?.label ?? label,
      amount: amount == null || (prev != null && prev.amount == null)
          ? null
          : (prev?.amount ?? 0) + amount,
    );
  }
  if (!methods.keys.any((k) => k != 'advance')) {
    final fallback = {
      for (final m in f.eligibility?.paymentModes ?? const <String>[])
        if (m.trim().isNotEmpty &&
            !advanceNames.contains(m.trim().toLowerCase()))
          m.trim(),
    };
    final paid = f.eligibility?.paidAmount;
    for (final label in fallback) {
      methods[label.toLowerCase()] = (
        label: label,
        amount: fallback.length == 1 && paid != null && paid > 0
            ? (paid * 100).round()
            : null,
      );
    }
  }
  if (advance > 0) methods['advance'] = (label: 'Advance', amount: advance);
  return methods.values
      .map(
        (m) => m.amount == null
            ? m.label
            : '${m.label}(${formatAmount(m.amount! / 100)})',
      )
      .join(', ');
}

class _Facts extends StatelessWidget {
  const _Facts({required this.f});
  final ClientReturnForm f;

  @override
  Widget build(BuildContext context) {
    final inv = f.invoice!;
    final pet = (f.facts?.petName.isNotEmpty ?? false)
        ? f.facts!.petName
        : f.eligibility?.petName ?? '';
    Widget fact(String label, String value) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppText.xs.copyWith(color: AppColors.slate500)),
          const SizedBox(height: 2),
          Text(
            value.isEmpty ? '—' : value,
            style: AppText.sm.copyWith(
              fontWeight: FontWeight.w600,
              color: Tone.ink,
            ),
          ),
        ],
      ),
    );
    final paid = _paidVia(f);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.slate100.withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              fact(
                'Customer',
                inv.clientName.isNotEmpty
                    ? inv.clientName
                    : f.eligibility?.clientName ?? '',
              ),
              fact('Invoice Date', _day(inv.issueDate)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              fact('Vehicle', pet),
              fact('Billing Entity', f.facts?.entity ?? ''),
            ],
          ),
          const SizedBox(height: 12),
          Row(children: [fact('Paid Via', paid)]),
        ],
      ),
    );
  }
}

/// Products or services on the invoice, each tickable.
class _ItemGroup extends ConsumerWidget {
  const _ItemGroup({
    required this.f,
    required this.service,
    required this.items,
  });
  final ClientReturnForm f;
  final bool service;
  final List<ReturnInvoiceItem> items;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.read(clientReturnForm.notifier);
    final picked = items.where((i) => f.lineOf(i.detailId) != null).length;
    return FormCard(
      title: service ? 'Labour on This Invoice' : 'Parts on This Invoice',
      icon: service ? LucideIcons.stethoscope : LucideIcons.package,
      children: [
        CheckRow(
          label: service ? 'Select All Labour' : 'Select All Parts',
          value: picked == items.length,
          onChanged: (v) => store.toggleGroup(items, v),
        ),
        for (final i in items) ...[
          const SizedBox(height: 10),
          _ItemTile(f: f, item: i),
        ],
      ],
    );
  }
}

class _ItemTile extends ConsumerWidget {
  const _ItemTile({required this.f, required this.item});
  final ClientReturnForm f;
  final ReturnInvoiceItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.read(clientReturnForm.notifier);
    final line = f.lineOf(item.detailId);
    final shown = line ?? newReturnLine(item);
    final max = item.maxFor(shown.batchId);
    final fact = f.facts?.lines[item.detailId];
    final gstFree = f.facts?.gst == false;
    final base = (fact?.total ?? 0) - (fact?.tax ?? 0);
    final gst =
        fact?.taxRate ??
        (f.facts?.gst == true && fact?.tax != null && base > 0
            ? (fact!.tax! * 10000 / base).round() / 100
            : null);
    final batches = item.restorableBatches;
    final batch = item.batches.where((b) => b.id == shown.batchId).firstOrNull;
    final on = line != null;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: on ? const Color(0xFFF5F6FF) : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: on ? AppColors.primary.withValues(alpha: 0.35) : Tone.hairline,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CheckRow(
            label: item.name,
            subtitle: [
              if ((fact?.sku ?? '').isNotEmpty) fact!.sku,
              'Rate ${formatAmount(fact?.rate ?? item.unitRefund)}',
              gst == 0 || gstFree
                  ? 'GST Exempt'
                  : gst != null
                  ? 'GST ${_qty(gst)}%'
                  : 'GST —',
            ].join(' · '),
            value: on,
            onChanged: (v) => store.toggleItem(item, v),
          ),
          if (!item.service && item.batchRequired) ...[
            const SizedBox(height: 8),
            if (!on || f.disabled || batches.length <= 1)
              Align(
                alignment: Alignment.centerLeft,
                child: Pill(
                  'Batch ${batch?.number ?? '—'}',
                  fg: AppColors.slate600,
                  bg: AppColors.slate100,
                ),
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final b in batches)
                    ChoiceChipX(
                      label: b.number,
                      selected: b.id == shown.batchId,
                      onTap: () => store.setBatch(item, b.id),
                    ),
                ],
              ),
          ],
          if (on) ...[
            const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: AppInput(
                    key: ValueKey('qty-${item.detailId}-${shown.batchId}'),
                    label: 'Return Qty (Of ${_qty(max)})',
                    numeric: true,
                    enabled: !f.disabled,
                    initialValue: shown.quantity,
                    onChanged: (v) => store.setQuantity(item.detailId, v),
                  ),
                ),
                if (item.service) ...[
                  const SizedBox(width: 10),
                  Expanded(
                    child: AppInput(
                      key: ValueKey('price-${item.detailId}'),
                      label:
                          'Refund Price (Of ${formatAmount(item.unitRefund)})',
                      numeric: true,
                      prefixText: '₹ ',
                      enabled: !f.disabled && f.action != ReturnAction.noRefund,
                      initialValue: shown.unitRefund ?? _qty(item.unitRefund),
                      onChanged: (v) => store.setServicePrice(item.detailId, v),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: Text(
                'Refund ${formatAmount(f.linePaise(line, item) / 100)}',
                style: AppText.sm.copyWith(
                  fontWeight: FontWeight.w700,
                  color: Tone.ink,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TotalCard extends StatelessWidget {
  const _TotalCard({required this.f});
  final ClientReturnForm f;

  @override
  Widget build(BuildContext context) {
    final none = f.action == ReturnAction.noRefund;
    final untaxed =
        f.lines.isNotEmpty &&
        f.lines.every((l) {
          if (f.facts?.gst == false) return true;
          final d = f.facts?.lines[l.detailId];
          return d?.taxRate == 0 || d?.tax == 0;
        });
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFEEF2FF).withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Total Refund To Customer',
                  style: AppText.sm.copyWith(
                    fontWeight: FontWeight.w600,
                    color: Tone.ink,
                  ),
                ),
              ),
              Text(
                formatAmount(f.settlement),
                style: AppText.xl.copyWith(
                  fontWeight: FontWeight.w700,
                  color: Tone.ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            f.advanceOnly
                ? 'Applied advance · ${formatAmount(f.advanceOnlyPaise / 100)}'
                : 'Parts · ${formatAmount(none ? 0 : f.productPaise / 100)}'
                      '    Labour · '
                      '${formatAmount(none ? 0 : f.servicePaise / 100)}',
            style: AppText.sm.copyWith(color: AppColors.slate500),
          ),
          if (untaxed) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFE0F2FE),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    LucideIcons.info,
                    size: 16,
                    color: Color(0xFF075985),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'The items being returned are not taxed, so no GST is '
                      'reversed.',
                      style: AppText.sm.copyWith(
                        color: const Color(0xFF075985),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RefundMethod extends ConsumerWidget {
  const _RefundMethod({required this.f});
  final ClientReturnForm f;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.read(clientReturnForm.notifier);
    return FormCard(
      title: 'Refund Method',
      icon: LucideIcons.wallet,
      children: [
        Row(
          children: [
            for (final (i, a) in ReturnAction.values.indexed) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: Opacity(
                  opacity: f.actionAllowed(a) && !f.disabled ? 1 : 0.45,
                  child: ChoiceChipX(
                    label: a.label,
                    selected: f.action == a,
                    onTap: () => store.setAction(a),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 12),
        _note(switch (f.action) {
          ReturnAction.cashRefund =>
            'Money goes back to the customer. Choose the payment mode below.',
          ReturnAction.creditNote =>
            'The return amount is added to the customer’s advance balance as '
                'credit.',
          ReturnAction.noRefund =>
            'The returned items are recorded with no refund or credit.',
        }),
      ],
    );
  }
}

class _AdvanceCard extends ConsumerWidget {
  const _AdvanceCard({required this.f});
  final ClientReturnForm f;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fund = f.funding;
    Widget line(String a, String b, {bool bold = false}) => Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              a,
              style: AppText.xs.copyWith(
                color: AppColors.slate600,
                fontWeight: bold ? FontWeight.w700 : null,
              ),
            ),
          ),
          Text(
            b,
            style: AppText.xs.copyWith(
              color: AppColors.slate600,
              fontWeight: bold ? FontWeight.w700 : null,
            ),
          ),
        ],
      ),
    );
    return FormCard(
      title: 'Applied Advance',
      icon: LucideIcons.piggyBank,
      children: [
        CheckRow(
          label:
              'Include Applied Advance — ${formatAmount(fund.advanceAvailable)}',
          subtitle: f.advanceOnly
              ? 'Refund the full remaining applied advance without returning '
                    'items again.'
              : 'The full applied advance is included when selected. The '
                    'return value must cover this amount.',
          value: f.includeAdvance,
          onChanged: ref.read(clientReturnForm.notifier).setIncludeAdvance,
        ),
        if (f.includeAdvance && fund.error.isEmpty) ...[
          const SizedBox(height: 6),
          line('Applied advance refund', formatAmount(fund.advance)),
          line('Regular payment refund', formatAmount(fund.regular)),
          line('Total refund', formatAmount(f.settlement), bold: true),
        ],
      ],
    );
  }
}

/// "Pay refund through": one row per source (or payment mode).
class _PayThrough extends ConsumerWidget {
  const _PayThrough({required this.f});
  final ClientReturnForm f;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.read(clientReturnForm.notifier);
    final o = f.refundOptions;
    final byMode = o?.byMode ?? false;
    final usable =
        o != null && (byMode ? o.modes.isNotEmpty : o.sources.isNotEmpty);
    return FormCard(
      title: 'Pay Refund Through',
      icon: LucideIcons.handCoins,
      children: [
        if (f.sourcesLoading) _spinner('Loading payment sources…'),
        if (f.sourcesError != null)
          _Alert(
            f.sourcesError!,
            actions: [
              AppButton.negative(
                label: 'Retry',
                size: AppButtonSize.small,
                onPressed: f.disabled ? null : store.loadSources,
              ),
            ],
          ),
        for (final (i, r) in f.rows.indexed) ...[
          if (i > 0) const SizedBox(height: 12),
          _RefundRowView(f: f, row: r, index: i, enabled: usable),
        ],
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            AppButton.negative(
              label: 'Add Payment Mode',
              icon: LucideIcons.plus,
              size: AppButtonSize.small,
              onPressed:
                  f.disabled ||
                      !usable ||
                      f.rows.length >=
                          (f.paymentSlots < 100 ? f.paymentSlots : 100)
                  ? null
                  : store.addRow,
            ),
            AppButton.negative(
              label: 'Fill Remaining',
              size: AppButtonSize.small,
              onPressed: f.disabled || f.totalPaise <= 0
                  ? null
                  : store.fillRemaining,
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text.rich(
          TextSpan(
            style: AppText.sm.copyWith(
              color: f.allocatedPaise == f.totalPaise
                  ? const Color(0xFF166534)
                  : AppColors.slate500,
            ),
            children: [
              TextSpan(
                text: formatAmount(f.allocatedPaise / 100),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              TextSpan(text: ' of ${formatAmount(f.settlement)} allocated'),
            ],
          ),
        ),
        const SizedBox(height: 8),
        _note(
          'One refund receipt is issued for each payment mode.'
          '${byMode ? '' : ' The selected source determines which entity '
                    'pays the money out.'}',
        ),
      ],
    );
  }
}

class _RefundRowView extends ConsumerWidget {
  const _RefundRowView({
    required this.f,
    required this.row,
    required this.index,
    required this.enabled,
  });
  final ClientReturnForm f;
  final RefundRow row;
  final int index;
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.read(clientReturnForm.notifier);
    final o = f.refundOptions;
    final byMode = o?.byMode ?? false;
    bool usedElsewhere(int id) =>
        f.rows.any((x) => x.id != row.id && x.sourceId == id);
    final options = <DropOption<int>>[
      if (o != null && byMode)
        for (final m in o.modes)
          if (!usedElsewhere(m.id)) DropOption(m.id, m.name),
      if (o != null && !byMode)
        for (final s in o.sources)
          if (!usedElsewhere(s.id))
            DropOption(s.id, s.label, subtitle: s.entityName),
    ];
    final entity = o?.sources
        .where((s) => s.id == row.sourceId)
        .firstOrNull
        ?.entityName;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              flex: 3,
              child: AppDropdown<int>(
                label: 'Payment ${index + 1}',
                required: true,
                hint: byMode ? 'Select payment mode' : 'Select payment source',
                enabled: enabled && !f.disabled,
                value: row.sourceId,
                options: options,
                onChanged: (v) => store.setRowSource(row.id, v),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: AppInput(
                // Auto rows follow the total; typing makes them fixed.
                key: ValueKey(
                  'refund-${row.id}-${row.auto ? f.rowPaise(row) : 'fixed'}',
                ),
                label: 'Amount',
                numeric: true,
                prefixText: '₹ ',
                enabled: !f.disabled,
                initialValue: row.auto
                    ? '${f.rowPaise(row) / 100}'
                    : row.amount,
                onChanged: (v) => store.setRowAmount(row.id, v),
              ),
            ),
            if (f.rows.length > 1)
              IconButton(
                tooltip: 'Remove Payment Mode ${index + 1}',
                onPressed: f.disabled ? null : () => store.removeRow(row.id),
                icon: const Icon(
                  LucideIcons.x,
                  size: 18,
                  color: AppColors.slate400,
                ),
              ),
          ],
        ),
        if (!byMode && entity != null && entity.isNotEmpty) ...[
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: Pill(
              entity,
              fg: index.isOdd ? AppColors.primary : const Color(0xFF164E63),
              bg: index.isOdd
                  ? const Color(0xFFEEF2FF)
                  : const Color(0xFFCFFAFE),
            ),
          ),
        ],
      ],
    );
  }
}

// ── New Return to Supplier ──────────────────────────────────────────────

void openSupplierReturnSheet(BuildContext context, WidgetRef ref) {
  // Keep the form while the sheet is open: nothing watches it until
  // the sheet builds, and an unwatched form is cleared.
  final keep = ref.listenManual(supplierReturnForm, (_, _) {});
  ref.read(supplierReturnForm.notifier).open();
  final nav = Navigator.of(context);
  final list = ref.read(returnsStore.notifier);
  showFormSheet<void>(
    context,
    title: 'Return To Supplier',
    subtitle: 'Garage → Supplier · Outward stock return (RTV)',
    icon: LucideIcons.cornerUpRight,
    canvas: true,
    body: (_) => const _SupplierReturnBody(),
    footer: (sheet) => Consumer(
      builder: (context, ref, _) {
        final f = ref.watch(supplierReturnForm);
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'RETURN VALUE',
                    style: AppText.xs.copyWith(
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.5,
                      color: AppColors.slate400,
                    ),
                  ),
                ),
                Text(
                  formatAmount(f.total),
                  style: AppText.lg.copyWith(
                    fontWeight: FontWeight.w700,
                    color: Tone.ink,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: AppButton.negative(
                    label: 'Cancel',
                    expand: true,
                    onPressed: f.saving
                        ? null
                        : () => Navigator.of(sheet).pop(),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: AppButton.positive(
                    label: f.saving ? 'Saving…' : 'Send Return Request',
                    expand: true,
                    onPressed: f.saving
                        ? null
                        : () async {
                            final r = await ref
                                .read(supplierReturnForm.notifier)
                                .submit();
                            if (r == null || !sheet.mounted) return;
                            Navigator.of(sheet).pop();
                            list.reload();
                            if (r.id > 0 && nav.mounted) {
                              openSupplierReturn(nav.context, r.id, r.number);
                            }
                          },
                  ),
                ),
              ],
            ),
          ],
        );
      },
    ),
  ).whenComplete(keep.close);
}

class _SupplierReturnBody extends ConsumerWidget {
  const _SupplierReturnBody();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final f = ref.watch(supplierReturnForm);
    final store = ref.read(supplierReturnForm.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (f.error != null) _Alert(f.error!),
        FormCard(
          title: 'Original GRN',
          icon: LucideIcons.fileInput,
          children: [
            if (f.grnsError != null)
              _Alert(
                f.grnsError!,
                actions: [
                  AppButton.negative(
                    label: 'Retry',
                    size: AppButtonSize.small,
                    onPressed: store.loadGrns,
                  ),
                ],
              ),
            AppDropdown<int>(
              label: 'Original GRN',
              required: true,
              hint: f.grnsLoading ? 'Loading GRNs…' : 'Select GRN',
              searchable: true,
              enabled: !f.saving,
              value: f.grnId,
              emptyText: 'No GRNs found',
              options: [
                for (final g in f.grns)
                  DropOption(g.id, 'GRN-${g.id} · ${g.vendorName}'),
              ],
              onChanged: store.selectGrn,
            ),
            _gap,
            _DateButton(
              label: 'Return Date',
              text: _day(f.returnDate),
              onTap: f.saving
                  ? null
                  : () async {
                      final d = await _pickDate(context, f.returnDate);
                      if (d != null) store.setDate(d);
                    },
            ),
          ],
        ),
        _gap,
        FormCard(
          title: 'Items Being Returned To Supplier',
          icon: LucideIcons.packageMinus,
          children: [
            _note(
              'Pick batches from the original GRN to send back. Stock will be '
              'deducted from your inventory.',
            ),
            const SizedBox(height: 12),
            if (f.grnId == null)
              _note('Select a GRN to load batches.')
            else if (f.batchesLoading)
              _spinner('Loading batches...')
            else if (f.batchesError != null)
              _Alert(
                f.batchesError!,
                actions: [
                  AppButton.negative(
                    label: 'Retry',
                    size: AppButtonSize.small,
                    onPressed: store.retryBatches,
                  ),
                ],
              )
            else if (f.batches.isEmpty)
              _note('No returnable batches found for this GRN.')
            else
              for (final (i, b) in f.batches.indexed) ...[
                if (i > 0) const Divider(height: 24),
                _BatchRow(f: f, batch: b),
              ],
          ],
        ),
        _gap,
        FormCard(
          title: 'Reason',
          icon: LucideIcons.messageSquareText,
          children: [
            AppDropdown<String>(
              label: 'Reason',
              required: true,
              hint: 'Select the reason',
              value: f.reason.isEmpty ? null : f.reason,
              enabled: !f.saving,
              options: [
                for (final r in supplierReturnReasons) _reasonOption(r),
              ],
              onChanged: store.setReason,
            ),
            _gap,
            AppInput(
              label: 'Notes',
              hint: 'Reference, lot info, etc...',
              maxLines: 3,
              enabled: !f.saving,
              onChanged: store.setNotes,
            ),
          ],
        ),
        _gap,
        FormCard(
          title: 'Settlement Method',
          icon: LucideIcons.arrowLeftRight,
          children: [
            // One card per method, so the full name and what it means fit.
            for (final (i, e) in settlementLabels.entries.indexed) ...[
              if (i > 0) const SizedBox(height: 8),
              _SettlementOption(
                code: e.key,
                label: e.value,
                selected: f.settlement == e.key,
                onTap: () => store.setSettlement(e.key),
              ),
            ],
          ],
        ),
        _gap,
        FormCard(
          title: 'Pickup',
          icon: LucideIcons.truck,
          children: [
            _DateButton(
              label: 'Expected Pickup Date',
              text: f.pickupDate == null ? 'Not set' : _day(f.pickupDate),
              onTap: f.saving
                  ? null
                  : () async {
                      final now = DateTime.now();
                      final d = await showDatePicker(
                        context: context,
                        initialDate: f.pickupDate ?? now,
                        firstDate: DateTime(now.year - 1),
                        lastDate: DateTime(now.year + 2),
                      );
                      if (d != null) store.setPickup(d);
                    },
              onClear: f.pickupDate == null || f.saving
                  ? null
                  : () => store.setPickup(null),
            ),
          ],
        ),
      ],
    );
  }
}

class _BatchRow extends ConsumerWidget {
  const _BatchRow({required this.f, required this.batch});
  final SupplierReturnForm f;
  final GrnBatch batch;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final store = ref.read(supplierReturnForm.notifier);
    final typed = f.quantities[batch.batchId] ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          batch.product,
          style: AppText.sm.copyWith(
            fontWeight: FontWeight.w600,
            color: Tone.ink,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          [
            batch.batchNumber,
            if (batch.expiry != null) 'Exp ${_day(batch.expiry)}',
            'Up to ${_qty(batch.returnable)} returnable',
          ].join(' · '),
          style: AppText.xs.copyWith(color: AppColors.slate500),
        ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: AppInput(
                key: ValueKey('rtv-${batch.batchId}-${typed.isEmpty}'),
                label: 'Return Qty',
                numeric: true,
                hint: '0',
                enabled: !f.saving,
                initialValue: typed,
                error: f.overLimit(batch),
                onChanged: (v) => store.setQuantity(batch, v),
              ),
            ),
            const SizedBox(width: 10),
            Padding(
              padding: const EdgeInsets.only(top: 30),
              child: Text(
                formatAmount(f.qtyOf(batch) * batch.rate),
                style: AppText.sm.copyWith(
                  fontWeight: FontWeight.w700,
                  color: Tone.ink,
                ),
              ),
            ),
            if (typed.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 18),
                child: IconButton(
                  tooltip: 'Clear ${batch.product}',
                  onPressed: f.saving
                      ? null
                      : () => store.setQuantity(batch, ''),
                  icon: const Icon(
                    LucideIcons.x,
                    size: 18,
                    color: AppColors.slate400,
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// A return reason with its icon and a line on when to use it.
DropOption<String> _reasonOption(String r) {
  final (icon, hint) = switch (r) {
    'Defective part' => (
      LucideIcons.triangleAlert,
      'Part failed or was faulty',
    ),
    'Wrong part fitted' => (LucideIcons.replace, 'A different part went in'),
    'Part not compatible with vehicle' => (
      LucideIcons.carFront,
      'Does not fit this make or model',
    ),
    'Customer changed mind' => (
      LucideIcons.userRoundX,
      'Customer no longer wants it',
    ),
    'Service not delivered' => (
      LucideIcons.wrench,
      'Billed, but the work was not done',
    ),
    'Customer requested service refund' => (
      LucideIcons.handCoins,
      'Customer unhappy with the work',
    ),
    'Incorrect quantity billed' => (
      LucideIcons.hash,
      'More units billed than used',
    ),
    'Duplicate billing' => (LucideIcons.copy, 'Same item billed twice'),
    'Wrong service done' => (
      LucideIcons.circleX,
      'Different work from what was asked',
    ),
    'Part or service no longer required' => (
      LucideIcons.packageMinus,
      'Not needed for this job any more',
    ),
    'Damaged on receipt' => (LucideIcons.packageX, 'Arrived broken or damaged'),
    'Wrong part shipped' => (
      LucideIcons.replace,
      'Supplier sent a different part',
    ),
    'Not compatible with model' => (
      LucideIcons.carFront,
      'Does not fit the vehicles it was ordered for',
    ),
    'Quality concern' => (
      LucideIcons.shieldAlert,
      'Looks fake, used or below standard',
    ),
    'Excess delivery' => (
      LucideIcons.packagePlus,
      'More units came than were ordered',
    ),
    _ => (LucideIcons.messageSquareText, 'Explain in the notes'),
  };
  return DropOption(r, reasonLabel(r), icon: icon, subtitle: hint);
}

/// A settlement method as a full-width card: icon, name, what it means,
/// and a radio.
class _SettlementOption extends StatelessWidget {
  const _SettlementOption({
    required this.code,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String code;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (icon, hint) = switch (code) {
      'DEBIT_NOTE' => (LucideIcons.fileMinus, 'Supplier owes you · most used'),
      'REPLACEMENT' => (LucideIcons.repeat, 'Supplier sends fresh stock'),
      _ => (LucideIcons.banknote, 'Supplier pays the money back'),
    };
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      decoration: BoxDecoration(
        color: selected ? Tone.selectedWash : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: selected ? Tone.accent : Tone.hairline,
          width: selected ? 1.5 : 1,
        ),
      ),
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
                    icon,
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
                        label,
                        style: AppText.sm.copyWith(
                          fontWeight: FontWeight.w600,
                          color: selected ? Tone.ink : Tone.body,
                        ),
                      ),
                      Text(hint, style: AppText.xs.copyWith(color: Tone.muted)),
                    ],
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
