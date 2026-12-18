import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_typography.dart';
import '../../core/widgets/common.dart';
import '../../core/widgets/page_header.dart';
import '../../features/clients/clients_widgets.dart';
import '../../features/invoices/invoice_view_screen.dart' show openInvoiceView;
import '../../features/returns/returns_screen.dart'
    show openClientReturn, openSupplierReturn;
import '../data/garage_models.dart';
import '../invoices/garage_invoices.dart';
import '../returns/garage_returns.dart';
import 'grn_detail_screen.dart' show openGrn;
import 'grn_form.dart' show openGrnForm;
import 'inventory_data.dart';
import 'inventory_screen.dart';
import 'product_form.dart';
import 'grn_scan.dart';

/// Item detail (the dashboard's `/inventory/:id`, FurrCrew's
/// ProductInventoryDetailV2): name with code, brand, category and HSN and
/// its status chips; a stock gauge beside eight numbers; then Batches,
/// Movement Log and Overview.

void openItem(BuildContext context, String id) => Navigator.of(
  context,
).push(MaterialPageRoute<void>(builder: (_) => ItemDetailScreen(id: id)));

enum _Tab { batches, movement, overview }

String _money(double n) => formatInr((n * 100).roundToDouble() / 100);

class ItemDetailScreen extends ConsumerStatefulWidget {
  const ItemDetailScreen({super.key, required this.id});

  final String id;

  @override
  ConsumerState<ItemDetailScreen> createState() => _ItemDetailState();
}

class _ItemDetailState extends ConsumerState<ItemDetailScreen> {
  _Tab _tab = _Tab.batches;

  @override
  Widget build(BuildContext context) {
    final inv = ref.watch(inventoryStore);
    final p = inv.product(widget.id);
    if (p == null) {
      return const Scaffold(
        backgroundColor: Tone.canvas,
        body: Column(
          children: [
            PageHeader(title: 'Master Inventory', showBack: true),
            Expanded(
              child: Center(
                child: EmptyNote(
                  icon: LucideIcons.packageX,
                  text: 'Item not found',
                ),
              ),
            ),
          ],
        ),
      );
    }
    final s = inv.stockOf(p);
    final batches = inv.batchesOf(p.id)
      ..sort((a, b) => b.received.compareTo(a.received));
    final moves = movementsOf(
      p,
      inv,
      bills: ref.watch(garageBillsProvider),
      returns: ref.watch(garageReturnsStore),
      grnNumbers: ref.watch(grnNumbersProvider),
    );

    return Scaffold(
      backgroundColor: Tone.canvas,
      body: Column(
        children: [
          PageHeader(
            title: 'Item Details',
            subtitle: p.code,
            showBack: true,
            actions: [
              HeaderIconButton(
                icon: LucideIcons.pencil,
                tooltip: 'Edit',
                onTap: () => openProductForm(context, editing: p),
              ),
              const SizedBox(width: 8),
              HeaderIconButton(
                icon: LucideIcons.ellipsisVertical,
                tooltip: 'More',
                onTap: () => showActionMenu(
                  context,
                  title: p.name,
                  subtitle: p.code,
                  actions: [
                    MenuAction(
                      'New GRN',
                      LucideIcons.plus,
                      () async {
                        final g = await openGrnForm(context, productId: p.id);
                        if (g != null && context.mounted) {
                          openGrn(context, g.id);
                        }
                      },
                      hint: 'Receive stock for this item',
                    ),
                    MenuAction(
                      'Scan GRN',
                      LucideIcons.scanLine,
                      () => scanGrn(context, productId: p.id),
                      hint: 'Read a supplier invoice',
                    ),
                    MenuAction(
                      p.archived ? 'Unarchive' : 'Archive',
                      p.archived
                          ? LucideIcons.archiveRestore
                          : LucideIcons.archive,
                      () =>
                          archiveProduct(context, ref, p, archive: !p.archived),
                      danger: !p.archived,
                    ),
                  ],
                ),
              ),
            ],
          ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                16,
                14,
                16,
                24 + MediaQuery.paddingOf(context).bottom,
              ),
              children: [
                _Header(product: p, stock: s),
                const SizedBox(height: 12),
                _GaugeCard(product: p, stock: s),
                const SizedBox(height: 14),
                _Tabs(
                  active: _tab,
                  batches: batches.length,
                  moves: moves.length,
                  onTap: (t) => setState(() => _tab = t),
                ),
                const SizedBox(height: 14),
                ...switch (_tab) {
                  _Tab.batches =>
                    batches.isEmpty
                        ? [
                            const _Empty(
                              'No batches yet. Stock arrives through a GRN or '
                              'opening stock.',
                            ),
                          ]
                        : [
                            for (final b in batches) ...[
                              _BatchCard(product: p, batch: b, inv: inv),
                              const SizedBox(height: 12),
                            ],
                          ],
                  _Tab.movement =>
                    moves.isEmpty
                        ? [const _Empty('No movements yet.')]
                        : [
                            for (final m in moves) ...[
                              _MoveCard(product: p, move: m),
                              const SizedBox(height: 12),
                            ],
                          ],
                  _Tab.overview => [_Overview(product: p)],
                },
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A rounded status chip with a border, as on the item header.
class _Chip extends StatelessWidget {
  const _Chip(this.text, {required this.fg, required this.bg, this.icon});

  final String text;
  final Color fg;
  final Color bg;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(99),
      border: Border.all(color: fg.withValues(alpha: 0.18)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 12, color: fg),
          const SizedBox(width: 4),
        ],
        Text(
          text,
          style: AppText.xs.copyWith(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: fg,
          ),
        ),
      ],
    ),
  );
}

class _Header extends StatelessWidget {
  const _Header({required this.product, required this.stock});

  final Product product;
  final StockInfo stock;

  @override
  Widget build(BuildContext context) {
    final p = product;
    final (sbg, sfg) = stockColors(stock.status);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: surface(radius: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            p.name,
            style: AppText.lg.copyWith(
              fontWeight: FontWeight.w700,
              color: Tone.ink,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Tone.wash,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  p.code,
                  style: AppText.xs.copyWith(
                    fontWeight: FontWeight.w600,
                    color: Tone.body,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
              Text(
                '· ${[p.brand, p.categories.join(', '), if (p.hsn.isNotEmpty) 'HSN ${p.hsn}'].join(' · ')}',
                style: AppText.xs.copyWith(color: Tone.muted),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _Chip(stock.status.label, fg: sfg, bg: sbg),
              p.saleEnabled
                  ? const _Chip(
                      'Sale ON',
                      fg: Color(0xFF067647),
                      bg: Color(0xFFECFDF3),
                    )
                  : const _Chip(
                      'Sale OFF',
                      fg: Tone.negative,
                      bg: Tone.negativeWash,
                    ),
              if (p.archived)
                const _Chip('Archived', fg: Tone.body, bg: Tone.wash),
              for (final t in p.tags)
                _Chip(t, fg: Tone.accent, bg: Tone.selectedWash),
              _Chip(
                '1 ${p.packUom} = ${qtyText(p.unitsPerPack, p.dispenseUom)}',
                icon: LucideIcons.arrowRightLeft,
                fg: const Color(0xFF4338CA),
                bg: const Color(0xFFEEF2FF),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

enum _Tone { good, warn, bad }

Color? _toneColor(_Tone? t) => switch (t) {
  _Tone.good => Tone.positive,
  _Tone.warn => const Color(0xFFB54708),
  _Tone.bad => Tone.negative,
  null => null,
};

class _GaugeCard extends StatelessWidget {
  const _GaugeCard({required this.product, required this.stock});

  final Product product;
  final StockInfo stock;

  @override
  Widget build(BuildContext context) {
    final p = product;
    final s = stock;
    final margin = s.avgCost > 0
        ? (p.selling - s.avgCost) / s.avgCost * 100
        : 0;
    final metrics = <(String, String, String?, _Tone?)>[
      (
        'Stock Value',
        _money(s.value),
        'Value of ${qtyText(s.qty, p.dispenseUom)}',
        _Tone.good,
      ),
      ('Avg Purchase Cost', _money(s.avgCost), 'per ${p.dispenseUom}', null),
      (
        'Default Selling Rate',
        formatInr(p.selling),
        'per ${p.dispenseUom}',
        null,
      ),
      ('MRP', formatInr(p.mrp), 'per ${p.dispenseUom}', null),
      ('GST Rate', gstText(p.gst), null, null),
      (
        'Margin',
        '${margin.toStringAsFixed(1)}%',
        'on default selling rate',
        margin >= 0 ? _Tone.good : _Tone.bad,
      ),
      ('Active Batches', '${s.activeBatches}', null, null),
      (
        'Nearest Expiry',
        fmtIsoDay(s.nearestExpiry),
        null,
        s.nearestExpiry == null ? null : _Tone.warn,
      ),
    ];
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: surface(radius: 16),
      child: Column(
        children: [
          _Gauge(product: p, qty: s.qty),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (_, box) {
              final w = (box.maxWidth - 8) / 2;
              return Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (label, value, hint, tone) in metrics)
                    SizedBox(
                      width: w,
                      child: _Metric(
                        label: label,
                        value: value,
                        hint: hint,
                        color: _toneColor(tone),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({
    required this.label,
    required this.value,
    this.hint,
    this.color,
  });

  final String label;
  final String value;
  final String? hint;
  final Color? color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0xFFF8F9FB),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: Tone.hairline),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppText.xs.copyWith(
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.5,
            color: Tone.faint,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppText.base.copyWith(
            fontWeight: FontWeight.w700,
            color: color ?? Tone.ink,
            fontFeatures: tabular,
          ),
        ),
        if (hint != null)
          Text(
            hint!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.xs.copyWith(fontSize: 10.5, color: Tone.faint),
          ),
      ],
    ),
  );
}

/// The stock ring: full at three times the critical stock (at least 10).
class _Gauge extends StatelessWidget {
  const _Gauge({required this.product, required this.qty});

  final Product product;
  final double qty;

  @override
  Widget build(BuildContext context) {
    final p = product;
    final full = math.max(10.0, p.critical * 3);
    final frac = (math.min(qty, full) / full).clamp(0.0, 1.0);
    final tone = qty <= 0
        ? _Tone.bad
        : qty <= p.critical
        ? _Tone.warn
        : _Tone.good;
    final (ring, pillBg, pillFg, text) = switch (tone) {
      _Tone.bad => (
        const Color(0xFFEF4444),
        Tone.negativeWash,
        Tone.negative,
        'Critical · Restock now',
      ),
      _Tone.warn => (
        const Color(0xFFF59E0B),
        const Color(0xFFFFFAEB),
        const Color(0xFFB54708),
        'Low · Reorder soon',
      ),
      _Tone.good => (
        const Color(0xFF10B981),
        const Color(0xFFE8F8F0),
        const Color(0xFF12B76A),
        'Healthy stock level',
      ),
    };
    // The status sits under the ring: inside it, the longer ones ran over
    // the stroke.
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 168,
          height: 168,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: frac),
                  duration: const Duration(milliseconds: 700),
                  curve: Curves.easeOutCubic,
                  builder: (_, v, _) =>
                      CustomPaint(painter: _RingPainter(v, ring)),
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    qty == qty.roundToDouble() ? '${qty.round()}' : '$qty',
                    style: AppText.xl.copyWith(
                      fontSize: 30,
                      fontWeight: FontWeight.w800,
                      color: Tone.navy,
                      fontFeatures: tabular,
                    ),
                  ),
                  Text(
                    '${p.dispenseUom}s in stock'.toUpperCase(),
                    style: AppText.xs.copyWith(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6,
                      color: Tone.faint,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: pillBg,
            borderRadius: BorderRadius.circular(99),
          ),
          child: Text(
            text,
            style: AppText.xs.copyWith(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: pillFg,
            ),
          ),
        ),
      ],
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.frac, this.color);

  final double frac;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 16.0;
    final rect = Offset.zero & size;
    final ring = rect.deflate(stroke / 2);
    canvas.drawArc(
      ring,
      0,
      math.pi * 2,
      false,
      Paint()
        ..color = const Color(0xFFE8EAF5)
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );
    if (frac <= 0) return;
    canvas.drawArc(
      ring,
      -math.pi / 2,
      math.pi * 2 * frac,
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = stroke,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.frac != frac || old.color != color;
}

/// Batches / Movement Log / Overview, underlined, with counts.
class _Tabs extends StatelessWidget {
  const _Tabs({
    required this.active,
    required this.batches,
    required this.moves,
    required this.onTap,
  });

  final _Tab active;
  final int batches;
  final int moves;
  final ValueChanged<_Tab> onTap;

  @override
  Widget build(BuildContext context) {
    Widget one(_Tab t, String label, IconData icon, int? count) {
      final on = t == active;
      return Expanded(
        child: InkWell(
          onTap: () => onTap(t),
          child: Container(
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: on ? Tone.accent : Colors.transparent,
                  width: 2.5,
                ),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 15, color: on ? Tone.accent : Tone.muted),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.sm.copyWith(
                      fontWeight: FontWeight.w700,
                      color: on ? Tone.accent : Tone.muted,
                    ),
                  ),
                ),
                if (count != null) ...[
                  const SizedBox(width: 5),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: on ? Tone.accent : Tone.wash,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Text(
                      '$count',
                      style: AppText.xs.copyWith(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: on ? Colors.white : Tone.muted,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Tone.hairline)),
      ),
      child: Row(
        children: [
          one(_Tab.batches, 'Batches', LucideIcons.boxes, batches),
          one(_Tab.movement, 'Movement', LucideIcons.history, moves),
          one(_Tab.overview, 'Overview', LucideIcons.info, null),
        ],
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => SectionCard(
    child: EmptyNote(icon: LucideIcons.boxes, text: text),
  );
}

/// Active green, Expiring amber, Low orange, Expired red, Depleted grey.
(Color, Color) batchColors(BatchStatus s) => switch (s) {
  BatchStatus.active => (const Color(0xFFECFDF3), const Color(0xFF067647)),
  BatchStatus.expiring => (const Color(0xFFFFFAEB), const Color(0xFFB54708)),
  BatchStatus.low => (const Color(0xFFFFF4ED), const Color(0xFFC4320A)),
  BatchStatus.expired => (Tone.negativeWash, Tone.negative),
  BatchStatus.depleted => (Tone.wash, Tone.body),
};

class _Small extends StatelessWidget {
  const _Small(this.label, this.value, {this.color, this.sub});

  final String label;
  final String value;
  final Color? color;
  final String? sub;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label.toUpperCase(),
        style: AppText.xs.copyWith(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.5,
          color: Tone.faint,
        ),
      ),
      const SizedBox(height: 2),
      Text(
        value,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: AppText.xs.copyWith(
          fontSize: 12.5,
          fontWeight: FontWeight.w600,
          color: color ?? Tone.body,
        ),
      ),
      if (sub != null)
        Text(
          sub!,
          style: AppText.xs.copyWith(fontSize: 11, color: Tone.accent),
        ),
    ],
  );
}

Widget _grid(List<Widget> cells) => LayoutBuilder(
  builder: (_, box) {
    final w = (box.maxWidth - 12) / 2;
    return Wrap(
      spacing: 12,
      runSpacing: 10,
      children: [for (final c in cells) SizedBox(width: w, child: c)],
    );
  },
);

class _BatchCard extends ConsumerWidget {
  const _BatchCard({
    required this.product,
    required this.batch,
    required this.inv,
  });

  final Product product;
  final Batch batch;
  final InventoryState inv;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = product;
    final b = batch;
    final st = inv.batchStatus(b);
    final (bg, fg) = batchColors(st);
    final grn = b.grnId == null
        ? 'Opening'
        : ref.watch(grnNumbersProvider)[b.grnId] ?? 'GRN-${b.grnId}';
    final dim = b.current <= 0;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: surface(radius: 16),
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
                      b.batchNo,
                      style: AppText.sm.copyWith(
                        fontWeight: FontWeight.w700,
                        color: dim ? Tone.muted : Tone.navy,
                        letterSpacing: 0.3,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Pill(st.label, fg: fg, bg: bg),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    qtyText(b.current, '').trim(),
                    style: AppText.lg.copyWith(
                      fontWeight: FontWeight.w800,
                      color: dim ? Tone.muted : Tone.navy,
                      fontFeatures: tabular,
                    ),
                  ),
                  Text(
                    'OF ${qtyText(b.initial, '').trim()} LEFT',
                    style: AppText.xs.copyWith(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.5,
                      color: Tone.faint,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          _grid([
            _Small(
              'GRN',
              grn,
              color: b.grnId == null ? Tone.muted : Tone.accent,
            ),
            _Small('Supplier', b.supplier ?? '—'),
            _Small(
              'Mfg / Expiry',
              '${fmtIsoDay(b.mfg)} / ${fmtIsoDay(b.expiry)}',
            ),
            _Small(
              'Purchase Rate',
              '${formatInr(b.purchaseRate)} / ${p.packUom}',
              sub: p.unitsPerPack > 1
                  ? '${_money(b.purchaseRate / p.unitsPerPack)} / '
                        '${p.dispenseUom}'
                  : null,
            ),
          ]),
        ],
      ),
    );
  }
}

/// GRN indigo, Opening grey, Sold sky, Customer Return green, Return to
/// Supplier violet, Used in Job amber, Damaged red.
(Color, Color) moveColors(MoveType t) => switch (t) {
  MoveType.grn => (const Color(0xFFEEF2FF), const Color(0xFF4338CA)),
  MoveType.opening => (Tone.wash, Tone.body),
  MoveType.sold => (const Color(0xFFF0F9FF), const Color(0xFF0369A1)),
  MoveType.customerReturn => (const Color(0xFFECFDF3), const Color(0xFF067647)),
  MoveType.supplierReturn => (const Color(0xFFF5F3FF), const Color(0xFF6D28D9)),
  MoveType.usedInJob => (const Color(0xFFFFFAEB), const Color(0xFFB54708)),
  MoveType.damaged => (Tone.negativeWash, Tone.negative),
};

class _MoveCard extends StatelessWidget {
  const _MoveCard({required this.product, required this.move});

  final Product product;
  final Movement move;

  @override
  Widget build(BuildContext context) {
    final m = move;
    final (bg, fg) = moveColors(m.type);
    final change = m.qty > 0
        ? '+${qtyText(m.qty, '').trim()}'
        : qtyText(m.qty, '').trim();
    final qtyColor = m.qty < 0
        ? Tone.negative
        : m.qty > 0
        ? Tone.positive
        : Tone.faint;
    final VoidCallback? open = m.billId != null
        ? () => openInvoiceView(context, m.billId!, number: m.reference)
        : m.clientReturnId != null
        ? () => openClientReturn(context, m.clientReturnId!, m.reference)
        : m.supplierReturnId != null
        ? () => openSupplierReturn(context, m.supplierReturnId!, m.reference)
        : null;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: surface(radius: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Pill(m.type.label, fg: fg, bg: bg),
              const Spacer(),
              Text(
                '$change ${product.dispenseUom}',
                style: AppText.sm.copyWith(
                  fontWeight: FontWeight.w700,
                  color: qtyColor,
                  fontFeatures: tabular,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _grid([
            _Small(
              'Date & Time',
              '${DateFormat('dd MMM yyyy').format(m.at)} · '
                  '${DateFormat('h:mm a').format(m.at)}',
            ),
            GestureDetector(
              onTap: open,
              behavior: HitTestBehavior.opaque,
              child: _Small(
                'Reference',
                m.reference,
                color: open == null ? null : Tone.accent,
              ),
            ),
          ]),
          if (m.note.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(m.note, style: AppText.xs.copyWith(color: Tone.muted)),
          ],
        ],
      ),
    );
  }
}

class _Overview extends ConsumerWidget {
  const _Overview({required this.product});

  final Product product;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = product;
    final rows = <(String, String)>[
      ('Product Code', p.code),
      ('HSN Code', p.hsn.isEmpty ? '—' : p.hsn),
      (
        'Default Billing Account',
        ref.watch(ledgerNamesProvider)[p.ledger] ?? '—',
      ),
      ('Categories', p.categories.join(', ')),
      ('Brand', p.brand),
      ('GST Rate', gstText(p.gst)),
      (
        'Unit Conversion',
        '1 ${p.packUom} = ${qtyText(p.unitsPerPack, p.dispenseUom)}',
      ),
      ('Default Purchase Rate', '${formatInr(p.purchase)} / ${p.packUom}'),
      ('Default Selling Rate', '${formatInr(p.selling)} / ${p.dispenseUom}'),
      ('MRP', '${formatInr(p.mrp)} / ${p.dispenseUom}'),
      ('Critical Stock', qtyText(p.critical, p.dispenseUom)),
      ('Available for Sale', p.saleEnabled ? 'Sale ON' : 'Sale OFF'),
      ('Added On', DateFormat('dd MMM yyyy').format(p.createdOn)),
    ];
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      decoration: surface(radius: 16),
      child: Column(
        children: [
          for (final (i, (label, value)) in rows.indexed)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                border: i == 0
                    ? null
                    : const Border(top: BorderSide(color: Tone.hairline)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    flex: 5,
                    child: Text(
                      label,
                      style: AppText.sm.copyWith(color: Tone.muted),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 6,
                    child: Text(
                      value,
                      textAlign: TextAlign.right,
                      style: AppText.sm.copyWith(
                        fontWeight: FontWeight.w600,
                        color: Tone.navy,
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
