import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_dropdown.dart';
import '../../core/widgets/app_input.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/pinned_bar.dart';
import '../../features/clients/clients_widgets.dart';
import '../data/garage_data.dart';
import 'inventory_data.dart';

/// Add New Product, or Edit Product for [editing] (the dashboard's
/// `ProductSheet`): Product Information, Dispense Setup, Pricing, Sales
/// Setup, Billing Account, Critical Stock and, when new, Opening Stock.
/// Selling rate and MRP are entered per Pack UoM and kept per Dispense UoM.
/// Resolves to the saved product.
Future<Product?> openProductForm(BuildContext context, {Product? editing}) =>
    Navigator.of(context).push<Product>(
      MaterialPageRoute(builder: (_) => ProductFormScreen(editing: editing)),
    );

List<String> _strs(Object? v) => [
  for (final e in (v is List ? v : const [])) '$e',
];
double _r2(num n) => (n * 100).roundToDouble() / 100;
String _num(double n) => n == n.roundToDouble() ? '${n.round()}' : '$n';
String _fmt2(double n) => n.toStringAsFixed(2);
String _qty(double n) {
  final s = n.toStringAsFixed(6).replaceFirst(RegExp(r'\.?0+$'), '');
  return s.isEmpty ? '0' : s;
}

/// One additional purchase UoM row while it is being edited.
class _UomRow {
  _UomRow({this.uom = '', this.contains = '1', this.to = ''});
  String uom;
  String contains;
  String to;
  final key = UniqueKey();
}

class ProductFormScreen extends ConsumerStatefulWidget {
  const ProductFormScreen({super.key, this.editing});

  final Product? editing;

  @override
  ConsumerState<ProductFormScreen> createState() => _ProductFormState();
}

class _ProductFormState extends ConsumerState<ProductFormScreen> {
  final _code = TextEditingController();
  final _tag = TextEditingController();
  final _openingRate = TextEditingController();

  String _name = '';
  String _brand = '';
  String _hsn = '';
  List<String> _categories = [];
  List<String> _tags = [];
  String _packUom = '';
  String _unitsPerPack = '1';
  String _dispenseUom = '';
  final _uoms = <_UomRow>[];
  String _purchase = '';
  String _mrp = '';
  String _selling = '';
  String _gst = '';
  bool _saleEnabled = true;
  String _ledger = '';
  String _critical = '';
  String _openingQty = '';
  bool _rateTouched = false;
  String? _openingExpiry;
  late String _openingDate;
  bool _submitted = false;

  @override
  void initState() {
    super.initState();
    _openingDate = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final p = widget.editing;
    if (p != null) {
      _code.text = p.code;
      _name = p.name;
      _brand = p.brand == '—' ? '' : p.brand;
      _hsn = p.hsn;
      _categories = [...p.categories];
      _tags = [...p.tags];
      _packUom = p.packUom;
      _unitsPerPack = _num(p.unitsPerPack);
      _dispenseUom = p.dispenseUom;
      _uoms.addAll([
        for (final u in p.purchaseUoms)
          _UomRow(uom: u.uom, contains: _num(u.contains), to: u.to),
      ]);
      _purchase = _num(p.purchase);
      _mrp = _num(_r2(p.mrp * p.unitsPerPack));
      _selling = _num(_r2(p.selling * p.unitsPerPack));
      _gst = _num(p.gst);
      _saleEnabled = p.saleEnabled;
      _ledger = p.ledger;
      _critical = _num(p.critical);
    }
  }

  @override
  void dispose() {
    _code.dispose();
    _tag.dispose();
    _openingRate.dispose();
    super.dispose();
  }

  double get _units {
    final u = double.tryParse(_unitsPerPack) ?? 0;
    return u > 0 ? u : 1;
  }

  double _n(String s) => double.tryParse(s) ?? 0;
  String get _packLabel => _packUom.isEmpty ? 'Pack UoM' : _packUom;
  String get _dispenseLabel =>
      _dispenseUom.isEmpty ? 'Dispense UoM' : _dispenseUom;

  bool get _priceAboveMrp =>
      _saleEnabled &&
      _selling.isNotEmpty &&
      _mrp.isNotEmpty &&
      _n(_selling) > _n(_mrp);

  /// Every problem, in form order (the web's `errors`).
  Map<String, String> _errors(InventoryState inv) {
    final code = _code.text.trim();
    final taken =
        code.isNotEmpty &&
        inv.products.any(
          (p) =>
              p.code.toLowerCase() == code.toLowerCase() &&
              p.id != widget.editing?.id,
        );
    final openingQty = _n(_openingQty);
    final openingDispense = openingQty * _units;
    return {
      if (code.isEmpty)
        'code': 'Product Code is required'
      else if (taken)
        'code': 'This Product Code is already used',
      if (_name.trim().isEmpty) 'name': 'Product Name is required',
      if (_categories.isEmpty)
        'categories': 'At least one category is required',
      if (_packUom.isEmpty) 'packUom': 'Pack UoM is required',
      if (!(_n(_unitsPerPack) > 0))
        'unitsPerPack': 'Units per pack must be greater than 0',
      if (_dispenseUom.isEmpty) 'dispenseUom': 'Dispense UoM is required',
      if (!(_n(_purchase) > 0))
        'purchase': _purchase.isEmpty
            ? 'Purchase Rate is required'
            : 'Purchase Rate must be greater than 0',
      if (_saleEnabled && !(_n(_selling) > 0))
        'selling': 'Selling Rate is required',
      if (_saleEnabled && _gst.isEmpty) 'gst': 'GST Rate is required',
      if (_critical.isEmpty) 'critical': 'Critical Stock is required',
      if (widget.editing == null && openingQty > 0) ...{
        if (double.parse(openingDispense.toStringAsFixed(6)) % 1 != 0)
          'openingQty':
              'Opening Quantity must convert to a whole Dispense UoM quantity',
        if (_openingRate.text.isEmpty)
          'openingRate':
              'Opening Rate is required when entering Opening Quantity'
        else if (_n(_openingRate.text) <= 0)
          'openingRate': 'Opening Rate must be greater than 0',
      },
    };
  }

  /// How many Pack UoMs one additional purchase UoM holds, following its
  /// chain.
  double? _factorToPack(String uom, [Set<String>? seen]) {
    final row = _uoms.where((r) => r.uom == uom).firstOrNull;
    final c = row == null ? 0 : _n(row.contains);
    seen ??= {};
    if (row == null || c <= 0 || seen.contains(uom)) return null;
    if (row.to == _packUom) return c.toDouble();
    seen.add(uom);
    final next = _factorToPack(row.to, seen);
    return next == null ? null : c * next;
  }

  @override
  Widget build(BuildContext context) {
    final inv = ref.watch(inventoryStore);
    final raw = (ref.watch(garageDataProvider).raw['inventory'] as Map?) ?? {};
    final packUoms = _strs(raw['PACK_UOMS']);
    final dispenseUoms = _strs(raw['DISPENSE_UOMS']);
    final gstRates = [
      for (final g in (raw['GST_RATES'] as List? ?? const [0, 5, 12, 18, 28]))
        (g as num).toDouble(),
    ];
    final ledgers = ref.watch(ledgerNamesProvider);
    final editing = widget.editing;
    final errors = _errors(inv);
    String? err(String k) =>
        _submitted ||
            (k == 'code' && errors[k] == 'This Product Code is already used')
        ? errors[k]
        : null;
    final missing = errors.length;
    final price = _n(_selling);
    final mrp = _n(_mrp);
    final critical = _n(_critical);
    final openingQty = _n(_openingQty);
    final openingRate = _n(_openingRate.text);

    Widget hint(String text, {Color? color, FontWeight? weight}) => Padding(
      padding: const EdgeInsets.only(top: 6, left: 2),
      child: Text(
        text,
        style: AppText.xs.copyWith(
          color: color ?? Tone.faint,
          fontWeight: weight,
        ),
      ),
    );
    Widget perUnit(double perPack) => Padding(
      padding: const EdgeInsets.only(top: 6, left: 2),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(text: '₹${_fmt2(perPack)} / $_packLabel = '),
            TextSpan(
              text: '₹${_fmt2(perPack / _units)} / $_dispenseLabel',
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                color: Tone.accent,
              ),
            ),
          ],
        ),
        style: AppText.xs.copyWith(color: Tone.faint),
      ),
    );
    const gap = SizedBox(height: 14);

    return PinnedBarLayout(
      background: Tone.canvas,
      body: Column(
        children: [
          PageHeader(
            showBack: true,
            title: editing == null ? 'Add New Product' : 'Edit Product',
            subtitle: editing == null
                ? 'Add a unique product to your inventory master'
                : 'Update product details',
          ),
          Expanded(
            child: ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: EdgeInsets.fromLTRB(
                16,
                16,
                16,
                pinnedBarInset(context, 96),
              ),
              children: [
                // ── Product Information ──
                FormCard(
                  title: 'Product Information',
                  icon: LucideIcons.package,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: AppInput(
                            label: 'Product Code',
                            required: true,
                            hint: 'e.g. SKU-1234',
                            controller: _code,
                            error: err('code'),
                            onChanged: (_) => setState(() {}),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Padding(
                          padding: const EdgeInsets.only(top: 24),
                          child: IconButton.outlined(
                            tooltip: 'Generate product code',
                            onPressed: () => setState(
                              () => _code.text =
                                  'SKU-${DateTime.now().millisecondsSinceEpoch ~/ 1000}',
                            ),
                            style: IconButton.styleFrom(
                              minimumSize: const Size(46, 46),
                              side: const BorderSide(color: AppColors.gray300),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            icon: const Icon(
                              LucideIcons.refreshCw,
                              size: 18,
                              color: Tone.muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                    gap,
                    AppInput(
                      label: 'Product Name',
                      required: true,
                      hint: 'e.g. Engine oil 5W-30',
                      initialValue: _name,
                      error: err('name'),
                      onChanged: (v) => setState(() => _name = v),
                    ),
                    gap,
                    _LabelWithAdd(
                      label: 'Brand Name',
                      onAdd: () async {
                        final b = await _addOne(
                          context,
                          title: 'Add Brand',
                          label: 'Brand Name',
                          hint: 'e.g. Mobil',
                          exists: inv.brands,
                        );
                        if (b == null) return;
                        ref.read(inventoryStore.notifier).addBrand(b);
                        setState(() => _brand = b);
                      },
                    ),
                    AppDropdown<String>(
                      label: 'Brand Name',
                      hideLabel: true,
                      icon: LucideIcons.tag,
                      hint: 'Select brand',
                      value: _brand.isEmpty ? null : _brand,
                      options: [
                        const DropOption('', 'No brand'),
                        for (final b in inv.brands) DropOption(b, b),
                      ],
                      onChanged: (v) => setState(() => _brand = v),
                    ),
                    gap,
                    AppInput(
                      label: 'HSN Code',
                      hint: 'Enter HSN Code',
                      keyboardType: TextInputType.number,
                      initialValue: _hsn,
                      onChanged: (v) => _hsn = v.trim(),
                    ),
                    gap,
                    _LabelWithAdd(
                      label: 'Category (one or more)',
                      required: true,
                      onAdd: () async {
                        final c = await _addOne(
                          context,
                          title: 'Add Category',
                          label: 'Category Name',
                          hint: 'e.g. Body Parts',
                          exists: inv.categories,
                        );
                        if (c == null) return;
                        ref.read(inventoryStore.notifier).addCategory(c);
                        setState(() => _categories = [..._categories, c]);
                      },
                    ),
                    _MultiField(
                      values: _categories,
                      hint: 'Select categories',
                      error: err('categories') != null,
                      onTap: () async {
                        final v = await _pickMany(
                          context,
                          title: 'Categories',
                          options: inv.categories,
                          selected: _categories,
                        );
                        if (v != null) setState(() => _categories = v);
                      },
                      onRemove: (c) => setState(
                        () => _categories = [..._categories]..remove(c),
                      ),
                    ),
                    if (err('categories') case final e?) _Error(e),
                    gap,
                    const AppFieldLabel('Tags'),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _tag,
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) => _addTag(),
                            style: AppText.sm.copyWith(
                              color: AppColors.textDark,
                            ),
                            decoration: InputDecoration(
                              hintText: 'Type a tag and press Enter',
                              hintStyle: AppText.sm.copyWith(
                                color: AppColors.gray500,
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 11,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        AppButton.negative(
                          label: 'Add',
                          size: AppButtonSize.small,
                          onPressed: _addTag,
                        ),
                      ],
                    ),
                    if (_tags.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final t in _tags)
                            _RemovableChip(
                              t,
                              onRemove: () =>
                                  setState(() => _tags = [..._tags]..remove(t)),
                            ),
                        ],
                      ),
                    ],
                    hint('Type a tag and press Enter to add it.'),
                  ],
                ),

                // ── Dispense Setup ──
                FormCard(
                  title: 'Dispense Setup',
                  icon: LucideIcons.arrowRightLeft,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF0F2FF),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFD9DDF8)),
                      ),
                      child: Text.rich(
                        TextSpan(
                          children: [
                            const TextSpan(
                              text: 'Configure how this product is ',
                            ),
                            _b('purchased'),
                            const TextSpan(text: ' vs '),
                            _b('dispensed'),
                            const TextSpan(text: ', exactly like GRN. Set '),
                            _b('Pack UoM'),
                            const TextSpan(
                              text: ' (what you buy: box, carton, can) and ',
                            ),
                            _b('Dispense UoM'),
                            const TextSpan(
                              text:
                                  ' (what you fit or sell: piece, litre, set). ',
                            ),
                            _b('Units per Pack'),
                            const TextSpan(
                              text:
                                  ' converts between them (e.g. 1 box = 10 '
                                  'pieces).',
                            ),
                          ],
                        ),
                        style: AppText.xs.copyWith(
                          fontSize: 12.5,
                          height: 1.5,
                          color: Tone.body,
                        ),
                      ),
                    ),
                    gap,
                    AppDropdown<String>(
                      label: 'Pack UoM',
                      required: true,
                      icon: LucideIcons.package,
                      value: _packUom.isEmpty ? null : _packUom,
                      options: [for (final u in packUoms) DropOption(u, u)],
                      onChanged: (v) {
                        if (_packUom.isNotEmpty &&
                            _packUom != v &&
                            _uoms.isNotEmpty) {
                          setState(() {
                            _packUom = v;
                            _uoms.clear();
                          });
                          toast(
                            context,
                            'Additional Purchase UoMs were cleared because '
                            'Pack UoM changed',
                          );
                        } else {
                          setState(() => _packUom = v);
                        }
                      },
                    ),
                    if (err('packUom') case final e?) _Error(e),
                    if (_packUom.isNotEmpty && _dispenseUom.isNotEmpty)
                      hint(
                        'Unit conversion: 1 $_packUom = '
                        '${_unitsPerPack.isEmpty ? '1' : _unitsPerPack} '
                        '$_dispenseUom',
                        color: Tone.muted,
                      ),
                    gap,
                    AppInput(
                      label: 'Units per Pack',
                      numeric: true,
                      initialValue: _unitsPerPack,
                      error: err('unitsPerPack'),
                      onChanged: (v) => setState(() => _unitsPerPack = v),
                    ),
                    gap,
                    AppDropdown<String>(
                      label: 'Dispense UoM',
                      required: true,
                      icon: LucideIcons.boxes,
                      enabled: _packUom.isNotEmpty,
                      hint: _packUom.isEmpty ? 'Pick Pack UoM first' : 'Select',
                      value: _dispenseUom.isEmpty ? null : _dispenseUom,
                      options: [for (final u in dispenseUoms) DropOption(u, u)],
                      onChanged: (v) => setState(() => _dispenseUom = v),
                    ),
                    if (err('dispenseUom') case final e?) _Error(e),
                    gap,
                    _PurchaseUoms(
                      packUom: _packUom,
                      rows: _uoms,
                      packUoms: packUoms,
                      onChanged: () => setState(() {}),
                    ),
                  ],
                ),

                // ── Pricing ──
                FormCard(
                  title: 'Pricing',
                  icon: LucideIcons.indianRupee,
                  children: [
                    AppInput(
                      label: 'Purchase Rate (₹/$_packLabel)',
                      required: true,
                      numeric: true,
                      hint: 'Enter purchase rate',
                      initialValue: _purchase,
                      error: err('purchase'),
                      onChanged: (v) => setState(() {
                        _purchase = v;
                        if (!_rateTouched) _openingRate.text = v;
                      }),
                    ),
                    hint(
                      _packUom.isEmpty
                          ? 'Per Pack UoM; may vary by GRN batch.'
                          : 'Per $_packUom (Pack UoM); may vary by GRN batch.',
                    ),
                    if (_saleEnabled) ...[
                      gap,
                      AppInput(
                        label: 'MRP (₹/$_packLabel)',
                        numeric: true,
                        hint: 'Enter MRP',
                        initialValue: _mrp,
                        onChanged: (v) => setState(() => _mrp = v),
                      ),
                      perUnit(mrp),
                      gap,
                      AppInput(
                        label: 'Selling Rate (₹/$_packLabel)',
                        required: true,
                        numeric: true,
                        hint: 'Enter selling rate',
                        initialValue: _selling,
                        error: err('selling'),
                        onChanged: (v) => setState(() => _selling = v),
                      ),
                      perUnit(price),
                      if (_priceAboveMrp)
                        hint(
                          'Selling Rate is above MRP. Confirmation will be '
                          'required before saving.',
                          color: const Color(0xFFB54708),
                          weight: FontWeight.w600,
                        ),
                      gap,
                      AppDropdown<String>(
                        label: 'GST Rate',
                        required: true,
                        icon: LucideIcons.percent,
                        value: _gst.isEmpty ? null : _gst,
                        options: [
                          for (final g in gstRates)
                            DropOption(
                              _num(g),
                              g == 0
                                  ? 'GST Exempt (0%)'
                                  : 'GST ${_num(g)}% (${_num(g)}%)',
                            ),
                        ],
                        onChanged: (v) => setState(() => _gst = v),
                      ),
                      if (err('gst') case final e?) _Error(e),
                    ],
                  ],
                ),

                // ── Sales Setup ──
                FormCard(
                  title: 'Sales Setup',
                  icon: LucideIcons.shoppingCart,
                  children: [
                    Container(
                      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8F9FB),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Tone.hairline),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Available for Sale',
                                  style: AppText.sm.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: Tone.ink,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  "When OFF, this product is hidden from "
                                  "Checkout search and can't be billed.",
                                  style: AppText.xs.copyWith(color: Tone.muted),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            _saleEnabled ? 'ON' : 'OFF',
                            style: AppText.xs.copyWith(
                              fontWeight: FontWeight.w800,
                              color: _saleEnabled ? Tone.accent : Tone.faint,
                            ),
                          ),
                          Switch(
                            value: _saleEnabled,
                            activeTrackColor: AppColors.primary,
                            onChanged: (v) => setState(() => _saleEnabled = v),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                // ── Billing Account ──
                FormCard(
                  title: 'Billing Account',
                  icon: LucideIcons.landmark,
                  children: [
                    AppDropdown<String>(
                      label: 'Default Billable Account',
                      icon: LucideIcons.landmark,
                      hint: 'Select billing account',
                      value: _ledger.isEmpty ? null : _ledger,
                      options: [
                        for (final MapEntry(:key, :value) in ledgers.entries)
                          DropOption(key, value),
                      ],
                      onChanged: (v) => setState(() => _ledger = v),
                    ),
                  ],
                ),

                // ── Critical Stock ──
                FormCard(
                  title: 'Critical Stock',
                  icon: LucideIcons.triangleAlert,
                  children: [
                    AppInput(
                      label: 'Critical Stock',
                      required: true,
                      keyboardType: TextInputType.number,
                      hint: 'Enter quantity in $_dispenseLabel',
                      initialValue: _critical,
                      error: err('critical'),
                      onChanged: (v) => setState(
                        () => _critical = v.replaceAll(RegExp(r'\D'), ''),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 1),
                          child: Icon(
                            LucideIcons.info,
                            size: 14,
                            color: Tone.muted,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text.rich(
                                TextSpan(
                                  children: [
                                    const TextSpan(
                                      text:
                                          'Enter the minimum stock threshold in ',
                                    ),
                                    _b(_dispenseLabel),
                                    TextSpan(
                                      text:
                                          '${_dispenseUom.isEmpty ? '' : ' (Dispense UoM)'}. A low-stock alert '
                                          'appears when available stock '
                                          'reaches this quantity.',
                                    ),
                                  ],
                                ),
                                style: AppText.xs.copyWith(
                                  fontSize: 12.5,
                                  color: Tone.body,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                critical > 0 && _packUom.isNotEmpty
                                    ? [
                                        'Equivalent: ${_qty(critical)} '
                                            '$_dispenseLabel',
                                        '${_qty(critical / _units)} '
                                            '$_packLabel (Pack UoM)',
                                        for (final u in _uoms)
                                          if (_factorToPack(u.uom)
                                              case final f?)
                                            '${_qty(critical / _units / f)} '
                                                '${u.uom} (Additional '
                                                'Purchase UoM)',
                                      ].join(' = ')
                                    : 'Pack UoM and additional Purchase UoM '
                                          'equivalents will be calculated '
                                          'here.',
                                style: AppText.xs.copyWith(color: Tone.muted),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),

                // ── Opening Stock ──
                if (editing == null)
                  FormCard(
                    title: 'Opening Stock (optional)',
                    icon: LucideIcons.boxes,
                    children: [
                      Text.rich(
                        TextSpan(
                          children: [
                            const TextSpan(text: 'Enter existing stock in '),
                            _b(_packLabel),
                            const TextSpan(
                              text:
                                  '. Additional Purchase UoMs are not used '
                                  'here. The system converts it to Dispense '
                                  'UoM for the opening batch.',
                            ),
                          ],
                        ),
                        style: AppText.xs.copyWith(
                          fontSize: 12.5,
                          color: Tone.body,
                        ),
                      ),
                      if (_packUom.isNotEmpty && _dispenseUom.isNotEmpty)
                        hint(
                          '${_qty(openingQty)} $_packLabel × ${_qty(_units)} '
                          '= ${_qty(openingQty * _units)} $_dispenseLabel',
                          color: Tone.accent,
                          weight: FontWeight.w600,
                        ),
                      gap,
                      AppInput(
                        label: 'Opening Quantity ($_packLabel)',
                        numeric: true,
                        hint: 'Enter opening quantity',
                        initialValue: _openingQty,
                        error: err('openingQty'),
                        onChanged: (v) => setState(() => _openingQty = v),
                      ),
                      gap,
                      AppInput(
                        label: 'Opening Rate (₹/$_packLabel)',
                        numeric: true,
                        hint: 'Enter opening rate',
                        controller: _openingRate,
                        error: err('openingRate'),
                        onChanged: (_) => setState(() => _rateTouched = true),
                      ),
                      perUnit(openingRate),
                      gap,
                      AppInput(
                        key: ValueKey('amount-${openingQty * openingRate}'),
                        label: 'Opening Amount',
                        enabled: false,
                        initialValue: openingQty * openingRate > 0
                            ? _fmt2(openingQty * openingRate)
                            : 'auto-calc',
                      ),
                      gap,
                      Row(
                        children: [
                          Expanded(
                            child: _DateField(
                              label: 'Opening Expiry',
                              value: _openingExpiry,
                              future: true,
                              onPicked: (d) =>
                                  setState(() => _openingExpiry = d),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: _DateField(
                              label: 'Entry Date',
                              value: _openingDate,
                              onPicked: (d) => setState(
                                () => _openingDate = d ?? _openingDate,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
      bar: PinnedActionBar(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              missing == 0
                  ? 'Ready to save'
                  : 'Fill $missing required field${missing == 1 ? '' : 's'} '
                        'to save',
              style: AppText.xs.copyWith(
                color: missing == 0 ? Tone.positive : Tone.muted,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: AppButton.negative(
                    label: 'Cancel',
                    expand: true,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: AppButton.positive(
                    label: 'Save Product',
                    icon: LucideIcons.check,
                    expand: true,
                    onPressed: () => _submit(errors),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _addTag() {
    final t = _tag.text.trim();
    if (t.isEmpty) return;
    setState(() {
      if (!_tags.contains(t)) _tags = [..._tags, t];
      _tag.clear();
    });
  }

  Future<void> _submit(Map<String, String> errors) async {
    setState(() => _submitted = true);
    if (errors.isNotEmpty) {
      toast(context, errors.values.first);
      return;
    }
    if (_priceAboveMrp) {
      final ok = await showConfirmSheet(
        context,
        title: 'Selling Rate exceeds MRP',
        message:
            'The Selling Rate is higher than the entered MRP. Parts can\'t '
            'be sold above their labelled MRP. Labour or fitting charges '
            'should preferably be billed as a separate service.\n\n'
            '${_name.trim().isEmpty ? 'New product' : _name.trim()}: MRP '
            '₹${_fmt2(_n(_mrp))} · Selling ₹${_fmt2(_n(_selling))} '
            '/ $_packLabel',
        yes: 'Continue Anyway',
        no: 'Review',
      );
      if (!ok || !mounted) return;
    }
    _save();
  }

  void _save() {
    final store = ref.read(inventoryStore.notifier);
    final old = widget.editing;
    final units = _units;
    final price = _n(_selling);
    final p = Product(
      id: old?.id ?? store.nextId(),
      code: _code.text.trim(),
      name: _name.trim(),
      brand: _brand.isEmpty ? '—' : _brand,
      categories: _categories,
      hsn: _hsn.trim(),
      tags: _tags,
      packUom: _packUom,
      dispenseUom: _dispenseUom,
      unitsPerPack: units,
      purchaseUoms: [
        for (final r in _uoms)
          if (r.uom.isNotEmpty && r.to.isNotEmpty && _n(r.contains) > 0)
            PurchaseUom(uom: r.uom, contains: _n(r.contains), to: r.to),
      ],
      purchase: _n(_purchase),
      selling: _saleEnabled ? _r2(price / units) : (old?.selling ?? 0),
      mrp: _saleEnabled && _mrp.isNotEmpty
          ? _r2(_n(_mrp) / units)
          : (old?.mrp ?? _r2(price / units)),
      gst: _gst.isEmpty ? (old?.gst ?? 0) : _n(_gst),
      saleEnabled: _saleEnabled,
      ledger: _ledger.isEmpty ? 'gst' : _ledger,
      critical: (int.tryParse(_critical) ?? 0).toDouble(),
      archived: old?.archived ?? false,
      createdOn: old?.createdOn ?? DateTime.now(),
    );
    if (old != null) {
      store.update(p);
      toast(context, 'Product updated successfully');
    } else {
      final qty = _n(_openingQty);
      store.add(
        p,
        openingQty: qty > 0 ? (qty * units).roundToDouble() : 0,
        openingRate: _n(_openingRate.text) > 0
            ? _n(_openingRate.text)
            : p.purchase,
        openingExpiry: _openingExpiry,
        openingDate: _openingDate,
      );
      toast(context, 'Product created successfully');
    }
    Navigator.of(context).pop(p);
  }
}

TextSpan _b(String t) => TextSpan(
  text: t,
  style: const TextStyle(fontWeight: FontWeight.w600, color: Tone.ink),
);

class _Error extends StatelessWidget {
  const _Error(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 6, left: 4),
    child: Text(text, style: AppText.xs.copyWith(color: AppColors.red500)),
  );
}

/// A field label with "+ Add New" on the right.
class _LabelWithAdd extends StatelessWidget {
  const _LabelWithAdd({
    required this.label,
    required this.onAdd,
    this.required = false,
  });

  final String label;
  final bool required;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(child: AppFieldLabel(label, required: required)),
      GestureDetector(
        onTap: onAdd,
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.only(left: 8, bottom: 6),
          child: Text(
            '+ Add New',
            style: AppText.xs.copyWith(
              fontWeight: FontWeight.w700,
              color: Tone.accent,
            ),
          ),
        ),
      ),
    ],
  );
}

class _RemovableChip extends StatelessWidget {
  const _RemovableChip(this.text, {required this.onRemove});

  final String text;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(10, 4, 4, 4),
    decoration: BoxDecoration(
      color: Tone.selectedWash,
      borderRadius: BorderRadius.circular(99),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          text,
          style: AppText.xs.copyWith(
            fontWeight: FontWeight.w600,
            color: Tone.accent,
          ),
        ),
        const SizedBox(width: 2),
        InkWell(
          onTap: onRemove,
          customBorder: const CircleBorder(),
          child: Padding(
            padding: const EdgeInsets.all(3),
            child: Icon(
              LucideIcons.x,
              size: 13,
              color: Tone.accent.withValues(alpha: 0.8),
              semanticLabel: 'Remove $text',
            ),
          ),
        ),
      ],
    ),
  );
}

/// The chosen values as chips in a field box; tap to pick more.
class _MultiField extends StatelessWidget {
  const _MultiField({
    required this.values,
    required this.hint,
    required this.onTap,
    required this.onRemove,
    this.error = false,
  });

  final List<String> values;
  final String hint;
  final VoidCallback onTap;
  final ValueChanged<String> onRemove;
  final bool error;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: BorderSide(color: error ? AppColors.red500 : AppColors.gray300),
    ),
    child: InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 46),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 10, 8),
          child: Row(
            children: [
              const Icon(LucideIcons.layoutGrid, size: 16, color: Tone.muted),
              const SizedBox(width: 10),
              Expanded(
                child: values.isEmpty
                    ? Text(
                        hint,
                        style: AppText.sm.copyWith(color: AppColors.gray500),
                      )
                    : Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final v in values)
                            _RemovableChip(v, onRemove: () => onRemove(v)),
                        ],
                      ),
              ),
              const Icon(LucideIcons.chevronDown, size: 16, color: Tone.muted),
            ],
          ),
        ),
      ),
    ),
  );
}

/// A bottom sheet of checkboxes; resolves to the new selection.
Future<List<String>?> _pickMany(
  BuildContext context, {
  required String title,
  required List<String> options,
  required List<String> selected,
}) {
  final picked = [...selected];
  return showFormSheet<List<String>>(
    context,
    title: title,
    icon: LucideIcons.layoutGrid,
    subtitle: 'Pick one or more',
    tall: false,
    primary: 'Done',
    onSubmit: () => Navigator.of(context).pop(picked),
    body: (sheet) => StatefulBuilder(
      builder: (_, set) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final o in options)
            CheckRow(
              label: o,
              value: picked.contains(o),
              onChanged: (v) => set(() => v ? picked.add(o) : picked.remove(o)),
            ),
        ],
      ),
    ),
  );
}

/// Add Brand / Add Category: one name, refused when it already exists.
Future<String?> _addOne(
  BuildContext context, {
  required String title,
  required String label,
  required String hint,
  required List<String> exists,
}) {
  var name = '';
  return showFormSheet<String>(
    context,
    title: title,
    icon: LucideIcons.plus,
    tall: false,
    footer: (sheet) => StatefulBuilder(
      builder: (_, set) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
        child: Row(
          children: [
            Expanded(
              child: AppButton.negative(
                label: 'Cancel',
                expand: true,
                onPressed: () => Navigator.of(sheet).pop(),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: AppButton.positive(
                label: 'Add',
                icon: LucideIcons.plus,
                expand: true,
                onPressed: () {
                  final n = name.trim();
                  if (n.isEmpty) return;
                  if (exists.any((e) => e.toLowerCase() == n.toLowerCase())) {
                    toast(sheet, '$n already exists');
                    return;
                  }
                  Navigator.of(sheet).pop(n);
                },
              ),
            ),
          ],
        ),
      ),
    ),
    body: (sheet) => StatefulBuilder(
      builder: (_, set) => AppInput(
        label: label,
        required: true,
        hint: hint,
        onChanged: (v) => name = v,
      ),
    ),
  );
}

/// A date button under a label; empty shows "Select date".
class _DateField extends StatelessWidget {
  const _DateField({
    required this.label,
    required this.value,
    required this.onPicked,
    this.future = false,
  });

  final String label;
  final String? value;
  final ValueChanged<String?> onPicked;

  /// Only today onwards (an expiry); else any past day.
  final bool future;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AppFieldLabel(label),
      OutlinedButton.icon(
        onPressed: () async {
          final today = DateTime.now();
          final cur = value == null ? null : DateTime.tryParse(value!);
          final d = await showDatePicker(
            context: context,
            initialDate: cur ?? today,
            firstDate: future ? today : DateTime(today.year - 5),
            lastDate: future ? DateTime(today.year + 10) : today,
          );
          if (d != null) onPicked(DateFormat('yyyy-MM-dd').format(d));
        },
        icon: const Icon(LucideIcons.calendarDays, size: 16),
        label: Align(
          alignment: Alignment.centerLeft,
          child: Text(
            value == null ? 'Select date' : fmtIsoDay(value),
            style: TextStyle(color: value == null ? AppColors.gray500 : null),
          ),
        ),
        style: OutlinedButton.styleFrom(
          alignment: Alignment.centerLeft,
          foregroundColor: AppColors.slate900,
          minimumSize: const Size.fromHeight(46),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          side: const BorderSide(color: AppColors.gray300),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    ],
  );
}

/// Additional Purchase UoMs: optional packaging used only on GRNs, each
/// converting down to the Pack UoM.
class _PurchaseUoms extends StatelessWidget {
  const _PurchaseUoms({
    required this.packUom,
    required this.rows,
    required this.packUoms,
    required this.onChanged,
  });

  final String packUom;
  final List<_UomRow> rows;
  final List<String> packUoms;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0xFFF8F9FB),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: Tone.hairline),
    ),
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
                    'Additional Purchase UoMs',
                    style: AppText.sm.copyWith(
                      fontWeight: FontWeight.w600,
                      color: Tone.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Optional packaging used only while entering a GRN. Each '
                    'conversion must reach the Pack UoM '
                    '(${packUom.isEmpty ? 'selected unit' : packUom}).',
                    style: AppText.xs.copyWith(color: Tone.muted, height: 1.4),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            AppButton.negative(
              label: 'Add UoM',
              icon: LucideIcons.plus,
              size: AppButtonSize.small,
              onPressed: packUom.isEmpty
                  ? null
                  : () {
                      rows.add(_UomRow(to: packUom));
                      onChanged();
                    },
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (rows.isEmpty)
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.gray300),
            ),
            child: Text(
              'No additional purchase packaging configured. GRN will '
              'continue using the Pack UoM directly.',
              style: AppText.xs.copyWith(color: Tone.muted),
            ),
          ),
        for (final (i, r) in rows.indexed) ...[
          if (i > 0) const SizedBox(height: 8),
          Container(
            key: r.key,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: Tone.hairline),
            ),
            child: Column(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: AppDropdown<String>(
                        label: 'Purchase UoM',
                        value: r.uom.isEmpty ? null : r.uom,
                        options: [
                          for (final u in packUoms)
                            if (u != packUom &&
                                !rows.any((o) => o != r && o.uom == u))
                              DropOption(u, u),
                        ],
                        onChanged: (v) {
                          r.uom = v;
                          onChanged();
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: 'Remove purchase UoM',
                      onPressed: () {
                        rows.remove(r);
                        onChanged();
                      },
                      icon: const Icon(
                        LucideIcons.trash2,
                        size: 18,
                        color: Tone.muted,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: AppInput(
                        label: 'Contains',
                        numeric: true,
                        initialValue: r.contains,
                        onChanged: (v) {
                          r.contains = v;
                          onChanged();
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: AppDropdown<String>(
                        label: 'Converts to',
                        value: r.to.isEmpty ? null : r.to,
                        options: [
                          for (final u in packUoms)
                            if (u != r.uom &&
                                (u == packUom || rows.any((o) => o.uom == u)))
                              DropOption(u, u),
                        ],
                        onChanged: (v) {
                          r.to = v;
                          onChanged();
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    ),
  );
}
