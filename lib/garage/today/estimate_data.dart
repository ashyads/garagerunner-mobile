import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../data/garage_data.dart';
import '../data/garage_models.dart';
import '../inventory/inventory_data.dart' show inventoryStore;
import '../services/services_data.dart';

/// An estimate for a job in Estimate Ready (`EstimateDrawer.tsx`): its
/// lines filled from the job's work, then changed before sending.

/// One line: a catalogue item, how many, at what rate.
class EstimateLine {
  const EstimateLine(this.item, {this.qty = 1, required this.rate});

  final CatalogItem item;
  final int qty;
  final double rate;

  double get amount => _r2(qty * rate);
  double get gst => _r2(amount * item.gst / 100);

  EstimateLine copyWith({int? qty, double? rate}) =>
      EstimateLine(item, qty: qty ?? this.qty, rate: rate ?? this.rate);
}

double _r2(num x) => (x * 100).roundToDouble() / 100;

/// Subtotal, GST and the total, rounded to the rupee (`totals`).
({double subtotal, double gst, double total}) estimateTotals(
  List<EstimateLine> lines,
) {
  final subtotal = _r2(lines.fold(0.0, (a, l) => a + l.amount));
  final gst = _r2(lines.fold(0.0, (a, l) => a + l.gst));
  return (
    subtotal: subtotal,
    gst: gst,
    total: (subtotal + gst).roundToDouble(),
  );
}

/// Words in the job's work that point at catalogue items: the labour and
/// the parts it usually needs (`WORK_HINTS`).
const _workHints = <(String, List<String>)>[
  (
    r'general|full service|periodic|oil change',
    ['General service', 'Engine oil', 'Oil filter'],
  ),
  (r'brake', ['Brake service', 'Front brake pads']),
  (r'\bac\b', ['AC service']),
  (r'alignment|balancing|suspension|pulling', ['Wheel alignment']),
  (r'clutch', ['Clutch overhaul', 'Clutch plate']),
  (r'diagnos|battery|engine|noise|warning', ['Diagnostics']),
  (r'wash|cleaning', ['Car wash']),
];

/// What an estimate can quote: the workshop's labour, and the parts on
/// sale in Master Inventory at their selling price (before GST).
final workshopCatalogProvider = Provider<List<CatalogItem>>((ref) {
  final inv = ref.watch(inventoryStore);
  return [
    for (final c in ref.watch(labourProvider)) CatalogItem.fromJson(c),
    for (final p in inv.sellable)
      CatalogItem(
        id: p.id,
        kind: 'part',
        name: p.name,
        rate: p.selling,
        gst: p.gst,
        code: p.code,
        category: p.categories.firstOrNull ?? '',
      ),
  ];
});

/// The lines a job's [service] suggests; Diagnostics when nothing matches
/// (`suggestLines`).
List<EstimateLine> suggestLines(String service, List<CatalogItem> catalog) {
  final names = [
    for (final (re, n) in _workHints)
      if (RegExp(re, caseSensitive: false).hasMatch(service)) ...n,
  ];
  final picked = <CatalogItem>[];
  for (final n in names.isEmpty ? ['Diagnostics'] : names) {
    final c = catalog
        .where(
          (c) => c.active && c.name.toLowerCase().startsWith(n.toLowerCase()),
        )
        .firstOrNull;
    if (c != null && !picked.contains(c)) picked.add(c);
  }
  return [for (final c in picked) EstimateLine(c, rate: c.rate.toDouble())];
}

/// "EST-1048" for job "JC-1048".
String estimateNo(WorkshopJob job) =>
    'EST-${job.jobNo.replaceAll(RegExp(r'\D'), '')}';

final _day = DateFormat('dd MMM yyyy');

/// The estimate as sent, kept for its PDF.
class EstimateDoc {
  const EstimateDoc({
    required this.no,
    required this.job,
    required this.lines,
    required this.date,
    required this.validDays,
    this.phone = '',
    this.email = '',
  });

  final String no;
  final WorkshopJob job;
  final List<EstimateLine> lines;
  final DateTime date;
  final int validDays;

  /// 10 digits, or empty.
  final String phone;
  final String email;

  DateTime get validTill =>
      DateTime(date.year, date.month, date.day).add(Duration(days: validDays));

  String get validTillText => _day.format(validTill);
}

/// The WhatsApp / email message for [d], from [garage] (`draft`).
String estimateMessage(EstimateDoc d, String garage, String garagePhone) {
  final t = estimateTotals(d.lines);
  final first = d.job.customer.split(' ').first;
  final items = [
    for (final l in d.lines)
      '• ${l.item.name}${l.qty > 1 ? ' × ${l.qty}' : ''} – '
          '${formatInr(l.amount)}',
  ].join('\n');
  return [
    'Hi $first,',
    '',
    'Your ${d.job.vehicle} (${formatPlate(d.job.plate)}) has been checked at '
        '$garage. Here is the estimate for job ${d.job.jobNo}:',
    '',
    items,
    '',
    'Estimate total: ${formatInr(t.total)} (incl. GST ${formatInr(t.gst)})',
    'Estimate no. ${d.no} · valid till ${d.validTillText}',
    '',
    'Reply YES to approve and we will start the work. For any questions, '
        'call us on $garagePhone.',
    '',
    '– $garage',
  ].join('\n');
}

/// Estimates as last previewed or sent, by number, for their PDFs.
class EstimatesStore extends Notifier<Map<String, EstimateDoc>> {
  @override
  Map<String, EstimateDoc> build() => const {};

  void put(EstimateDoc d) => state = {...state, d.no: d};
}

final estimatesStore =
    NotifierProvider<EstimatesStore, Map<String, EstimateDoc>>(
      EstimatesStore.new,
    );
