import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/external_link.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_tone.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_refresh.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/pinned_bar.dart';
import '../checkout/checkout_widgets.dart' show formatAmount;
import '../clients/clients_screen.dart' show openClient;
import '../clients/clients_widgets.dart'
    show ClientAvatar, showFormSheet, speciesIcon;
import '../clients/pet_detail_screen.dart' show PetDetailScreen;
import 'invoice_view_screen.dart';
import 'invoices_api.dart';
import 'invoices_screen.dart' show InvoicePill, receiptKindColors;
import 'receipt_view_store.dart';

/// Opens the receipt behind list row [r].
void openReceiptView(BuildContext context, ReceiptRow r) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ReceiptViewScreen(receipt: receiptKeyOf(r)),
      ),
    );

const _red = Color(0xFFB42318);
const _strip = Color(0xFFF8F9FB);

void _toast(BuildContext context, String m) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(m)));

/// The web's receipt page (`/receipts/{id}/print`, mobile view): Share and
/// Print on top, the receipt (who, amount, how it was paid), the invoices
/// it settled, and any advance booked or cash returned.
class ReceiptViewScreen extends ConsumerWidget {
  const ReceiptViewScreen({super.key, required this.receipt});

  final ReceiptKey receipt;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = receiptViewStore(receipt);
    final s = ref.watch(provider);
    final store = ref.read(provider.notifier);
    final r = s.receipt;

    return Scaffold(
      backgroundColor: AppColors.slate50,
      appBar: PageHeader(
        title: r?.title ?? 'Receipt',
        showBack: true,
        actions: [
          if (r != null && r.canShare)
            AppButton.negative(
              label: 'Share',
              icon: LucideIcons.send,
              size: AppButtonSize.small,
              onPressed: () => _openShare(context, receipt),
            ),
          if (r != null)
            HeaderIconButton(
              icon: LucideIcons.printer,
              tooltip: 'Print Receipt',
              onTap: () => openPdf(context, r.pdf),
            ),
        ],
      ),
      body: r == null
          ? ViewPlaceholder(
              loading: s.loading,
              error: s.error,
              onRetry: store.load,
              icon: LucideIcons.receipt,
              empty: 'Receipt not found.',
            )
          : AppRefresh(
              onRefresh: store.load,
              child: ListView(
                // Clear of the phone's navigation bar.
                padding: EdgeInsets.fromLTRB(
                  16,
                  16,
                  16,
                  pinnedBarInset(context, 32),
                ),
                children: [
                  if (s.loading)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 12),
                      child: LinearProgressIndicator(
                        minHeight: 2,
                        color: AppColors.action,
                        backgroundColor: AppColors.gray200,
                      ),
                    ),
                  if (r.row.voided) ...[
                    _VoidedNotice(r),
                    const SizedBox(height: 16),
                  ],
                  _ReceiptCard(r),
                  if (r.showPets) ...[
                    const SizedBox(height: 16),
                    _PetCard(receipt),
                  ],
                  const SizedBox(height: 16),
                  _PaymentCard(r),
                  if (r.allocations.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    _AllocationsCard(r),
                  ],
                  if (r.advanceBooked > 0.004 || r.cashReturned > 0.004) ...[
                    const SizedBox(height: 16),
                    _BalanceCard(r),
                  ],
                ],
              ),
            ),
    );
  }
}

/// Voided receipts stay for the audit trail; say so first.
class _VoidedNotice extends StatelessWidget {
  const _VoidedNotice(this.r);

  final ReceiptView r;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Tone.negativeWash,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: Tone.negativeBorder),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          r.voidedAt == null
              ? 'This receipt was voided.'
              : 'Voided on ${DateFormat('d MMM yyyy, h:mm a').format(r.voidedAt!)}.',
          style: AppText.xs.copyWith(fontWeight: FontWeight.w700, color: _red),
        ),
        if (r.replacedBy.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Replaced by receipt #${r.replacedBy}.',
              style: AppText.xs.copyWith(color: const Color(0xFF7A271A)),
            ),
          ),
        if (r.voidReason.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              'Reason: ${r.voidReason}',
              style: AppText.xs.copyWith(color: const Color(0xFF7A271A)),
            ),
          ),
      ],
    ),
  );
}

/// Three bands like the list card: the receipt (number, kind, date), who
/// it's for (client, or client and pet for a visit), and the amount.
class _ReceiptCard extends StatelessWidget {
  const _ReceiptCard(this.r);

  final ReceiptView r;

  @override
  Widget build(BuildContext context) {
    final row = r.row;
    final (bg, fg) = receiptKindColors(row.kind);
    final meta = AppText.xs.copyWith(color: Tone.muted);
    final client = r.hasClient ? row.clientName : 'Anonymous';

    return Container(
      decoration: raisedSurface(),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── The receipt ──
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        row.number.isEmpty ? r.title : '#${row.number}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.base.copyWith(
                          fontWeight: FontWeight.w700,
                          color: Tone.ink,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    InvoicePill(row.kind, bg, fg),
                    if (row.voided) ...[
                      const SizedBox(width: 6),
                      const InvoicePill('Void', Color(0xFFFEE4E2), _red),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    const Icon(
                      LucideIcons.calendar,
                      size: 12,
                      color: Tone.faint,
                    ),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        row.date == null
                            ? '—'
                            : '${r.reissued ? 'Receipt date' : 'Paid'}  ·  '
                                  '${DateFormat('d MMM yyyy, h:mm a').format(row.date!)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: meta.copyWith(fontFeatures: tabular),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // ── Who it's for ──
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
            child: Row(
              children: [
                ClientAvatar(name: client, size: 40),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        client,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.sm.copyWith(
                          fontWeight: FontWeight.w700,
                          color: Tone.ink,
                        ),
                      ),
                      Text(
                        r.clientPhone.isEmpty ? '—' : r.clientPhone,
                        maxLines: 1,
                        style: meta.copyWith(fontFeatures: tabular),
                      ),
                      if (r.clientId != null && r.hasClient)
                        _ProfileLink(
                          onTap: () => openClient(context, r.clientId!),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // ── Amount ──
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            decoration: const BoxDecoration(
              color: _strip,
              border: Border(top: BorderSide(color: Tone.hairline)),
            ),
            child: ViewFigure(
              label: r.refund ? 'REFUNDED' : 'AMOUNT RECEIVED',
              value: formatAmount(row.amount.abs()),
              color: r.refund ? _red : Tone.ink,
            ),
          ),
        ],
      ),
    );
  }
}

/// "View Profile →", as the web's owner and pet cards link it.
class _ProfileLink extends StatelessWidget {
  const _ProfileLink({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(6),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Text(
        'View Profile →',
        style: AppText.xs.copyWith(
          fontWeight: FontWeight.w700,
          color: Tone.accent,
        ),
      ),
    ),
  );
}

/// The web's pet-and-owner card for a visit's receipt: the pet, its
/// owner, the visit's date and time, species, breed, gender and age.
class _PetCard extends ConsumerWidget {
  const _PetCard(this.receiptKey);

  final ReceiptKey receiptKey;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(receiptViewStore(receiptKey));
    final r = s.receipt!;
    final p = s.pet!;
    final start = s.visitStart;
    final end = s.visitEnd;
    final time = DateFormat('h:mm a');
    final when = start == null
        ? ''
        : '${DateFormat('dd MMM yyyy').format(start)} | ${time.format(start)}'
              '${end == null ? '' : ' - ${time.format(end)}'}';
    final rows = <(IconData, String)>[
      if (when.isNotEmpty) (LucideIcons.calendar, when),
      if (p.speciesLabel.isNotEmpty) (speciesIcon(p.species), p.speciesLabel),
      if (p.breed.isNotEmpty) (LucideIcons.dna, p.breed),
      if (p.sex.isNotEmpty) (LucideIcons.venusAndMars, p.sex),
      if (p.age.isNotEmpty) (LucideIcons.cake, p.age),
    ];

    return Container(
      decoration: raisedSurface(),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: Tone.selectedWash,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  speciesIcon(p.species),
                  size: 26,
                  color: Tone.accent,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.base.copyWith(
                        fontWeight: FontWeight.w700,
                        color: Tone.ink,
                      ),
                    ),
                    if (r.hasClient)
                      Text(
                        r.row.clientName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.xs.copyWith(color: Tone.body),
                      ),
                    if (r.clientId != null && r.hasClient)
                      _ProfileLink(
                        onTap: () => p.id == null
                            ? openClient(context, r.clientId!)
                            : Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => PetDetailScreen(
                                    clientId: r.clientId!,
                                    petId: p.id!,
                                  ),
                                ),
                              ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (rows.isNotEmpty) ...[
            const Divider(height: 28, color: Tone.hairline),
            for (final (i, (icon, text)) in rows.indexed) ...[
              if (i > 0) const SizedBox(height: 12),
              Row(
                children: [
                  Icon(icon, size: 16, color: Tone.muted),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.sm.copyWith(
                        fontWeight: FontWeight.w500,
                        color: Tone.body,
                        fontFeatures: tabular,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }
}

/// How the money moved: source and method, where it landed, the
/// reference, the patients, and any refund reason or internal note.
class _PaymentCard extends StatelessWidget {
  const _PaymentCard(this.r);

  final ReceiptView r;

  @override
  Widget build(BuildContext context) {
    final row = r.row;
    final rows = <(String, String)>[
      ('Payment Source · Method', row.method.isEmpty ? '—' : row.method),
      if (row.receivedIn.isNotEmpty)
        (r.refund ? 'Refunded From' : 'Received In', row.receivedIn),
      if (r.reference.isNotEmpty) ('Transaction Reference', r.reference),
      if (r.pets.isNotEmpty)
        ('Patients', [for (final p in r.pets) p.name].join(', ')),
      if (row.invoices != '—' && r.allocations.isEmpty)
        ('Invoices', row.invoices),
      if (r.replaces.isNotEmpty) ('Replaces Receipt', '#${r.replaces}'),
      if (r.refundReason.isNotEmpty) ('Refund Reason', r.refundReason),
      if (r.internalNote.isNotEmpty) ('Internal Note', r.internalNote),
    ];
    return ViewSection(
      icon: LucideIcons.wallet,
      title: 'Payment',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, (label, value)) in rows.indexed) ...[
            if (i > 0) const SizedBox(height: 12),
            Text(label.toUpperCase(), style: viewLabel),
            const SizedBox(height: 2),
            Text(
              value,
              style: AppText.sm.copyWith(
                fontWeight: FontWeight.w600,
                color: Tone.ink,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The invoices this receipt paid; tap one to open it.
class _AllocationsCard extends StatelessWidget {
  const _AllocationsCard(this.r);

  final ReceiptView r;

  @override
  Widget build(BuildContext context) => ViewSection(
    icon: LucideIcons.fileText,
    title: 'Invoice Allocations',
    child: Column(
      children: [
        for (final (i, a) in r.allocations.indexed) ...[
          if (i > 0) const Divider(height: 1, color: Tone.hairline),
          InkWell(
            onTap: a.invoiceId == null
                ? null
                : () =>
                      openInvoiceView(context, a.invoiceId!, number: a.number),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          a.number.isEmpty ? 'Invoice' : '#${a.number}',
                          style: AppText.sm.copyWith(
                            fontWeight: FontWeight.w600,
                            color: Tone.ink,
                          ),
                        ),
                        if (a.entity.isNotEmpty)
                          Text(
                            a.entity,
                            style: AppText.xs.copyWith(color: Tone.muted),
                          ),
                      ],
                    ),
                  ),
                  Text(
                    formatAmount(a.amount),
                    style: AppText.sm.copyWith(
                      fontWeight: FontWeight.w700,
                      color: Tone.ink,
                      fontFeatures: tabular,
                    ),
                  ),
                  if (a.invoiceId != null) ...[
                    const SizedBox(width: 6),
                    const Icon(
                      LucideIcons.chevronRight,
                      size: 16,
                      color: Tone.faint,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ],
    ),
  );
}

/// Money that didn't go to an invoice.
class _BalanceCard extends StatelessWidget {
  const _BalanceCard(this.r);

  final ReceiptView r;

  @override
  Widget build(BuildContext context) => ViewSection(
    icon: LucideIcons.piggyBank,
    title: 'Balance',
    child: Column(
      children: [
        if (r.cashReturned > 0.004)
          ViewRow('Excess Returned in Cash', formatAmount(r.cashReturned)),
        if (r.advanceBooked > 0.004)
          ViewRow(
            'Booked as Advance',
            formatAmount(r.advanceBooked),
            color: Tone.positive,
            strong: true,
          ),
      ],
    ),
  );
}

// ── Share ─────────────────────────────────────────────────

/// "Share to Client": one row per channel, each sent on its own.
Future<void> _openShare(BuildContext context, ReceiptKey key) =>
    showFormSheet<void>(
      context,
      title: 'Share to Client',
      icon: LucideIcons.send,
      tall: false,
      body: (_) => Consumer(
        builder: (context, ref, _) {
          final s = ref.watch(receiptViewStore(key));
          final r = s.receipt;
          if (r == null) return const SizedBox.shrink();
          return Container(
            decoration: raisedSurface(radius: 16),
            child: Column(
              children: [
                for (final (i, c) in ShareChannel.values.indexed) ...[
                  if (i > 0) const Divider(height: 1, color: Tone.hairline),
                  ShareRow(
                    channel: c,
                    option: r.shareOption(c),
                    busy: s.sharing == c,
                    done: s.shared.contains(c),
                    locked: s.sharing != null,
                    onSend: () async {
                      final err = await ref
                          .read(receiptViewStore(key).notifier)
                          .share(c);
                      if (err != null && context.mounted) _toast(context, err);
                    },
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );

/// Opens [url] (an invoice or receipt PDF) where it can be printed.
Future<void> openPdf(BuildContext context, String url) async {
  final err = await openExternalUrl(url);
  if (err != null && context.mounted) _toast(context, err);
}

/// One channel in a "Share to Client" sheet, with its recipient (or why
/// it's off) and a send button that turns into a spinner, then a tick.
class ShareRow extends StatelessWidget {
  const ShareRow({
    super.key,
    required this.channel,
    required this.option,
    required this.busy,
    required this.done,
    required this.locked,
    required this.onSend,
  });

  final ShareChannel channel;
  final ShareOption option;
  final bool busy;
  final bool done;
  final bool locked;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final icon = switch (channel) {
      ShareChannel.sms => LucideIcons.messageSquare,
      ShareChannel.email => LucideIcons.mail,
      ShareChannel.whatsApp => LucideIcons.messageCircle,
      ShareChannel.push => LucideIcons.smartphone,
    };
    final note = option.available ? option.recipient : option.reason;
    final enabled = option.available && !locked;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
      child: Row(
        children: [
          Icon(icon, size: 20, color: option.available ? Tone.ink : Tone.faint),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  channel.label,
                  style: AppText.sm.copyWith(
                    fontWeight: FontWeight.w600,
                    color: option.available ? Tone.ink : Tone.muted,
                  ),
                ),
                if (note.isNotEmpty)
                  Text(
                    note,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.xs.copyWith(color: Tone.muted),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 40,
            height: 40,
            child: busy
                ? const Padding(
                    padding: EdgeInsets.all(11),
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.action,
                    ),
                  )
                : done
                ? const Icon(
                    LucideIcons.circleCheck,
                    size: 20,
                    color: Tone.positive,
                  )
                : Material(
                    color: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                      side: const BorderSide(color: AppColors.gray200),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: enabled ? onSend : null,
                      child: Icon(
                        LucideIcons.send,
                        size: 18,
                        color: enabled ? Tone.ink : Tone.faint,
                        semanticLabel: channel.label,
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
