import 'inventory_data.dart';

/// Import on Master Inventory, as the web's: products from a CSV laid out
/// like the Export (plus pack and dispense units). A row whose code is on
/// file updates that product's details; a new code adds a product with its
/// Stock as opening stock. Stock of products on file only moves through
/// GRNs, returns and bills.
const importColumns = [
  'Code',
  'Product Name',
  'Category',
  'Brand',
  'HSN',
  'Stock',
  'Purchase Price',
  'Selling Price',
  'GST',
  'MRP',
  'Pack Unit',
  'Dispense Unit',
  'Units Per Pack',
];

/// The template: the columns and one example row.
const importTemplate = [
  importColumns,
  [
    'BRK-PAD-R08',
    'Rear Brake Pads (Set)',
    'Brakes',
    'Brembo',
    '87083000',
    6,
    1450,
    1900,
    '28%',
    2100,
    'Set',
    'Set',
    1,
  ],
];

/// RFC 4180 CSV: quoted fields, doubled quotes, commas and line breaks
/// inside quotes. Blank rows are dropped.
List<List<String>> parseCsv(String text) {
  final rows = <List<String>>[];
  var row = <String>[];
  final cell = StringBuffer();
  var quoted = false;
  final src = text.startsWith('﻿') ? text.substring(1) : text;
  void endCell() {
    row.add(cell.toString());
    cell.clear();
  }

  for (var i = 0; i < src.length; i++) {
    final ch = src[i];
    if (quoted) {
      if (ch == '"' && i + 1 < src.length && src[i + 1] == '"') {
        cell.write('"');
        i++;
      } else if (ch == '"') {
        quoted = false;
      } else {
        cell.write(ch);
      }
    } else if (ch == '"') {
      quoted = true;
    } else if (ch == ',') {
      endCell();
    } else if (ch == '\n' || ch == '\r') {
      if (ch == '\r' && i + 1 < src.length && src[i + 1] == '\n') i++;
      endCell();
      rows.add(row);
      row = [];
    } else {
      cell.write(ch);
    }
  }
  if (cell.isNotEmpty || row.isNotEmpty) {
    endCell();
    rows.add(row);
  }
  return [
    for (final r in rows)
      if (r.any((c) => c.trim().isNotEmpty)) r,
  ];
}

enum ImportAction {
  add('New'),
  update('Update'),
  error('Error');

  const ImportAction(this.label);
  final String label;
}

class ImportRow {
  const ImportRow({
    required this.line,
    required this.code,
    required this.name,
    required this.action,
    required this.errors,
    required this.stock,
    this.product,
  });

  /// Line in the file (the header is line 1).
  final int line;
  final String code;
  final String name;
  final ImportAction action;
  final List<String> errors;

  /// Opening stock of a new product.
  final double stock;

  /// What the row saves, when it has no errors (the existing id for an update).
  final Product? product;
}

String _title(String s) => s
    .trim()
    .replaceAll(RegExp(r'\s+'), ' ')
    .replaceAllMapped(RegExp(r'\b\w'), (m) => m[0]!.toUpperCase());

double? _num(String s) {
  final t = s.replaceAll(RegExp(r'[₹,\s%]'), '');
  return t.isEmpty ? null : double.tryParse(t);
}

/// Reads the file into rows to review: what each does, or why it can't.
({List<ImportRow> rows, String? error}) planImport(
  String text,
  InventoryState inv,
  List<double> gstRates,
) {
  final all = parseCsv(text);
  if (all.isEmpty) return (rows: const [], error: 'The file is empty.');
  final head = all.first;
  int at(String name) =>
      head.indexWhere((h) => h.trim().toLowerCase() == name.toLowerCase());
  final missing = [
    'Code',
    'Product Name',
    'Selling Price',
    'MRP',
  ].where((c) => at(c) < 0).toList();
  if (missing.isNotEmpty) {
    return (
      rows: const [],
      error:
          'Missing column${missing.length > 1 ? 's' : ''}: '
          '${missing.join(', ')}. Use the template.',
    );
  }
  final seen = <String>{};
  var nextId = inv.products
      .map((p) => int.tryParse(p.id.replaceAll(RegExp(r'\D'), '')) ?? 0)
      .fold(0, (a, b) => a > b ? a : b);
  String fmt(double g) => g == g.roundToDouble() ? '${g.round()}' : '$g';
  final rows = <ImportRow>[];
  for (final (i, r) in all.skip(1).indexed) {
    String get(String c) {
      final n = at(c);
      return n < 0 || n >= r.length ? '' : r[n].trim();
    }

    final code = get('Code').toUpperCase();
    final name = _title(get('Product Name'));
    final errors = <String>[];
    if (code.isEmpty) {
      errors.add('Code is required');
    } else if (!seen.add(code)) {
      errors.add('Code appears twice in the file');
    }
    if (name.isEmpty) errors.add('Product Name is required');
    final existing = inv.products
        .where((p) => p.code.toUpperCase() == code)
        .firstOrNull;
    final selling = _num(get('Selling Price'));
    final mrp = _num(get('MRP'));
    final purchase = get('Purchase Price').isEmpty
        ? existing?.purchase ?? 0
        : _num(get('Purchase Price'));
    final gst = get('GST').isEmpty ? existing?.gst ?? 18 : _num(get('GST'));
    final stock = get('Stock').isEmpty ? 0.0 : _num(get('Stock'));
    final upp = get('Units Per Pack').isEmpty
        ? existing?.unitsPerPack ?? 1
        : _num(get('Units Per Pack'));
    if (selling == null || selling < 0) {
      errors.add('Selling Price must be a number');
    }
    if (mrp == null || mrp <= 0) errors.add('MRP must be more than 0');
    if (selling != null && mrp != null && selling > mrp) {
      errors.add('Selling Price is above MRP');
    }
    if (purchase == null || purchase < 0) {
      errors.add('Purchase Price must be a number');
    }
    if (gst == null || !gstRates.contains(gst)) {
      errors.add('GST must be one of ${gstRates.map(fmt).join(', ')}%');
    }
    if (stock == null || stock < 0) errors.add('Stock must be 0 or more');
    if (upp == null || upp < 1) errors.add('Units Per Pack must be 1 or more');
    final categories = get(
      'Category',
    ).split(RegExp('[,;|]')).map(_title).where((c) => c.isNotEmpty).toList();
    final dispense =
        _title(get('Dispense Unit')).ifEmpty(existing?.dispenseUom) ?? 'Piece';
    Product? product;
    if (errors.isEmpty) {
      product = Product(
        id: existing?.id ?? 'P-${'${++nextId}'.padLeft(2, '0')}',
        code: code,
        name: name,
        brand: _title(get('Brand')).ifEmpty(existing?.brand) ?? '',
        categories: categories.isEmpty
            ? existing?.categories ?? const []
            : categories,
        hsn: get('HSN').ifEmpty(existing?.hsn) ?? '',
        tags: existing?.tags ?? const [],
        packUom:
            _title(get('Pack Unit')).ifEmpty(existing?.packUom) ?? dispense,
        dispenseUom: dispense,
        unitsPerPack: upp!,
        purchase: purchase!,
        selling: selling!,
        mrp: mrp!,
        gst: gst!,
        saleEnabled: existing?.saleEnabled ?? true,
        ledger: gst > 0 ? 'gst' : 'exempt',
        critical: existing?.critical ?? 0,
        purchaseUoms: existing?.purchaseUoms ?? const [],
        archived: existing?.archived ?? false,
        createdOn: existing?.createdOn ?? DateTime.parse(inv.today),
      );
    }
    rows.add(
      ImportRow(
        line: i + 2,
        code: code,
        name: name,
        action: errors.isNotEmpty
            ? ImportAction.error
            : existing != null
            ? ImportAction.update
            : ImportAction.add,
        errors: errors,
        stock: stock ?? 0,
        product: product,
      ),
    );
  }
  return (rows: rows, error: null);
}

extension on String {
  /// This, or [other] when this is empty.
  String? ifEmpty(String? other) => isEmpty ? other : this;
}

/// Adds and updates the rows without errors through [store]; how many of each.
({int added, int updated}) applyImport(
  InventoryStore store,
  List<ImportRow> rows,
) {
  var added = 0;
  var updated = 0;
  for (final r in rows) {
    final p = r.product;
    if (p == null) continue;
    p.categories.forEach(store.addCategory);
    store.addBrand(p.brand);
    if (r.action == ImportAction.update) {
      store.update(p);
      updated++;
    } else {
      final day =
          '${p.createdOn.year}-${'${p.createdOn.month}'.padLeft(2, '0')}'
          '-${'${p.createdOn.day}'.padLeft(2, '0')}';
      store.add(
        p,
        openingQty: r.stock,
        openingRate: p.purchase,
        openingDate: day,
      );
      added++;
    }
  }
  return (added: added, updated: updated);
}
