import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_tone.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/action_menu.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/pinned_bar.dart';
import '../checkout/garage_checkout.dart';
import '../data/garage_data.dart';
import '../data/garage_models.dart';
import '../data/garage_stores.dart';
import '../data/job_board_store.dart';
import 'job_card_form.dart';
import '../../features/documents/pdf_viewer_screen.dart' show openPdf;
import '../invoices/garage_pdf.dart' show garageJobCardPdfUrl;

/// Opens a job card's details: one on the Job Cards list by [id], or a job
/// on Today's board by its job number.
void openJobCard(BuildContext context, String id) => Navigator.of(
  context,
).push(MaterialPageRoute<void>(builder: (_) => JobCardDetailScreen(id: id)));

/// A job card as a phone page, built like the appointment details: a navy
/// header card, who is involved, the vehicle and the work, and Edit /
/// Checkout pinned at the bottom.
class JobCardDetailScreen extends ConsumerWidget {
  const JobCardDetailScreen({super.key, required this.id});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final found = _resolve(ref);
    if (found == null) {
      return const Scaffold(
        backgroundColor: AppColors.slate50,
        appBar: PageHeader(title: 'Job Card', showBack: true),
        body: Center(child: Text('This job card is no longer on file.')),
      );
    }
    final (card, boardJob, stage) = found;
    final money = ref.watch(garageUserProvider).canSeeMoney;
    final people = ref.watch(customersStore);
    final customer = people.customerNamed(card.customer);

    void edit() => openJobCardForm(
      context,
      editing: boardJob == null ? card : null,
      boardJob: boardJob,
      boardStage: stage ?? JobStage.received,
    );

    return Scaffold(
      backgroundColor: AppColors.slate50,
      // The page scrolls behind the pinned action bar.
      extendBody: true,
      appBar: PageHeader(
        title: 'Job Card',
        showBack: true,
        actions: [
          HeaderIconButton(
            icon: LucideIcons.ellipsisVertical,
            tooltip: 'More actions',
            onTap: () => showActionMenu(
              context,
              title: card.id,
              subtitle: '${card.vehicle} · ${card.plate}',
              actions: [
                MenuAction('Edit Job Card', LucideIcons.squarePen, edit),
                MenuAction(
                  'Print Job Card',
                  LucideIcons.printer,
                  () => openPdf(
                    context,
                    garageJobCardPdfUrl(card.id),
                    title: 'Job Card ${card.id}',
                  ),
                ),
                for (final s in JobCardStatus.values)
                  if (s != card.status)
                    MenuAction(
                      'Move to ${s.label}',
                      LucideIcons.arrowRight,
                      () => _setStatus(ref, card, boardJob, s),
                    ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: PinnedActionBar(
        child: Row(
          children: [
            Expanded(
              child: AppButton.negative(
                label: 'Edit',
                icon: LucideIcons.squarePen,
                size: AppButtonSize.cta,
                expand: true,
                onPressed: edit,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AppButton.positive(
                label: 'Checkout',
                icon: LucideIcons.shoppingCart,
                size: AppButtonSize.cta,
                expand: true,
                onPressed: () => openJobCheckout(context, ref, card),
              ),
            ),
          ],
        ),
      ),
      body: Builder(
        // Below the Scaffold, so the inset includes the pinned bar.
        builder: (context) => ListView(
          padding: EdgeInsets.fromLTRB(16, 16, 16, pinnedBarInset(context, 24)),
          children: [
            _Header(card),
            const SizedBox(height: 16),
            _PeopleCard(card: card, customer: customer),
            const SizedBox(height: 16),
            _WorkCard(
              card: card,
              services: ref.watch(garageDataProvider).services,
              money: money,
            ),
          ],
        ),
      ),
    );
  }

  /// The card on the Job Cards list, or the board job behind it.
  (JobCard, WorkshopJob?, JobStage?)? _resolve(WidgetRef ref) {
    final card = ref.watch(jobCardsStore).where((j) => j.id == id).firstOrNull;
    if (card != null) return (card, null, null);
    final board = ref.watch(jobBoardStore);
    for (final MapEntry(key: stage, value: jobs) in board.entries) {
      for (final w in jobs) {
        if (w.id == id || w.jobNo == id) {
          return (jobCardFromBoard(w, stage), w, stage);
        }
      }
    }
    return null;
  }

  void _setStatus(
    WidgetRef ref,
    JobCard card,
    WorkshopJob? boardJob,
    JobCardStatus s,
  ) {
    if (boardJob != null) {
      ref.read(jobBoardStore.notifier).save(boardJob, s.stage);
    } else {
      ref.read(jobCardsStore.notifier).update(card.copyWith(status: s));
    }
  }
}

/// Navy card: job number, when it was opened, the status, and tags.
class _Header extends StatelessWidget {
  const _Header(this.card);
  final JobCard card;

  static const _glass = Color(0x1FFFFFFF);
  static const _soft = Color(0xB3FFFFFF);

  @override
  Widget build(BuildContext context) {
    final tags = <(IconData, String, Color?)>[
      (LucideIcons.layers, card.status.label, null),
      if (card.priority == JobPriority.high)
        (LucideIcons.flame, 'Urgent', const Color(0xFFD90034)),
      if (card.unassigned)
        (LucideIcons.userX, 'Unassigned', const Color(0xFFD88200)),
    ];
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: Tone.navyGradient,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Tone.navy.withValues(alpha: 0.22),
            blurRadius: 24,
            spreadRadius: -6,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: _glass,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0x26FFFFFF)),
                ),
                child: const Icon(
                  LucideIcons.clipboardList,
                  size: 24,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'JOB CARD',
                      style: AppText.xs.copyWith(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.2,
                        color: _soft,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      card.id,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.lg.copyWith(
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        const Icon(LucideIcons.clock, size: 13, color: _soft),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            'Opened ${card.createdAt}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.xs.copyWith(
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                              fontFeatures: tabular,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final (icon, label, color) in tags)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: color ?? _glass,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, size: 12, color: Colors.white),
                      const SizedBox(width: 5),
                      Text(
                        label,
                        style: AppText.xs.copyWith(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The manager and the customer, in one card.
class _PeopleCard extends StatelessWidget {
  const _PeopleCard({required this.card, required this.customer});
  final JobCard card;
  final Customer? customer;

  @override
  Widget build(BuildContext context) {
    final contact = [
      customer?.phone ?? '',
      customer?.email ?? '',
    ].where((v) => v.isNotEmpty).join('  ·  ');
    return Container(
      decoration: raisedSurface(radius: 16),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          _PersonRow(
            label: 'Assigned to',
            name: card.unassigned ? 'Unassigned' : card.manager,
            icon: LucideIcons.wrench,
            tint: const Color(0xFFFFE2E2),
            ink: AppColors.red600,
          ),
          const Divider(height: 1, indent: 70, color: Tone.hairline),
          _PersonRow(
            label: 'Customer',
            name: card.customer,
            detail: contact,
            tint: const Color(0xFFDCFCE7),
            ink: const Color(0xFF008236),
          ),
        ],
      ),
    );
  }
}

class _PersonRow extends StatelessWidget {
  const _PersonRow({
    required this.label,
    required this.name,
    required this.tint,
    required this.ink,
    this.icon,
    this.detail = '',
  });

  final String label;
  final String name;
  final String detail;
  final IconData? icon;
  final Color tint;
  final Color ink;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
    child: Row(
      children: [
        Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(color: tint, shape: BoxShape.circle),
          child: Text(
            InitialsAvatar.initials(name),
            style: AppText.sm.copyWith(fontWeight: FontWeight.w700, color: ink),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 11, color: Tone.muted),
                    const SizedBox(width: 4),
                  ],
                  Text(
                    label.toUpperCase(),
                    style: AppText.xs.copyWith(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                      color: Tone.muted,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.base.copyWith(
                  fontWeight: FontWeight.w700,
                  color: Tone.ink,
                ),
              ),
              if (detail.isNotEmpty)
                Text(
                  detail,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.xs.copyWith(color: Tone.body),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// The vehicle, then one row per piece of work, then the estimate.
class _WorkCard extends StatelessWidget {
  const _WorkCard({
    required this.card,
    required this.services,
    required this.money,
  });

  final JobCard card;
  final List<CatalogItem> services;
  final bool money;

  @override
  Widget build(BuildContext context) {
    // "General Service + Brake Service", or the customer's own words.
    final lines = [
      for (final part in card.service.split(RegExp(r'\s\+\s|,\s')))
        if (part.trim().isNotEmpty) part.trim(),
    ];
    num? rateOf(String line) => services
        .where((s) => s.short.toLowerCase() == line.toLowerCase())
        .firstOrNull
        ?.rate;
    final count = lines.length;

    return Container(
      decoration: raisedSurface(radius: 16),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    gradient: Tone.navyGradient,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    LucideIcons.car,
                    size: 20,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        card.vehicle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.base.copyWith(
                          fontWeight: FontWeight.w700,
                          color: Tone.ink,
                        ),
                      ),
                      Text(
                        card.plate,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.xs.copyWith(
                          color: Tone.muted,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Tone.selectedWash,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    '$count item${count == 1 ? '' : 's'}',
                    style: AppText.xs.copyWith(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Tone.navySoft,
                    ),
                  ),
                ),
              ],
            ),
          ),
          for (final (i, l) in lines.indexed)
            Container(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: Tone.hairline)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Tone.wash,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${i + 1}',
                      style: AppText.xs.copyWith(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Tone.body,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      l,
                      style: AppText.sm.copyWith(
                        fontWeight: FontWeight.w600,
                        color: Tone.ink,
                      ),
                    ),
                  ),
                  if (money && rateOf(l) != null) ...[
                    const SizedBox(width: 8),
                    Text(
                      formatInr(rateOf(l)!),
                      style: AppText.sm.copyWith(
                        fontWeight: FontWeight.w600,
                        color: Tone.ink,
                        fontFeatures: tabular,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          if (money)
            Container(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              color: Tone.selectedWash,
              child: Row(
                children: [
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        text: 'Estimate',
                        children: [
                          TextSpan(
                            text: '  ·  before parts and GST',
                            style: AppText.xs.copyWith(
                              fontWeight: FontWeight.w500,
                              color: Tone.muted,
                            ),
                          ),
                        ],
                      ),
                      style: AppText.sm.copyWith(
                        fontWeight: FontWeight.w700,
                        color: Tone.navySoft,
                      ),
                    ),
                  ),
                  Text(
                    card.estimatedCost,
                    style: AppText.lg.copyWith(
                      fontWeight: FontWeight.w800,
                      color: Tone.navy,
                      fontFeatures: tabular,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
