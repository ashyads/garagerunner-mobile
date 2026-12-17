import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_dropdown.dart';
import '../clients/clients_store.dart' show draftStore;
import '../clients/clients_widgets.dart' show showFormSheet;
import '../invoices/invoice_view_store.dart' show invoiceViewStore;
import '../invoices/invoices_api.dart' show InvoiceEditPreview;
import '../invoices/invoices_store.dart' show invoicesStore;
import 'checkout_entry.dart';
import 'checkout_store.dart';
import 'checkout_widgets.dart' show formatAmount;

/// Edit Invoice (`/appointments/{id}/invoice/edit`): checkout, filled in
/// from invoice [invoiceId], saved back onto it.
void openInvoiceEdit(
  BuildContext context,
  WidgetRef ref,
  int invoiceId, {
  String number = '',
}) {
  ref.read(checkoutStore.notifier).loadInvoiceEdit(invoiceId, number: number);
  openCheckout(context);
}

/// The invoice in checkout, filled in and greyed out: Edit Invoice at the
/// bottom makes it editable (a tap on its card in the list).
void openInvoiceLocked(
  BuildContext context,
  WidgetRef ref,
  int invoiceId, {
  String number = '',
}) {
  ref
      .read(checkoutStore.notifier)
      .loadInvoiceEdit(invoiceId, number: number, locked: true);
  openCheckout(context);
}

/// Saves the edit. When the server's review needs a decision, shows it.
Future<void> saveInvoiceEdit(
  BuildContext context,
  WidgetRef ref, {
  bool draft = false,
  List<Map<String, dynamic>> excess = const [],
}) async {
  final store = ref.read(checkoutStore.notifier);
  final editing = ref.read(checkoutStore).editing;
  final id = editing?.invoiceId;
  final messenger = ScaffoldMessenger.of(context);
  final res = await store.saveEdit(draft: draft, excess: excess);
  if (!context.mounted) return;
  if (res.error case final err?) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(err)));
    return;
  }
  if (res.review case final preview?) {
    await _openReview(context, ref, preview);
    return;
  }
  // On the app's own records: say what was saved.
  if (ref.read(checkoutSeedProvider) != null && editing != null) {
    final no = editing.number.isEmpty ? 'Invoice' : '#${editing.number}';
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            editing.draft
                ? (draft ? 'Draft $no saved' : 'Invoice $no generated')
                : 'Invoice $no updated',
          ),
        ),
      );
  }
  // Saved: the invoice and the lists show the new figures.
  if (id != null) ref.invalidate(invoiceViewStore(id));
  ref.read(invoicesStore.notifier).reloadAll();
  if (context.mounted) Navigator.of(context).maybePop();
}

/// Which invoice is being edited, what it already holds, and whether its
/// details are still loading.
class EditInvoiceBanner extends ConsumerWidget {
  const EditInvoiceBanner({super.key, required this.editing});

  final InvoiceEditing editing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final e = editing;
    final error = e.error;
    final store = ref.read(checkoutStore.notifier);
    final facts = [
      if (e.paidTotal > 0) 'Paid earlier ${formatAmount(e.paidTotal)}',
      if (e.advance.isNotEmpty)
        'Advance ${formatAmount(e.advance.values.fold(0.0, (a, b) => a + b))}',
      if (e.priorDue > 0) 'Due ${formatAmount(e.priorDue)}',
    ];
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      decoration: BoxDecoration(
        color: error != null ? AppColors.red50 : const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: error != null
              ? AppColors.red500.withValues(alpha: 0.3)
              : const Color(0xFFFDE68A),
        ),
      ),
      child: Row(
        children: [
          Icon(
            error != null ? LucideIcons.circleAlert : LucideIcons.squarePen,
            size: 18,
            color: error != null ? AppColors.red600 : AppColors.amber600,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  [
                    e.draft ? 'Draft Invoice' : 'Editing Invoice',
                    if (e.number.isNotEmpty) '#${e.number}',
                  ].join(' '),
                  style: AppText.sm.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.slate900,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  error ??
                      (e.loading
                          ? 'Loading invoice details...'
                          : facts.isEmpty
                          ? 'Change the items, discount or due, then update.'
                          : facts.join(' · ')),
                  style: AppText.xs.copyWith(
                    color: error != null
                        ? AppColors.red600
                        : AppColors.slate600,
                  ),
                ),
                if (e.loading) ...[
                  const SizedBox(height: 8),
                  const LinearProgressIndicator(minHeight: 2),
                ],
              ],
            ),
          ),
          if (error != null)
            TextButton(
              onPressed: () =>
                  store.loadInvoiceEdit(e.invoiceId, number: e.number),
              child: const Text('Retry'),
            ),
          IconButton(
            tooltip: 'Stop editing and start a new checkout',
            onPressed: store.clear,
            icon: const Icon(
              LucideIcons.x,
              size: 18,
              color: AppColors.slate500,
            ),
          ),
        ],
      ),
    );
  }
}

/// The server's review of the edit (`InvoiceEditReviewDialog`): each
/// entity's old and new totals, and what happens to money paid beyond the
/// new total. Update saves it with the chosen resolutions.
Future<void> _openReview(
  BuildContext context,
  WidgetRef ref,
  InvoiceEditPreview preview,
) async {
  const id = 'invoice-edit-review';
  final s = ref.read(checkoutStore);
  final anonymous = !s.hasClient;
  final excess = [
    for (final e in preview.entities)
      if (e.excess > 0.005) e,
  ];
  final draft = ref.read(draftStore(id).notifier)
    ..reset({
      for (final e in excess)
        'd${e.id}': anonymous ? 'CASH_REFUND' : 'CLIENT_ADVANCE',
    });
  List<({int id, String label})> sourcesOf(int ledgerId) => [
    for (final l in s.ledgers)
      if (l.id == ledgerId)
        for (final x in l.sources) (id: x.id, label: x.label),
  ];

  String? problem() {
    final d = ref.read(draftStore(id));
    for (final e in excess) {
      if (d['d${e.id}'] == 'CASH_REFUND' &&
          sourcesOf(e.id).isNotEmpty &&
          d['s${e.id}'] == null) {
        return 'Select a payment source for each refund.';
      }
    }
    return null;
  }

  await showFormSheet<void>(
    context,
    title: 'Review Invoice Changes',
    subtitle: preview.changes.isEmpty
        ? null
        : '${preview.changes.length} change'
              '${preview.changes.length == 1 ? '' : 's'}',
    icon: LucideIcons.fileCheck,
    primary: 'Update Invoice',
    canSubmit: () =>
        ref.read(draftStore(id))['saving'] != true && problem() == null,
    onSubmit: () async {
      final d = ref.read(draftStore(id));
      if (d['saving'] == true) return;
      if (problem() case final p?) {
        draft.set('error', p);
        return;
      }
      draft.setAll({'saving': true, 'error': null});
      final resolutions = [
        for (final e in excess)
          {
            'billingEntityId': e.id,
            'disposition': d['d${e.id}'],
            'amount': e.excess,
            if (d['d${e.id}'] == 'CASH_REFUND' && d['s${e.id}'] != null)
              'paymentSourceId': d['s${e.id}'],
          },
      ];
      Navigator.of(context).pop();
      await saveInvoiceEdit(context, ref, excess: resolutions);
    },
    body: (_) => Consumer(
      builder: (context, ref, _) {
        final d = ref.watch(draftStore(id));
        final saving = d['saving'] == true;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (d['error'] case final String err)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  err,
                  style: AppText.sm.copyWith(color: AppColors.red600),
                ),
              ),
            for (final m in preview.validationMessages)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      LucideIcons.info,
                      size: 14,
                      color: AppColors.amber600,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        m,
                        style: AppText.xs.copyWith(color: AppColors.slate700),
                      ),
                    ),
                  ],
                ),
              ),
            for (final c in preview.changes)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text(
                  '${c.label}: ${c.before.isEmpty ? '—' : c.before} → '
                  '${c.after.isEmpty ? '—' : c.after}',
                  style: AppText.xs.copyWith(color: AppColors.slate600),
                ),
              ),
            for (final e in preview.entities) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.slate50,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.slate200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      e.name,
                      style: AppText.sm.copyWith(
                        fontWeight: FontWeight.w700,
                        color: AppColors.slate900,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _Line(
                      'Total',
                      '${formatAmount(e.previousTotal)} → '
                          '${formatAmount(e.total)}',
                    ),
                    if (e.paymentsKept > 0)
                      _Line('Payments kept', formatAmount(e.paymentsKept)),
                    if (e.advanceApplied > 0)
                      _Line('Advance applied', formatAmount(e.advanceApplied)),
                    if (e.advanceRestored > 0)
                      _Line(
                        'Advance returned',
                        formatAmount(e.advanceRestored),
                      ),
                    if (e.newPayment > 0)
                      _Line('Collected now', formatAmount(e.newPayment)),
                    _Line('Due', formatAmount(e.due)),
                    if (e.excess > 0.005) ...[
                      _Line(
                        'Paid beyond the new total',
                        formatAmount(e.excess),
                        strong: true,
                      ),
                      const SizedBox(height: 10),
                      AppDropdown<String>(
                        label: 'Return it as',
                        required: true,
                        enabled: !saving,
                        value: d['d${e.id}'] as String?,
                        options: [
                          if (!anonymous)
                            const DropOption(
                              'CLIENT_ADVANCE',
                              'Client Advance',
                            ),
                          const DropOption('CASH_REFUND', 'Refund'),
                        ],
                        onChanged: (v) => draft.set('d${e.id}', v),
                      ),
                      if (d['d${e.id}'] == 'CASH_REFUND' &&
                          sourcesOf(e.id).isNotEmpty) ...[
                        const SizedBox(height: 10),
                        AppDropdown<int>(
                          label: 'Refund from',
                          required: true,
                          enabled: !saving,
                          value: d['s${e.id}'] as int?,
                          hint: 'Select payment source',
                          options: [
                            for (final x in sourcesOf(e.id))
                              DropOption(x.id, x.label),
                          ],
                          onChanged: (v) => draft.set('s${e.id}', v),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ],
          ],
        );
      },
    ),
  );
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.value, {this.strong = false});

  final String label;
  final String value;
  final bool strong;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: AppText.xs.copyWith(
              color: strong ? AppColors.amber600 : AppColors.slate600,
              fontWeight: strong ? FontWeight.w700 : FontWeight.w400,
            ),
          ),
        ),
        Text(
          value,
          style: AppText.xs.copyWith(
            fontWeight: FontWeight.w700,
            color: strong ? AppColors.amber600 : AppColors.slate800,
          ),
        ),
      ],
    ),
  );
}
