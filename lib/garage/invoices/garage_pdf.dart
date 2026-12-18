import '../payments/garage_payments.dart';
import '../settings/logo_image.dart';
import '../today/estimate_data.dart';
import 'dart:io' show ZLibEncoder;
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat, NumberFormat;
import 'package:qr_flutter/qr_flutter.dart' show QrImageView;

import '../../features/documents/pdf_store.dart';
import '../../features/invoices/invoices_api.dart' show ReceiptRow;
import '../data/garage_data.dart';
import '../settings/business_data.dart' show garageFirmProvider;
import '../settings/print_templates.dart';
import '../data/garage_models.dart';
import '../data/garage_stores.dart';
import '../inventory/inventory_data.dart' show fmtIsoDay;
import '../inventory/procurement_data.dart';
import 'garage_invoices.dart';

part 'procurement_pdf.dart';
part 'print_blocks.dart';

/// The workshop's invoices and receipts as PDFs, made on the phone (the
/// Furcrew app downloads them from its server; GarageRunner's backend
/// isn't in yet). Links: `garage://invoice/<id>`, `...?ledger=<id>` for
/// one ledger's invoice, `garage://receipt/<id>`.
String garageInvoicePdfUrl(int billId, [int? ledger]) =>
    'garage://invoice/$billId${ledger == null ? '' : '?ledger=$ledger'}';

String garageReceiptPdfUrl(int receiptId) => 'garage://receipt/$receiptId';

/// [pdfDownloaderProvider] for GarageRunner: `garage://` links are made
/// here, anything else goes to [fallback].
PdfDownloader garagePdfDownloader(
  Ref ref,
  PdfDownloader fallback,
) => (url) async {
  final uri = Uri.tryParse(url);
  if (uri == null || uri.scheme != 'garage') return fallback(url);
  if (uri.host == 'estimate') {
    final no = uri.pathSegments.firstOrNull ?? '';
    final d = ref.read(estimatesStore)[no];
    if (d == null) return const [];
    return estimatePdf(d, ref.read(garageFirmProvider));
  }
  if (uri.host == 'jobcard') {
    final id = uri.pathSegments.firstOrNull ?? '';
    final card = ref.read(jobCardsStore).where((j) => j.id == id).firstOrNull;
    if (card == null) return const [];
    return jobCardPdf(
      card,
      ref.read(garageFirmProvider),
      ref.read(customersStore),
    );
  }
  if (uri.host == 'money') {
    final key = uri.pathSegments.firstOrNull ?? '';
    final row = ref
        .read(moneyRowsProvider)
        .where((r) => r.key == key)
        .firstOrNull;
    if (row == null) return const [];
    return moneyReceiptPdf(
      row,
      ref.read(garageFirmProvider),
      ref.read(garageBillsProvider),
    );
  }
  final id = int.tryParse(
    uri.pathSegments.isEmpty ? '' : uri.pathSegments.first,
  );
  if (id == null) return const [];
  final firm = ref.read(garageFirmProvider);
  if (const {'po', 'grn', 'grn-labels'}.contains(uri.host)) {
    final proc = ref.read(procurementProvider);
    if (uri.host == 'po') {
      final po = proc.po(id);
      return po == null ? const [] : purchaseOrderPdf(po, proc, firm);
    }
    final g = proc.grn(id);
    if (g == null) return const [];
    return uri.host == 'grn' ? grnPdf(g, proc, firm) : grnLabelsPdf(g, proc);
  }
  final people = ref.read(customersStore);
  final bills = ref.read(garageBillsProvider);
  switch (uri.host) {
    case 'invoice':
      final bill = bills.where((b) => b.id == id).firstOrNull;
      if (bill == null) return const [];
      final ledger = int.tryParse(uri.queryParameters['ledger'] ?? '');
      return invoicePdf(bill, firm, people, ledger: ledger);
    case 'receipt':
      final row = receiptRowsOf(bills).where((r) => r.id == id);
      if (row.isEmpty) return const [];
      final bill = bills
          .where((b) => '#${b.no}' == row.first.invoices)
          .firstOrNull;
      return receiptPdf(row.first, bill, firm, people);
  }
  return const [];
};

// ── The business ─────────────────────────────────────────────────────────

/// One of the business's ledgers as it prints: legal name, address,
/// tax numbers and bank.
class FirmLedger {
  const FirmLedger({
    required this.id,
    required this.name,
    required this.gst,
    this.gstin = '',
    this.pan = '',
    this.address = const [],
    this.bank = const {},
  });

  final int id;
  final String name;
  final bool gst;
  final String gstin;
  final String pan;
  final List<String> address;
  final Map<String, String> bank;
}

class GarageFirm {
  const GarageFirm({
    required this.name,
    required this.phone,
    required this.email,
    required this.address,
    required this.ledgers,
    this.logo = '',
  });

  /// From `business` in the sample data (the dashboard's Business page).
  factory GarageFirm.of(GarageData data) =>
      GarageFirm.fromBusiness((data.raw['business'] as Map?) ?? const {});

  /// From the business settings as they stand now (Garage Settings).
  factory GarageFirm.fromBusiness(Map biz) {
    final garage = (biz['GARAGE'] as Map?) ?? const {};
    List<String> lines(Object? a) {
      if (a is! Map) return const [];
      final city = [
        a['city'],
        a['state'],
      ].where((x) => '${x ?? ''}'.isNotEmpty).join(', ');
      return [
        '${a['line1'] ?? ''}',
        '${a['line2'] ?? ''}',
        [city, '${a['pin'] ?? ''}'].where((x) => x.isNotEmpty).join(' - '),
      ].where((x) => x.trim().isNotEmpty).toList();
    }

    const ids = {'gst': 1, 'exempt': 2};
    return GarageFirm(
      name: '${garage['name'] ?? 'Workshop'}',
      phone: '${garage['phone'] ?? ''}',
      email: '${garage['email'] ?? ''}',
      address: lines(garage['address']),
      logo: '${garage['logo'] ?? ''}',
      ledgers: [
        for (final e in (biz['ENTITIES'] as List? ?? const []).cast<Map>())
          FirmLedger(
            id: ids['${e['slot']}'] ?? 1,
            name: '${e['legalName'] ?? e['displayName'] ?? ''}',
            gst: e['gstRegistered'] == true,
            gstin: '${e['gstin'] ?? ''}',
            pan: '${e['pan'] ?? ''}',
            address: e['sameAddress'] == false
                ? lines(e['address'])
                : lines(garage['address']),
            bank: {
              for (final MapEntry(:key, :value)
                  in ((e['bank'] as Map?) ?? const {}).entries)
                '$key': '$value',
            },
          ),
      ],
    );
  }

  final String name;
  final String phone;
  final String email;
  final List<String> address;
  final List<FirmLedger> ledgers;

  /// The logo's file on the phone, or empty.
  final String logo;

  FirmLedger ledger(int id) =>
      ledgers.where((l) => l.id == id).firstOrNull ??
      FirmLedger(id: id, name: name, gst: id == 1, address: address);
}

// ── Documents ────────────────────────────────────────────────────────────

/// The invoice: one invoice per ledger that billed something (each from
/// its own legal entity), or only [ledger]'s.
Future<Uint8List> invoicePdf(
  GarageBill bill,
  GarageFirm firm,
  CustomersState people, {
  int? ledger,
}) async {
  final customer = bill.customerId == null
      ? null
      : people.customer(bill.customerId!);
  final vehicle = bill.vehicleId == null
      ? null
      : people.vehicles.where((v) => v.id == bill.vehicleId).firstOrNull;
  final pages = <Widget>[];
  final shares = [
    for (final s in bill.shares)
      if (s.total > 0 && (ledger == null || s.id == ledger)) s,
  ];
  for (final s in shares) {
    final lines = bill.lines.where((l) => l.ledger == s.id).toList();
    final chunks = _pagesOf(lines);
    for (final (i, chunk) in chunks.indexed) {
      pages.add(
        _InvoicePage(
          bill: bill,
          share: s,
          firm: firm,
          ledger: firm.ledger(s.id),
          customer: customer,
          vehicle: vehicle,
          lines: chunk,
          first: chunks.take(i).fold(0, (a, x) => a + x.length),
          last: i == chunks.length - 1,
          page: (i + 1, chunks.length),
        ),
      );
    }
  }
  return _pdf(DocKind.invoice, pages);
}

/// A payment's receipt.
Future<Uint8List> receiptPdf(
  ReceiptRow row,
  GarageBill? bill,
  GarageFirm firm,
  CustomersState people,
) {
  final pay = bill?.payments
      .where((p) => p.mode == row.method && (p.amount - row.amount).abs() < .01)
      .firstOrNull;
  final ledgerId = pay?.ledger ?? bill?.shares.first.id ?? 1;
  final customer = bill?.customerId == null
      ? null
      : people.customer(bill!.customerId!);
  return _pdf(DocKind.receipt, [
    _ReceiptPage(
      row: row,
      bill: bill,
      firm: firm,
      ledger: firm.ledger(ledgerId),
      customer: customer,
    ),
  ]);
}

/// Payments' receipt for any money movement: a payment, an advance, a
/// refund voucher, or an advance set against a bill.
Future<Uint8List> moneyReceiptPdf(
  MoneyRow row,
  GarageFirm firm,
  List<GarageBill> bills,
) => _pdf(DocKind.receipt, [
  _MoneyReceiptPage(
    row: row,
    firm: firm,
    ledger: firm.ledger(row.ledger),
    bill: bills.where((b) => b.id == row.billId).firstOrNull,
  ),
]);

/// `garage://money/<key>`: [moneyReceiptPdf] for the row with that key.
String garageMoneyPdfUrl(MoneyRow row) => 'garage://money/${row.key}';

/// The job's estimate (`printEstimate`): letterhead, customer and vehicle,
/// the work, items with HSN / SAC and GST, totals, terms, and lines to
/// sign.
Future<Uint8List> estimatePdf(EstimateDoc d, GarageFirm firm) => _pdf(
  DocKind.estimate,
  [_EstimatePage(d: d, firm: firm, ledger: firm.ledger(1))],
);

/// The workshop's sheet for a job card (`garage://jobcard/<id>`).
Future<Uint8List> jobCardPdf(
  JobCard card,
  GarageFirm firm,
  CustomersState people,
) => _pdf(DocKind.jobcard, [
  _JobCardPage(card: card, firm: firm, people: people),
]);

String garageJobCardPdfUrl(String id) => 'garage://jobcard/$id';

/// `garage://estimate/<no>`: [estimatePdf] for the estimate kept under it.
String garageEstimatePdfUrl(String no) => 'garage://estimate/$no';

// ── Rendering ────────────────────────────────────────────────────────────

/// A4 in points; pages are laid out at this size.
const _a4 = Size(595, 842);

/// Rows split into pages: [per] a page, the last no more than [lastMax]
/// so its totals, terms and signatures fit; rows past that start the page
/// before it.
List<List<T>> _pagesOf<T>(List<T> rows, {int per = 14, int lastMax = 7}) {
  final pages = <List<T>>[];
  var i = 0;
  while (rows.length - i > lastMax) {
    final n = math.min(per, rows.length - i - (rows.length - i > per ? 0 : 1));
    pages.add(rows.sublist(i, i + n));
    i += n;
  }
  pages.add(rows.sublist(i));
  return pages;
}

/// A5 in points: the A4 page shrunk onto it (both are 1 : √2).
const _a5 = Size(420, 595);

/// Pixels per point in the page images (about 180 dpi).
const _scale = 2.5;

Future<Uint8List> _pdf(
  DocKind kind,
  List<Widget> pages, {
  bool sheetOnly = false,
}) async {
  final t = printTemplatesNow[kind] ?? defaultPrintTemplates[kind]!;
  final images = <({int w, int h, Uint8List rgba})>[];
  for (final p in pages) {
    final img = await _render(PrintScope(kind: kind, template: t, child: p));
    final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
    images.add((w: img.width, h: img.height, rgba: data!.buffer.asUint8List()));
    img.dispose();
  }
  // Sticker sheets keep A4 whatever the template says
  return compute(t.a5 && !sheetOnly ? _writePdfA5 : _writePdf, images);
}

/// The pages' font: the phone's own unless set (tests load one).
@visibleForTesting
String? pdfFontFamily;

/// Lays [page] out off screen at A4 and paints it to an image.
Future<ui.Image> _render(Widget page) async {
  final boundary = RenderRepaintBoundary();
  final dispatcher = WidgetsBinding.instance.platformDispatcher;
  final view = dispatcher.implicitView ?? dispatcher.views.first;
  final renderView = RenderView(
    view: view,
    child: RenderPositionedBox(alignment: Alignment.topLeft, child: boundary),
    configuration: ViewConfiguration(
      logicalConstraints: BoxConstraints.tight(_a4),
      physicalConstraints: BoxConstraints.tight(_a4 * _scale),
      devicePixelRatio: _scale,
    ),
  );
  final pipeline = PipelineOwner()..rootNode = renderView;
  renderView.prepareInitialFrame();
  final build = BuildOwner(focusManager: FocusManager());
  final root = RenderObjectToWidgetAdapter<RenderBox>(
    container: boundary,
    child: MediaQuery(
      data: const MediaQueryData(size: _a4),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: DefaultTextStyle(
          style: TextStyle(
            fontSize: 9,
            height: 1.35,
            color: _ink,
            fontFamily: pdfFontFamily,
          ),
          child: SizedBox.fromSize(
            size: _a4,
            child: ColoredBox(color: Colors.white, child: page),
          ),
        ),
      ),
    ),
  ).attachToRenderTree(build);
  build.buildScope(root);
  build.finalizeTree();
  pipeline
    ..flushLayout()
    ..flushCompositingBits()
    ..flushPaint();
  return boundary.toImage(pixelRatio: _scale);
}

Uint8List _writePdfA5(List<({int w, int h, Uint8List rgba})> pages) =>
    _writePdf(pages, _a5);

/// The pages as a PDF: each page one full-bleed image.
Uint8List _writePdf(
  List<({int w, int h, Uint8List rgba})> pages, [
  Size paper = _a4,
]) {
  final out = BytesBuilder(copy: false);
  final offsets = <int>[];
  void raw(String s) => out.add(latin1Bytes(s));
  void obj(int n, String dict, [List<int>? stream]) {
    offsets.add(out.length);
    raw('$n 0 obj\n$dict\n');
    if (stream != null) {
      raw('stream\n');
      out.add(stream);
      raw('\nendstream\n');
    }
    raw('endobj\n');
  }

  raw('%PDF-1.4\n%âãÏÓ\n');
  final n = pages.length;
  obj(1, '<< /Type /Catalog /Pages 2 0 R >>');
  final kids = [for (var i = 0; i < n; i++) '${3 + i * 3} 0 R'].join(' ');
  obj(2, '<< /Type /Pages /Kids [$kids] /Count $n >>');
  final w = paper.width.toInt();
  final h = paper.height.toInt();
  for (final (i, p) in pages.indexed) {
    final page = 3 + i * 3;
    obj(
      page,
      '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 $w $h] '
      '/Resources << /XObject << /Im0 ${page + 2} 0 R >> >> '
      '/Contents ${page + 1} 0 R >>',
    );
    final draw = latin1Bytes('q $w 0 0 $h 0 0 cm /Im0 Do Q');
    obj(page + 1, '<< /Length ${draw.length} >>', draw);
    final rgb = Uint8List(p.w * p.h * 3);
    for (var s = 0, d = 0; s < p.rgba.length; s += 4, d += 3) {
      rgb[d] = p.rgba[s];
      rgb[d + 1] = p.rgba[s + 1];
      rgb[d + 2] = p.rgba[s + 2];
    }
    final packed = ZLibEncoder(level: 6).convert(rgb);
    obj(
      page + 2,
      '<< /Type /XObject /Subtype /Image /Width ${p.w} /Height ${p.h} '
      '/ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /FlateDecode '
      '/Length ${packed.length} >>',
      packed,
    );
  }
  final xref = out.length;
  final count = offsets.length + 1;
  raw('xref\n0 $count\n0000000000 65535 f \n');
  for (final o in offsets) {
    raw('${o.toString().padLeft(10, '0')} 00000 n \n');
  }
  raw('trailer\n<< /Size $count /Root 1 0 R >>\nstartxref\n$xref\n%%EOF\n');
  return out.takeBytes();
}

@visibleForTesting
List<int> latin1Bytes(String s) => [for (final c in s.codeUnits) c & 0xFF];

// ── Page layout ──────────────────────────────────────────────────────────

const _ink = Color(0xFF0F172B);
const _body = Color(0xFF475569);
const _muted = Color(0xFF94A3B8);
const _line = Color(0xFFE2E8F0);
const _wash = Color(0xFFF1F5F9);

String _money(num v) => NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: 2,
).format(v);

String _qty(double q) =>
    q == q.roundToDouble() ? q.toInt().toString() : q.toStringAsFixed(2);

const _caps = TextStyle(
  fontSize: 7.5,
  fontWeight: FontWeight.w700,
  letterSpacing: 0.8,
  color: _muted,
);

class _InvoicePage extends StatelessWidget {
  const _InvoicePage({
    required this.bill,
    required this.share,
    required this.firm,
    required this.ledger,
    required this.lines,
    required this.first,
    required this.last,
    required this.page,
    this.customer,
    this.vehicle,
  });

  /// Lines that fit on one page.
  static const perPage = 14;

  final GarageBill bill;
  final LedgerShare share;
  final GarageFirm firm;
  final FirmLedger ledger;
  final Customer? customer;
  final Vehicle? vehicle;
  final List<BillLine> lines;

  /// The number of lines on earlier pages.
  final int first;
  final bool last;
  final (int, int) page;

  @override
  Widget build(BuildContext context) {
    final p = PrintScope.of(context);
    final gst = ledger.gst;
    final all = bill.lines.where((l) => l.ledger == share.id).toList();
    // Rates include GST: the tax inside each line's amount.
    double taxOf(BillLine l) =>
        gst && l.gst > 0 ? l.total - l.total / (1 + l.gst / 100) : 0;
    final tax = all.fold(0.0, (a, l) => a + taxOf(l));
    final lineDiscounts = all.fold(0.0, (a, l) => a + l.discountAmount);
    // A payment without a ledger settles the whole bill.
    final payments = [
      for (final pay in bill.payments)
        if (pay.ledger == null || pay.ledger == share.id) pay,
    ];
    final title = bill.draft
        ? 'DRAFT INVOICE'
        : gst
        ? 'TAX INVOICE'
        : 'INVOICE';
    final c = customer;
    final v = vehicle;
    final code = p.on(ShowKey.hsn);
    final upi = ledger.bank['upi'] ?? '';
    final qr =
        p.on(ShowKey.upiQr) &&
            !bill.draft &&
            share.balance > 0 &&
            upi.isNotEmpty
        ? upiPayLink(upi, ledger.name, share.balance, bill.no)
        : null;

    return _Sheet(
      firm: firm,
      page: page,
      children: [
        _Letterhead(
          firm: firm,
          ledger: ledger,
          title: title,
          facts: [
            ('Invoice No.', bill.no),
            ('Date', DateFormat('dd MMM yyyy, h:mm a').format(bill.at)),
            if (!bill.draft) ('Status', bill.status),
          ],
        ),
        _Panels([
          (
            'Billed to',
            [
              bill.customerName.isEmpty ? 'Walk-in' : bill.customerName,
              bill.customerPhone,
              c?.email ?? '',
              c?.addresses.firstOrNull?.line ?? '',
            ],
            null,
          ),
          if (p.on(ShowKey.vehicle))
            (
              'Vehicle',
              [
                bill.vehicleName,
                [
                  bill.vehiclePlate,
                  bill.vehicleType,
                ].where((x) => x.isNotEmpty).join('  ·  '),
                [
                  if (v != null && v.fuel.isNotEmpty) v.fuel,
                  if (v != null && v.year.isNotEmpty) v.year,
                  if (v?.odometer != null) '${v!.odometer} km',
                ].join('  ·  '),
              ],
              null,
            ),
          (
            'Service',
            [
              bill.channel,
              if (bill.lines.any((l) => l.mechanic.isNotEmpty))
                'Mechanic: ${{for (final l in bill.lines)
                  if (l.mechanic.isNotEmpty) l.mechanic}.join(', ')}',
            ],
            110,
          ),
        ]),
        _Items(
          cols: [
            _col('#', 18, false),
            _col('Item', null, false),
            if (code) _col(gst ? 'HSN/SAC' : 'Code', 52, false),
            _col('Qty', 32),
            _col('Rate', 64),
            _col('Disc.', 50),
            if (gst) _col('GST', 34),
            _col('Amount', 72),
          ],
          rows: [
            for (final (i, l) in lines.indexed)
              [
                _t('${first + i + 1}', color: _muted),
                _itemName(
                  l.name,
                  [
                    l.product ? 'Part' : 'Labour',
                    if (l.mechanic.isNotEmpty) l.mechanic,
                    if (l.mrp != null && l.mrp! > l.rate)
                      'MRP ${_money(l.mrp!)}',
                  ].join('  ·  '),
                ),
                if (code) _t(l.hsn.isEmpty ? '-' : l.hsn),
                _t(_qty(l.qty)),
                _t(_money(l.rate)),
                _t(l.discountAmount > 0 ? _money(l.discountAmount) : '-'),
                if (gst) _t(l.gst > 0 ? '${_qty(l.gst)}%' : '-'),
                _t(_money(l.total), strong: true),
              ],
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
                  children: [
                    _Words(share.afterDiscount),
                    if (payments.isNotEmpty) ...[
                      const Text('PAID BY', style: _caps),
                      const SizedBox(height: 3),
                      Text(
                        '${{for (final pay in payments) pay.mode}.join(', ')}'
                        '  ·  ${DateFormat('dd MMM yyyy').format(bill.at)}',
                        style: const TextStyle(color: _body),
                      ),
                    ],
                    _note('Notes', bill.notes),
                  ],
                ),
              ),
              const SizedBox(width: 24),
              _Totals([
                if (gst) ...[
                  ('Taxable Value', _money(share.total - tax), false),
                  ('CGST', _money(tax / 2), false),
                  ('SGST', _money(tax / 2), false),
                ] else
                  ('Subtotal', _money(share.total), false),
                if (lineDiscounts > 0)
                  ('Item Discounts (incl.)', _money(lineDiscounts), false),
                if (share.discount > 0)
                  ('Discount', '- ${_money(share.discount)}', false),
                ('Total', _money(share.afterDiscount), true),
                if (!bill.draft) ...[
                  ('Paid', _money(share.paid), false),
                  ('Balance Due', _money(share.balance), true),
                ],
              ]),
            ],
          ),
          const _Terms(),
          const SizedBox(height: 18),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Flexible(child: _Bank(ledger)),
              if (qr != null) ...[
                const SizedBox(width: 18),
                _PayQr(link: qr, amount: _money(share.balance)),
              ],
              const SizedBox(width: 18),
              const Spacer(),
              _Signatory(ledger.name),
            ],
          ),
        ],
      ],
    );
  }
}

/// The amount in a box (in the accent's tint; red for money paid out).
class _AmountBox extends StatelessWidget {
  const _AmountBox({
    required this.label,
    required this.amount,
    this.out = false,
  });

  final String label;
  final double amount;
  final bool out;

  @override
  Widget build(BuildContext context) {
    final p = PrintScope.of(context);
    return Container(
      margin: const EdgeInsets.only(top: 22),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: out ? const Color(0xFFFEF2F2) : p.accent.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: out
              ? const Color(0xFFFECACA)
              : p.accent.withValues(alpha: 0.25),
          width: 0.8,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: _caps),
          const SizedBox(height: 4),
          Text(
            _money(amount),
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w800,
              color: _ink,
            ),
          ),
          if (p.on(ShowKey.amountWords)) ...[
            const SizedBox(height: 2),
            Text(rupeesInWords(amount), style: const TextStyle(color: _body)),
          ],
        ],
      ),
    );
  }
}

Widget _detailRows(List<(String, String)> rows) => Padding(
  padding: const EdgeInsets.only(top: 18),
  child: Column(
    children: [
      for (final (k, v) in rows)
        Container(
          padding: const EdgeInsets.symmetric(vertical: 7),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: _line, width: 0.6)),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 130,
                child: Text(k, style: const TextStyle(color: _muted)),
              ),
              Expanded(
                child: Text(
                  v,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: _ink,
                  ),
                ),
              ),
            ],
          ),
        ),
    ],
  ),
);

class _ReceiptPage extends StatelessWidget {
  const _ReceiptPage({
    required this.row,
    required this.bill,
    required this.firm,
    required this.ledger,
    this.customer,
  });

  final ReceiptRow row;
  final GarageBill? bill;
  final GarageFirm firm;
  final FirmLedger ledger;
  final Customer? customer;

  @override
  Widget build(BuildContext context) {
    final b = bill;
    return _Sheet(
      firm: firm,
      children: [
        _Letterhead(
          firm: firm,
          ledger: ledger,
          title: row.voided ? 'VOIDED RECEIPT' : 'PAYMENT RECEIPT',
          facts: [
            ('Receipt No.', row.number),
            if (row.date != null)
              ('Date', DateFormat('dd MMM yyyy, h:mm a').format(row.date!)),
          ],
        ),
        _AmountBox(label: 'AMOUNT RECEIVED', amount: row.amount),
        _detailRows([
          (
            'Received From',
            row.clientName.isEmpty ? 'Walk-in' : row.clientName,
          ),
          if (b != null && b.customerPhone.isNotEmpty)
            ('Phone', b.customerPhone),
          ('Payment Mode', row.method),
          if (row.receivedIn.isNotEmpty) ('Received In', row.receivedIn),
          if (b != null) ...[
            ('Against Invoice', '${b.no}  ·  ${ledger.name}'),
            if (b.vehicleName.isNotEmpty)
              ('Vehicle', '${b.vehicleName}  ·  ${b.vehiclePlate}'),
            ('Invoice Total', _money(b.grand)),
            ('Balance Due', _money(b.balance)),
          ],
        ]),
        const _Terms(),
        const SizedBox(height: 28),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            const Expanded(
              child: Text(
                'Thank you for your payment.',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: _body,
                ),
              ),
            ),
            _Signatory(ledger.name),
          ],
        ),
      ],
    );
  }
}

class _MoneyReceiptPage extends StatelessWidget {
  const _MoneyReceiptPage({
    required this.row,
    required this.firm,
    required this.ledger,
    this.bill,
  });

  final MoneyRow row;
  final GarageFirm firm;
  final FirmLedger ledger;
  final GarageBill? bill;

  @override
  Widget build(BuildContext context) {
    final out = row.kind == MoneyKind.refund;
    final b = bill;
    return _Sheet(
      firm: firm,
      children: [
        _Letterhead(
          firm: firm,
          ledger: ledger,
          title: switch (row.kind) {
            MoneyKind.payment => 'PAYMENT RECEIPT',
            MoneyKind.advance => 'ADVANCE RECEIPT',
            MoneyKind.refund => 'REFUND VOUCHER',
            MoneyKind.adjusted => 'ADVANCE ADJUSTED',
          },
          facts: [
            ('Receipt No.', row.no),
            ('Date', DateFormat('dd MMM yyyy, h:mm a').format(row.at)),
          ],
        ),
        _AmountBox(
          label: out
              ? 'AMOUNT PAID OUT'
              : row.kind == MoneyKind.adjusted
              ? 'SET AGAINST THE BILL'
              : 'AMOUNT RECEIVED',
          amount: row.value,
          out: out,
        ),
        _detailRows([
          (out ? 'Paid To' : 'Received From', row.customer),
          if (row.phone.isNotEmpty) ('Phone', row.phone),
          if (row.vehicle.isNotEmpty)
            (
              'Vehicle',
              [row.vehicle, row.plate].where((x) => x.isNotEmpty).join('  ·  '),
            ),
          ('Against', row.against),
          (
            'Mode',
            [
              row.kind == MoneyKind.adjusted ? 'Advance' : row.mode,
              if (row.reference.isNotEmpty) row.reference,
            ].join('  ·  '),
          ),
          ('Received In', ledger.name),
          if (b != null) ...[
            ('Invoice Total', _money(b.grand)),
            ('Balance Due', _money(b.balance)),
          ],
          if (row.note.isNotEmpty) ('Note', row.note),
        ]),
        const _Terms(),
        const SizedBox(height: 28),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Text(
                out ? '' : 'Thank you for your payment.',
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: _body,
                ),
              ),
            ),
            _Signatory(ledger.name),
          ],
        ),
      ],
    );
  }
}

class _EstimatePage extends StatelessWidget {
  const _EstimatePage({
    required this.d,
    required this.firm,
    required this.ledger,
  });

  final EstimateDoc d;
  final GarageFirm firm;
  final FirmLedger ledger;

  @override
  Widget build(BuildContext context) {
    final p = PrintScope.of(context);
    final t = estimateTotals(d.lines);
    final code = p.on(ShowKey.hsn);
    return _Sheet(
      firm: firm,
      children: [
        _Letterhead(
          firm: firm,
          ledger: ledger,
          title: 'ESTIMATE',
          facts: [
            ('Estimate No.', d.no),
            ('Date', DateFormat('dd MMM yyyy').format(d.date)),
            ('Valid Till', d.validTillText),
          ],
        ),
        _Panels([
          (
            'Customer',
            [d.job.customer, if (d.phone.isNotEmpty) '+91 ${d.phone}', d.email],
            null,
          ),
          if (p.on(ShowKey.vehicle))
            (
              'Vehicle',
              [d.job.vehicle, formatPlate(d.job.plate), 'Job ${d.job.jobNo}'],
              null,
            ),
          ('Work', [d.job.service], 150),
        ]),
        _Items(
          cols: [
            _col('#', 18, false),
            _col('Item', null, false),
            if (code) _col('HSN / SAC', 62, false),
            _col('Qty', 30),
            _col('Rate', 70),
            _col('GST', 34),
            _col('Amount', 78),
          ],
          rows: [
            for (final (i, l) in d.lines.indexed)
              [
                _t('${i + 1}', color: _muted),
                _itemName(
                  l.item.name,
                  l.item.kind == 'labour' ? 'Labour' : 'Part',
                ),
                if (code) _t(l.item.code),
                _t('${l.qty}'),
                _t(_money(l.rate)),
                _t('${_qty(l.item.gst.toDouble())}%'),
                _t(_money(l.amount), strong: true),
              ],
          ],
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _Words(t.total.toDouble())),
            const SizedBox(width: 24),
            _Totals([
              ('Subtotal', _money(t.subtotal), false),
              ('GST', _money(t.gst), false),
              ('Estimate Total', _money(t.total), true),
            ]),
          ],
        ),
        _Terms(extra: 'Prices are valid till ${d.validTillText}.'),
        _SignRow(name: ledger.name, customer: 'Customer Approval'),
      ],
    );
  }
}

/// The workshop's sheet: who and what, the work to do with room to add
/// more, check-in notes and signatures.
class _JobCardPage extends StatelessWidget {
  const _JobCardPage({
    required this.card,
    required this.firm,
    required this.people,
  });

  final JobCard card;
  final GarageFirm firm;
  final CustomersState people;

  @override
  Widget build(BuildContext context) {
    final p = PrintScope.of(context);
    final owner = people.customers
        .where((c) => c.name == card.customer)
        .firstOrNull;
    final work = card.service
        .split(RegExp(r'\s*[+,]\s*'))
        .where((w) => w.trim().isNotEmpty)
        .toList();
    final blank = math.max(3, 8 - work.length);
    Widget box() => Align(
      alignment: Alignment.topRight,
      child: Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          border: Border.all(color: _muted, width: 0.8),
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
    return _Sheet(
      firm: firm,
      children: [
        _Letterhead(
          firm: firm,
          ledger: firm.ledger(1),
          title: 'JOB CARD',
          facts: [
            ('Job Card No.', card.id),
            ('Opened', card.createdAt),
            (
              'Priority',
              switch (card.priority) {
                JobPriority.high => 'Urgent',
                JobPriority.medium => 'Normal',
                JobPriority.low => 'Low',
              },
            ),
          ],
        ),
        _Panels([
          (
            'Customer',
            [card.customer, owner?.phone ?? '', owner?.email ?? ''],
            null,
          ),
          if (p.on(ShowKey.vehicle))
            ('Vehicle', [card.vehicle, formatPlate(card.plate)], null),
          (
            'Assigned To',
            [
              card.manager,
              if (card.estimatedCost.isNotEmpty && card.estimatedCost != '-')
                'Estimate ${card.estimatedCost}',
            ],
            140,
          ),
        ]),
        _Items(
          cols: [
            _col('#', 20, false),
            _col('Work to Do', null, false),
            _col('Mechanic', 110, false),
            _col('Done', 40),
          ],
          rows: [
            for (final (i, w) in work.indexed)
              [
                _t('${i + 1}', color: _muted),
                _t(w, strong: true),
                const SizedBox(),
                box(),
              ],
            for (var i = 0; i < blank; i++)
              [
                _t('${work.length + i + 1}', color: _muted),
                const SizedBox(height: 11),
                const SizedBox(),
                box(),
              ],
          ],
        ),
        const SizedBox(height: 18),
        const Text('AT CHECK-IN', style: _caps),
        const SizedBox(height: 6),
        for (final pair in const [
          ['Odometer (km)', 'Fuel Level'],
          ['Belongings in the Car', 'Dents and Scratches'],
        ])
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Row(
              children: [
                for (final (i, k) in pair.indexed) ...[
                  if (i > 0) const SizedBox(width: 24),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.only(bottom: 3),
                      decoration: const BoxDecoration(
                        border: Border(
                          bottom: BorderSide(color: _line, width: 0.8),
                        ),
                      ),
                      child: Text(k, style: const TextStyle(color: _muted)),
                    ),
                  ),
                ],
              ],
            ),
          ),
        const _Terms(),
        _SignRow(
          name: firm.name,
          customer: 'Customer Signature',
          signLabel: 'Service Advisor',
        ),
      ],
    );
  }
}

/// The first page of a document on sample data from the garage's own
/// records, for Settings > Print Templates.
Widget printSamplePage(
  DocKind kind, {
  required GarageFirm firm,
  required List<GarageBill> bills,
  required CustomersState people,
  required ProcurementState proc,
  required List<JobCard> jobCards,
  required List<CatalogItem> catalog,
}) {
  const none = SizedBox();
  switch (kind) {
    case DocKind.invoice:
      final withLines = bills
          .where((b) => !b.draft && b.lines.isNotEmpty)
          .toList();
      final bill =
          withLines.where((b) => b.balance > 0).firstOrNull ??
          withLines.firstOrNull;
      final share = bill?.shares.where((s) => s.total > 0).firstOrNull;
      if (bill == null || share == null) return none;
      final lines = bill.lines
          .where((l) => l.ledger == share.id)
          .take(_InvoicePage.perPage)
          .toList();
      return _InvoicePage(
        bill: bill,
        share: share,
        firm: firm,
        ledger: firm.ledger(share.id),
        lines: lines,
        first: 0,
        last: true,
        page: (1, 1),
        customer: bill.customerId == null
            ? null
            : people.customer(bill.customerId!),
        vehicle: people.vehicles
            .where((v) => v.id == bill.vehicleId)
            .firstOrNull,
      );
    case DocKind.receipt:
      final row = receiptRowsOf(bills).firstOrNull;
      if (row == null) return none;
      final bill = bills.where((b) => '#${b.no}' == row.invoices).firstOrNull;
      return _ReceiptPage(
        row: row,
        bill: bill,
        firm: firm,
        ledger: firm.ledger(bill?.shares.first.id ?? 1),
      );
    case DocKind.estimate:
      final items = catalog.where((c) => c.active).take(4).toList();
      return _EstimatePage(
        d: EstimateDoc(
          no: 'EST-0042',
          job: const WorkshopJob(
            id: 'sample',
            jobNo: 'JC-001',
            vehicle: 'Honda City 2023',
            plate: 'MH12AB1234',
            customer: 'Rajesh Kumar',
            service: 'Full Service + AC',
            inStage: '',
          ),
          lines: [
            for (final (i, c) in items.indexed)
              EstimateLine(c, qty: i == 1 ? 2 : 1, rate: c.rate.toDouble()),
          ],
          date: DateTime.now(),
          validDays: 7,
          phone: '9811023456',
        ),
        firm: firm,
        ledger: firm.ledger(1),
      );
    case DocKind.jobcard:
      final card = jobCards.firstOrNull;
      return card == null
          ? none
          : _JobCardPage(card: card, firm: firm, people: people);
    case DocKind.grn:
      final g = proc.grns.firstOrNull;
      if (g == null) return none;
      return _ProcPage(
        firm: firm,
        page: (1, 1),
        child: _GrnBody(
          g: g,
          proc: proc,
          firm: firm,
          lines: [
            for (var i = 0; i < g.batches.length && i < _ProcPage.perPage; i++)
              i,
          ],
          head: true,
          last: true,
        ),
      );
    case DocKind.po:
      final po = proc.pos.firstOrNull;
      if (po == null) return none;
      return _ProcPage(
        firm: firm,
        page: (1, 1),
        child: _PoBody(
          po: po,
          proc: proc,
          firm: firm,
          items: po.items.take(_ProcPage.perPage).toList(),
          first: 0,
          head: true,
          last: true,
        ),
      );
  }
}

/// A page laid out at A4 and shrunk to [width], for previews.
class PrintPagePreview extends StatelessWidget {
  const PrintPagePreview({
    super.key,
    required this.kind,
    required this.template,
    required this.page,
    required this.width,
  });

  final DocKind kind;
  final PrintTemplate template;
  final Widget page;
  final double width;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: SizedBox(
      width: width,
      height: width * _a4.height / _a4.width,
      child: FittedBox(
        fit: BoxFit.contain,
        alignment: Alignment.topLeft,
        child: SizedBox.fromSize(
          size: _a4,
          child: MediaQuery(
            data: const MediaQueryData(
              size: _a4,
              textScaler: TextScaler.noScaling,
            ),
            child: DefaultTextStyle(
              style: TextStyle(
                fontSize: 9,
                height: 1.35,
                color: _ink,
                fontFamily: pdfFontFamily,
              ),
              child: ColoredBox(
                color: Colors.white,
                child: PrintScope(kind: kind, template: template, child: page),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

// ── Amount in words (Indian numbering) ──────────────────────────────────

const _ones = [
  '', 'One', 'Two', 'Three', 'Four', 'Five', 'Six', 'Seven', 'Eight', //
  'Nine', 'Ten', 'Eleven', 'Twelve', 'Thirteen', 'Fourteen', 'Fifteen',
  'Sixteen', 'Seventeen', 'Eighteen', 'Nineteen',
];
const _tens = [
  '', '', 'Twenty', 'Thirty', 'Forty', 'Fifty', 'Sixty', 'Seventy', //
  'Eighty', 'Ninety',
];

String _upTo99(int n) => n < 20
    ? _ones[n]
    : [_tens[n ~/ 10], _ones[n % 10]].where((x) => x.isNotEmpty).join(' ');

String _words(int n) {
  if (n == 0) return 'Zero';
  final parts = <String>[];
  for (final (size, name) in [
    (10000000, 'Crore'),
    (100000, 'Lakh'),
    (1000, 'Thousand'),
    (100, 'Hundred'),
  ]) {
    if (n >= size) {
      parts.add('${_words(n ~/ size)} $name');
      n %= size;
    }
  }
  if (n > 0) parts.add(_upTo99(n));
  return parts.join(' ');
}

/// "Rupees Six Thousand Forty One and Sixty Paise Only".
String rupeesInWords(double amount) {
  final paise = (amount * 100).round();
  final r = paise ~/ 100;
  final p = paise % 100;
  return 'Rupees ${_words(r)}'
      '${p > 0 ? ' and ${_upTo99(p)} Paise' : ''} Only';
}
