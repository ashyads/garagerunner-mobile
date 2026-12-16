import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_dropdown.dart';
import '../../core/widgets/app_input.dart';
import '../../core/widgets/app_refresh.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/page_header.dart';
import '../../features/calendar/calendar_screen.dart' show CreateFab;
import '../../features/clients/clients_screen.dart' show StatTile;
import '../../features/clients/clients_widgets.dart';
import '../../features/documents/pdf_viewer_screen.dart';
import '../../features/invoices/invoice_view_screen.dart' show openInvoiceView;
import '../data/garage_data.dart';
import '../data/garage_models.dart';
import '../data/garage_stores.dart';
import '../invoices/garage_invoices.dart';
import '../invoices/garage_pdf.dart';
import '../widgets/garage_widgets.dart';
import 'garage_payments.dart';
import 'payment_sheets.dart';
import '../settings/business_data.dart' show garageFirmProvider;

/// Payments (the dashboard's `/payments`, mobile view): one place for the
/// money. Received lists every payment, advance and refund; Dues shows who
/// owes what and for how long; Advances holds money paid before the work;
/// Cash Closing counts the drawer at the end of the day.

enum PaymentsTab {
  received('Received', LucideIcons.indianRupee),
  dues('Dues', LucideIcons.handCoins),
  advances('Advances', LucideIcons.wallet),
  closing('Cash Closing', LucideIcons.walletCards);

  const PaymentsTab(this.label, this.icon);
  final String label;
  final IconData icon;
}

enum _Period {
  today('Today'),
  yesterday('Yesterday'),
  week('Last 7 Days'),
  month('This Month'),
  all('All Time');

  const _Period(this.label);
  final String label;

  bool has(DateTime d, DateTime now) {
    final day = DateTime(d.year, d.month, d.day);
    final start = DateTime(now.year, now.month, now.day);
    return switch (this) {
      _Period.all => true,
      _Period.today => day == start,
      _Period.yesterday => day == start.subtract(const Duration(days: 1)),
      _Period.week =>
        !day.isBefore(start.subtract(const Duration(days: 6))) &&
            !day.isAfter(start),
      _Period.month => d.year == now.year && d.month == now.month,
    };
  }
}

/// Payment (green), Advance (violet), Refund (red), Adjusted (grey).
(Color, Color) _kindColors(MoneyKind k) => switch (k) {
  MoneyKind.payment => (const Color(0xFFECFDF3), const Color(0xFF067647)),
  MoneyKind.advance => (const Color(0xFFF4F3FF), const Color(0xFF5925DC)),
  MoneyKind.refund => (Tone.negativeWash, Tone.negative),
  MoneyKind.adjusted => (Tone.wash, Tone.body),
};

/// 0-30 sky, 31-60 amber, 61-90 orange, 90+ red.
(Color, Color) _bucketColors(AgeBucket b) => switch (b) {
  AgeBucket.upTo30 => (const Color(0xFFF0F9FF), const Color(0xFF026AA2)),
  AgeBucket.upTo60 => (const Color(0xFFFFFAEB), const Color(0xFFB54708)),
  AgeBucket.upTo90 => (const Color(0xFFFFF4ED), const Color(0xFFC4320A)),
  AgeBucket.over90 => (Tone.negativeWash, Tone.negative),
};

String _signed(double v) => v < 0 ? '− ${formatInr(-v)}' : formatInr(v);

void openPayments(BuildContext context) => Navigator.of(context).push(
  MaterialPageRoute<void>(builder: (_) => const PaymentsScreen(pushed: true)),
);

class PaymentsScreen extends ConsumerStatefulWidget {
  const PaymentsScreen({super.key, this.pushed = false});

  final bool pushed;

  @override
  ConsumerState<PaymentsScreen> createState() => _PaymentsScreenState();
}

class _PaymentsScreenState extends ConsumerState<PaymentsScreen> {
  PaymentsTab _tab = PaymentsTab.received;
  String _query = '';
  int _search = 0;

  // Received
  _Period _period = _Period.month;

  /// 'all', a mode, or 'refunds'.
  String _mode = 'all';

  /// 0 for every entity, else a ledger id.
  int _entity = 0;

  // Dues
  AgeBucket? _bucket;
  String? _open;

  // Advances
  bool _withBalance = true;

  void _setTab(PaymentsTab t) => setState(() {
    _tab = t;
    _query = '';
    _search++;
  });

  bool _has(List<String> fields) {
    final q = _query.trim().toLowerCase();
    return q.isEmpty || fields.join(' ').toLowerCase().contains(q);
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final rows = ref.watch(moneyRowsProvider);
    final book = ref.watch(paymentsStore);
    final bills = ref.watch(garageBillsProvider);
    final people = ref.watch(customersStore);
    final firm = ref.watch(garageFirmProvider);
    final dues = customerDues(bills, book, people);

    final todayT = totalsByMode(
      rows.where((r) => _Period.today.has(r.at, now)),
    );
    final monthT = totalsByMode(
      rows.where((r) => _Period.month.has(r.at, now)),
    );
    final duesTotal = dues.fold(0.0, (a, d) => a + d.total);
    final over90 = dues.fold(0.0, (a, d) => a + d.byBucket[AgeBucket.over90]!);
    final held = [
      for (final a in book.advances)
        if (a.left > 0) a,
    ];
    final heldTotal = held.fold(0.0, (a, x) => a + x.left);

    final periodRows = [
      for (final r in rows)
        if (_period.has(r.at, now) && (_entity == 0 || r.ledger == _entity)) r,
    ];

    final tiles = [
      (
        'Collected Today',
        LucideIcons.indianRupee,
        _signed(todayT.net),
        _entries(rows.where((r) => _Period.today.has(r.at, now)).length),
      ),
      (
        'This Month',
        LucideIcons.walletCards,
        _signed(monthT.net),
        _entries(rows.where((r) => _Period.month.has(r.at, now)).length),
      ),
      (
        'Outstanding Dues',
        LucideIcons.handCoins,
        formatInr(duesTotal),
        over90 > 0
            ? '${formatInr(over90)} over 90 days'
            : '${dues.length} customers',
      ),
      (
        'Advances Held',
        LucideIcons.wallet,
        formatInr(heldTotal),
        '${{for (final a in held) a.customerId}.length} customers',
      ),
    ];

    final slivers = switch (_tab) {
      PaymentsTab.received => _received(periodRows, firm),
      PaymentsTab.dues => _dues(dues),
      PaymentsTab.advances => _advances(book, bills, people),
      PaymentsTab.closing => [const SliverToBoxAdapter(child: _CashClosing())],
    };

    final body = ColoredBox(
      color: Tone.canvas,
      child: Column(
        children: [
          PageHeader(
            title: 'Payments',
            showBack: widget.pushed,
            actions: [
              HeaderIconButton(
                icon: LucideIcons.walletCards,
                tooltip: 'Close Day',
                onTap: () => _setTab(PaymentsTab.closing),
              ),
              const SizedBox(width: 8),
              AppButton.negative(
                label: 'Take Advance',
                icon: LucideIcons.wallet,
                size: AppButtonSize.small,
                onPressed: () => openTakeAdvance(context, ref),
              ),
            ],
          ),
          Expanded(
            child: AppRefresh(
              onRefresh: mockRefresh,
              child: CustomScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                slivers: [
                  if (_tab != PaymentsTab.closing)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                        child: AppSearchField(
                          key: ValueKey(_search),
                          hint: switch (_tab) {
                            PaymentsTab.dues =>
                              'Search customer or bill number',
                            PaymentsTab.advances =>
                              'Search customer or advance number',
                            _ => 'Search receipt, customer, bill or reference',
                          },
                          onChanged: (v) => setState(() => _query = v),
                        ),
                      ),
                    )
                  else
                    const SliverToBoxAdapter(child: SizedBox(height: 14)),
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: 148,
                      child: ListView.separated(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
                        itemCount: tiles.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 12),
                        itemBuilder: (_, i) {
                          final (title, icon, value, note) = tiles[i];
                          return StatTile(
                            title: title,
                            icon: icon,
                            value: value,
                            growth: null,
                            hero: i == 0,
                            note: note,
                          );
                        },
                      ),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: _Tabs(
                      active: _tab,
                      counts: {
                        PaymentsTab.received: periodRows.length,
                        PaymentsTab.dues: dues.length,
                        PaymentsTab.advances: held.length,
                      },
                      onTap: _setTab,
                    ),
                  ),
                  ...slivers,
                  const SliverToBoxAdapter(child: SizedBox(height: 104)),
                ],
              ),
            ),
          ),
        ],
      ),
    );

    final page = Stack(
      children: [
        Positioned.fill(child: body),
        Positioned(
          right: 16,
          bottom:
              16 + (widget.pushed ? MediaQuery.paddingOf(context).bottom : 0),
          child: CreateFab(
            icon: LucideIcons.plus,
            label: 'Record Payment',
            onTap: () => openRecordPayment(context, ref),
          ),
        ),
      ],
    );
    return widget.pushed ? Scaffold(body: page) : page;
  }

  /// "6 entries", or "Nothing yet" (the split by mode is in the strip
  /// under the tabs).
  static String _entries(int n) =>
      n == 0 ? 'Nothing yet' : '$n ${n == 1 ? 'entry' : 'entries'}';

  // ── Received ──────────────────────────────────────────────────────────

  List<Widget> _received(List<MoneyRow> periodRows, GarageFirm firm) {
    final t = totalsByMode(periodRows);
    final refunds = periodRows
        .where((r) => r.kind == MoneyKind.refund)
        .fold(0.0, (a, r) => a + r.amount);
    final shown = [
      for (final r in periodRows)
        if ((_mode == 'all' ||
                (_mode == 'refunds'
                    ? r.kind == MoneyKind.refund
                    : r.mode == _mode)) &&
            _has([
              r.no,
              r.customer,
              r.phone,
              r.against,
              r.reference,
              r.vehicle,
              r.plate,
            ]))
          r,
    ];
    return [
      SliverToBoxAdapter(
        child: _ModeStrip(
          active: _mode,
          totals: {
            'all': t.net,
            for (final m in payModes) m: t.byMode[m] ?? 0,
            'refunds': refunds,
          },
          onTap: (m) => setState(() => _mode = m),
        ),
      ),
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Row(
            children: [
              _FilterChip(
                icon: LucideIcons.calendarRange,
                label: _period.label,
                onTap: () async {
                  final v = await showAppPicker<_Period>(
                    context,
                    title: 'Period',
                    selected: _period,
                    options: [
                      for (final p in _Period.values) DropOption(p, p.label),
                    ],
                  );
                  if (v != null) setState(() => _period = v.value);
                },
              ),
              if (firm.ledgers.length > 1) ...[
                const SizedBox(width: 8),
                Flexible(
                  child: _FilterChip(
                    icon: LucideIcons.building2,
                    label: _entity == 0
                        ? 'All Entities'
                        : firm.ledger(_entity).name,
                    onTap: () async {
                      final v = await showAppPicker<int>(
                        context,
                        title: 'Received In',
                        selected: _entity,
                        options: [
                          const DropOption(0, 'All Entities'),
                          for (final l in firm.ledgers)
                            DropOption(
                              l.id,
                              l.name,
                              subtitle: l.bank['bankName'],
                            ),
                        ],
                      );
                      if (v != null) setState(() => _entity = v.value);
                    },
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      SliverToBoxAdapter(
        child: _ResultLine(
          '${shown.length} ${shown.length == 1 ? 'entry' : 'entries'}',
        ),
      ),
      if (shown.isEmpty)
        SliverToBoxAdapter(
          child: _Empty(
            icon: LucideIcons.receipt,
            text:
                'No money ${_mode == 'refunds' ? 'refunded' : 'received'} '
                'in this period',
          ),
        ),
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        sliver: SliverList.separated(
          itemCount: shown.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (_, i) => _MoneyCard(row: shown[i], firm: firm),
        ),
      ),
    ];
  }

  // ── Dues ──────────────────────────────────────────────────────────────

  List<Widget> _dues(List<CustomerDue> dues) {
    final byBucket = {
      for (final b in AgeBucket.values)
        b: dues.fold(0.0, (a, d) => a + d.byBucket[b]!),
    };
    final shown = [
      for (final d in dues)
        if ((_bucket == null || d.byBucket[_bucket]! > 0) &&
            _has([d.customer, d.phone, for (final b in d.bills) b.bill.no]))
          d,
    ];
    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          child: Column(
            children: [
              for (final pair in [
                [AgeBucket.upTo30, AgeBucket.upTo60],
                [AgeBucket.upTo90, AgeBucket.over90],
              ]) ...[
                Row(
                  children: [
                    for (final (i, b) in pair.indexed) ...[
                      if (i > 0) const SizedBox(width: 10),
                      Expanded(
                        child: _BucketTile(
                          bucket: b,
                          total: byBucket[b]!,
                          customers: dues
                              .where((d) => d.byBucket[b]! > 0)
                              .length,
                          selected: _bucket == b,
                          onTap: () =>
                              setState(() => _bucket = _bucket == b ? null : b),
                        ),
                      ),
                    ],
                  ],
                ),
                if (pair.first == AgeBucket.upTo30) const SizedBox(height: 10),
              ],
            ],
          ),
        ),
      ),
      SliverToBoxAdapter(
        child: _ResultLine(
          '${shown.length} customer${shown.length == 1 ? '' : 's'}',
        ),
      ),
      if (shown.isEmpty)
        SliverToBoxAdapter(
          child: _Empty(
            icon: LucideIcons.badgeCheck,
            text:
                'No dues${_bucket == null ? '' : ' in ${_bucket!.label} days'}'
                '. Everyone has paid.',
          ),
        ),
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        sliver: SliverList.separated(
          itemCount: shown.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (_, i) {
            final d = shown[i];
            final key = '${d.customerId ?? d.bills.first.bill.id}';
            return _DueCard(
              due: d,
              open: _open == key,
              onToggle: () => setState(() => _open = _open == key ? null : key),
            );
          },
        ),
      ),
    ];
  }

  // ── Advances ──────────────────────────────────────────────────────────

  List<Widget> _advances(
    PaymentsBook book,
    List<GarageBill> bills,
    CustomersState people,
  ) {
    final shown = [
      for (final a in book.advances)
        if ((!_withBalance || a.left > 0) &&
            _has([a.no, people.customer(a.customerId)?.name ?? '']))
          a,
    ];
    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ChoiceChipX(
                label: 'With Balance',
                selected: _withBalance,
                onTap: () => setState(() => _withBalance = true),
              ),
              ChoiceChipX(
                label: 'All Advances',
                selected: !_withBalance,
                onTap: () => setState(() => _withBalance = false),
              ),
            ],
          ),
        ),
      ),
      SliverToBoxAdapter(
        child: _ResultLine(
          '${shown.length} advance${shown.length == 1 ? '' : 's'}',
        ),
      ),
      if (shown.isEmpty)
        const SliverToBoxAdapter(
          child: _Empty(icon: LucideIcons.wallet, text: 'No advances held'),
        ),
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        sliver: SliverList.separated(
          itemCount: shown.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (_, i) => _AdvanceCard(
            advance: shown[i],
            customer: people.customer(shown[i].customerId)?.name ?? 'Customer',
            openBills: openBills(bills, customerId: shown[i].customerId).length,
          ),
        ),
      ),
    ];
  }
}

/// Received / Dues / Advances / Cash Closing, with counts.
class _Tabs extends StatelessWidget {
  const _Tabs({
    required this.active,
    required this.counts,
    required this.onTap,
  });

  final PaymentsTab active;
  final Map<PaymentsTab, int> counts;
  final ValueChanged<PaymentsTab> onTap;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Row(
      children: [
        for (final t in PaymentsTab.values)
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Material(
              color: t == active ? Tone.navy : Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(99),
                side: BorderSide(
                  color: t == active ? Tone.navy : Tone.hairline,
                ),
              ),
              child: InkWell(
                customBorder: const StadiumBorder(),
                onTap: () => onTap(t),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        t.icon,
                        size: 13,
                        color: t == active
                            ? Colors.white.withValues(alpha: 0.85)
                            : Tone.muted,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        t.label,
                        style: AppText.sm.copyWith(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: t == active ? Colors.white : Tone.body,
                        ),
                      ),
                      if (counts[t] case final n?) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: t == active
                                ? Colors.white.withValues(alpha: 0.16)
                                : Tone.wash,
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            '$n',
                            style: AppText.xs.copyWith(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: t == active ? Colors.white : Tone.muted,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

class _ResultLine extends StatelessWidget {
  const _ResultLine(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 18, 16, 10),
    child: Text(
      text.toUpperCase(),
      style: AppText.xs.copyWith(
        fontSize: 11,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.8,
        color: Tone.muted,
      ),
    ),
  );
}

class _Empty extends StatelessWidget {
  const _Empty({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
    child: SectionCard(
      child: EmptyNote(icon: icon, text: text),
    ),
  );
}

/// All / UPI / Cash / Card / Bank / Refunds, each with its total.
class _ModeStrip extends StatelessWidget {
  const _ModeStrip({
    required this.active,
    required this.totals,
    required this.onTap,
  });

  final String active;
  final Map<String, double> totals;
  final ValueChanged<String> onTap;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
    child: Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0xFFECEEF2),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          for (final MapEntry(key: m, value: v) in totals.entries)
            GestureDetector(
              onTap: () => onTap(m),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: m == active ? Colors.white : Colors.transparent,
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: m == active
                      ? const [
                          BoxShadow(
                            color: Color(0x14000000),
                            blurRadius: 4,
                            offset: Offset(0, 1),
                          ),
                        ]
                      : null,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      switch (m) {
                        'all' => 'All',
                        'refunds' => 'Refunds',
                        _ => m,
                      },
                      style: AppText.xs.copyWith(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: m == active ? Tone.accent : Tone.muted,
                      ),
                    ),
                    Text(
                      _signed(v),
                      style: AppText.sm.copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: v < 0 ? Tone.negative : Tone.ink,
                        fontFeatures: tabular,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

/// A rounded filter button: icon, value, chevron.
class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(99),
      side: const BorderSide(color: Tone.hairline),
    ),
    child: InkWell(
      customBorder: const StadiumBorder(),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: Tone.muted),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.sm.copyWith(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Tone.body,
                ),
              ),
            ),
            const SizedBox(width: 4),
            const Icon(LucideIcons.chevronDown, size: 14, color: Tone.muted),
          ],
        ),
      ),
    ),
  );
}

/// One money movement: who, what for and how much; then its kind, mode
/// and when.
class _MoneyCard extends ConsumerWidget {
  const _MoneyCard({required this.row, required this.firm});

  final MoneyRow row;
  final GarageFirm firm;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = row;
    final (bg, fg) = _kindColors(r.kind);
    final meta = AppText.xs.copyWith(color: Tone.muted);
    return Container(
      decoration: raisedSurface(),
      clipBehavior: Clip.antiAlias,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: () => openMoneyReceipt(context, ref, row: r),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 4, 12),
                child: Row(
                  children: [
                    ClientAvatar(name: r.customer, size: 40),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            r.customer,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.base.copyWith(
                              fontWeight: FontWeight.w700,
                              color: Tone.ink,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${r.no} · ${r.against}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: meta,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      r.kind == MoneyKind.adjusted
                          ? formatInr(r.value)
                          : _signed(r.amount),
                      style: AppText.base.copyWith(
                        fontWeight: FontWeight.w800,
                        color: r.kind == MoneyKind.adjusted
                            ? Tone.muted
                            : r.amount < 0
                            ? Tone.negative
                            : Tone.ink,
                        fontFeatures: tabular,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Receipt options',
                      icon: const Icon(
                        LucideIcons.ellipsisVertical,
                        size: 18,
                        color: Tone.muted,
                      ),
                      onPressed: () => showActionMenu(
                        context,
                        title: r.no,
                        subtitle: r.customer,
                        actions: [
                          MenuAction(
                            'View Receipt',
                            LucideIcons.receipt,
                            () => openMoneyReceipt(context, ref, row: r),
                          ),
                          MenuAction(
                            'Print',
                            LucideIcons.printer,
                            () => openPdf(
                              context,
                              garageMoneyPdfUrl(r),
                              title: r.no,
                            ),
                          ),
                          MenuAction(
                            'Send On WhatsApp',
                            LucideIcons.messageCircle,
                            () => sendOnWhatsApp(
                              context,
                              ref,
                              phone: r.phone,
                              text: _whatsAppText(r, firm),
                            ),
                          ),
                          if (r.billId != null && r.kind != MoneyKind.refund)
                            MenuAction(
                              'Open ${r.against}',
                              LucideIcons.receiptText,
                              () => openInvoiceView(
                                context,
                                r.billId!,
                                number: r.against,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                decoration: const BoxDecoration(
                  border: Border(top: BorderSide(color: Tone.hairline)),
                ),
                child: Row(
                  children: [
                    Pill(r.kind.label, fg: fg, bg: bg),
                    const SizedBox(width: 8),
                    Icon(modeIcon(r.mode), size: 14, color: Tone.muted),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        [
                          r.mode,
                          if (r.reference.isNotEmpty) r.reference,
                        ].join(' · '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.xs.copyWith(color: Tone.body),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        '${fmtDay(r.at)}, ${fmtClock(r.at)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.right,
                        style: meta,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _whatsAppText(MoneyRow r, GarageFirm firm) {
  final business = firm.ledger(r.ledger).name;
  return r.kind == MoneyKind.refund
      ? 'Hi ${r.customer}, we have refunded ${formatInr(r.value)} by '
            '${r.mode} (${r.no}). – $business'
      : 'Hi ${r.customer}, thank you! We received ${formatInr(r.value)} by '
            '${r.mode} against ${r.against}. Receipt ${r.no}, '
            '${fmtDay(r.at)}. – $business';
}

/// "31-60 Days", the total owed in it and by how many customers.
class _BucketTile extends StatelessWidget {
  const _BucketTile({
    required this.bucket,
    required this.total,
    required this.customers,
    required this.selected,
    required this.onTap,
  });

  final AgeBucket bucket;
  final double total;
  final int customers;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = _bucketColors(bucket);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      decoration: selected
          ? pickDecoration(true)
          : BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Tone.hairline),
            ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Pill('${bucket.label} Days', fg: fg, bg: bg),
                const SizedBox(height: 8),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    formatInr(total),
                    style: AppText.lg.copyWith(
                      fontWeight: FontWeight.w800,
                      color: Tone.ink,
                      fontFeatures: tabular,
                    ),
                  ),
                ),
                Text(
                  '$customers customer${customers == 1 ? '' : 's'}',
                  style: AppText.xs.copyWith(color: Tone.muted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One customer's dues: name, oldest bill's age, bills and advance, the
/// total; Remind and Collect (or Use Advance); the bills when opened.
class _DueCard extends ConsumerWidget {
  const _DueCard({
    required this.due,
    required this.open,
    required this.onToggle,
  });

  final CustomerDue due;
  final bool open;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = due;
    final (bg, fg) = _bucketColors(d.bucket);
    return Container(
      decoration: raisedSurface(),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onToggle,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                child: Row(
                  children: [
                    ClientAvatar(name: d.customer, size: 40),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  d.customer,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppText.base.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: Tone.ink,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Pill('${d.oldest} days', fg: fg, bg: bg),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text.rich(
                            TextSpan(
                              text:
                                  '${d.phone.isEmpty ? 'No mobile' : d.phone}'
                                  ' · ${d.bills.length} '
                                  '${d.bills.length == 1 ? 'bill' : 'bills'}',
                              children: [
                                if (d.advance > 0)
                                  TextSpan(
                                    text: ' · Advance ${formatInr(d.advance)}',
                                    style: const TextStyle(
                                      color: Color(0xFF067647),
                                    ),
                                  ),
                              ],
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.xs.copyWith(color: Tone.muted),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          formatInr(d.total),
                          style: AppText.base.copyWith(
                            fontWeight: FontWeight.w800,
                            color: Tone.negative,
                            fontFeatures: tabular,
                          ),
                        ),
                        Icon(
                          open
                              ? LucideIcons.chevronUp
                              : LucideIcons.chevronDown,
                          size: 16,
                          color: Tone.faint,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (open)
            Container(
              color: Tone.wash,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Column(
                children: [
                  for (final b in d.bills)
                    InkWell(
                      onTap: () => openInvoiceView(
                        context,
                        b.bill.id,
                        number: b.bill.no,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 9),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    b.bill.no,
                                    style: AppText.sm.copyWith(
                                      fontWeight: FontWeight.w700,
                                      color: Tone.accent,
                                    ),
                                  ),
                                  Text(
                                    [
                                      fmtDay(b.bill.at),
                                      b.bill.vehicleName.isEmpty
                                          ? '—'
                                          : b.bill.vehicleName,
                                      '${b.age} days',
                                    ].join(' · '),
                                    style: AppText.xs.copyWith(
                                      color: Tone.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              formatInr(b.outstanding),
                              style: AppText.sm.copyWith(
                                fontWeight: FontWeight.w700,
                                color: Tone.ink,
                                fontFeatures: tabular,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: Tone.hairline)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: AppButton.negative(
                    label: 'Remind',
                    icon: LucideIcons.messageCircle,
                    size: AppButtonSize.small,
                    expand: true,
                    onPressed: () => sendOnWhatsApp(
                      context,
                      ref,
                      phone: d.phone,
                      text: duesReminder(d, ref),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: d.advance > 0 && d.customerId != null
                      ? AppButton.negative(
                          label: 'Use Advance',
                          icon: LucideIcons.wallet,
                          size: AppButtonSize.small,
                          expand: true,
                          onPressed: () {
                            final used = ref
                                .read(paymentsStore.notifier)
                                .applyAdvances(
                                  ref.read(garageBillsProvider),
                                  d.customerId!,
                                );
                            toast(
                              context,
                              '${formatInr(used)} of advance set against '
                              "${d.customer}'s bills",
                            );
                          },
                        )
                      : AppButton.positive(
                          label: 'Collect',
                          icon: LucideIcons.indianRupee,
                          size: AppButtonSize.small,
                          expand: true,
                          onPressed: d.customerId == null
                              ? null
                              : () => openRecordPayment(
                                  context,
                                  ref,
                                  customerId: d.customerId,
                                ),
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

/// One advance: whose, when, what for, what is left of it; Use On Bills
/// and Refund while some is left.
class _AdvanceCard extends ConsumerWidget {
  const _AdvanceCard({
    required this.advance,
    required this.customer,
    required this.openBills,
  });

  final Advance advance;
  final String customer;
  final int openBills;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final a = advance;
    final left = a.left;
    final (label, bg, fg) = left > 0
        ? ('Open', const Color(0xFFECFDF3), const Color(0xFF067647))
        : a.refunded > 0
        ? ('Refunded', Tone.negativeWash, Tone.negative)
        : ('Used', Tone.wash, Tone.body);
    final spent = a.amount <= 0 ? 0.0 : (a.used + a.refunded) / a.amount;
    return Container(
      decoration: raisedSurface(),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      customer,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.base.copyWith(
                        fontWeight: FontWeight.w700,
                        color: Tone.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Icon(modeIcon(a.mode), size: 13, color: Tone.muted),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            '${a.no} · ${fmtDay(a.at)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.xs.copyWith(color: Tone.muted),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Pill(label, fg: fg, bg: bg),
            ],
          ),
          if (a.note.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              a.note,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: AppText.sm.copyWith(color: Tone.body),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Left', style: AppText.xs.copyWith(color: Tone.muted)),
                    Text(
                      formatInr(left),
                      style: AppText.xl.copyWith(
                        fontWeight: FontWeight.w800,
                        color: Tone.ink,
                        fontFeatures: tabular,
                      ),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final t in [
                    'of ${formatInr(a.amount)}',
                    if (a.used > 0) 'Used ${formatInr(a.used)}',
                    if (a.refunded > 0) 'Refunded ${formatInr(a.refunded)}',
                  ])
                    Text(t, style: AppText.xs.copyWith(color: Tone.muted)),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: spent.clamp(0, 1),
              minHeight: 6,
              backgroundColor: Tone.wash,
              color: Tone.accent,
            ),
          ),
          if (left > 0) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: AppButton.negative(
                    label: openBills > 0 ? 'Use On Bills' : 'No Bills Yet',
                    icon: LucideIcons.wallet,
                    size: AppButtonSize.small,
                    expand: true,
                    onPressed: openBills == 0
                        ? null
                        : () {
                            final used = ref
                                .read(paymentsStore.notifier)
                                .applyAdvances(
                                  ref.read(garageBillsProvider),
                                  a.customerId,
                                );
                            toast(
                              context,
                              '${formatInr(used)} set against $openBills '
                              'bill(s)',
                            );
                          },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: AppButton.negative(
                    label: 'Refund',
                    icon: LucideIcons.undo2,
                    size: AppButtonSize.small,
                    expand: true,
                    onPressed: () => openRefundAdvance(context, ref, a),
                  ),
                ),
              ],
            ),
            if (openBills == 0) ...[
              const SizedBox(height: 6),
              Text(
                'No unpaid bills yet. It will be used at checkout.',
                style: AppText.xs.copyWith(color: Tone.muted),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

// ── Cash Closing ────────────────────────────────────────────────────────

/// End of the day (`CashClosing`): opening + cash received − cash refunds
/// − cash spent = expected in the drawer. Count it, say what goes to the
/// bank, and close the day; a difference needs a note.
class _CashClosing extends ConsumerStatefulWidget {
  const _CashClosing();

  @override
  ConsumerState<_CashClosing> createState() => _CashClosingState();
}

class _CashClosingState extends ConsumerState<_CashClosing> {
  DateTime _day = DateTime.now();
  String _counted = '';
  String _deposited = '';
  String _note = '';
  int _form = 0;
  String _outWhy = '';
  String _outAmt = '';
  int _outForm = 0;

  @override
  Widget build(BuildContext context) {
    final rows = ref.watch(moneyRowsProvider);
    final book = ref.watch(paymentsStore);
    final firm = ref.watch(garageFirmProvider);
    final day = cashDay(_day, rows, book);
    final dayRows = [
      for (final r in rows)
        if (sameDay(r.at, _day)) r,
    ];
    final modes = totalsByMode(dayRows);
    final today = sameDay(_day, DateTime.now());
    final closed = day.closing;
    final counted = double.tryParse(_counted) ?? 0;
    final dep = double.tryParse(_deposited) ?? 0;
    final diff = _counted.isEmpty
        ? 0.0
        : ((counted - day.expected) * 100).roundToDouble() / 100;
    final matched = diff.abs() < 0.5;
    final canClose =
        _counted.isNotEmpty &&
        dep <= counted &&
        (matched || _note.trim().isNotEmpty);

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Cash Closing · ${fmtDay(_day)}',
                      style: AppText.lg.copyWith(
                        fontWeight: FontWeight.w700,
                        color: Tone.ink,
                      ),
                    ),
                    Text(
                      'Count the drawer at the end of the day and close it',
                      style: AppText.xs.copyWith(color: Tone.muted),
                    ),
                  ],
                ),
              ),
              _FilterChip(
                icon: LucideIcons.calendarDays,
                label: today ? 'Today' : fmtDay(_day),
                onTap: () async {
                  final now = DateTime.now();
                  final d = await showDatePicker(
                    context: context,
                    initialDate: _day,
                    firstDate: DateTime(now.year - 2),
                    lastDate: now,
                  );
                  if (d != null) {
                    setState(() {
                      _day = d;
                      _counted = _deposited = _note = '';
                      _form++;
                    });
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 14),
          // Every mode for the day, and the net.
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 2.3,
            children: [
              for (final m in payModes)
                _ModeTotal(
                  icon: modeIcon(m),
                  label: m,
                  value: modes.byMode[m] ?? 0,
                ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Tone.selectedWash,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Tone.accent.withValues(alpha: 0.2)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Net For The Day',
                  style: AppText.xs.copyWith(
                    fontWeight: FontWeight.w600,
                    color: Tone.accent,
                  ),
                ),
                Text(
                  _signed(modes.net),
                  style: AppText.xl.copyWith(
                    fontWeight: FontWeight.w800,
                    color: Tone.ink,
                    fontFeatures: tabular,
                  ),
                ),
                if (firm.ledgers.length > 1)
                  for (final l in firm.ledgers)
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            l.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppText.xs.copyWith(color: Tone.muted),
                          ),
                        ),
                        Text(
                          _signed(
                            dayRows
                                .where((r) => r.ledger == l.id)
                                .fold(0.0, (a, r) => a + r.amount),
                          ),
                          style: AppText.xs.copyWith(
                            fontWeight: FontWeight.w600,
                            color: Tone.body,
                          ),
                        ),
                      ],
                    ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          SectionCard(
            title: 'Cash Drawer',
            icon: LucideIcons.banknote,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Line('Opening cash', formatInr(day.opening)),
                _Line(
                  'Cash received (${day.rows.where((r) => r.amount > 0).length})',
                  '+ ${formatInr(day.cashIn)}',
                  tone: Tone.positive,
                ),
                _Line(
                  'Cash refunds',
                  '− ${formatInr(day.refunds.abs())}',
                  tone: Tone.negative,
                ),
                _Line(
                  'Cash spent (${day.outs.length})',
                  '− ${formatInr(day.spent.abs())}',
                  tone: Tone.negative,
                ),
                _Line(
                  'Expected in drawer',
                  formatInr(day.expected),
                  strong: true,
                ),
                const SizedBox(height: 12),
                if (closed != null)
                  _ClosedNote(closed)
                else ...[
                  AppInput(
                    key: ValueKey('counted-$_form'),
                    label: 'Cash Counted',
                    required: true,
                    numeric: true,
                    prefixText: '₹ ',
                    hint: day.expected.toStringAsFixed(0),
                    onChanged: (v) => setState(() => _counted = v.trim()),
                  ),
                  const SizedBox(height: 12),
                  AppInput(
                    key: ValueKey('deposit-$_form'),
                    label: 'Deposit / Hand To Owner',
                    numeric: true,
                    prefixText: '₹ ',
                    hint: '0',
                    error: _counted.isNotEmpty && dep > counted
                        ? 'More than counted'
                        : null,
                    onChanged: (v) => setState(() => _deposited = v.trim()),
                  ),
                  if (_counted.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: matched
                            ? const Color(0xFFECFDF3)
                            : const Color(0xFFFFFAEB),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            matched
                                ? LucideIcons.circleCheck
                                : LucideIcons.triangleAlert,
                            size: 16,
                            color: matched
                                ? const Color(0xFF067647)
                                : const Color(0xFFB54708),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              matched
                                  ? 'Cash matches'
                                  : '${diff > 0 ? 'Excess' : 'Short'} by '
                                        '${formatInr(diff.abs())}. Add a note '
                                        'to close.',
                              style: AppText.sm.copyWith(
                                fontWeight: FontWeight.w600,
                                color: matched
                                    ? const Color(0xFF067647)
                                    : const Color(0xFFB54708),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Tomorrow opens with '
                      '${formatInr((counted - dep).clamp(0, double.infinity))}',
                      style: AppText.xs.copyWith(color: Tone.muted),
                    ),
                  ],
                  const SizedBox(height: 12),
                  AppInput(
                    key: ValueKey('note-$_form'),
                    label: 'Note',
                    hint: matched ? 'Optional' : 'Why is it different?',
                    onChanged: (v) => setState(() => _note = v),
                  ),
                  const SizedBox(height: 14),
                  AppButton.positive(
                    label: 'Close ${today ? 'Today' : fmtDay(_day)}',
                    icon: LucideIcons.lock,
                    expand: true,
                    onPressed: canClose
                        ? () {
                            final now = DateTime.now();
                            ref
                                .read(paymentsStore.notifier)
                                .closeDay(
                                  DayClosing(
                                    day: DateTime(
                                      _day.year,
                                      _day.month,
                                      _day.day,
                                    ),
                                    opening: day.opening,
                                    cashIn: day.cashIn,
                                    cashOut: day.cashOut,
                                    expected: day.expected,
                                    counted: counted,
                                    deposited: dep,
                                    note: _note.trim(),
                                    closedBy: ref.read(garageUserProvider).name,
                                    closedAt: now,
                                  ),
                                );
                            toast(
                              context,
                              '${fmtDay(_day)} closed. '
                              '${matched ? 'Cash matched' : '${diff > 0 ? 'Excess' : 'Short'} by ${formatInr(diff.abs())}'}',
                            );
                            setState(() {
                              _counted = _deposited = _note = '';
                              _form++;
                            });
                          }
                        : null,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          SectionCard(
            title: 'Cash Received',
            icon: LucideIcons.arrowDownLeft,
            action: Text(
              '${day.rows.length} entries',
              style: AppText.xs.copyWith(color: Tone.muted),
            ),
            child: day.rows.isEmpty
                ? const EmptyNote(
                    icon: LucideIcons.banknote,
                    text: 'No cash received on this day',
                  )
                : Column(
                    children: [
                      for (final r in day.rows)
                        _CashLine(
                          title: r.customer,
                          sub: '${r.no} · ${r.against} · ${fmtClock(r.at)}',
                          amount: r.amount,
                          onTap: () => openMoneyReceipt(context, ref, row: r),
                        ),
                    ],
                  ),
          ),
          const SizedBox(height: 14),
          SectionCard(
            title: 'Cash Spent',
            icon: LucideIcons.arrowUpRight,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Petty expenses paid from the drawer',
                  style: AppText.xs.copyWith(color: Tone.muted),
                ),
                const SizedBox(height: 8),
                if (day.outs.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      'Nothing spent from the drawer',
                      style: AppText.sm.copyWith(color: Tone.muted),
                    ),
                  ),
                for (final o in day.outs)
                  _CashLine(
                    title: o.purpose,
                    sub: fmtClock(o.at),
                    amount: -o.amount,
                    onRemove: closed == null
                        ? () => ref
                              .read(paymentsStore.notifier)
                              .removeCashOut(o.id)
                        : null,
                  ),
                if (closed == null) ...[
                  const SizedBox(height: 10),
                  AppInput(
                    key: ValueKey('why-$_outForm'),
                    label: 'What For',
                    hint: 'e.g. Tea, courier',
                    onChanged: (v) => setState(() => _outWhy = v),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: AppInput(
                          key: ValueKey('amt-$_outForm'),
                          label: 'Amount',
                          numeric: true,
                          prefixText: '₹ ',
                          hint: '0',
                          onChanged: (v) => setState(() => _outAmt = v),
                        ),
                      ),
                      const SizedBox(width: 10),
                      AppButton.negative(
                        label: 'Add',
                        icon: LucideIcons.plus,
                        onPressed:
                            (double.tryParse(_outAmt) ?? 0) > 0 &&
                                _outWhy.trim().isNotEmpty
                            ? () {
                                final a = double.parse(_outAmt);
                                ref
                                    .read(paymentsStore.notifier)
                                    .addCashOut(_day, a, _outWhy.trim());
                                toast(
                                  context,
                                  '${formatInr(a)} cash out added',
                                );
                                setState(() {
                                  _outWhy = _outAmt = '';
                                  _outForm++;
                                });
                              }
                            : null,
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),
          SectionCard(
            title: 'Past Closings',
            icon: LucideIcons.history,
            child: book.closings.isEmpty
                ? const EmptyNote(
                    icon: LucideIcons.lock,
                    text: 'No days closed yet',
                  )
                : Column(
                    children: [
                      for (final c in [
                        ...book.closings,
                      ]..sort((a, b) => b.day.compareTo(a.day)))
                        _PastClosing(c),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _ModeTotal extends StatelessWidget {
  const _ModeTotal({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final double value;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    decoration: surface(radius: 14),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Row(
          children: [
            Icon(icon, size: 14, color: Tone.muted),
            const SizedBox(width: 6),
            Text(
              label,
              style: AppText.xs.copyWith(
                fontWeight: FontWeight.w600,
                color: Tone.muted,
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            _signed(value),
            style: AppText.lg.copyWith(
              fontWeight: FontWeight.w800,
              color: value < 0 ? Tone.negative : Tone.ink,
              fontFeatures: tabular,
            ),
          ),
        ),
      ],
    ),
  );
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.value, {this.tone, this.strong = false});

  final String label;
  final String value;
  final Color? tone;
  final bool strong;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.only(top: strong ? 10 : 6, bottom: 6),
    margin: EdgeInsets.only(top: strong ? 4 : 0),
    decoration: strong
        ? const BoxDecoration(
            border: Border(top: BorderSide(color: Tone.hairline)),
          )
        : null,
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: (strong ? AppText.base : AppText.sm).copyWith(
              fontWeight: strong ? FontWeight.w700 : FontWeight.w400,
              color: strong ? Tone.ink : Tone.body,
            ),
          ),
        ),
        Text(
          value,
          style: (strong ? AppText.base : AppText.sm).copyWith(
            fontWeight: FontWeight.w700,
            color: tone ?? Tone.ink,
            fontFeatures: tabular,
          ),
        ),
      ],
    ),
  );
}

/// "Closed by … at …": counted, to bank, left for tomorrow, matched.
class _ClosedNote extends StatelessWidget {
  const _ClosedNote(this.c);

  final DayClosing c;

  @override
  Widget build(BuildContext context) {
    final matched = c.difference.abs() < 0.5;
    final fg = matched ? const Color(0xFF067647) : const Color(0xFFB54708);
    final style = AppText.sm.copyWith(color: fg);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: matched ? const Color(0xFFECFDF3) : const Color(0xFFFFFAEB),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(LucideIcons.lock, size: 15, color: fg),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Closed by ${c.closedBy} at ${fmtClock(c.closedAt)}',
                  style: style.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text('Counted ${formatInr(c.counted)}', style: style),
          Text('To bank ${formatInr(c.deposited)}', style: style),
          Text(
            'Left for tomorrow ${formatInr(c.counted - c.deposited)}',
            style: style,
          ),
          Text(
            matched
                ? 'Matched'
                : '${c.difference > 0 ? 'Excess' : 'Short'} '
                      '${formatInr(c.difference.abs())}',
            style: style.copyWith(fontWeight: FontWeight.w600),
          ),
          if (c.note.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(c.note, style: style),
          ],
        ],
      ),
    );
  }
}

class _CashLine extends StatelessWidget {
  const _CashLine({
    required this.title,
    required this.sub,
    required this.amount,
    this.onTap,
    this.onRemove,
  });

  final String title;
  final String sub;
  final double amount;
  final VoidCallback? onTap;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.sm.copyWith(
                    fontWeight: FontWeight.w600,
                    color: Tone.ink,
                  ),
                ),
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
            '${amount < 0 ? '−' : '+'} ${formatInr(amount.abs())}',
            style: AppText.sm.copyWith(
              fontWeight: FontWeight.w700,
              color: amount < 0 ? Tone.negative : Tone.positive,
              fontFeatures: tabular,
            ),
          ),
          if (onRemove != null)
            IconButton(
              tooltip: 'Remove',
              visualDensity: VisualDensity.compact,
              icon: const Icon(LucideIcons.trash2, size: 15, color: Tone.faint),
              onPressed: onRemove,
            ),
        ],
      ),
    ),
  );
}

/// A closed day: counted, difference and who closed it.
class _PastClosing extends StatelessWidget {
  const _PastClosing(this.c);

  final DayClosing c;

  @override
  Widget build(BuildContext context) {
    final matched = c.difference.abs() < 0.5;
    final meta = AppText.xs.copyWith(color: Tone.muted);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  fmtDay(c.day),
                  style: AppText.sm.copyWith(
                    fontWeight: FontWeight.w700,
                    color: Tone.ink,
                  ),
                ),
              ),
              Pill(
                matched
                    ? 'Matched'
                    : '${c.difference > 0 ? '+' : '−'}'
                          '${formatInr(c.difference.abs())}',
                fg: matched ? const Color(0xFF067647) : const Color(0xFFB54708),
                bg: matched ? const Color(0xFFECFDF3) : const Color(0xFFFFFAEB),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Opening ${formatInr(c.opening)} · In ${formatInr(c.cashIn)} · '
            'Out ${formatInr(c.cashOut)}',
            style: meta,
          ),
          Text(
            'Expected ${formatInr(c.expected)} · Counted '
            '${formatInr(c.counted)} · To bank ${formatInr(c.deposited)}',
            style: meta,
          ),
          Text('${c.closedBy} · ${fmtClock(c.closedAt)}', style: meta),
        ],
      ),
    );
  }
}
