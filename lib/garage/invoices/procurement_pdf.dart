part of 'garage_pdf.dart';

/// Purchase orders, GRNs and GRN stickers as PDFs (the dashboard's
/// `procurementPrint.ts`). Links: `garage://po/<id>`, `garage://grn/<id>`,
/// `garage://grn-labels/<id>`.
String garagePoPdfUrl(int id) => 'garage://po/$id';
String garageGrnPdfUrl(int id) => 'garage://grn/$id';
String garageGrnLabelsPdfUrl(int id) => 'garage://grn-labels/$id';

/// The PO to send the supplier: supplier and deliver-to, the lines with
/// discount and GST, the total, notes and payment terms.
Future<Uint8List> purchaseOrderPdf(
  PurchaseOrder po,
  ProcurementState proc,
  GarageFirm firm,
) {
  final chunks = _pagesOf(po.items);
  return _pdf(DocKind.po, [
    for (final (i, c) in chunks.indexed)
      _ProcPage(
        firm: firm,
        page: (i + 1, chunks.length),
        child: _PoBody(
          po: po,
          proc: proc,
          firm: firm,
          items: c,
          first: chunks.take(i).fold(0, (a, x) => a + x.length),
          head: i == 0,
          last: i == chunks.length - 1,
        ),
      ),
  ]);
}

/// The goods receipt note: supplier and source, the batches received, the
/// totals with what is paid and due, and remarks.
Future<Uint8List> grnPdf(Grn g, ProcurementState proc, GarageFirm firm) {
  final chunks = _pagesOf([for (var i = 0; i < g.batches.length; i++) i]);
  return _pdf(DocKind.grn, [
    for (final (i, c) in chunks.indexed)
      _ProcPage(
        firm: firm,
        page: (i + 1, chunks.length),
        child: _GrnBody(
          g: g,
          proc: proc,
          firm: firm,
          lines: c,
          head: i == 0,
          last: i == chunks.length - 1,
        ),
      ),
  ]);
}

/// One sticker per unit received, four across: name, code, batch, expiry,
/// MRP and the GRN (at most 60 a batch, as on the web).
Future<Uint8List> grnLabelsPdf(Grn g, ProcurementState proc) {
  final labels = [
    for (final b in g.batches)
      for (var i = 0; i < b.received.clamp(0, 60).floor(); i++) b,
  ];
  const per = 40;
  final pages = <Widget>[];
  for (var i = 0; i < labels.length || i == 0; i += per) {
    final chunk = labels.sublist(i, (i + per).clamp(0, labels.length));
    pages.add(
      Padding(
        padding: const EdgeInsets.all(16),
        child: Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final b in chunk)
              _Label(
                b: b,
                code: proc.inv.product(b.itemId)?.code ?? '',
                mrp: b.mrp ?? proc.inv.product(b.itemId)?.mrp ?? 0,
                grn: g.no,
              ),
          ],
        ),
      ),
    );
    if (labels.isEmpty) break;
  }
  return _pdf(DocKind.grn, pages, sheetOnly: true);
}

class _Label extends StatelessWidget {
  const _Label({
    required this.b,
    required this.code,
    required this.mrp,
    required this.grn,
  });

  final GrnBatch b;
  final String code;
  final double mrp;
  final String grn;

  @override
  Widget build(BuildContext context) {
    const c = TextStyle(fontSize: 7, color: Color(0xFF64748B));
    return Container(
      width: (595 - 32 - 18) / 4,
      height: 72,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      decoration: BoxDecoration(
        border: Border.all(color: _muted, width: 0.6),
        borderRadius: BorderRadius.circular(5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            b.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 8, fontWeight: FontWeight.w700),
          ),
          Text(code, style: c),
          Text(
            'Batch ${b.batchNo}',
            style: const TextStyle(
              fontSize: 7.5,
              fontWeight: FontWeight.w700,
              fontFamily: 'monospace',
            ),
          ),
          Text(b.expiry == null ? '' : 'Exp ${fmtIsoDay(b.expiry)}', style: c),
          Text(
            'MRP ${_money(mrp)}',
            style: const TextStyle(
              fontSize: 8,
              fontWeight: FontWeight.w800,
              color: Color(0xFF3244F9),
            ),
          ),
          Text(grn, style: c),
        ],
      ),
    );
  }
}

/// A page of a purchase document, from the primary billing entity.
class _ProcPage extends StatelessWidget {
  const _ProcPage({
    required this.firm,
    required this.page,
    required this.child,
  });

  static const perPage = 14;

  final GarageFirm firm;
  final (int, int) page;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      _Sheet(firm: firm, page: page, children: [child]);
}

class _PoBody extends StatelessWidget {
  const _PoBody({
    required this.po,
    required this.proc,
    required this.firm,
    required this.items,
    required this.first,
    required this.head,
    required this.last,
  });

  final PurchaseOrder po;
  final ProcurementState proc;
  final GarageFirm firm;
  final List<PoItem> items;
  final int first;
  final bool head;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final p = PrintScope.of(context);
    final s = proc.supplier(po.supplierId);
    final m = poMath(po);
    final ledger = firm.ledger(1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Letterhead(
          firm: firm,
          ledger: ledger,
          title: 'PURCHASE ORDER',
          facts: [('PO No.', po.no), ('Date', fmtIsoDay(po.date))],
        ),
        if (head)
          _Panels([
            (
              'Supplier',
              [
                s?.name ?? '-',
                s?.legalName ?? '',
                [s?.address, s?.city, s?.pin].whereType<String>().join(', '),
                s?.gstin != null ? 'GSTIN ${s!.gstin}' : 'Unregistered',
                if (s?.phone != null) '+91 ${s!.phone}',
              ],
              null,
            ),
            ('Deliver To', [ledger.name, 'Workshop store', firm.phone], null),
          ]),
        _Items(
          cols: [
            _col('#', 16, false),
            _col('Product', null, false),
            _col('UoM', 34, false),
            _col('Qty', 30),
            _col('Rate', 56),
            _col('Disc.', 32),
            _col('GST', 30),
            _col('Amount', 66),
          ],
          rows: [
            for (final (k, i) in items.indexed)
              () {
                final prod = proc.inv.product(i.productId);
                final l = poItemMath(
                  qty: i.qty,
                  rate: i.rate,
                  discPct: i.discPct,
                  gst: i.gst,
                );
                return [
                  _t('${first + k + 1}', color: _muted),
                  _itemName(
                    prod?.name ?? i.productId,
                    [
                      prod?.code ?? '',
                      if (p.on(ShowKey.hsn) && (prod?.hsn ?? '').isNotEmpty)
                        'HSN ${prod!.hsn}',
                    ].where((x) => x.isNotEmpty).join('  ·  '),
                  ),
                  _t(prod?.packUom ?? ''),
                  _t(_qty(i.qty)),
                  _t(_money(i.rate)),
                  _t(i.discPct > 0 ? '${_qty(i.discPct)}%' : '-'),
                  _t('${_qty(i.gst)}%'),
                  _t(_money(l.amount), strong: true),
                ];
              }(),
          ],
        ),
        if (last) ...[
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [_Words(m.total), _note('Notes', po.remarks)],
                ),
              ),
              const SizedBox(width: 24),
              _Totals([
                ('Net', _money(m.net), false),
                ('GST', _money(m.gst), false),
                ('Total', _money(m.total), true),
              ]),
            ],
          ),
          _Terms(extra: 'Payment terms: ${s?.terms ?? 'As agreed'}.'),
          _SignRow(name: ledger.name),
        ],
      ],
    );
  }
}

class _GrnBody extends StatelessWidget {
  const _GrnBody({
    required this.g,
    required this.proc,
    required this.firm,
    required this.lines,
    required this.head,
    required this.last,
  });

  final Grn g;
  final ProcurementState proc;
  final GarageFirm firm;
  final List<int> lines;
  final bool head;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final p = PrintScope.of(context);
    final s = proc.supplier(proc.supplierIdOf(g));
    final po = proc.po(g.poId);
    final m = proc.grnMath(g);
    final ledger = firm.ledger(1);
    final batch = p.on(ShowKey.batch);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Letterhead(
          firm: firm,
          ledger: ledger,
          title: g.draft ? 'DRAFT GRN' : 'GOODS RECEIPT NOTE',
          facts: [('GRN No.', g.no), ('Date', fmtIsoDay(g.date))],
        ),
        if (head)
          _Panels([
            (
              'Supplier',
              [
                g.supplier,
                s?.gstin != null ? 'GSTIN ${s!.gstin}' : 'Unregistered',
                'Invoice ${g.invoiceNo} · ${fmtIsoDay(g.purchaseDate ?? g.date)}',
              ],
              null,
            ),
            (
              'Source',
              po != null
                  ? ['PO ${po.no}', 'Ordered ${fmtIsoDay(po.date)}']
                  : ['Direct GRN', 'Received without a PO'],
              null,
            ),
          ]),
        _Items(
          cols: [
            _col('Product', null, false),
            if (batch) ...[_col('Batch', 58, false), _col('Expiry', 50, false)],
            _col('Qty', 50),
            _col('Rate / Pack', 52),
            _col('Disc.', 44),
            _col('Taxable', 54),
            _col('GST', 26),
            _col('Total', 58),
          ],
          rows: [
            for (final k in lines)
              () {
                final b = g.batches[k];
                final l = m.lines[k];
                final prod = l.product;
                return [
                  _itemName(
                    b.name,
                    [
                      prod?.code ?? '',
                      if (p.on(ShowKey.hsn) && (prod?.hsn ?? '').isNotEmpty)
                        'HSN ${prod!.hsn}',
                    ].where((x) => x.isNotEmpty).join('  ·  '),
                  ),
                  if (batch) ...[
                    _t(b.batchNo),
                    _t(b.expiry == null ? '-' : fmtIsoDay(b.expiry)),
                  ],
                  _t(
                    '${_qty(l.paidPacks)}${l.freePacks > 0 ? ' + ${_qty(l.freePacks)} free' : ''} ${prod?.packUom ?? ''}',
                  ),
                  _t(_money(l.ratePack)),
                  _t(_money(l.disc + l.overall)),
                  _t(_money(l.taxable)),
                  _t('${_qty(l.gst)}%'),
                  _t(_money(l.total), strong: true),
                ];
              }(),
          ],
        ),
        if (last) ...[
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _note('Remarks', g.remarks)),
              const SizedBox(width: 24),
              _Totals([
                ('Gross', _money(m.gross), false),
                (
                  'Discounts',
                  '- ${_money(m.lineDiscount + m.overallDiscount)}',
                  false,
                ),
                ('Taxable', _money(m.taxable), false),
                ('GST', _money(m.gst), false),
                if (m.rounding != 0) ('Rounding', _money(m.rounding), false),
                ('Grand Total', _money(m.total), true),
                ('Paid', _money(m.paid), false),
                if (m.debitNotes > 0)
                  ('Debit Notes', _money(m.debitNotes), false),
                ('Balance Due', _money(m.balance), true),
              ]),
            ],
          ),
          const _Terms(),
          _SignRow(name: ledger.name, signLabel: 'Received By'),
        ],
      ],
    );
  }
}
