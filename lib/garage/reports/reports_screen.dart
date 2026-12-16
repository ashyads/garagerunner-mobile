import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_refresh.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/page_header.dart';
import '../../features/clients/clients_widgets.dart';
import '../../features/settings/settings_widgets.dart'
    show StatusPill, rowChevron;
import 'business_overview_screen.dart';

/// Reports (the dashboard's `ReportsHub`): a searchable list of reports in
/// groups. Business Overview opens; the rest are marked Soon until each is
/// built, as on the web.
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key, this.pushed = false});

  final bool pushed;

  @override
  State<ReportsScreen> createState() => _ReportsState();
}

typedef _Report = ({String title, String desc, IconData icon, bool live});

const _groups = <(String, List<_Report>)>[
  (
    'Overview',
    [
      (
        title: 'Business Overview',
        desc: 'Revenue trend, job volume, service mix and mechanic performance',
        icon: LucideIcons.chartColumn,
        live: true,
      ),
    ],
  ),
  (
    'Sales & Money',
    [
      (
        title: 'Sales Report',
        desc: 'Sales across parts and labour, by day, entity and payment mode',
        icon: LucideIcons.shoppingBag,
        live: false,
      ),
      (
        title: 'Transaction Report',
        desc: 'Every invoice, payment and refund in one list',
        icon: LucideIcons.receiptIndianRupee,
        live: false,
      ),
      (
        title: 'Service Sales',
        desc: 'How much each service earned and how often it was billed',
        icon: LucideIcons.wrench,
        live: false,
      ),
      (
        title: 'Parts Sales',
        desc: 'Parts sold, margin over purchase price and top movers',
        icon: LucideIcons.boxes,
        live: false,
      ),
      (
        title: 'GST Summary',
        desc: 'Taxable value and CGST, SGST, IGST per entity, ready for filing',
        icon: LucideIcons.landmark,
        live: false,
      ),
    ],
  ),
  (
    'Customers',
    [
      (
        title: 'Customer Spend',
        desc: 'Total spend, visits and average bill per customer',
        icon: LucideIcons.userRound,
        live: false,
      ),
      (
        title: 'Customer Dues',
        desc: 'Who owes what, and for how long',
        icon: LucideIcons.handCoins,
        live: false,
      ),
      (
        title: 'Credit Notes',
        desc: 'Advances and credit held for customers',
        icon: LucideIcons.fileMinus,
        live: false,
      ),
      (
        title: 'Service Reminders Due',
        desc: 'Vehicles due for their next service by date or kilometres',
        icon: LucideIcons.bell,
        live: false,
      ),
    ],
  ),
  (
    'Workshop',
    [
      (
        title: 'Job Card Report',
        desc: 'Every job card with its stage, mechanic and time in the bay',
        icon: LucideIcons.clipboardList,
        live: false,
      ),
      (
        title: 'Vehicle History',
        desc: 'All work done on a vehicle across visits',
        icon: LucideIcons.carFront,
        live: false,
      ),
    ],
  ),
];

class _ReportsState extends State<ReportsScreen> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final groups = [
      for (final (title, reports) in _groups)
        (
          title,
          [
            for (final r in reports)
              if (q.isEmpty || '${r.title} ${r.desc}'.toLowerCase().contains(q))
                r,
          ],
        ),
    ].where((g) => g.$2.isNotEmpty).toList();

    final body = ColoredBox(
      color: Tone.canvas,
      child: Column(
        children: [
          PageHeader(
            title: 'Reports',
            subtitle: 'Sales, customers and workshop numbers',
            showBack: widget.pushed,
          ),
          Expanded(
            child: AppRefresh(
              onRefresh: mockRefresh,
              child: ListView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: EdgeInsets.fromLTRB(
                  16,
                  14,
                  16,
                  32 +
                      (widget.pushed
                          ? MediaQuery.paddingOf(context).bottom
                          : 0),
                ),
                children: [
                  AppSearchField(
                    hint: 'Search reports',
                    onChanged: (v) => setState(() => _query = v),
                  ),
                  if (groups.isEmpty) ...[
                    const SizedBox(height: 18),
                    SectionCard(
                      child: EmptyNote(
                        icon: LucideIcons.search,
                        text: 'No reports match "${_query.trim()}"',
                      ),
                    ),
                  ],
                  for (final (title, reports) in groups) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 22, 4, 10),
                      child: Text(
                        title.toUpperCase(),
                        style: AppText.xs.copyWith(
                          color: Tone.muted,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                    for (final (i, r) in reports.indexed) ...[
                      if (i > 0) const SizedBox(height: 10),
                      _ReportCard(report: r),
                    ],
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
    return widget.pushed ? Scaffold(body: body) : body;
  }
}

/// One report, styled like the Settings option cards.
class _ReportCard extends StatelessWidget {
  const _ReportCard({required this.report});

  final _Report report;

  @override
  Widget build(BuildContext context) {
    final r = report;
    return DecoratedBox(
      decoration: surface(radius: 16),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: r.live
              ? () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const BusinessOverviewScreen(),
                  ),
                )
              : null,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: Tone.wash,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Tone.hairline),
                  ),
                  child: Icon(
                    r.icon,
                    size: 20,
                    color: r.live ? Tone.navy : Tone.faint,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        r.title,
                        style: AppText.sm.copyWith(
                          color: r.live ? Tone.ink : Tone.body,
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        r.desc,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.xs.copyWith(color: Tone.muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (r.live)
                  rowChevron
                else
                  const StatusPill('Soon', color: Tone.muted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
