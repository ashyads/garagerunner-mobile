import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_input.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/pinned_bar.dart';
import '../../features/clients/clients_widgets.dart';
import '../../features/settings/settings_widgets.dart' show Segmented;
import '../data/garage_stores.dart';
import '../inventory/procurement_data.dart' show procurementProvider;
import '../invoices/garage_invoices.dart' show garageBillsProvider;
import '../invoices/garage_pdf.dart' show PrintPagePreview, printSamplePage;
import '../today/estimate_data.dart' show workshopCatalogProvider;
import 'business_data.dart' show garageFirmProvider;
import 'garage_settings_screen.dart' show saveBar;
import 'print_templates.dart';
import 'garage_subscription_screen.dart';

/// Settings > Print Templates (the dashboard's `/settings/print-templates`):
/// how each document prints. For the document picked from the chips: its
/// layout (Classic is free; the others come with Premium and can be
/// previewed before upgrading), colour (a swatch, any colour, or a hex
/// code), paper, what it shows, up to four fields of the garage's own, its
/// terms and footer. Preview shows the page on sample data as it is
/// edited. Edits to every document are kept until Save, which saves them
/// all.
class PrintTemplatesScreen extends ConsumerStatefulWidget {
  const PrintTemplatesScreen({super.key});

  @override
  ConsumerState<PrintTemplatesScreen> createState() => _PrintTemplatesState();
}

class _PrintTemplatesState extends ConsumerState<PrintTemplatesScreen> {
  DocKind _kind = DocKind.jobcard;
  late Map<DocKind, PrintTemplate> _drafts = {...ref.read(printTemplatesStore)};

  /// Bumped on Discard and Save so the fields show the drafts again.
  int _round = 0;

  PrintTemplate get _t => _drafts[_kind]!;
  void _set(PrintTemplate t) =>
      setState(() => _drafts = {..._drafts, _kind: t});

  bool _changed(DocKind k, Map<DocKind, PrintTemplate> saved) =>
      _drafts[k] != saved[k];
  bool get _premiumPicked =>
      !premiumPlan && _drafts.values.any((t) => t.layout.premium);

  Widget _page(DocKind kind) {
    return printSamplePage(
      kind,
      firm: ref.watch(garageFirmProvider),
      bills: ref.watch(garageBillsProvider),
      people: ref.watch(customersStore),
      proc: ref.watch(procurementProvider),
      jobCards: ref.watch(jobCardsStore),
      catalog: ref.watch(workshopCatalogProvider),
    );
  }

  Future<void> _commit(Map<DocKind, PrintTemplate> next) async {
    final err = await ref.read(printTemplatesStore.notifier).saveAll(next);
    if (!mounted) return;
    if (err != null) return toast(context, err);
    setState(() {
      _drafts = {...ref.read(printTemplatesStore)};
      _round++;
    });
    toast(context, 'Print templates saved');
  }

  void _save() {
    if (!_premiumPicked) {
      _commit(_drafts);
      return;
    }
    _unlock();
  }

  Future<void> _unlock() async {
    final classic = await showFormSheet<bool>(
      context,
      title: 'Unlock Premium',
      subtitle: "Premium layouts aren't on your plan",
      icon: LucideIcons.crown,
      tall: false,
      body: (_) => const _PremiumBody(),
      footer: (sheet) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const AppButton.positive(
            label: 'Upgrade (Coming Soon)',
            icon: LucideIcons.crown,
            expand: true,
            onPressed: null,
          ),
          const SizedBox(height: 10),
          AppButton.negative(
            label: 'Save with Classic',
            expand: true,
            onPressed: () => Navigator.of(sheet).pop(true),
          ),
          TextButton(
            onPressed: () => Navigator.of(sheet).pop(false),
            child: Text(
              'See Plans and Add-ons',
              style: AppText.sm.copyWith(
                color: Tone.accent,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
    if (classic == false && mounted) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => const GarageSubscriptionScreen(),
        ),
      );
      return;
    }
    if (classic != true) return;
    _commit({
      for (final MapEntry(:key, :value) in _drafts.entries)
        key: value.layout.premium
            ? value.copyWith(layout: PrintLayout.classic)
            : value,
    });
  }

  void _preview() => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) =>
          _FullPreview(kind: _kind, template: _t, page: _page(_kind)),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final saved = ref.watch(printTemplatesStore);
    final dirty = DocKind.values.any((k) => _changed(k, saved));
    final t = _t;
    final page = _page(_kind);
    return Scaffold(
      backgroundColor: Tone.canvas,
      body: PinnedBarLayout(
        background: Tone.canvas,
        body: Column(
          children: [
            PageHeader(
              showBack: true,
              title: 'Print Templates',
              subtitle: 'How your documents look when printed or shared',
              actions: [
                AppButton.negative(
                  label: 'Preview',
                  icon: LucideIcons.eye,
                  size: AppButtonSize.small,
                  onPressed: _preview,
                ),
              ],
            ),
            SizedBox(
              height: 58,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                itemCount: DocKind.values.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (_, i) {
                  final k = DocKind.values[i];
                  return Stack(
                    clipBehavior: Clip.none,
                    children: [
                      ChoiceChipX(
                        label: k.label,
                        icon: k.icon,
                        selected: k == _kind,
                        onTap: () => setState(() => _kind = k),
                      ),
                      if (_changed(k, saved))
                        Positioned(
                          right: 2,
                          top: 0,
                          child: Container(
                            width: 9,
                            height: 9,
                            decoration: BoxDecoration(
                              color: Tone.accent,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
            Expanded(
              child: ListView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: EdgeInsets.fromLTRB(
                  16,
                  12,
                  16,
                  pinnedBarInset(context, dirty ? 120 : 24),
                ),
                children: [
                  FormCard(
                    title: 'Layout',
                    icon: LucideIcons.layoutTemplate,
                    children: [
                      Text(
                        'Classic is free. The others come with Premium: try them here before you upgrade.',
                        style: AppText.xs.copyWith(color: Tone.muted),
                      ),
                      const SizedBox(height: 12),
                      _LayoutGrid(
                        kind: _kind,
                        template: t,
                        page: page,
                        onPick: (l) => _set(t.copyWith(layout: l)),
                      ),
                    ],
                  ),
                  FormCard(
                    title: 'Look',
                    icon: LucideIcons.palette,
                    children: [
                      Text(
                        'Free on every plan',
                        style: AppText.xs.copyWith(color: Tone.muted),
                      ),
                      const SizedBox(height: 12),
                      _ColourRow(
                        value: t.accent,
                        onChanged: (c) => _set(t.copyWith(accent: c)),
                      ),
                      const SizedBox(height: 14),
                      const AppFieldLabel('Paper'),
                      Segmented(
                        options: const ['A4 · Full Page', 'A5 · Half Page'],
                        index: t.a5 ? 1 : 0,
                        onChanged: (i) => _set(t.copyWith(a5: i == 1)),
                      ),
                    ],
                  ),
                  FormCard(
                    title: 'What to Show',
                    icon: LucideIcons.listChecks,
                    children: [
                      for (final o in optionsFor(_kind))
                        _SwitchRow(
                          title: o.label,
                          hint: o.hint,
                          value: t.shows(_kind, o),
                          onChanged: (v) => _set(t.toggled(o, v)),
                        ),
                    ],
                  ),
                  FormCard(
                    title: 'Your Own Fields',
                    icon: LucideIcons.textCursorInput,
                    children: [
                      Text(
                        "Printed with the document's details, up to $maxPrintFields",
                        style: AppText.xs.copyWith(color: Tone.muted),
                      ),
                      for (final (i, f) in t.fields.indexed) ...[
                        const SizedBox(height: 12),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Expanded(
                              child: AppInput(
                                key: ValueKey(
                                  '$_kind-$_round-$i-${t.fields.length}-label',
                                ),
                                label: 'Label',
                                hint: 'e.g. Service Advisor',
                                maxLength: 24,
                                initialValue: f.label,
                                onChanged: (v) => _set(
                                  t.copyWith(
                                    fields: [
                                      for (final (k, x) in t.fields.indexed)
                                        k == i ? (label: v, value: x.value) : x,
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: AppInput(
                                key: ValueKey(
                                  '$_kind-$_round-$i-${t.fields.length}-value',
                                ),
                                label: 'Text',
                                hint: 'e.g. Amit Verma',
                                maxLength: 40,
                                initialValue: f.value,
                                onChanged: (v) => _set(
                                  t.copyWith(
                                    fields: [
                                      for (final (k, x) in t.fields.indexed)
                                        k == i ? (label: x.label, value: v) : x,
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            IconButton(
                              tooltip:
                                  'Remove ${f.label.isEmpty ? 'field' : f.label}',
                              icon: const Icon(
                                LucideIcons.trash2,
                                size: 18,
                                color: Tone.negative,
                              ),
                              onPressed: () => setState(() {
                                _drafts = {
                                  ..._drafts,
                                  _kind: t.copyWith(
                                    fields: [...t.fields]..removeAt(i),
                                  ),
                                };
                                _round++;
                              }),
                            ),
                          ],
                        ),
                      ],
                      if (t.fields.length < maxPrintFields) ...[
                        const SizedBox(height: 12),
                        AppButton.negative(
                          label: 'Add Field',
                          icon: LucideIcons.plus,
                          expand: true,
                          onPressed: () => _set(
                            t.copyWith(
                              fields: [...t.fields, (label: '', value: '')],
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  FormCard(
                    title: 'Text',
                    icon: LucideIcons.type,
                    children: [
                      AppInput(
                        key: ValueKey('$_kind-$_round-terms'),
                        label: 'Terms & Conditions',
                        hint: 'Leave empty to print no terms',
                        maxLines: 4,
                        maxLength: 600,
                        initialValue: t.terms,
                        onChanged: (v) => _set(t.copyWith(terms: v)),
                      ),
                      const SizedBox(height: 14),
                      AppInput(
                        key: ValueKey('$_kind-$_round-footer'),
                        label: 'Footer Note',
                        hint: 'e.g. Thank you for choosing us.',
                        maxLength: 90,
                        initialValue: t.footer,
                        onChanged: (v) => _set(t.copyWith(footer: v)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        bar: dirty
            ? saveBar(
                onSave: _save,
                onDiscard: () => setState(() {
                  _drafts = {...saved};
                  _round++;
                }),
                hint: _premiumPicked ? 'A Premium layout is picked' : null,
              )
            : null,
      ),
    );
  }
}

/// The layouts as small pages, two across; Premium ones carry a crown.
class _LayoutGrid extends StatelessWidget {
  const _LayoutGrid({
    required this.kind,
    required this.template,
    required this.page,
    required this.onPick,
  });

  final DocKind kind;
  final PrintTemplate template;
  final Widget page;
  final ValueChanged<PrintLayout> onPick;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final w = (box.maxWidth - 10) / 2;
      return Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final l in PrintLayout.values)
            () {
              final on = template.layout == l;
              return GestureDetector(
                onTap: () => onPick(l),
                child: Container(
                  width: w,
                  padding: const EdgeInsets.all(7),
                  decoration: BoxDecoration(
                    color: on ? Tone.selectedWash : Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: on ? Tone.accent : Tone.hairline,
                      width: on ? 2 : 1,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(6),
                        child: Stack(
                          children: [
                            DecoratedBox(
                              position: DecorationPosition.foreground,
                              decoration: BoxDecoration(
                                border: Border.all(color: Tone.hairline),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: PrintPagePreview(
                                kind: kind,
                                template: template.copyWith(layout: l),
                                page: page,
                                width: w - (on ? 18 : 16),
                              ),
                            ),
                            if (on)
                              Positioned(
                                right: 6,
                                top: 6,
                                child: Container(
                                  width: 20,
                                  height: 20,
                                  decoration: const BoxDecoration(
                                    color: Tone.accent,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(
                                    LucideIcons.check,
                                    size: 12,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            Positioned(
                              left: 6,
                              bottom: 6,
                              child: _PlanBadge(premium: l.premium),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 7),
                      Text(
                        l.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.sm.copyWith(
                          fontWeight: FontWeight.w600,
                          color: Tone.ink,
                        ),
                      ),
                      Text(
                        l.hint,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.xs.copyWith(
                          color: Tone.muted,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }(),
        ],
      );
    },
  );
}

class _PlanBadge extends StatelessWidget {
  const _PlanBadge({required this.premium});

  final bool premium;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
    decoration: BoxDecoration(
      color: premium ? const Color(0xFFFFF4DB) : const Color(0xFFE8F7EF),
      borderRadius: BorderRadius.circular(6),
      boxShadow: const [
        BoxShadow(
          color: Color(0x14000000),
          blurRadius: 3,
          offset: Offset(0, 1),
        ),
      ],
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (premium) ...[
          const Icon(LucideIcons.crown, size: 11, color: Color(0xFFA15C00)),
          const SizedBox(width: 3),
        ],
        Text(
          premium ? 'PREMIUM' : 'FREE',
          style: TextStyle(
            fontSize: 9.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.5,
            color: premium ? const Color(0xFFA15C00) : Tone.positive,
          ),
        ),
      ],
    ),
  );
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.title,
    required this.hint,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String hint;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: () => onChanged(!value),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppText.sm.copyWith(
                    color: Tone.ink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(hint, style: AppText.xs.copyWith(color: Tone.muted)),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Switch.adaptive(value: value, onChanged: onChanged),
        ],
      ),
    ),
  );
}

String _hexOf(Color c) =>
    (c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase();

Color? _colourOf(String hex) {
  final m = RegExp(r'^#?([0-9a-fA-F]{6})$').firstMatch(hex.trim());
  return m == null
      ? null
      : Color(0xFF000000 | int.parse(m.group(1)!, radix: 16));
}

final _hexFormat = FilteringTextInputFormatter.allow(RegExp('[0-9a-fA-F]'));

/// The six swatches, any colour from the full picker, and the hex code.
class _ColourRow extends StatefulWidget {
  const _ColourRow({required this.value, required this.onChanged});

  final Color value;
  final ValueChanged<Color> onChanged;

  @override
  State<_ColourRow> createState() => _ColourRowState();
}

class _ColourRowState extends State<_ColourRow> {
  late final _hex = TextEditingController(text: _hexOf(widget.value));

  @override
  void didUpdateWidget(_ColourRow old) {
    super.didUpdateWidget(old);
    // Follow the colour when it changes elsewhere (a swatch, the picker, Discard, another document)
    final now = _hexOf(widget.value);
    if (_colourOf(_hex.text)?.toARGB32() != widget.value.toARGB32()) {
      _hex.text = now;
    }
  }

  @override
  void dispose() {
    _hex.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final c = await showColourPicker(context, widget.value);
    if (c != null) widget.onChanged(c);
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.value.toARGB32();
    final custom = !printAccents.any((a) => a.$1.toARGB32() == v);
    final bad = _hex.text.isNotEmpty && _colourOf(_hex.text) == null;
    Widget dot({
      required Widget child,
      required bool on,
      Color? ring,
      Gradient? gradient,
      Color? color,
      required VoidCallback onTap,
      required String label,
    }) => Semantics(
      button: true,
      selected: on,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 40,
          height: 40,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: on ? (ring ?? Tone.ink) : Colors.transparent,
              width: 2,
            ),
          ),
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color,
              gradient: gradient,
            ),
            child: child,
          ),
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const AppFieldLabel('Colour'),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final (c, name) in printAccents)
              dot(
                label: name,
                on: c.toARGB32() == v,
                ring: c,
                color: c,
                onTap: () => widget.onChanged(c),
                child: c.toARGB32() == v
                    ? const Icon(
                        LucideIcons.check,
                        size: 16,
                        color: Colors.white,
                      )
                    : const SizedBox(),
              ),
            dot(
              label: 'Pick any colour',
              on: custom,
              ring: widget.value,
              color: custom ? widget.value : null,
              gradient: custom
                  ? null
                  : const SweepGradient(
                      colors: [
                        Color(0xFFEF4444),
                        Color(0xFFF59E0B),
                        Color(0xFF22C55E),
                        Color(0xFF06B6D4),
                        Color(0xFF3B82F6),
                        Color(0xFF8B5CF6),
                        Color(0xFFEC4899),
                        Color(0xFFEF4444),
                      ],
                    ),
              onTap: _pick,
              child: Icon(
                custom ? LucideIcons.check : LucideIcons.pipette,
                size: 16,
                color: Colors.white,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: 220,
          child: AppInput(
            label: 'Hex Code',
            controller: _hex,
            hint: '2563EB',
            maxLength: 6,
            prefixText: '# ',
            inputFormatters: [_hexFormat],
            error: bad ? '6 characters, 0-9 and A-F' : null,
            suffix: Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  color: widget.value,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: Tone.hairline),
                ),
              ),
            ),
            onChanged: (s) {
              setState(() {});
              final c = _colourOf(s);
              if (c != null) widget.onChanged(c);
            },
          ),
        ),
      ],
    );
  }
}

/// The full colour picker: saturation and brightness on a square, the hue
/// on a bar, and the hex code. Null when closed without picking.
Future<Color?> showColourPicker(BuildContext context, Color initial) =>
    showFormSheet<Color>(
      context,
      title: 'Pick a Colour',
      subtitle: 'Drag on the square and the bar, or type a hex code',
      icon: LucideIcons.pipette,
      tall: false,
      body: (_) => _ColourPickerBody(initial: initial),
      footer: (sheet) => Row(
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
              label: 'Use Colour',
              icon: LucideIcons.check,
              expand: true,
              onPressed: () =>
                  Navigator.of(sheet).pop(_ColourPickerBody.picked),
            ),
          ),
        ],
      ),
    );

class _ColourPickerBody extends StatefulWidget {
  const _ColourPickerBody({required this.initial});

  final Color initial;

  /// The colour as it stands, for Use Colour.
  static Color? picked;

  @override
  State<_ColourPickerBody> createState() => _ColourPickerBodyState();
}

class _ColourPickerBodyState extends State<_ColourPickerBody> {
  late HSVColor _hsv = HSVColor.fromColor(widget.initial);
  late final _hex = TextEditingController(text: _hexOf(widget.initial));

  @override
  void initState() {
    super.initState();
    _ColourPickerBody.picked = widget.initial;
  }

  @override
  void dispose() {
    _hex.dispose();
    super.dispose();
  }

  void _setHsv(HSVColor h, {bool fromHex = false}) {
    setState(() => _hsv = h);
    final c = h.toColor();
    _ColourPickerBody.picked = c;
    if (!fromHex) _hex.text = _hexOf(c);
  }

  @override
  Widget build(BuildContext context) {
    final colour = _hsv.toColor();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, box) {
            const h = 180.0;
            final w = box.maxWidth;
            void at(Offset p) => _setHsv(
              _hsv
                  .withSaturation((p.dx / w).clamp(0, 1))
                  .withValue(1 - (p.dy / h).clamp(0, 1)),
            );
            return GestureDetector(
              onPanDown: (d) => at(d.localPosition),
              onPanUpdate: (d) => at(d.localPosition),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: SizedBox(
                  width: w,
                  height: h,
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: ColoredBox(
                          color: HSVColor.fromAHSV(1, _hsv.hue, 1, 1).toColor(),
                        ),
                      ),
                      const Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [Colors.white, Color(0x00FFFFFF)],
                            ),
                          ),
                        ),
                      ),
                      const Positioned.fill(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.bottomCenter,
                              end: Alignment.topCenter,
                              colors: [Colors.black, Color(0x00000000)],
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        left: _hsv.saturation * w - 9,
                        top: (1 - _hsv.value) * h - 9,
                        child: Container(
                          width: 18,
                          height: 18,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: colour,
                            border: Border.all(color: Colors.white, width: 3),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x40000000),
                                blurRadius: 4,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (context, box) {
            final w = box.maxWidth;
            void at(Offset p) =>
                _setHsv(_hsv.withHue((p.dx / w).clamp(0, 1) * 359.9));
            return GestureDetector(
              onPanDown: (d) => at(d.localPosition),
              onPanUpdate: (d) => at(d.localPosition),
              child: SizedBox(
                height: 24,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(
                      top: 4,
                      bottom: 4,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(8),
                          gradient: LinearGradient(
                            colors: [
                              for (var i = 0; i <= 6; i++)
                                HSVColor.fromAHSV(
                                  1,
                                  i * 60.0 % 360,
                                  1,
                                  1,
                                ).toColor(),
                            ],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: _hsv.hue / 360 * w - 12,
                      child: Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: HSVColor.fromAHSV(1, _hsv.hue, 1, 1).toColor(),
                          border: Border.all(color: Colors.white, width: 3),
                          boxShadow: const [
                            BoxShadow(color: Color(0x40000000), blurRadius: 4),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: colour,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Tone.hairline),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: AppInput(
                label: 'Hex Code',
                controller: _hex,
                maxLength: 6,
                prefixText: '# ',
                inputFormatters: [_hexFormat],
                onChanged: (s) {
                  final c = _colourOf(s);
                  if (c != null) _setHsv(HSVColor.fromColor(c), fromHex: true);
                },
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// What Premium adds; the sheet's buttons upgrade (soon) or save with
/// Classic.
class _PremiumBody extends StatelessWidget {
  const _PremiumBody();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: Tone.navyGradient,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(LucideIcons.crown, size: 26, color: Color(0xFFFFC94D)),
            const SizedBox(height: 8),
            Text(
              'Premium Layouts',
              style: AppText.base.copyWith(
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Modern, Minimal, Bold, Compact and Elegant, for every document. Classic stays free on every plan.',
              style: AppText.sm.copyWith(
                color: Colors.white.withValues(alpha: 0.75),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 14),
      for (final x in const [
        'Five more layouts for each document',
        'Use a different layout on each document',
        'Every new layout we add',
      ])
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: [
              const Icon(LucideIcons.check, size: 16, color: Tone.positive),
              const SizedBox(width: 8),
              Expanded(
                child: Text(x, style: AppText.sm.copyWith(color: Tone.body)),
              ),
            ],
          ),
        ),
      const SizedBox(height: 4),
      Text(
        'Premium Print Templates is an add-on, coming soon to your subscription. Your colour, switches, fields and text are free and can be saved now.',
        style: AppText.xs.copyWith(color: Tone.muted),
      ),
    ],
  );
}

/// The page full screen, on sample data.
class _FullPreview extends StatelessWidget {
  const _FullPreview({
    required this.kind,
    required this.template,
    required this.page,
  });

  final DocKind kind;
  final PrintTemplate template;
  final Widget page;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFF1F5F9),
    body: Column(
      children: [
        PageHeader(
          showBack: true,
          title: '${kind.label} Preview',
          subtitle:
              'Sample data · ${template.layout.label} · ${template.a5 ? 'A5' : 'A4'}',
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) => InteractiveViewer(
              maxScale: 4,
              child: ListView(
                padding: const EdgeInsets.all(12),
                children: [
                  DecoratedBox(
                    decoration: const BoxDecoration(
                      boxShadow: [
                        BoxShadow(
                          color: Color(0x14000000),
                          blurRadius: 10,
                          offset: Offset(0, 3),
                        ),
                      ],
                    ),
                    child: PrintPagePreview(
                      kind: kind,
                      template: template,
                      page: page,
                      width: box.maxWidth - 24,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
