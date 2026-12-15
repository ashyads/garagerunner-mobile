import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/pinned_bar.dart';
import '../clients/clients_store.dart' show draftStore;
import 'checkout_catalog.dart';
import 'checkout_store.dart';
import 'checkout_widgets.dart';

/// The client combobox ("Search client by name, phone or email...") as a
/// bottom sheet, with Walk-in on top.
void openClientSheet(BuildContext context, WidgetRef ref) {
  final search = ref.read(clientSearchStore.notifier)..open();
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.white,
    builder: (sheet) => _SearchSheet(
      title: 'Select customer',
      hint: 'Search customer by name, phone or email...',
      onSearch: search.search,
      list: const _ClientList(),
    ),
  );
}

const _petSearch = 'checkout-pet-search';

/// The client's pets as a searchable sheet, for clients with more pets
/// than fit as cards on the checkout screen.
void openPetSheet(BuildContext context, WidgetRef ref, List<Pet> pets) {
  ref.read(draftStore(_petSearch).notifier).reset({'q': ''});
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.white,
    builder: (sheet) => _SearchSheet(
      title: 'Select vehicle',
      hint: 'Search by model or number plate...',
      onSearch: (v) => ref.read(draftStore(_petSearch).notifier).set('q', v),
      list: _PetList(pets: pets),
    ),
  );
}

class _PetList extends ConsumerWidget {
  const _PetList({required this.pets});

  final List<Pet> pets;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final q = '${ref.watch(draftStore(_petSearch))['q'] ?? ''}'
        .trim()
        .toLowerCase();
    final selected = ref.watch(checkoutStore.select((s) => s.petId));
    final list = [
      for (final p in pets)
        if (q.isEmpty ||
            p.name.toLowerCase().contains(q) ||
            p.breed.toLowerCase().contains(q))
          p,
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
      children: [
        if (list.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'No result found',
              textAlign: TextAlign.center,
              style: AppText.sm.copyWith(color: AppColors.slate500),
            ),
          ),
        for (final p in list)
          _Option(
            selected: selected == p.id,
            onTap: () {
              if (selected != p.id) {
                ref.read(checkoutStore.notifier).togglePet(p.id);
              }
              Navigator.of(context).pop();
            },
            leading: const _IconAvatar(LucideIcons.car),
            title: p.name,
            subtitle: [p.breed, p.age].where((x) => x.isNotEmpty).join(' · '),
          ),
      ],
    );
  }
}

/// Catalog search (`Search catalog...`); the pick lands in [ledgerId].
void openCatalogSheet(BuildContext context, WidgetRef ref, int ledgerId) {
  final search = ref.read(catalogSearchStore.notifier)..open();
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.white,
    builder: (sheet) => _SearchSheet(
      title: 'Add Item',
      hint: search.productsOnly ? 'Search product...' : 'Search catalog...',
      onSearch: search.search,
      list: _CatalogList(ledgerId: ledgerId),
    ),
  );
}

class _SearchSheet extends StatelessWidget {
  const _SearchSheet({
    required this.title,
    required this.hint,
    required this.onSearch,
    required this.list,
  });

  final String title;
  final String hint;
  final ValueChanged<String> onSearch;
  final Widget list;

  @override
  Widget build(BuildContext context) {
    final insets = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: insets),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.75,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SheetTitle(title),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: AppSearchField(hint: hint, onChanged: onSearch),
            ),
            Expanded(child: list),
          ],
        ),
      ),
    );
  }
}

class _ClientList extends ConsumerWidget {
  const _ClientList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(checkoutStore);
    final store = ref.read(checkoutStore.notifier);
    final search = ref.watch(clientSearchStore);
    final remote = ref.read(clientSearchStore.notifier).remote;
    // Signed in, clients come from the server search; the one already
    // picked stays listed while it matches, as on the web.
    final picked = s.customer;
    final q = search.query.trim().toLowerCase();
    final list = !remote
        ? s.filteredCustomers
        : [
            if (picked != null &&
                !search.clients.any((c) => c.id == picked.id) &&
                (q.isEmpty || picked.name.toLowerCase().contains(q)))
              picked,
            ...search.clients,
          ];

    void pick(String id) {
      if (remote && id != anonymousId) {
        final c = list.firstWhere((x) => x.id == id);
        if (c.id != s.customerId) store.pickCustomer(c);
      } else {
        store.selectCustomer(id);
      }
      Navigator.of(context).pop();
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
      children: [
        if (remote && search.loading && list.isNotEmpty)
          const LinearProgressIndicator(minHeight: 2),
        if (s.customerQuery.isEmpty)
          _Option(
            selected: s.customerId == anonymousId,
            onTap: () => pick(anonymousId),
            leading: const _IconAvatar(LucideIcons.userRound),
            title: 'Walk-in Customer',
            subtitle: 'No customer record',
          ),
        if (remote && search.loading && list.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Center(
              child: SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              ),
            ),
          )
        else if (remote && search.error != null)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                Text(
                  search.error!,
                  textAlign: TextAlign.center,
                  style: AppText.sm.copyWith(color: AppColors.slate500),
                ),
                const SizedBox(height: 12),
                AppButton.negative(
                  label: 'Retry',
                  icon: LucideIcons.refreshCw,
                  size: AppButtonSize.small,
                  onPressed: ref.read(clientSearchStore.notifier).retry,
                ),
              ],
            ),
          )
        else if (list.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'No result found',
              textAlign: TextAlign.center,
              style: AppText.sm.copyWith(color: AppColors.slate500),
            ),
          ),
        for (final c in list)
          _Option(
            selected: s.customerId == c.id,
            onTap: () => pick(c.id),
            leading: InitialsAvatar(
              name: c.name,
              size: 36,
              radius: AppRadius.md,
              fontSize: 13,
            ),
            title: c.name,
            badges: [
              if (c.due > 0)
                _Badge(
                  'Due ${formatAmount(c.due)}',
                  AppColors.red600,
                  AppColors.red50,
                ),
              if (c.advance > 0)
                _Badge(
                  'Advance ${formatAmount(c.advance)}',
                  AppColors.emerald700,
                  AppColors.emerald50,
                ),
            ],
            subtitle: [
              c.phoneDisplay,
              c.email,
              c.pets.map((p) => p.name).join(', '),
            ].where((x) => x.trim().isNotEmpty).join(' | '),
          ),
      ],
    );
  }
}

class _CatalogList extends ConsumerWidget {
  const _CatalogList({required this.ledgerId});

  final int ledgerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final search = ref.watch(catalogSearchStore);
    final store = ref.read(catalogSearchStore.notifier);
    final remote = store.remote;
    // Rebuild when the cart changes, so items already added grey out.
    ref.watch(checkoutStore.select((s) => s.items));
    final checkout = ref.read(checkoutStore.notifier);
    final list = remote
        ? search.items
        : ref.watch(checkoutStore).filteredCatalog;

    Widget message(String text) => Padding(
      padding: const EdgeInsets.all(24),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: AppText.sm.copyWith(color: AppColors.slate500),
      ),
    );

    if (remote && search.loading && list.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(32),
        child: Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          ),
        ),
      );
    }
    if (remote && search.error != null) {
      return Column(
        children: [
          message(search.error!),
          AppButton.negative(
            label: 'Retry',
            icon: LucideIcons.refreshCw,
            size: AppButtonSize.small,
            onPressed: store.retry,
          ),
        ],
      );
    }
    if (list.isEmpty) return message('No result found');

    String? lastProduct;
    return ListView(
      padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
      children: [
        if (remote && search.loading)
          const LinearProgressIndicator(minHeight: 2),
        for (final c in list) ...[
          // Batches sit under their product's name, as on the web.
          if (c.product.isNotEmpty && c.product != lastProduct)
            _ProductHeader(
              name: lastProduct = c.product,
              batches: c.batchCount,
            ),
          _catalogOption(context, checkout, c),
        ],
      ],
    );
  }

  Widget _catalogOption(
    BuildContext context,
    CheckoutStore checkout,
    CatalogItem c,
  ) {
    final taken = checkout.inCart(c);
    final batch = c.product.isNotEmpty && c.name.startsWith('${c.product} - ');
    return _Option(
      selected: false,
      onTap: taken
          ? null
          : () {
              checkout.addItem(c, ledgerId: ledgerId);
              Navigator.of(context).pop();
            },
      leading: _IconAvatar(
        c.type == ItemType.service
            ? LucideIcons.wrench
            : batch
            ? LucideIcons.layers
            : LucideIcons.package,
      ),
      title: batch ? 'Batch ${c.name.substring(c.product.length + 3)}' : c.name,
      subtitle: [
        if (taken) 'Already added',
        if (!batch) c.type == ItemType.service ? 'Service' : 'Product',
        if (c.stock != null) '${c.stock} ${c.unit} in stock',
        if (c.gst > 0) 'GST ${NumberBox.fmt(c.gst)}%',
      ].join(' · '),
      trailing: Text(
        formatAmount(c.rate),
        style: AppText.sm.copyWith(
          fontWeight: FontWeight.w600,
          color: AppColors.slate900,
        ),
      ),
    );
  }
}

/// A product with batches: its name over the batches to pick from.
class _ProductHeader extends StatelessWidget {
  const _ProductHeader({required this.name, required this.batches});

  final String name;
  final int batches;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
    child: Row(
      children: [
        const Icon(LucideIcons.box, size: 15, color: AppColors.emerald700),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.sm.copyWith(
              fontWeight: FontWeight.w700,
              color: AppColors.slate900,
            ),
          ),
        ),
        Text(
          '$batches ${batches == 1 ? 'Batch' : 'Batches'}',
          style: AppText.xs.copyWith(
            fontWeight: FontWeight.w600,
            color: AppColors.slate500,
          ),
        ),
      ],
    ),
  );
}

class _Option extends StatelessWidget {
  const _Option({
    required this.selected,
    required this.onTap,
    required this.leading,
    required this.title,
    required this.subtitle,
    this.badges = const [],
    this.trailing,
  });

  final bool selected;

  /// Null greys the option out (already on the bill).
  final VoidCallback? onTap;
  final Widget leading;
  final String title;
  final String subtitle;
  final List<Widget> badges;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final option = Material(
      color: selected ? AppColors.blue50 : Colors.transparent,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              leading,
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          title,
                          style: AppText.base.copyWith(
                            fontWeight: FontWeight.w600,
                            color: AppColors.gray900,
                          ),
                        ),
                        ...badges,
                      ],
                    ),
                    if (subtitle.isNotEmpty)
                      Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.xs.copyWith(color: AppColors.gray500),
                      ),
                  ],
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: 8), trailing!],
              if (selected)
                const Padding(
                  padding: EdgeInsets.only(left: 8),
                  child: Icon(
                    LucideIcons.check,
                    size: 18,
                    color: AppColors.blue600,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    return onTap == null ? Opacity(opacity: 0.5, child: option) : option;
  }
}

class _IconAvatar extends StatelessWidget {
  const _IconAvatar(this.icon);

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: AppColors.slate100,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Icon(icon, size: 18, color: AppColors.slate600),
    );
  }
}

/// `CustomerBalanceBadges`.
class _Badge extends StatelessWidget {
  const _Badge(this.text, this.fg, this.bg);

  final String text;
  final Color fg;
  final Color bg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadius.xs),
      ),
      child: Text(
        text,
        style: AppText.xs.copyWith(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: fg,
        ),
      ),
    );
  }
}

// ── Past dues (`DueInvoicesDrawerV2`) ─────────────────────

void openPastDuesSheet(BuildContext context, WidgetRef ref) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.white,
    builder: (_) => SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.8,
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetTitle('Due Amounts'),
          Expanded(child: _PastDuesList()),
        ],
      ),
    ),
  );
}

class _PastDuesList extends ConsumerWidget {
  const _PastDuesList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(checkoutStore);
    final store = ref.read(checkoutStore.notifier);
    final invoices = s.customer?.dueInvoices ?? const <DueInvoice>[];

    if (invoices.isEmpty) {
      return Center(
        child: Text(
          'No due invoices found for this customer.',
          style: AppText.sm.copyWith(color: AppColors.gray500),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      children: [
        Text(
          'Tap an entity to collect that due in it. Tap it again to remove.',
          style: AppText.xs.copyWith(color: AppColors.slate500),
        ),
        const SizedBox(height: 16),
        for (final inv in invoices)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Timeline rail + dot.
                SizedBox(
                  width: 20,
                  child: Stack(
                    alignment: Alignment.topCenter,
                    children: [
                      Container(width: 2, color: AppColors.gray100),
                      Container(
                        margin: const EdgeInsets.only(top: 4),
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          color: AppColors.blue600,
                          shape: BoxShape.circle,
                          border: Border.all(color: AppColors.white, width: 3),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 20),
                    child: _DueInvoiceTile(
                      invoice: inv,
                      applied: s.appliedDueIds.contains(inv.id),
                      assignedTo: s.pastDueAssignments[inv.id],
                      ledgers: s.ledgers,
                      onAssign: (l) => store.assignPastDue(inv.id, l),
                      onRemove: () => store.removePastDue(inv.id),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _DueInvoiceTile extends StatelessWidget {
  const _DueInvoiceTile({
    required this.invoice,
    required this.applied,
    required this.assignedTo,
    required this.ledgers,
    required this.onAssign,
    required this.onRemove,
  });

  final DueInvoice invoice;
  final bool applied;
  final int? assignedTo;
  final List<Ledger> ledgers;
  final ValueChanged<int> onAssign;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final i = invoice;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    formatAmount(i.balanceDue),
                    style: AppText.lg.copyWith(
                      fontWeight: FontWeight.w700,
                      color: AppColors.gray900,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text.rich(
                    TextSpan(
                      text: DateFormat('dd MMM yyyy, HH:mm').format(i.date),
                      style: AppText.sm.copyWith(color: AppColors.gray500),
                      children: [
                        TextSpan(
                          text: ' • ${i.number}',
                          style: const TextStyle(
                            color: AppColors.blue600,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (i.bookingNumber != null)
                    Text(
                      'Appointment ID : #${i.bookingNumber}',
                      style: AppText.sm.copyWith(color: AppColors.blue600),
                    ),
                  if (i.petName != null)
                    Text.rich(
                      TextSpan(
                        text: 'Vehicle(s) : ',
                        style: AppText.sm.copyWith(color: AppColors.gray600),
                        children: [
                          TextSpan(
                            text: i.petName,
                            style: const TextStyle(
                              fontWeight: FontWeight.w500,
                              color: AppColors.gray900,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            if (applied)
              OutlinedButton.icon(
                onPressed: onRemove,
                icon: const Icon(LucideIcons.x, size: 12),
                label: const Text('Remove'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.red600,
                  backgroundColor: AppColors.red50,
                  side: const BorderSide(color: Color(0xFFFFC9C9)),
                  visualDensity: VisualDensity.compact,
                  textStyle: AppText.xs.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final l in ledgers)
              _EntityChip(
                ledger: l,
                selected: applied && assignedTo == l.id,
                onTap: () => onAssign(l.id),
              ),
          ],
        ),
      ],
    );
  }
}

class _EntityChip extends StatelessWidget {
  const _EntityChip({
    required this.ledger,
    required this.selected,
    required this.onTap,
  });

  final Ledger ledger;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.blue600 : AppColors.white,
      shape: StadiumBorder(
        side: BorderSide(
          color: selected ? AppColors.blue600 : AppColors.slate200,
        ),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 16,
                height: 16,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected
                      ? AppColors.white.withValues(alpha: 0.2)
                      : AppColors.slate100,
                ),
                child: Text(
                  ledger.name.substring(0, 1),
                  style: AppText.xs.copyWith(
                    fontSize: 9,
                    fontWeight: FontWeight.w700,
                    color: selected ? AppColors.white : AppColors.slate600,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                ledger.name,
                style: AppText.xs.copyWith(
                  fontWeight: FontWeight.w600,
                  color: selected ? AppColors.white : AppColors.slate600,
                ),
              ),
              if (selected) ...[
                const SizedBox(width: 4),
                const Icon(LucideIcons.x, size: 10, color: AppColors.white),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ── Lab requests (`LabRequestsDrawerV2`) ──────────────────

void openLabRequestsSheet(BuildContext context, WidgetRef ref) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.white,
    builder: (_) => SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.7,
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetTitle('Eligible Lab Requests'),
          Expanded(child: _LabRequestList()),
        ],
      ),
    ),
  );
}

class _LabRequestList extends ConsumerWidget {
  const _LabRequestList();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(checkoutStore);
    final list = s.customer?.labRequests ?? const <LabRequest>[];
    if (list.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: AppColors.slate50,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.slate100),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                LucideIcons.fileText,
                size: 32,
                color: AppColors.slate300,
              ),
              const SizedBox(height: 12),
              Text(
                'No eligible lab requests found.',
                style: AppText.sm.copyWith(
                  fontWeight: FontWeight.w500,
                  color: AppColors.slate600,
                ),
              ),
              Text(
                "Completed lab requests that haven't been billed yet will "
                'appear here.',
                textAlign: TextAlign.center,
                style: AppText.xs.copyWith(color: AppColors.slate500),
              ),
            ],
          ),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      children: [
        for (final r in list)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _LabRequestTile(
              request: r,
              selected: s.appliedLabIds.contains(r.id),
              onTap: () => ref.read(checkoutStore.notifier).toggleLabRequest(r),
            ),
          ),
      ],
    );
  }
}

class _LabRequestTile extends StatelessWidget {
  const _LabRequestTile({
    required this.request,
    required this.selected,
    required this.onTap,
  });

  final LabRequest request;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final r = request;
    final muted = AppText.sm.copyWith(color: AppColors.slate500);
    return Material(
      color: selected ? const Color(0xFFF2F7FD) : AppColors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: selected ? AppColors.petSelected : AppColors.slate200,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                selected ? LucideIcons.squareCheck : LucideIcons.square,
                size: 20,
                color: selected ? AppColors.petSelected : AppColors.slate400,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      r.number,
                      style: AppText.base.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.slate900,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Status: ${r.status.replaceAll('_', ' ').toLowerCase()}',
                      style: muted,
                    ),
                    Text(
                      'Completed: ${DateFormat('dd/MM/yyyy').format(r.completedAt)}',
                      style: muted,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Linked Services:',
                      style: AppText.xs.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.slate700,
                      ),
                    ),
                    for (final (name, price) in r.services)
                      Text(
                        '•  $name - ${formatAmount(price)}',
                        style: AppText.xs.copyWith(color: AppColors.slate600),
                      ),
                  ],
                ),
              ),
              Text(
                formatAmount(r.total),
                style: AppText.sm.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.slate900,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Estimate preview (`EstimatePreviewModal` / combined) ─────

/// One ledger's estimate, or the combined one when [ledger] is null.
void openEstimateSheet(BuildContext context, Ledger? ledger) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.slate100,
    builder: (_) => SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.88,
      child: _EstimatePreview(ledger: ledger),
    ),
  );
}

class _EstimatePreview extends ConsumerWidget {
  const _EstimatePreview({required this.ledger});

  final Ledger? ledger;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(checkoutStore);
    final ledgers = ledger == null
        ? s.ledgers.where((l) => s.itemsOf(l.id).isNotEmpty).toList()
        : [ledger!];
    final c = s.customer;
    final pet = c?.pets.where((p) => p.id == s.petId).firstOrNull;
    final small = AppText.xs.copyWith(color: AppColors.slate500);
    final grand = ledgers.fold<double>(0, (a, l) => a + s.subtotalOf(l));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SheetTitle(ledger == null ? 'Combined Estimate' : 'Estimate'),
        Expanded(
          // The estimate scrolls behind the pinned Share / Print bar.
          child: PinnedBarLayout(
            background: AppColors.slate100,
            bar: PinnedActionBar(
              child: Row(
                children: [
                  Expanded(
                    child: AppButton.negative(
                      label: 'Share',
                      icon: LucideIcons.share2,
                      expand: true,
                      onPressed: () => checkoutNotReady(context, 'Sharing'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: AppButton.positive(
                      label: 'Print',
                      icon: LucideIcons.printer,
                      expand: true,
                      onPressed: () => checkoutNotReady(context, 'Printing'),
                    ),
                  ),
                ],
              ),
            ),
            body: Builder(
              builder: (inner) => ListView(
                padding: EdgeInsets.fromLTRB(16, 0, 16, pinnedBarInset(inner)),
                children: [
                  // Paper.
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: raisedDecoration(radius: 6),
                    child: Column(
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
                                    'ESTIMATE',
                                    style: AppText.lg.copyWith(
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 1,
                                      color: AppColors.slate900,
                                    ),
                                  ),
                                  Text(
                                    ledgers.map((l) => l.name).join(' & '),
                                    style: small,
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              DateFormat('dd MMM yyyy').format(s.visitDate),
                              style: small,
                            ),
                          ],
                        ),
                        const Divider(height: 24),
                        Text(
                          'Bill to: ${c?.name ?? 'Walk-in Customer'}'
                          '${c == null ? '' : ' · ${c.phoneDisplay}'}',
                          style: AppText.sm.copyWith(color: AppColors.slate700),
                        ),
                        if (pet != null)
                          Text(
                            'Vehicle: ${pet.name} (${pet.breed})',
                            style: small,
                          ),
                        const SizedBox(height: 12),
                        for (final l in ledgers) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 6,
                            ),
                            color: l.isGst
                                ? AppColors.ledgerGst.withValues(alpha: 0.08)
                                : AppColors.ledgerExempt.withValues(
                                    alpha: 0.08,
                                  ),
                            child: Text(
                              l.title,
                              style: AppText.xs.copyWith(
                                fontWeight: FontWeight.w700,
                                color: l.isGst
                                    ? AppColors.ledgerGst
                                    : AppColors.ledgerExempt,
                              ),
                            ),
                          ),
                          for (final i in s.itemsOf(l.id))
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 6,
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          i.name,
                                          style: AppText.sm.copyWith(
                                            color: AppColors.slate900,
                                          ),
                                        ),
                                        Text(
                                          '${NumberBox.fmt(i.qty)} ${i.unitLabel} × '
                                          '${formatAmount(i.rate)}'
                                          '${i.discountAmount > 0 ? ' − ${formatAmount(i.discountAmount)}' : ''}'
                                          '${l.isGst && i.gst > 0 ? ' · GST ${NumberBox.fmt(i.gst)}%' : ''}',
                                          style: small,
                                        ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    formatAmount(i.total),
                                    style: AppText.sm.copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.slate900,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(8, 4, 8, 14),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    l.isGst
                                        ? 'Net ${formatAmount(s.netOf(l))} · GST ${formatAmount(s.subtotalOf(l) - s.netOf(l))}'
                                        : 'Exempt',
                                    style: small,
                                  ),
                                ),
                                Text(
                                  formatAmount(s.subtotalOf(l)),
                                  style: AppText.sm.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.slate900,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const Divider(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Grand total',
                                style: AppText.base.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.slate900,
                                ),
                              ),
                            ),
                            Text(
                              formatAmount(grand),
                              style: AppText.lg.copyWith(
                                fontWeight: FontWeight.w800,
                                color: AppColors.slate900,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'This is an estimate, not a tax invoice. Prices may '
                          'change at billing.',
                          style: small.copyWith(fontSize: 10),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
