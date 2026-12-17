import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/api/api_client.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_tone.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/action_menu.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_dropdown.dart';
import '../../core/widgets/app_input.dart';
import '../../core/widgets/app_refresh.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/page_header.dart';
import '../calendar/calendar_screen.dart' show CreateFab;
import '../checkout/checkout_entry.dart' show openNewCheckout;
import '../checkout/checkout_widgets.dart' show formatAmount;
import '../clients/clients_store.dart' show draftStore;
import '../clients/clients_widgets.dart'
    show ClientAvatar, EmptyNote, PetChip, SectionCard, showFormSheet;
import '../session/session_store.dart';
import '../checkout/checkout_store.dart' show checkoutSeedProvider;
import '../checkout/invoice_edit.dart' show openInvoiceEdit, openInvoiceLocked;
import 'invoice_view_screen.dart' show openInvoiceView;
import 'invoices_api.dart';
import 'receipt_view_screen.dart' show openReceiptView;
import 'invoices_store.dart';

/// Route name of a pushed Invoices page.
const invoicesRouteName = 'invoices';

MaterialPageRoute<void> invoicesRoute() => MaterialPageRoute<void>(
  settings: const RouteSettings(name: invoicesRouteName),
  builder: (_) => const InvoicesScreen(pushed: true),
);

void openInvoices(BuildContext context) =>
    Navigator.of(context, rootNavigator: true).push(invoicesRoute());

/// After an invoice is generated: back to the Invoices page it was started
/// from (closing checkout), or a new one if checkout wasn't opened from it.
void returnToInvoices(BuildContext context) {
  final nav = Navigator.of(context, rootNavigator: true);
  var found = false;
  nav.popUntil((r) {
    found = r.settings.name == invoicesRouteName;
    return found || r.isFirst;
  });
  if (!found) nav.push(invoicesRoute());
}

/// What the app can't do yet, said plainly (never a silent no-op).
void _notYet(BuildContext context, String what) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text('$what is coming to the app next.')));
}

void _toast(BuildContext context, String m) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(m)));

/// Invoices (`app/pr/receipts/page.tsx`, mobile view). The header holds the
/// open tab's actions (Invoices: Import, Export, dates; Receipts: Refund,
/// Import, Export, dates). The floating button bottom right is New Invoice on
/// Invoices and Receive Payment on Receipts. Then
/// search, Invoices / Receipts tabs, the payment-in / due / credit summary
/// and one detailed card per invoice or receipt.
class InvoicesScreen extends ConsumerStatefulWidget {
  const InvoicesScreen({super.key, this.pushed = false});

  final bool pushed;

  @override
  ConsumerState<InvoicesScreen> createState() => _InvoicesScreenState();
}

class _InvoicesScreenState extends ConsumerState<InvoicesScreen> {
  // Swipe left / right between Invoices and Receipts. The store's tab is
  // the source of truth; the pager follows it when a tab is tapped.
  late final _pages = PageController(
    initialPage: ref.read(invoicesStore).tab.index,
  );

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pushed = widget.pushed;
    ref.listen(invoicesStore.select((s) => s.tab), (_, t) {
      if (_pages.hasClients && (_pages.page ?? 0).round() != t.index) {
        _pages.animateToPage(
          t.index,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
        );
      }
    });
    final s = ref.watch(invoicesStore);
    final store = ref.read(invoicesStore.notifier);
    final session = ref.watch(sessionStore);
    final receipts = s.onReceipts;
    final canReceipts = session.can('clients.receipts.edit');
    final canCreate = receipts ? canReceipts : session.can('invoices.create');

    final calendar = HeaderIconButton(
      icon: LucideIcons.calendarRange,
      tooltip: 'Filter by date',
      onTap: () => _pickRange(context, ref),
    );
    final what = receipts ? 'Receipt' : 'Invoice';
    // Receipts: Refund, Import, Export, dates. Invoices: Import, Export,
    // dates. Receive Payment / New Invoice float bottom right.
    final export = AppButton.negative(
      label: 'Export',
      icon: LucideIcons.download,
      size: AppButtonSize.small,
      onPressed: () => _notYet(context, '$what export'),
    );
    final import = AppButton.negative(
      label: 'Import',
      icon: LucideIcons.fileInput,
      size: AppButtonSize.small,
      onPressed: () => _notYet(context, '$what import'),
    );
    final actions = <Widget>[
      if (receipts) ...[
        if (canReceipts)
          AppButton.negative(
            label: 'Refund',
            icon: LucideIcons.undo2,
            size: AppButtonSize.small,
            onPressed: () => _notYet(context, 'Refund'),
          ),
        import,
        export,
      ] else ...[
        import,
        export,
      ],
      calendar,
    ];

    final body = ColoredBox(
      color: Tone.canvas,
      child: Column(
        children: [
          PageHeader(showBack: pushed, actions: actions),
          _SearchBar(
            key: ValueKey(s.tab),
            initial: s.query,
            onChanged: store.setQuery,
          ),
          _Tabs(tab: s.tab),
          Expanded(
            child: PageView(
              controller: _pages,
              onPageChanged: (i) => store.setTab(InvoicesTab.values[i]),
              children: [
                _TabList(receipts: false, fabRoom: canCreate),
                _TabList(receipts: true, fabRoom: canCreate),
              ],
            ),
          ),
        ],
      ),
    );

    final page = Stack(
      children: [
        Positioned.fill(child: body),
        if (canCreate)
          Positioned(
            right: 16,
            bottom: 16 + (pushed ? MediaQuery.paddingOf(context).bottom : 0),
            child: receipts
                ? CreateFab(
                    icon: LucideIcons.handCoins,
                    label: 'Receive Payment',
                    onTap: () => _notYet(context, 'Receive Payment'),
                  )
                : CreateFab(
                    tooltip: 'New invoice',
                    onTap: () => openNewCheckout(context, ref),
                  ),
          ),
      ],
    );
    return pushed ? Scaffold(body: page) : page;
  }
}

/// One tab's page: the summary (invoices), states, cards, and more as it
/// scrolls.
class _TabList extends ConsumerWidget {
  const _TabList({required this.receipts, required this.fabRoom});

  final bool receipts;

  /// Leave room under the last card for the floating button.
  final bool fabRoom;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(invoicesStore);
    final store = ref.read(invoicesStore.notifier);
    final list = receipts ? s.receipts : s.invoices;
    final count = list.rows.length;
    final firstLoad = list.loading && count == 0;
    return AppRefresh(
      onRefresh: store.reload,
      child: NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n.metrics.axis == Axis.vertical && n.metrics.extentAfter < 400) {
            store.loadMore();
          }
          return false;
        },
        child: CustomScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          slivers: [
            if (!receipts) SliverToBoxAdapter(child: _Summary(s)),
            if (list.error != null)
              SliverToBoxAdapter(
                child: _ErrorNotice(text: list.error!, onRetry: store.reload),
              ),
            if (s.offline)
              const SliverToBoxAdapter(
                child: _Empty(
                  icon: LucideIcons.wifiOff,
                  text: 'Sign in and connect to the internet to see invoices.',
                ),
              )
            else if (firstLoad)
              const SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 48),
                  child: Center(
                    child: SizedBox(
                      width: 28,
                      height: 28,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    ),
                  ),
                ),
              )
            else if (count == 0 && list.error == null)
              SliverToBoxAdapter(
                child: _Empty(
                  icon: receipts
                      ? LucideIcons.receipt
                      : LucideIcons.receiptText,
                  text: receipts
                      ? 'No receipts found\nNo payments match the current '
                            'filters.'
                      : 'No invoices found\nNo invoices match the current '
                            'filters.',
                ),
              ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(16, receipts ? 14 : 4, 16, 0),
              sliver: receipts
                  ? SliverList.separated(
                      itemCount: s.receipts.rows.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 16),
                      itemBuilder: (_, i) =>
                          ReceiptCard(row: s.receipts.rows[i]),
                    )
                  : SliverList.separated(
                      itemCount: s.invoices.rows.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 16),
                      itemBuilder: (_, i) =>
                          InvoiceCard(row: s.invoices.rows[i]),
                    ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(16, 16, 16, fabRoom ? 104 : 40),
                child: Center(
                  child: list.loadingMore
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : count == 0
                      ? const SizedBox.shrink()
                      : Text(
                          'Showing $count of ${list.total}',
                          style: AppText.xs.copyWith(color: Tone.muted),
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> _pickRange(BuildContext context, WidgetRef ref) async {
  final s = ref.read(invoicesStore);
  final now = DateTime.now();
  final picked = await showDateRangePicker(
    context: context,
    firstDate: DateTime(now.year - 5),
    lastDate: now,
    initialDateRange: DateTimeRange(start: s.from, end: s.to),
  );
  if (picked == null) return;
  ref.read(invoicesStore.notifier).setRange(picked.start, picked.end);
}

/// Search with a clear button (the web's search input and its ✕).
class _SearchBar extends StatefulWidget {
  const _SearchBar({super.key, required this.initial, required this.onChanged});

  final String initial;
  final ValueChanged<String> onChanged;

  @override
  State<_SearchBar> createState() => _SearchBarState();
}

class _SearchBarState extends State<_SearchBar> {
  late final _c = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
      child: SizedBox(
        height: 44,
        child: ValueListenableBuilder(
          valueListenable: _c,
          builder: (context, v, _) => TextField(
            controller: _c,
            onChanged: widget.onChanged,
            style: AppText.input,
            textAlignVertical: TextAlignVertical.center,
            decoration: InputDecoration(
              hintText: 'Search invoice, customer, vehicle...',
              prefixIcon: const Icon(
                LucideIcons.search,
                size: 18,
                color: AppColors.gray500,
              ),
              suffixIcon: v.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear search',
                      icon: const Icon(LucideIcons.x, size: 16),
                      onPressed: () {
                        _c.clear();
                        widget.onChanged('');
                      },
                    ),
              filled: true,
              fillColor: AppColors.white,
              contentPadding: EdgeInsets.zero,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Tone.hairline),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Tone.hairline),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Invoices | Receipts, underlined like the web's tabs.
class _Tabs extends ConsumerWidget {
  const _Tabs({required this.tab});

  final InvoicesTab tab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Widget one(InvoicesTab t, String label) {
      final on = t == tab;
      return Expanded(
        child: InkWell(
          onTap: () => ref.read(invoicesStore.notifier).setTab(t),
          child: Container(
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: on ? Tone.accent : Colors.transparent,
                  width: 2.5,
                ),
              ),
            ),
            child: Text(
              label,
              style: AppText.base.copyWith(
                fontWeight: FontWeight.w700,
                color: on ? Tone.accent : Tone.muted,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Tone.hairline)),
      ),
      child: Row(
        children: [
          one(InvoicesTab.invoices, 'Invoices'),
          one(InvoicesTab.receipts, 'Receipts'),
        ],
      ),
    );
  }
}

/// "Total payment in", "Total due amount", "Credit used" (the web's chips).
class _Summary extends StatelessWidget {
  const _Summary(this.s);

  final InvoicesState s;

  @override
  Widget build(BuildContext context) {
    Widget tile(String label, double v, Color bg, Color fg) => Expanded(
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.xs.copyWith(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: fg,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                formatAmount(v),
                style: AppText.base.copyWith(
                  fontWeight: FontWeight.w800,
                  color: fg,
                ),
              ),
            ),
          ],
        ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
      child: Row(
        children: [
          tile(
            'Payment in',
            s.paymentIn,
            const Color(0xFFE6F5EC),
            const Color(0xFF096A36),
          ),
          const SizedBox(width: 8),
          tile(
            'Due amount',
            s.dueAmount,
            const Color(0xFFFDE9E7),
            const Color(0xFFC92A1D),
          ),
          const SizedBox(width: 8),
          tile(
            'Credit used',
            s.creditUsed,
            const Color(0xFFE8EDFF),
            const Color(0xFF2448B5),
          ),
        ],
      ),
    );
  }
}

/// One invoice (the web's mobile card), in three bands: the invoice (number,
/// status, when, booking, actions), who it's for (client and pet), and the
/// money (sale price, paid / due / credit, how it was paid).
class InvoiceCard extends ConsumerWidget {
  const InvoiceCard({super.key, required this.row});

  final InvoiceRow row;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final r = row;
    final client = r.customerName.isNotEmpty
        ? r.customerName
        : (r.generatedBy.isNotEmpty ? r.generatedBy : 'Anonymous');
    final phone = r.customerPhone.isEmpty
        ? ''
        : '${r.countryCode.isEmpty ? '' : '${r.countryCode} '}${r.customerPhone}';
    final when = r.appointmentDate;
    final money = <(String, double, Color)>[
      if (r.paid > 0) ('Paid', r.paid, Tone.positive),
      if (r.due > 0) ('Due', r.due, Tone.negative),
      if (r.credit > 0) ('Credit', r.credit, const Color(0xFF2448B5)),
    ];
    final meta = AppText.xs.copyWith(color: Tone.muted);

    return Container(
      decoration: raisedSurface(),
      clipBehavior: Clip.antiAlias,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          splashColor: Tone.wash,
          highlightColor: Tone.wash,
          // On the workshop's own bills the card opens the invoice in
          // checkout, greyed out until Edit Invoice.
          onTap: () => ref.read(checkoutSeedProvider) != null
              ? openInvoiceLocked(
                  context,
                  ref,
                  r.parentId ?? r.id,
                  number: r.number,
                )
              : openInvoiceView(context, r.parentId ?? r.id, number: r.number),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── The invoice ──
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 4, 0),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    '#${r.number}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppText.base.copyWith(
                                      fontWeight: FontWeight.w700,
                                      color: Tone.ink,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                InvoiceStatusBadge(r.status),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text.rich(
                              TextSpan(
                                children: [
                                  const WidgetSpan(
                                    alignment: PlaceholderAlignment.middle,
                                    child: Padding(
                                      padding: EdgeInsets.only(right: 5),
                                      child: Icon(
                                        LucideIcons.clock3,
                                        size: 12,
                                        color: Tone.faint,
                                      ),
                                    ),
                                  ),
                                  TextSpan(
                                    text: when == null
                                        ? 'No visit date'
                                        : DateFormat(
                                            'dd MMM yyyy • hh:mm a',
                                          ).format(when),
                                  ),
                                  if (r.bookingId.isNotEmpty)
                                    TextSpan(
                                      text: '  ·  Booking #${r.bookingId}',
                                      style: const TextStyle(color: Tone.faint),
                                    ),
                                ],
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: meta,
                            ),
                          ],
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Actions for invoice ${r.number}',
                      onPressed: () => _invoiceActions(context, ref, r),
                      icon: const Icon(
                        LucideIcons.ellipsisVertical,
                        size: 18,
                        color: Tone.body,
                      ),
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
                          if (phone.isNotEmpty) ...[
                            const SizedBox(height: 1),
                            Text(phone, style: meta),
                          ],
                        ],
                      ),
                    ),
                    if (r.petName.isNotEmpty) ...[
                      const SizedBox(width: 10),
                      PetChip(
                        name: r.petName,
                        breed: r.petBreed,
                        species: _species(r.petType),
                        maxWidth: 140,
                      ),
                    ],
                  ],
                ),
              ),

              // ── The money ──
              Container(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                decoration: const BoxDecoration(
                  color: Color(0xFFF8F9FB),
                  border: Border(top: BorderSide(color: Tone.hairline)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'SALE PRICE',
                                style: AppText.xs.copyWith(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.8,
                                  color: Tone.faint,
                                ),
                              ),
                              const SizedBox(height: 2),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  formatAmount(r.amount),
                                  style: AppText.lg.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: Tone.ink,
                                    fontFeatures: tabular,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (money.isNotEmpty)
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              for (final (label, v, c) in money)
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Text.rich(
                                    TextSpan(
                                      text: '$label  ',
                                      style: const TextStyle(color: Tone.muted),
                                      children: [
                                        TextSpan(
                                          text: formatAmount(v),
                                          style: TextStyle(
                                            color: c,
                                            fontWeight: FontWeight.w700,
                                            fontFeatures: tabular,
                                          ),
                                        ),
                                      ],
                                    ),
                                    style: AppText.xs,
                                  ),
                                ),
                            ],
                          ),
                      ],
                    ),
                    if (r.paymentModes != '-') ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          const Icon(
                            LucideIcons.wallet,
                            size: 13,
                            color: Tone.muted,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              r.paymentModes,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: meta.copyWith(fontWeight: FontWeight.w500),
                            ),
                          ),
                        ],
                      ),
                    ],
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

/// "DOG" / "dog" → "Dog", as [speciesIcon] expects.
String _species(String t) =>
    t.isEmpty ? t : t[0].toUpperCase() + t.substring(1).toLowerCase();

/// The invoice ⋮ menu, gated like the web by `flowStatus` and permissions.
void _invoiceActions(BuildContext context, WidgetRef ref, InvoiceRow r) {
  final session = ref.read(sessionStore);
  final canReceive =
      session.can('clients.receipts.edit') && r.canReceivePayment;
  final canRefund =
      session.can('clients.receipts.edit') && r.canRefund && !r.anonymous;
  final preview =
      !r.isDraft &&
      (r.readOnly
          ? session.can('invoices.view')
          : session.can('invoices.share') ||
                session.can('invoices.receipt.share'));
  final edit =
      !r.readOnly &&
      r.canEdit &&
      (session.can('invoices.edit') || session.can('clients.receipts.edit'));
  final nullify = r.canNullify && session.can('invoices.nullify');
  final delete = r.canDelete && session.can('invoices.delete');

  showActionMenu(
    context,
    title: 'Invoice #${r.number}',
    subtitle: r.customerName.isEmpty ? null : r.customerName,
    actions: [
      if (canReceive)
        MenuAction(
          'Receive Payment',
          LucideIcons.receiptText,
          () => _notYet(context, 'Receive Payment'),
        ),
      if (canRefund)
        MenuAction(
          'Refund',
          LucideIcons.undo2,
          () => _notYet(context, 'Refund'),
        ),
      MenuAction(
        'View Invoice',
        LucideIcons.eye,
        () => openInvoiceView(context, r.parentId ?? r.id, number: r.number),
      ),
      MenuAction(
        r.readOnly ? 'Invoice Print Preview' : 'Send / Share',
        LucideIcons.send,
        () => r.readOnly
            ? openInvoiceView(context, r.parentId ?? r.id, number: r.number)
            : openInvoiceView(
                context,
                r.parentId ?? r.id,
                number: r.number,
                share: true,
              ),
        enabled: preview,
      ),
      MenuAction(
        'Edit Invoice',
        LucideIcons.squarePen,
        () =>
            openInvoiceEdit(context, ref, r.parentId ?? r.id, number: r.number),
        enabled: edit,
      ),
      MenuAction(
        'Nullify Invoice',
        LucideIcons.ban,
        () => _openNullify(context, ref, r),
        enabled: nullify,
        danger: true,
      ),
      if (delete)
        MenuAction('Delete Invoice', LucideIcons.trash2, () async {
          final ok = await showConfirmSheet(
            context,
            title: 'Discard Draft',
            message:
                'Discard this draft invoice and all its billing entity '
                'invoices? Existing appointments will be kept.',
            yes: 'Discard Draft',
          );
          if (!ok) return;
          final err = await ref.read(invoicesStore.notifier).discardDraft(r.id);
          if (err != null && context.mounted) _toast(context, err);
        }, danger: true),
    ],
  );
}

/// `InvoiceNullifyDialog`: a reason, what nullifying settles, and how any
/// money already paid goes back (refund, client advance or none).
Future<void> _openNullify(
  BuildContext context,
  WidgetRef ref,
  InvoiceRow r,
) async {
  final id = 'nullify-${r.id}';
  final draft = ref.read(draftStore(id).notifier)
    ..reset({'loading': true, 'action': 'NULLIFY'});
  final store = ref.read(invoicesStore.notifier);
  () async {
    try {
      final (preview, products) = await (
        store.nullifyPreview(r.id),
        store.hasRestockProducts(r.id),
      ).wait;
      draft.setAll({
        'preview': preview,
        'products': products,
        'loading': false,
      });
    } on ParallelWaitError<dynamic, dynamic> catch (e) {
      final x = e.errors.$1;
      draft.setAll({
        'loading': false,
        'error': x is AsyncError && x.error is ApiException
            ? (x.error as ApiException).message
            : 'Could not load nullification details',
      });
    }
  }();

  await showFormSheet<void>(
    context,
    title: 'Nullify Invoice #${r.number}',
    subtitle: r.customerName.isEmpty ? null : r.customerName,
    icon: LucideIcons.ban,
    primary: 'Confirm Nullify',
    canSubmit: () {
      final d = ref.read(draftStore(id));
      final p = d['preview'] as NullifyPreview?;
      if (p == null || d['saving'] == true) return false;
      if (p.paymentsToSettle > 0) {
        final disp = d['disposition'] as String?;
        if (disp == null) return false;
        if (disp == 'CASH_REFUND' && d['refund'] == null) return false;
      }
      return true;
    },
    onSubmit: () async {
      final d = ref.read(draftStore(id));
      final p = d['preview'] as NullifyPreview?;
      if (p == null || d['saving'] == true) return;
      final remarks = '${d['remarks'] ?? ''}'.trim();
      if (remarks.isEmpty) {
        draft.set('error', 'Enter a reason to nullify this invoice.');
        return;
      }
      if (d['action'] == 'RESTOCK') {
        _notYet(context, 'Restock & Nullify (stock return)');
        return;
      }
      draft.setAll({'saving': true, 'error': null});
      final err = await store.nullify(
        r.id,
        p,
        remarks: remarks,
        disposition: d['disposition'] as String?,
        refund: d['refund'] as String?,
        reference: '${d['reference'] ?? ''}',
      );
      if (!context.mounted) return;
      if (err != null) {
        draft.setAll({'saving': false, 'error': err});
        return;
      }
      Navigator.of(context).pop();
    },
    body: (_) => Consumer(
      builder: (context, ref, _) {
        final d = ref.watch(draftStore(id));
        final p = d['preview'] as NullifyPreview?;
        final paid = p?.paymentsToSettle ?? 0;
        final disp = d['disposition'] as String?;
        final saving = d['saving'] == true;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (d['error'] case final String e)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(e, style: AppText.sm.copyWith(color: _red)),
              ),
            AppInput(
              label: 'Reason',
              required: true,
              hint: 'Why is this invoice being nullified?',
              maxLines: 3,
              maxLength: 255,
              enabled: !saving,
              onChanged: (v) => draft.setAll({'remarks': v, 'error': null}),
            ),
            const SizedBox(height: 14),
            if (d['loading'] == true)
              const LinearProgressIndicator(minHeight: 2)
            else if (p != null) ...[
              if (d['products'] == true) ...[
                _Choice(
                  options: const [
                    ('NULLIFY', 'Nullify Only'),
                    ('RESTOCK', 'Restock & Nullify'),
                  ],
                  value: d['action'] as String?,
                  onChanged: (v) => draft.setAll({'action': v, 'error': null}),
                ),
                const SizedBox(height: 14),
              ],
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Tone.wash,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    _Line('Payment to Settle', formatAmount(paid), bold: true),
                    _Line('Due Cleared', formatAmount(p.dueToClear)),
                    _Line(
                      'Applied Advance Restored',
                      formatAmount(p.advanceToRestore),
                    ),
                    if (p.entities.length > 1)
                      for (final (n, a) in p.entities)
                        _Line('#$n', formatAmount(a), small: true),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (paid > 0) ...[
                Text(
                  'How should ${formatAmount(paid)} be settled?',
                  style: AppText.sm.copyWith(
                    fontWeight: FontWeight.w600,
                    color: Tone.ink,
                  ),
                ),
                const SizedBox(height: 8),
                _Choice(
                  options: [
                    ('CASH_REFUND', 'Refund'),
                    if (p.canCreateAdvance)
                      ('CLIENT_ADVANCE', 'Client Advance'),
                    ('NO_REFUND', 'No Refund'),
                  ],
                  value: disp,
                  onChanged: (v) => draft.setAll({
                    'disposition': v,
                    'refund': null,
                    'reference': '',
                    'error': null,
                  }),
                ),
                if (disp == 'CASH_REFUND') ...[
                  const SizedBox(height: 12),
                  AppDropdown<String>(
                    label: 'Refund payment source / mode',
                    required: true,
                    value: d['refund'] as String?,
                    hint: 'Select payment source / mode',
                    options: [
                      for (final (v, l) in p.refundOptions) DropOption(v, l),
                    ],
                    onChanged: (v) =>
                        draft.setAll({'refund': v, 'error': null}),
                  ),
                  const SizedBox(height: 12),
                  AppInput(
                    label: 'Transaction / reference (optional)',
                    maxLength: 100,
                    enabled: !saving,
                    onChanged: (v) => draft.set('reference', v),
                  ),
                ],
                if (disp != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      disp == 'NO_REFUND'
                          ? '${formatAmount(paid)} will be retained. No '
                                'refund or new client advance will be issued.'
                          : '${formatAmount(paid)} will be '
                                '${disp == 'CASH_REFUND' ? 'refunded to the client.' : 'added to the client’s advance balance.'}',
                      style: AppText.sm.copyWith(color: Tone.body),
                    ),
                  ),
              ] else
                Text(
                  'No payment remains to refund or add to advance.',
                  style: AppText.sm.copyWith(color: Tone.body),
                ),
              if (p.advanceToRestore > 0)
                const _Note(
                  'Applied advance returns to the client’s existing advance '
                  'balance separately.',
                ),
              if (p.receipts.isNotEmpty)
                _Note(
                  'Receipts to void: ${p.receipts.join(', ')}. Any '
                  'allocations for other invoices remain on replacement '
                  'receipts.',
                ),
            ],
          ],
        );
      },
    ),
  );
}

const _red = Color(0xFFB42318);

class _Choice extends StatelessWidget {
  const _Choice({
    required this.options,
    required this.value,
    required this.onChanged,
  });

  final List<(String, String)> options;
  final String? value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final (i, (v, l)) in options.indexed) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: Material(
              color: value == v ? Tone.selectedWash : AppColors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: BorderSide(
                  color: value == v ? Tone.accent : Tone.hairline,
                  width: value == v ? 1.5 : 1,
                ),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => onChanged(v),
                child: Container(
                  height: 42,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Text(
                    l,
                    textAlign: TextAlign.center,
                    style: AppText.xs.copyWith(
                      fontWeight: FontWeight.w700,
                      color: value == v ? Tone.accent : Tone.body,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.label, this.value, {this.bold = false, this.small = false});

  final String label;
  final String value;
  final bool bold;
  final bool small;

  @override
  Widget build(BuildContext context) {
    final style = (small ? AppText.xs : AppText.sm).copyWith(
      color: small ? Tone.muted : Tone.body,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text(
            value,
            style: style.copyWith(
              fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
              color: small ? Tone.muted : Tone.ink,
            ),
          ),
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Text(text, style: AppText.xs.copyWith(color: Tone.muted)),
  );
}

/// One receipt (`ManagedReceiptsTable`, mobile), in the invoice card's
/// three bands: the receipt (number, type, Void, when), who paid and for
/// which invoices, and the money (amount, refunds negative; method and
/// where it was received).
class ReceiptCard extends StatelessWidget {
  const ReceiptCard({super.key, required this.row});

  final ReceiptRow row;

  @override
  Widget build(BuildContext context) {
    final r = row;
    final (bg, fg) = receiptKindColors(r.kind);
    final client = r.clientName.isEmpty ? 'Anonymous' : r.clientName;
    final meta = AppText.xs.copyWith(color: Tone.muted);

    return Opacity(
      opacity: r.voided ? 0.6 : 1,
      child: Container(
        decoration: raisedSurface(),
        clipBehavior: Clip.antiAlias,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: () => openReceiptView(context, r),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // ── The receipt ──
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 12, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    '#${r.number}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppText.base.copyWith(
                                      fontWeight: FontWeight.w700,
                                      color: Tone.ink,
                                      decoration: r.voided
                                          ? TextDecoration.lineThrough
                                          : null,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                InvoicePill(r.kind, bg, fg),
                                if (r.voided) ...[
                                  const SizedBox(width: 6),
                                  const InvoicePill(
                                    'Void',
                                    Color(0xFFFEE4E2),
                                    _red,
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                const Icon(
                                  LucideIcons.clock3,
                                  size: 12,
                                  color: Tone.faint,
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  r.date == null
                                      ? 'No date'
                                      : DateFormat(
                                          'dd MMM yyyy • hh:mm a',
                                        ).format(r.date!),
                                  style: meta,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const Icon(
                        LucideIcons.chevronRight,
                        size: 18,
                        color: Tone.faint,
                      ),
                    ],
                  ),
                ),

                // ── Who paid, for what ──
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
                            const SizedBox(height: 1),
                            Row(
                              children: [
                                const Icon(
                                  LucideIcons.receiptText,
                                  size: 12,
                                  color: Tone.faint,
                                ),
                                const SizedBox(width: 5),
                                Expanded(
                                  child: Text(
                                    r.invoices == '—'
                                        ? 'No invoice linked'
                                        : 'For ${r.invoices}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: meta,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // ── The money ──
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  decoration: const BoxDecoration(
                    color: Color(0xFFF8F9FB),
                    border: Border(top: BorderSide(color: Tone.hairline)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              r.isRefund ? 'REFUNDED' : 'AMOUNT',
                              style: AppText.xs.copyWith(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.8,
                                color: Tone.faint,
                              ),
                            ),
                            const SizedBox(height: 2),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                '${r.isRefund ? '- ' : ''}'
                                '${formatAmount(r.amount.abs())}',
                                style: AppText.lg.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: r.isRefund ? _red : Tone.ink,
                                  fontFeatures: tabular,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Flexible(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  LucideIcons.wallet,
                                  size: 13,
                                  color: Tone.muted,
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    r.method.isEmpty ? '—' : r.method,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppText.xs.copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: Tone.body,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (r.receivedIn.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                'Received in ${r.receivedIn}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: meta,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// `getReceiptTypeInfo` colours: Refund red, Credit note purple, Invoice
/// blue, Dues amber.
(Color, Color) receiptKindColors(String kind) => switch (kind) {
  'Refund' => (const Color(0xFFFEE4E2), _red),
  'Credit note' => (const Color(0xFFF4EBFF), const Color(0xFF6941C6)),
  'Invoice' => (const Color(0xFFEFF8FF), const Color(0xFF175CD3)),
  _ => (const Color(0xFFFEF9C3), const Color(0xFF854D0E)),
};

/// Status colours as the web's card: paid/generated green, refund red,
/// draft grey, due amber, app payments purple.
class InvoiceStatusBadge extends StatelessWidget {
  const InvoiceStatusBadge(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    final k = label.toLowerCase();
    final (Color bg, Color fg) = k == 'paid' || k == 'generated'
        ? (const Color(0xFFDCFCE7), const Color(0xFF166534))
        : k == 'refund'
        ? (const Color(0xFFFEE2E2), const Color(0xFF991B1B))
        : k.contains('due')
        ? (const Color(0xFFFEF9C3), const Color(0xFF854D0E))
        : k.contains('furrcrew') || k.contains('app')
        ? (const Color(0xFFF3E8FF), const Color(0xFF6B21A8))
        : (const Color(0xFFF1F5F9), const Color(0xFF1F2937));
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label.isEmpty ? '—' : label,
        style: AppText.xs.copyWith(fontWeight: FontWeight.w700, color: fg),
      ),
    );
  }
}

class InvoicePill extends StatelessWidget {
  const InvoicePill(this.text, this.bg, this.fg, {super.key});

  final String text;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(99),
    ),
    child: Text(
      text,
      style: AppText.xs.copyWith(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        color: fg,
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
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
    child: SectionCard(
      child: EmptyNote(icon: icon, text: text),
    ),
  );
}

class _ErrorNotice extends StatelessWidget {
  const _ErrorNotice({required this.text, required this.onRetry});

  final String text;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Material(
        color: const Color(0xFFFEF3F2),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onRetry,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                const Icon(LucideIcons.wifiOff, size: 16, color: _red),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(text, style: AppText.sm.copyWith(color: _red)),
                ),
                Text(
                  'Retry',
                  style: AppText.sm.copyWith(
                    color: _red,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
