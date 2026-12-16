import '../payments/garage_payments.dart';
import '../today/estimate_data.dart';
import 'dart:io' show ZLibEncoder;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat, NumberFormat;

import '../../features/documents/pdf_store.dart';
import '../../features/invoices/invoices_api.dart' show ReceiptRow;
import '../data/garage_data.dart';
import '../settings/business_data.dart' show garageFirmProvider;
import '../data/garage_models.dart';
import '../data/garage_stores.dart';
import '../inventory/inventory_data.dart' show fmtIsoDay;
import '../inventory/procurement_data.dart';
import 'garage_invoices.dart';

part 'procurement_pdf.dart';

/// The workshop's invoices and receipts as PDFs, made on the phone (the
/// Furcrew app downloads them from its server; GarageRunner's backend
/// isn't in yet). Links: `garage://invoice/<id>`, `...?ledger=<id>` for
/// one ledger's invoice, `garage://receipt/<id>`.
String garageInvoicePdfUrl(int billId, [int? ledger]) =>
    'garage://invoice/$billId${ledger == null ? '' : '?ledger=$ledger'}';

String garageReceiptPdfUrl(int receiptId) => 'garage://receipt/$receiptId';

/// [pdfDownloaderProvider] for GarageRunner: `garage://` links are made
/// here, anything else goes to [fallback].
PdfDownloader garagePdfDownloader(Ref ref, PdfDownloader fallback) =>
    (url) async {
      final uri = Uri.tryParse(url);
      if (uri == null || uri.scheme != 'garage') return fallback(url);
      if (uri.host == 'estimate') {
        final no = uri.pathSegments.firstOrNull ?? '';
        final d = ref.read(estimatesStore)[no];
        if (d == null) return const [];
        return estimatePdf(d, ref.read(garageFirmProvider));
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
        return uri.host == 'grn'
            ? grnPdf(g, proc, firm)
            : grnLabelsPdf(g, proc);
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
    final chunks = <List<BillLine>>[
      for (var i = 0; i < lines.length; i += _InvoicePage.perPage)
        lines.sublist(i, (i + _InvoicePage.perPage).clamp(0, lines.length)),
    ];
    if (chunks.isEmpty) chunks.add(const []);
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
          first: i * _InvoicePage.perPage,
          last: i == chunks.length - 1,
          page: (i + 1, chunks.length),
        ),
      );
    }
  }
  return _pdf(pages);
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
  return _pdf([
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
) => _pdf([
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
Future<Uint8List> estimatePdf(EstimateDoc d, GarageFirm firm) =>
    _pdf([_EstimatePage(d: d, firm: firm, ledger: firm.ledger(1))]);

/// `garage://estimate/<no>`: [estimatePdf] for the estimate kept under it.
String garageEstimatePdfUrl(String no) => 'garage://estimate/$no';

// ── Rendering ────────────────────────────────────────────────────────────

/// A4 in points; pages are laid out at this size.
const _a4 = Size(595, 842);

/// Pixels per point in the page images (about 180 dpi).
const _scale = 2.5;

Future<Uint8List> _pdf(List<Widget> pages) async {
  final images = <({int w, int h, Uint8List rgba})>[];
  for (final p in pages) {
    final img = await _render(p);
    final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
    images.add((w: img.width, h: img.height, rgba: data!.buffer.asUint8List()));
    img.dispose();
  }
  return compute(_writePdf, images);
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

/// The pages as a PDF: each page one full-bleed image.
Uint8List _writePdf(List<({int w, int h, Uint8List rgba})> pages) {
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
  final w = _a4.width.toInt();
  final h = _a4.height.toInt();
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
const _accent = Color(0xFF2563EB);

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

/// The ledger's letterhead and the document's title block.
class _Letterhead extends StatelessWidget {
  const _Letterhead({
    required this.firm,
    required this.ledger,
    required this.title,
    required this.facts,
  });

  final GarageFirm firm;
  final FirmLedger ledger;
  final String title;
  final List<(String, String)> facts;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              ledger.name,
              style: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: _ink,
              ),
            ),
            const SizedBox(height: 4),
            for (final l in ledger.address)
              Text(l, style: const TextStyle(color: _body)),
            Text(
              [firm.phone, firm.email].where((x) => x.isNotEmpty).join('  ·  '),
              style: const TextStyle(color: _body),
            ),
            const SizedBox(height: 3),
            Text(
              [
                if (ledger.gstin.isNotEmpty) 'GSTIN ${ledger.gstin}',
                if (ledger.pan.isNotEmpty) 'PAN ${ledger.pan}',
              ].join('  ·  '),
              style: const TextStyle(fontWeight: FontWeight.w600, color: _ink),
            ),
          ],
        ),
      ),
      const SizedBox(width: 20),
      Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
              color: _accent,
            ),
          ),
          const SizedBox(height: 8),
          for (final (k, v) in facts)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '$k  ',
                      style: const TextStyle(color: _muted),
                    ),
                    TextSpan(
                      text: v,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        color: _ink,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    ],
  );
}

/// A labelled block: "BILLED TO" and its lines.
class _Block extends StatelessWidget {
  const _Block(this.label, this.lines);

  final String label;
  final List<String> lines;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: _caps),
      const SizedBox(height: 4),
      for (final (i, l) in lines.where((l) => l.isNotEmpty).indexed)
        Text(
          l,
          style: i == 0
              ? const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: _ink,
                )
              : const TextStyle(color: _body),
        ),
    ],
  );
}

class _Footer extends StatelessWidget {
  const _Footer({required this.firm, required this.ledger, this.page});

  final GarageFirm firm;
  final FirmLedger ledger;
  final (int, int)? page;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      const Divider(height: 1, thickness: 0.6, color: _line),
      const SizedBox(height: 6),
      Row(
        children: [
          Expanded(
            child: Text(
              'This is a computer-generated document and needs no signature.'
              '  ·  ${firm.name}, ${firm.phone}',
              style: const TextStyle(fontSize: 7.5, color: _muted),
            ),
          ),
          if (page case (final i, final n) when n > 1)
            Text(
              'Page $i of $n',
              style: const TextStyle(fontSize: 7.5, color: _muted),
            ),
        ],
      ),
    ],
  );
}

/// Bank details for paying by transfer or UPI.
class _Bank extends StatelessWidget {
  const _Bank(this.ledger);

  final FirmLedger ledger;

  @override
  Widget build(BuildContext context) {
    final b = ledger.bank;
    final rows = [
      ('Account Name', b['holder'] ?? ''),
      ('Bank', b['bankName'] ?? ''),
      ('Account No.', b['account'] ?? ''),
      ('IFSC', b['ifsc'] ?? ''),
      ('UPI', b['upi'] ?? ''),
    ].where((r) => r.$2.isNotEmpty);
    if (rows.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('BANK DETAILS', style: _caps),
        const SizedBox(height: 4),
        for (final (k, v) in rows)
          Row(
            children: [
              SizedBox(
                width: 70,
                child: Text(k, style: const TextStyle(color: _muted)),
              ),
              Text(
                v,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  color: _ink,
                ),
              ),
            ],
          ),
      ],
    );
  }
}

class _Signatory extends StatelessWidget {
  const _Signatory(this.name);

  final String name;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      Text('For $name', style: const TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 30),
      Container(width: 130, height: 0.6, color: _muted),
      const SizedBox(height: 3),
      const Text('Authorised Signatory', style: TextStyle(color: _muted)),
    ],
  );
}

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
    final gst = ledger.gst;
    final all = bill.lines.where((l) => l.ledger == share.id).toList();
    // Rates include GST: the tax inside each line's amount.
    double taxOf(BillLine l) =>
        gst && l.gst > 0 ? l.total - l.total / (1 + l.gst / 100) : 0;
    final tax = all.fold(0.0, (a, l) => a + taxOf(l));
    final lineDiscounts = all.fold(0.0, (a, l) => a + l.discountAmount);
    // A payment without a ledger settles the whole bill.
    final payments = [
      for (final p in bill.payments)
        if (p.ledger == null || p.ledger == share.id) p,
    ];
    final title = bill.draft
        ? 'DRAFT INVOICE'
        : gst
        ? 'TAX INVOICE'
        : 'INVOICE';
    final c = customer;
    final v = vehicle;

    return Padding(
      padding: const EdgeInsets.fromLTRB(36, 0, 36, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(height: 5, color: _accent),
          const SizedBox(height: 22),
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
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _wash,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: _Block('BILLED TO', [
                    bill.customerName.isEmpty ? 'Walk-in' : bill.customerName,
                    bill.customerPhone,
                    c?.email ?? '',
                    c?.addresses.firstOrNull?.line ?? '',
                  ]),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: _Block('VEHICLE', [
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
                  ]),
                ),
                const SizedBox(width: 16),
                SizedBox(
                  width: 110,
                  child: _Block('SERVICE', [
                    bill.channel,
                    if (bill.lines.any((l) => l.mechanic.isNotEmpty))
                      'Mechanic: ${{for (final l in bill.lines)
                        if (l.mechanic.isNotEmpty) l.mechanic}.join(', ')}',
                  ]),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _Table(gst: gst, first: first, lines: lines),
          if (last) ...[
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('AMOUNT IN WORDS', style: _caps),
                      const SizedBox(height: 3),
                      Text(
                        rupeesInWords(share.afterDiscount),
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          color: _ink,
                        ),
                      ),
                      if (payments.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        const Text('PAID BY', style: _caps),
                        const SizedBox(height: 3),
                        Text(
                          '${{for (final p in payments) p.mode}.join(', ')}'
                          '  ·  ${DateFormat('dd MMM yyyy').format(bill.at)}',
                          style: const TextStyle(color: _body),
                        ),
                      ],
                      if (bill.notes.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        const Text('NOTES', style: _caps),
                        const SizedBox(height: 3),
                        Text(bill.notes, style: const TextStyle(color: _body)),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 24),
                SizedBox(
                  width: 210,
                  child: _Totals(
                    rows: [
                      if (gst) ...[
                        ('Taxable Value', _money(share.total - tax), false),
                        ('CGST', _money(tax / 2), false),
                        ('SGST', _money(tax / 2), false),
                      ] else
                        ('Subtotal', _money(share.total), false),
                      if (lineDiscounts > 0)
                        (
                          'Item Discounts (incl.)',
                          _money(lineDiscounts),
                          false,
                        ),
                      if (share.discount > 0)
                        ('Discount', '- ${_money(share.discount)}', false),
                      ('Total', _money(share.afterDiscount), true),
                      if (!bill.draft) ...[
                        ('Paid', _money(share.paid), false),
                        ('Balance Due', _money(share.balance), true),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ],
          const Spacer(),
          if (last)
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(child: _Bank(ledger)),
                _Signatory(ledger.name),
              ],
            ),
          const SizedBox(height: 14),
          _Footer(firm: firm, ledger: ledger, page: page),
        ],
      ),
    );
  }
}

class _Table extends StatelessWidget {
  const _Table({required this.gst, required this.first, required this.lines});

  final bool gst;
  final int first;
  final List<BillLine> lines;

  @override
  Widget build(BuildContext context) {
    const head = TextStyle(
      fontSize: 7.5,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.6,
      color: _body,
    );
    Widget cell(
      String text, {
      int flex = 0,
      double? width,
      TextAlign align = TextAlign.right,
      TextStyle? style,
    }) {
      final t = Text(text, textAlign: align, style: style);
      return width != null
          ? SizedBox(width: width, child: t)
          : Expanded(flex: flex, child: t);
    }

    List<Widget> row(List<String> v, {TextStyle? style, bool name = false}) => [
      cell(v[0], width: 18, align: TextAlign.left, style: style),
      cell(v[1], flex: 1, align: TextAlign.left, style: style),
      cell(v[2], width: 52, align: TextAlign.left, style: style),
      cell(v[3], width: 32, style: style),
      cell(v[4], width: 64, style: style),
      cell(v[5], width: 50, style: style),
      if (gst) cell(v[6], width: 34, style: style),
      cell(v[7], width: 72, style: style),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: const BoxDecoration(
            border: Border(
              top: BorderSide(color: _ink, width: 0.8),
              bottom: BorderSide(color: _ink, width: 0.8),
            ),
          ),
          child: Row(
            children: row([
              '#',
              'ITEM',
              gst ? 'HSN/SAC' : 'CODE',
              'QTY',
              'RATE',
              'DISC.',
              'GST',
              'AMOUNT',
            ], style: head),
          ),
        ),
        for (final (i, l) in lines.indexed)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: _line, width: 0.6)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                cell('${first + i + 1}', width: 18, align: TextAlign.left),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          color: _ink,
                        ),
                      ),
                      Text(
                        [
                          l.product ? 'Part' : 'Labour',
                          if (l.mechanic.isNotEmpty) l.mechanic,
                          if (l.mrp != null && l.mrp! > l.rate)
                            'MRP ${_money(l.mrp!)}',
                        ].join('  ·  '),
                        style: const TextStyle(fontSize: 7.5, color: _muted),
                      ),
                    ],
                  ),
                ),
                cell(
                  l.hsn.isEmpty ? '-' : l.hsn,
                  width: 52,
                  align: TextAlign.left,
                ),
                cell(_qty(l.qty), width: 32),
                cell(_money(l.rate), width: 64),
                cell(
                  l.discountAmount > 0 ? _money(l.discountAmount) : '-',
                  width: 50,
                ),
                if (gst) cell(l.gst > 0 ? '${_qty(l.gst)}%' : '-', width: 34),
                cell(
                  _money(l.total),
                  width: 72,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: _ink,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Totals extends StatelessWidget {
  const _Totals({required this.rows});

  final List<(String, String, bool)> rows;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final (k, v, strong) in rows)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          color: strong ? _wash : null,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  k,
                  style: TextStyle(
                    fontWeight: strong ? FontWeight.w700 : FontWeight.w400,
                    color: strong ? _ink : _body,
                  ),
                ),
              ),
              Text(
                v,
                style: TextStyle(
                  fontSize: strong ? 10.5 : 9,
                  fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
                  color: _ink,
                ),
              ),
            ],
          ),
        ),
    ],
  );
}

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
    final rows = <(String, String)>[
      ('Received From', row.clientName.isEmpty ? 'Walk-in' : row.clientName),
      if (b != null && b.customerPhone.isNotEmpty) ('Phone', b.customerPhone),
      ('Payment Mode', row.method),
      if (row.receivedIn.isNotEmpty) ('Received In', row.receivedIn),
      if (b != null) ...[
        ('Against Invoice', '${b.no}  ·  ${ledger.name}'),
        if (b.vehicleName.isNotEmpty)
          ('Vehicle', '${b.vehicleName}  ·  ${b.vehiclePlate}'),
        ('Invoice Total', _money(b.grand)),
        ('Balance Due', _money(b.balance)),
      ],
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(36, 0, 36, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(height: 5, color: _accent),
          const SizedBox(height: 22),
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
          const SizedBox(height: 22),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFBFDBFE), width: 0.8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('AMOUNT RECEIVED', style: _caps),
                const SizedBox(height: 4),
                Text(
                  _money(row.amount),
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  rupeesInWords(row.amount),
                  style: const TextStyle(color: _body),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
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
          const Spacer(),
          _Footer(firm: firm, ledger: ledger),
        ],
      ),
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
    final rows = <(String, String)>[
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
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(36, 0, 36, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(height: 5, color: _accent),
          const SizedBox(height: 22),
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
          const SizedBox(height: 22),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: out ? const Color(0xFFFEF2F2) : const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: out ? const Color(0xFFFECACA) : const Color(0xFFBFDBFE),
                width: 0.8,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  out
                      ? 'AMOUNT PAID OUT'
                      : row.kind == MoneyKind.adjusted
                      ? 'SET AGAINST THE BILL'
                      : 'AMOUNT RECEIVED',
                  style: _caps,
                ),
                const SizedBox(height: 4),
                Text(
                  _money(row.value),
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: _ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  rupeesInWords(row.value),
                  style: const TextStyle(color: _body),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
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
          const SizedBox(height: 28),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              const Expanded(
                child: Text(
                  'This is a computer-generated receipt and needs no '
                  'signature.',
                  style: TextStyle(fontSize: 9, color: _muted),
                ),
              ),
              _Signatory(ledger.name),
            ],
          ),
          const Spacer(),
          _Footer(firm: firm, ledger: ledger),
        ],
      ),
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
    final t = estimateTotals(d.lines);
    const head = TextStyle(
      fontSize: 7.5,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.6,
      color: _body,
    );
    Widget cell(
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
      return width == null
          ? Expanded(child: w)
          : SizedBox(width: width, child: w);
    }

    Widget row(List<Widget> cells, {bool top = false, bool strong = false}) =>
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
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
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: cells,
          ),
        );

    Widget total(String k, String v, {bool grand = false}) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(
              k,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontWeight: grand ? FontWeight.w800 : FontWeight.w400,
                color: grand ? _ink : _body,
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
                fontWeight: grand ? FontWeight.w800 : FontWeight.w600,
                color: grand ? _accent : _ink,
              ),
            ),
          ),
        ],
      ),
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(36, 0, 36, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(height: 5, color: _accent),
          const SizedBox(height: 22),
          _Letterhead(
            firm: firm,
            ledger: ledger,
            title: 'ESTIMATE',
            facts: [
              ('No.', d.no),
              ('Date', DateFormat('dd MMM yyyy').format(d.date)),
              ('Valid till', d.validTillText),
            ],
          ),
          const SizedBox(height: 20),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _wash,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: _Block('CUSTOMER', [
                    d.job.customer,
                    [
                      if (d.phone.isNotEmpty) '+91 ${d.phone}',
                      if (d.email.isNotEmpty) d.email,
                    ].join('  ·  '),
                  ]),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _wash,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: _Block('VEHICLE', [
                    formatPlate(d.job.plate),
                    '${d.job.vehicle}  ·  Job ${d.job.jobNo}',
                  ]),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text.rich(
            TextSpan(
              children: [
                const TextSpan(text: 'WORK  ', style: _caps),
                TextSpan(
                  text: d.job.service,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          row(top: true, [
            cell('#', 18, left: true, style: head),
            cell('ITEM', null, left: true, style: head),
            cell('HSN / SAC', 62, left: true, style: head),
            cell('QTY', 30, style: head),
            cell('RATE', 70, style: head),
            cell('GST', 34, style: head),
            cell('AMOUNT', 78, style: head),
          ]),
          for (final (i, l) in d.lines.indexed)
            row([
              cell('${i + 1}', 18, left: true),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l.item.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        color: _ink,
                      ),
                    ),
                    Text(
                      l.item.kind == 'labour' ? 'Labour' : 'Part',
                      style: const TextStyle(fontSize: 7.5, color: _muted),
                    ),
                  ],
                ),
              ),
              cell(l.item.code, 62, left: true),
              cell('${l.qty}', 30),
              cell(_money(l.rate), 70),
              cell('${_qty(l.item.gst.toDouble())}%', 34),
              cell(_money(l.amount), 78),
            ]),
          const SizedBox(height: 6),
          total('Subtotal', _money(t.subtotal)),
          total('GST', _money(t.gst)),
          Container(
            margin: const EdgeInsets.only(top: 4),
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: _ink, width: 0.8)),
            ),
            child: total('Estimate Total', _money(t.total), grand: true),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 2, 8, 0),
            child: Text(
              rupeesInWords(t.total),
              textAlign: TextAlign.right,
              style: const TextStyle(color: _body),
            ),
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: _line, width: 0.8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('TERMS', style: _caps),
                const SizedBox(height: 4),
                Text(
                  'This is an estimate, not a bill. The final amount may '
                  'change if more work is found once the job starts; we will '
                  'ask you before doing any extra work. Parts are subject to '
                  'availability. Prices are valid till ${d.validTillText}.',
                  style: const TextStyle(color: _body, height: 1.6),
                ),
              ],
            ),
          ),
          const SizedBox(height: 48),
          Row(
            children: [
              const Expanded(
                child: _SignLine('Customer approval', TextAlign.left),
              ),
              const SizedBox(width: 60),
              Expanded(child: _SignLine('For ${ledger.name}', TextAlign.right)),
            ],
          ),
          const Spacer(),
          _Footer(firm: firm, ledger: ledger),
        ],
      ),
    );
  }
}

class _SignLine extends StatelessWidget {
  const _SignLine(this.text, this.align);

  final String text;
  final TextAlign align;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.only(top: 6),
    decoration: const BoxDecoration(
      border: Border(top: BorderSide(color: Color(0xFFCBD5E1), width: 0.8)),
    ),
    child: Text(
      text,
      textAlign: align,
      style: const TextStyle(color: _muted),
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
