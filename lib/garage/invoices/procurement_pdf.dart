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
  const per = _ProcPage.perPage;
  final chunks = [
    for (var i = 0; i < po.items.length; i += per)
      po.items.sublist(i, (i + per).clamp(0, po.items.length)),
  ];
  if (chunks.isEmpty) chunks.add(const []);
  return _pdf([
    for (final (i, c) in chunks.indexed)
      _ProcPage(
        firm: firm,
        page: (i + 1, chunks.length),
        child: _PoBody(
          po: po,
          proc: proc,
          firm: firm,
          items: c,
          first: i * per,
          head: i == 0,
          last: i == chunks.length - 1,
        ),
      ),
  ]);
}

/// The goods receipt note: supplier and source, the batches received, the
/// totals with what is paid and due, and remarks.
Future<Uint8List> grnPdf(Grn g, ProcurementState proc, GarageFirm firm) {
  const per = _ProcPage.perPage;
  final idx = [for (var i = 0; i < g.batches.length; i++) i];
  final chunks = [
    for (var i = 0; i < idx.length; i += per)
      idx.sublist(i, (i + per).clamp(0, idx.length)),
  ];
  if (chunks.isEmpty) chunks.add(const []);
  return _pdf([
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
  return _pdf(pages);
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

/// An A4 page with the accent rule on top and the footer at the bottom.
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
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(36, 0, 36, 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(height: 5, color: _accent),
        const SizedBox(height: 22),
        Expanded(child: child),
        _Footer(firm: firm, ledger: firm.ledger(1), page: page),
      ],
    ),
  );
}

/// Title and number on the left, the workshop and its GSTIN on the right.
class _ProcHead extends StatelessWidget {
  const _ProcHead({required this.title, required this.sub, required this.firm});

  final String title;
  final String sub;
  final GarageFirm firm;

  @override
  Widget build(BuildContext context) {
    final gstin = firm.ledger(1).gstin;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title.toUpperCase(),
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.2,
                  color: _accent,
                ),
              ),
              const SizedBox(height: 4),
              Text(sub, style: const TextStyle(color: _body)),
            ],
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(
              firm.name,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: _ink,
              ),
            ),
            if (gstin.isNotEmpty)
              Text('GSTIN $gstin', style: const TextStyle(color: _body)),
          ],
        ),
      ],
    );
  }
}

Widget _party(String label, List<String> lines) => Expanded(
  child: Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: _wash,
      borderRadius: BorderRadius.circular(6),
    ),
    child: _Block(label.toUpperCase(), lines),
  ),
);

const _th = TextStyle(
  fontSize: 7,
  fontWeight: FontWeight.w700,
  letterSpacing: 0.5,
  color: _body,
);

Widget _cell(
  String text,
  double? width, {
  bool left = false,
  TextStyle? style,
}) {
  final w = Text(
    text,
    textAlign: left ? TextAlign.left : TextAlign.right,
    style: style,
  );
  return width == null ? Expanded(child: w) : SizedBox(width: width, child: w);
}

Widget _tr(List<Widget> cells, {bool top = false, bool strong = false}) =>
    Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      decoration: BoxDecoration(
        border: Border(
          top: top
              ? const BorderSide(color: _ink, width: 0.8)
              : BorderSide.none,
          bottom: BorderSide(
            color: top || strong ? _ink : _line,
            width: top || strong ? 0.8 : 0.6,
          ),
        ),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: cells),
    );

Widget _sumRow(String k, String v, {bool grand = false, bool bold = false}) =>
    Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              k,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontWeight: grand || bold ? FontWeight.w800 : FontWeight.w400,
                color: grand || bold ? _ink : _body,
              ),
            ),
          ),
          SizedBox(
            width: 90,
            child: Text(
              v,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: grand ? 12 : 9,
                fontWeight: grand || bold ? FontWeight.w800 : FontWeight.w600,
                color: grand ? _accent : _ink,
              ),
            ),
          ),
        ],
      ),
    );

Widget _product(String name, String sub) => Expanded(
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        name,
        style: const TextStyle(fontWeight: FontWeight.w600, color: _ink),
      ),
      Text(sub, style: const TextStyle(fontSize: 7, color: _muted)),
    ],
  ),
);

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
    final s = proc.supplier(po.supplierId);
    final m = poMath(po);
    final gstin = firm.ledger(1).gstin;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ProcHead(
          title: 'Purchase Order',
          sub: '${po.no}  ·  ${fmtIsoDay(po.date)}',
          firm: firm,
        ),
        if (head) ...[
          const SizedBox(height: 18),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _party('Supplier', [
                s?.name ?? '—',
                s?.legalName ?? '',
                [s?.address, s?.city, s?.pin].whereType<String>().join(', '),
                s?.gstin != null ? 'GSTIN ${s!.gstin}' : 'Unregistered',
                if (s?.phone != null) '+91 ${s!.phone}',
              ]),
              const SizedBox(width: 12),
              _party('Deliver To', [
                firm.name,
                'Workshop store',
                if (gstin.isNotEmpty) 'GSTIN $gstin',
              ]),
            ],
          ),
        ],
        const SizedBox(height: 16),
        _tr(top: true, [
          _cell('#', 16, left: true, style: _th),
          _cell('PRODUCT', null, left: true, style: _th),
          _cell('UOM', 34, left: true, style: _th),
          _cell('QTY', 28, style: _th),
          _cell('RATE', 52, style: _th),
          _cell('DISC', 30, style: _th),
          _cell('NET', 56, style: _th),
          _cell('GST', 28, style: _th),
          _cell('GST ₹', 48, style: _th),
          _cell('AMOUNT', 60, style: _th),
        ]),
        for (final (k, i) in items.indexed)
          () {
            final p = proc.inv.product(i.productId);
            final l = poItemMath(
              qty: i.qty,
              rate: i.rate,
              discPct: i.discPct,
              gst: i.gst,
            );
            return _tr([
              _cell('${first + k + 1}', 16, left: true),
              _product(
                p?.name ?? i.productId,
                '${p?.code ?? ''} · HSN ${p?.hsn ?? ''}',
              ),
              _cell(p?.packUom ?? '', 34, left: true),
              _cell(_qty(i.qty), 28),
              _cell(_money(i.rate), 52),
              _cell(i.discPct > 0 ? '${_qty(i.discPct)}%' : '—', 30),
              _cell(_money(l.net), 56),
              _cell('${_qty(i.gst)}%', 28),
              _cell(_money(l.gstAmt), 48),
              _cell(
                _money(l.amount),
                60,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ]);
          }(),
        if (last) ...[
          const SizedBox(height: 6),
          _sumRow('Net', _money(m.net)),
          _sumRow('GST', _money(m.gst)),
          Container(
            margin: const EdgeInsets.only(top: 4),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: _ink, width: 0.8)),
            ),
            child: _sumRow('Total', _money(m.total), grand: true),
          ),
          if (po.remarks != null) ...[
            const SizedBox(height: 16),
            Text.rich(
              TextSpan(
                children: [
                  const TextSpan(
                    text: 'Notes: ',
                    style: TextStyle(fontWeight: FontWeight.w700, color: _ink),
                  ),
                  TextSpan(text: po.remarks),
                ],
              ),
              style: const TextStyle(color: _body, height: 1.5),
            ),
          ],
          const SizedBox(height: 24),
          Text(
            'Payment terms: ${s?.terms ?? 'As agreed'}. Please quote the PO '
            'number on your invoice.',
            style: const TextStyle(color: _body),
          ),
          const SizedBox(height: 40),
          Align(
            alignment: Alignment.centerRight,
            child: _Signatory(firm.ledger(1).name),
          ),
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
    final s = proc.supplier(proc.supplierIdOf(g));
    final po = proc.po(g.poId);
    final m = proc.grnMath(g);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ProcHead(
          title: 'Goods Receipt Note',
          sub: '${g.no}  ·  ${fmtIsoDay(g.date)}${g.draft ? '  ·  DRAFT' : ''}',
          firm: firm,
        ),
        if (head) ...[
          const SizedBox(height: 18),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _party('Supplier', [
                g.supplier,
                s?.gstin != null ? 'GSTIN ${s!.gstin}' : 'Unregistered',
                'Invoice ${g.invoiceNo} · '
                    '${fmtIsoDay(g.purchaseDate ?? g.date)}',
              ]),
              const SizedBox(width: 12),
              _party('Source', [
                po != null ? 'Linked PO ${po.no}' : 'Direct GRN',
                po != null
                    ? 'Ordered ${fmtIsoDay(po.date)}'
                    : 'Stock received without a PO',
              ]),
            ],
          ),
        ],
        const SizedBox(height: 16),
        _tr(top: true, [
          _cell('PRODUCT', null, left: true, style: _th),
          _cell('BATCH', 62, left: true, style: _th),
          _cell('EXPIRY', 52, left: true, style: _th),
          _cell('QTY', 50, style: _th),
          _cell('RATE / PACK', 52, style: _th),
          _cell('DISCOUNT', 48, style: _th),
          _cell('TAXABLE', 56, style: _th),
          _cell('GST', 26, style: _th),
          _cell('TOTAL', 58, style: _th),
        ]),
        for (final k in lines)
          () {
            final b = g.batches[k];
            final l = m.lines[k];
            final p = l.product;
            return _tr([
              _product(b.name, '${p?.code ?? ''} · HSN ${p?.hsn ?? ''}'),
              _cell(b.batchNo, 62, left: true),
              _cell(
                b.expiry == null ? '—' : fmtIsoDay(b.expiry),
                52,
                left: true,
              ),
              _cell(
                '${_qty(l.paidPacks)}'
                '${l.freePacks > 0 ? ' + ${_qty(l.freePacks)} free' : ''}'
                ' ${p?.packUom ?? ''}',
                50,
              ),
              _cell(_money(l.ratePack), 52),
              _cell(_money(l.disc + l.overall), 48),
              _cell(_money(l.taxable), 56),
              _cell('${_qty(l.gst)}%', 26),
              _cell(
                _money(l.total),
                58,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ]);
          }(),
        if (last) ...[
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerRight,
            child: SizedBox(
              width: 260,
              child: Column(
                children: [
                  _sumRow('Gross', _money(m.gross)),
                  _sumRow(
                    'Discounts',
                    '−${_money(m.lineDiscount + m.overallDiscount)}',
                  ),
                  _sumRow('Taxable', _money(m.taxable)),
                  _sumRow('GST', _money(m.gst)),
                  if (m.rounding != 0) _sumRow('Rounding', _money(m.rounding)),
                  Container(
                    margin: const EdgeInsets.only(top: 4),
                    decoration: const BoxDecoration(
                      border: Border(top: BorderSide(color: _ink, width: 0.8)),
                    ),
                    child: _sumRow('Grand Total', _money(m.total), grand: true),
                  ),
                  _sumRow('Paid', _money(m.paid)),
                  if (m.debitNotes > 0)
                    _sumRow('Debit notes', _money(m.debitNotes)),
                  _sumRow('Balance Due', _money(m.balance), bold: true),
                ],
              ),
            ),
          ),
          if (g.remarks != null) ...[
            const SizedBox(height: 14),
            Text.rich(
              TextSpan(
                children: [
                  const TextSpan(
                    text: 'Remarks: ',
                    style: TextStyle(fontWeight: FontWeight.w700, color: _ink),
                  ),
                  TextSpan(text: g.remarks),
                ],
              ),
              style: const TextStyle(color: _body, height: 1.5),
            ),
          ],
        ],
      ],
    );
  }
}
