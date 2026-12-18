part of 'garage_pdf.dart';

/// The blocks every printed document is built from (the dashboard's
/// `DocBlocks.tsx`): the sheet, letterhead, party panels, items table,
/// totals, terms and signatures, drawn in the document's template (Settings
/// > Print Templates): its layout, accent colour, switches and the
/// garage's own fields.

/// How a layout draws the blocks.
class _Look {
  const _Look({
    this.bar = 5,
    this.band = false,
    this.frame = false,
    this.serif = false,
    this.center = false,
    this.size = 9,
    this.title = 15,
    this.name = 17,
    this.cellV = 6,
    this.gap = 18,
    this.head = _Head.rule,
    this.strong = _Strong.wash,
    this.panel = _Panel.wash,
  });

  /// Accent bar along the top, pt (0: none).
  final double bar;

  /// The letterhead sits on an accent band.
  final bool band;

  /// A ruled border round the page.
  final bool frame;
  final bool serif;

  /// Letterhead centred.
  final bool center;
  final double size;
  final double title;
  final double name;

  /// Table cell padding, top and bottom.
  final double cellV;

  /// Space between blocks.
  final double gap;
  final _Head head;
  final _Strong strong;
  final _Panel panel;
}

enum _Head { rule, accent, ink, line, double }

enum _Strong { wash, accent, ink, rule, double }

enum _Panel { wash, tint, line, left }

const _looks = <PrintLayout, _Look>{
  PrintLayout.classic: _Look(),
  PrintLayout.modern: _Look(
    bar: 0,
    band: true,
    title: 15.5,
    head: _Head.accent,
    strong: _Strong.accent,
    panel: _Panel.tint,
  ),
  PrintLayout.minimal: _Look(
    bar: 0,
    title: 12.5,
    name: 15.5,
    cellV: 7.5,
    gap: 24,
    head: _Head.line,
    strong: _Strong.rule,
    panel: _Panel.left,
  ),
  PrintLayout.bold: _Look(
    bar: 11,
    title: 23,
    name: 18.5,
    head: _Head.ink,
    strong: _Strong.ink,
    panel: _Panel.line,
  ),
  PrintLayout.compact: _Look(
    bar: 3,
    size: 8.2,
    title: 12.5,
    name: 14,
    cellV: 3,
    gap: 10,
  ),
  PrintLayout.elegant: _Look(
    bar: 0,
    frame: true,
    serif: true,
    center: true,
    title: 14,
    name: 20,
    head: _Head.double,
    strong: _Strong.double,
    panel: _Panel.line,
  ),
};

/// Pages inside print as [kind] with [template] (the saved one in PDFs, a
/// draft in Settings > Print Templates).
class PrintScope extends InheritedWidget {
  const PrintScope({
    super.key,
    required this.kind,
    required this.template,
    required super.child,
  });

  final DocKind kind;
  final PrintTemplate template;

  static PrintScope of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<PrintScope>() ??
      PrintScope(
        kind: DocKind.invoice,
        template: printTemplatesNow[DocKind.invoice]!,
        child: const SizedBox(),
      );

  _Look get _look => _looks[template.layout]!;
  Color get accent => template.accent;
  bool on(ShowKey k) => template.shows(kind, k);

  @override
  bool updateShouldNotify(PrintScope old) =>
      old.template != template || old.kind != kind;
}

/// One A4 sheet: the layout's bar or frame, the content, and the footer
/// pinned to the bottom.
class _Sheet extends StatelessWidget {
  const _Sheet({required this.firm, required this.children, this.page});

  final GarageFirm firm;
  final List<Widget> children;
  final (int, int)? page;

  @override
  Widget build(BuildContext context) {
    final p = PrintScope.of(context);
    final look = p._look;
    final footer = [
      p.template.footer.trim(),
      [firm.name, firm.phone].where((x) => x.isNotEmpty).join(', '),
    ].where((x) => x.isNotEmpty).join('  ·  ');
    // The band letterhead and the bar run edge to edge; the rest sits
    // inside the margins.
    final side = EdgeInsets.symmetric(horizontal: look.frame ? 48 : 36);
    final body = Padding(
      padding: look.frame
          ? const EdgeInsets.symmetric(vertical: 30)
          : const EdgeInsets.only(bottom: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (look.bar > 0) Container(height: look.bar, color: p.accent),
          // The content takes the room above the footer; anything taller is
          // cut at the footer rather than pushing it off the page.
          Expanded(
            child: ClipRect(
              child: OverflowBox(
                alignment: Alignment.topCenter,
                minHeight: 0,
                maxHeight: double.infinity,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final c in children)
                      c is _Letterhead && look.band
                          ? c
                          : Padding(padding: side, child: c),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Padding(
            padding: side,
            child: const Divider(height: 1, thickness: 0.6, color: _line),
          ),
          const SizedBox(height: 6),
          Padding(
            padding: side,
            child: Row(
              mainAxisAlignment: look.center
                  ? MainAxisAlignment.center
                  : MainAxisAlignment.start,
              children: [
                Flexible(
                  child: Text(
                    footer,
                    textAlign: look.center ? TextAlign.center : TextAlign.left,
                    style: const TextStyle(fontSize: 7.5, color: _muted),
                  ),
                ),
                if (page case (final i, final n) when n > 1) ...[
                  if (!look.center) const Spacer(),
                  const SizedBox(width: 12),
                  Text(
                    'Page $i of $n',
                    style: const TextStyle(fontSize: 7.5, color: _muted),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
    return DefaultTextStyle.merge(
      style: TextStyle(
        fontSize: look.size,
        fontFamily: look.serif ? 'serif' : null,
      ),
      child: look.frame
          ? Stack(
              children: [
                Positioned.fill(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border.all(color: p.accent, width: 0.7),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(2),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            border: Border.all(color: p.accent, width: 0.7),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned.fill(child: body),
              ],
            )
          : body,
    );
  }
}

/// The garage's logo, or its initials on the accent colour.
class _Logo extends StatelessWidget {
  const _Logo({required this.firm, required this.color, this.onBand = false});

  final GarageFirm firm;
  final Color color;
  final bool onBand;

  @override
  Widget build(BuildContext context) {
    final file = firm.logo.isEmpty ? null : File(firm.logo);
    if (file != null && file.existsSync()) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.file(file, width: 48, height: 48, fit: BoxFit.cover),
      );
    }
    final initials = firm.name
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => w[0].toUpperCase())
        .join();
    return Container(
      width: 48,
      height: 48,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: onBand ? Colors.white : color,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        initials.isEmpty ? 'G' : initials,
        style: TextStyle(
          fontSize: 16.5,
          fontWeight: FontWeight.w800,
          color: onBand ? color : Colors.white,
        ),
      ),
    );
  }
}

/// The firm on the left (logo, name, address, contact, GSTIN), the
/// document's title and its facts on the right, with the garage's own
/// fields after the facts.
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
  Widget build(BuildContext context) {
    final p = PrintScope.of(context);
    final look = p._look;
    final all = [
      ...facts,
      for (final f in p.template.fields)
        if (f.label.trim().isNotEmpty && f.value.trim().isNotEmpty)
          (f.label, f.value),
    ];
    final ink = look.band ? Colors.white : _ink;
    final soft = look.band ? Colors.white.withValues(alpha: 0.8) : _body;
    final faint = look.band ? Colors.white.withValues(alpha: 0.72) : _muted;
    final contact = [
      firm.phone,
      firm.email,
    ].where((x) => x.isNotEmpty).join('  ·  ');
    final tax = [
      if (ledger.gstin.isNotEmpty) 'GSTIN ${ledger.gstin}',
      if (ledger.pan.isNotEmpty) 'PAN ${ledger.pan}',
    ].join('  ·  ');
    final align = look.center
        ? CrossAxisAlignment.center
        : CrossAxisAlignment.start;
    final textAlign = look.center ? TextAlign.center : TextAlign.left;
    final firmLines = Column(
      crossAxisAlignment: align,
      children: [
        Text(
          ledger.name,
          textAlign: textAlign,
          style: TextStyle(
            fontSize: look.name,
            fontWeight: FontWeight.w800,
            color: ink,
            height: 1.15,
          ),
        ),
        const SizedBox(height: 4),
        for (final l in ledger.address)
          Text(
            l,
            textAlign: textAlign,
            style: TextStyle(color: soft),
          ),
        if (contact.isNotEmpty)
          Text(
            contact,
            textAlign: textAlign,
            style: TextStyle(color: soft),
          ),
        if (p.on(ShowKey.gstin) && tax.isNotEmpty) ...[
          const SizedBox(height: 3),
          Text(
            tax,
            textAlign: textAlign,
            style: TextStyle(fontWeight: FontWeight.w600, color: ink),
          ),
        ],
      ],
    );
    final titleText = Text(
      title,
      style: TextStyle(
        fontSize: look.title,
        fontWeight: FontWeight.w800,
        letterSpacing: 1.2,
        color: look.band ? Colors.white : p.accent,
      ),
    );

    if (look.center) {
      return Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Column(
          children: [
            if (p.on(ShowKey.logo)) ...[
              _Logo(firm: firm, color: p.accent),
              const SizedBox(height: 8),
            ],
            firmLines,
            const SizedBox(height: 12),
            Container(width: 70, height: 0.8, color: p.accent),
            const SizedBox(height: 10),
            titleText,
            const SizedBox(height: 5),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 14,
              runSpacing: 2,
              children: [
                for (final (k, v) in all)
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '$k ',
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
              ],
            ),
          ],
        ),
      );
    }

    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (p.on(ShowKey.logo)) ...[
          _Logo(firm: firm, color: p.accent, onBand: look.band),
          const SizedBox(width: 12),
        ],
        Expanded(child: firmLines),
        const SizedBox(width: 20),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            titleText,
            const SizedBox(height: 8),
            for (final (k, v) in all)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '$k  ',
                        style: TextStyle(color: faint),
                      ),
                      TextSpan(
                        text: v,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: ink,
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
    if (look.band) {
      return Container(
        padding: const EdgeInsets.fromLTRB(36, 22, 36, 18),
        color: p.accent,
        child: row,
      );
    }
    return Padding(
      padding: EdgeInsets.only(top: look.size < 9 ? 12 : 22),
      child: row,
    );
  }
}

/// A labelled block: "BILLED TO" and its lines.
class _Block extends StatelessWidget {
  const _Block(this.label, this.lines, {this.labelColor = _muted});

  final String label;
  final List<String> lines;
  final Color labelColor;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label.toUpperCase(), style: _caps.copyWith(color: labelColor)),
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

/// Who and what the document is about, side by side; a block with a
/// width keeps it, the rest share the room.
class _Panels extends StatelessWidget {
  const _Panels(this.blocks);

  final List<(String, List<String>, double?)> blocks;

  @override
  Widget build(BuildContext context) {
    final p = PrintScope.of(context);
    final look = p._look;
    final deco = switch (look.panel) {
      _Panel.wash => BoxDecoration(
        color: _wash,
        borderRadius: BorderRadius.circular(6),
      ),
      _Panel.tint => BoxDecoration(
        color: p.accent.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(6),
      ),
      _Panel.line => BoxDecoration(
        border: Border.all(color: _line, width: 0.8),
        borderRadius: BorderRadius.circular(6),
      ),
      _Panel.left => const BoxDecoration(),
    };
    Widget one((String, List<String>, double?) b) {
      Widget w = _Block(
        b.$1,
        b.$2,
        labelColor: look.panel == _Panel.tint ? p.accent : _muted,
      );
      if (look.panel == _Panel.left) {
        w = Container(
          padding: const EdgeInsets.only(left: 9),
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: p.accent, width: 1.5)),
          ),
          child: w,
        );
      }
      return b.$3 != null
          ? SizedBox(width: b.$3, child: w)
          : Expanded(child: w);
    }

    return Container(
      margin: EdgeInsets.only(top: look.gap),
      padding: look.panel == _Panel.left
          ? EdgeInsets.zero
          : EdgeInsets.all(look.size < 9 ? 9 : 12),
      decoration: deco,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, b) in blocks.indexed) ...[
            if (i > 0) const SizedBox(width: 16),
            one(b),
          ],
        ],
      ),
    );
  }
}

/// A column of the items table: a fixed width, or a share of what's left.
typedef _Col = ({String label, double? width, bool right});

_Col _col(String label, [double? width, bool right = true]) =>
    (label: label, width: width, right: right);

/// The items: a header in the layout's style, one row per item.
class _Items extends StatelessWidget {
  const _Items({required this.cols, required this.rows});

  final List<_Col> cols;
  final List<List<Widget>> rows;

  @override
  Widget build(BuildContext context) {
    final p = PrintScope.of(context);
    final look = p._look;
    final headInk = switch (look.head) {
      _Head.accent || _Head.ink => Colors.white,
      _Head.line => _muted,
      _Head.double => p.accent,
      _Head.rule => _body,
    };
    final headDeco = switch (look.head) {
      _Head.rule => const BoxDecoration(
        border: Border(
          top: BorderSide(color: _ink, width: 0.8),
          bottom: BorderSide(color: _ink, width: 0.8),
        ),
      ),
      _Head.accent => BoxDecoration(color: p.accent),
      _Head.ink => const BoxDecoration(color: _ink),
      _Head.double => BoxDecoration(
        border: Border(
          top: BorderSide(color: p.accent, width: 2),
          bottom: BorderSide(color: p.accent, width: 2),
        ),
      ),
      _Head.line => const BoxDecoration(
        border: Border(bottom: BorderSide(color: _line, width: 0.8)),
      ),
    };
    final pad = EdgeInsets.symmetric(horizontal: 6, vertical: look.cellV);
    Widget cell(_Col c, Widget child) {
      final w = Align(
        alignment: c.right ? Alignment.topRight : Alignment.topLeft,
        child: child,
      );
      return c.width != null
          ? SizedBox(width: c.width, child: w)
          : Expanded(child: w);
    }

    return Padding(
      padding: EdgeInsets.only(top: look.size < 9 ? 10 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: pad,
            decoration: headDeco,
            child: Row(
              children: [
                for (final c in cols)
                  cell(
                    c,
                    Text(
                      c.label.toUpperCase(),
                      textAlign: c.right ? TextAlign.right : TextAlign.left,
                      style: TextStyle(
                        fontSize: 7,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                        color: headInk,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          for (final r in rows)
            Container(
              padding: pad,
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: look.head == _Head.line
                        ? const Color(0xFFF1F5F9)
                        : _line,
                    width: 0.6,
                  ),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final (i, c) in cols.indexed)
                    cell(c, i < r.length ? r[i] : const SizedBox()),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

Widget _t(String text, {bool strong = false, Color? color}) => Text(
  text,
  style: TextStyle(
    fontWeight: strong ? FontWeight.w700 : null,
    color: color ?? (strong ? _ink : null),
  ),
);

/// An item's name with a small line under it.
Widget _itemName(String name, String sub) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    Text(
      name,
      style: const TextStyle(fontWeight: FontWeight.w600, color: _ink),
    ),
    if (sub.isNotEmpty)
      Text(sub, style: const TextStyle(fontSize: 7.5, color: _muted)),
  ],
);

/// The totals; the strong ones (Total, Balance Due) in the layout's style.
class _Totals extends StatelessWidget {
  const _Totals(this.rows);

  final List<(String, String, bool)> rows;

  @override
  Widget build(BuildContext context) {
    final p = PrintScope.of(context);
    final look = p._look;
    return SizedBox(
      width: 210,
      child: Column(
        children: [
          for (final (k, v, strong) in rows)
            () {
              final (bg, fg, border) = !strong
                  ? (null, _body, null)
                  : switch (look.strong) {
                      _Strong.wash => (_wash, _ink, null),
                      _Strong.accent => (p.accent, Colors.white, null),
                      _Strong.ink => (_ink, Colors.white, null),
                      _Strong.rule => (
                        null,
                        _ink,
                        const Border(top: BorderSide(color: _ink, width: 0.8)),
                      ),
                      _Strong.double => (
                        null,
                        _ink,
                        Border(top: BorderSide(color: p.accent, width: 2)),
                      ),
                    };
              final light = fg == Colors.white;
              return Container(
                padding: EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: look.size < 9 ? 3 : 4,
                ),
                decoration: BoxDecoration(
                  color: bg,
                  border: border,
                  borderRadius: bg != null ? BorderRadius.circular(3) : null,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        k,
                        style: TextStyle(
                          fontWeight: strong
                              ? FontWeight.w700
                              : FontWeight.w400,
                          color: fg,
                        ),
                      ),
                    ),
                    Text(
                      v,
                      style: TextStyle(
                        fontSize: strong
                            ? (look.head == _Head.ink ? 12 : 10.5)
                            : 9,
                        fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
                        color: light ? Colors.white : _ink,
                      ),
                    ),
                  ],
                ),
              );
            }(),
        ],
      ),
    );
  }
}

/// "Amount in words", when the template shows it.
class _Words extends StatelessWidget {
  const _Words(this.amount);

  final double amount;

  @override
  Widget build(BuildContext context) {
    if (!PrintScope.of(context).on(ShowKey.amountWords)) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('AMOUNT IN WORDS', style: _caps),
          const SizedBox(height: 3),
          Text(
            rupeesInWords(amount),
            style: const TextStyle(fontWeight: FontWeight.w600, color: _ink),
          ),
        ],
      ),
    );
  }
}

/// A small labelled note (Notes, Remarks), when there is one.
Widget _note(String label, String? text) => text == null || text.trim().isEmpty
    ? const SizedBox.shrink()
    : Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Text.rich(
          TextSpan(
            children: [
              TextSpan(text: '${label.toUpperCase()}  ', style: _caps),
              TextSpan(
                text: text,
                style: const TextStyle(color: _ink),
              ),
            ],
          ),
        ),
      );

/// The template's terms, and any the document adds (an estimate's
/// validity, a supplier's payment terms).
class _Terms extends StatelessWidget {
  const _Terms({this.extra});

  final String? extra;

  @override
  Widget build(BuildContext context) {
    final p = PrintScope.of(context);
    final text = [
      p.template.terms.trim(),
      ?extra,
    ].where((x) => x.isNotEmpty).join(' ');
    if (text.isEmpty) return const SizedBox.shrink();
    return Container(
      margin: EdgeInsets.only(top: p._look.size < 9 ? 10 : 16),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: _line, width: 0.8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('TERMS', style: _caps),
          const SizedBox(height: 3),
          Text(text, style: const TextStyle(color: _body, height: 1.5)),
        ],
      ),
    );
  }
}

/// A QR code that opens a UPI app to pay.
class _PayQr extends StatelessWidget {
  const _PayQr({required this.link, required this.amount});

  final String link;
  final String amount;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: _line, width: 0.8),
          borderRadius: BorderRadius.circular(4),
        ),
        child: QrImageView(data: link, size: 70, padding: EdgeInsets.zero),
      ),
      const SizedBox(height: 3),
      Text(
        'Scan to pay $amount',
        style: const TextStyle(
          fontSize: 7.5,
          fontWeight: FontWeight.w600,
          color: _ink,
        ),
      ),
    ],
  );
}

class _SignLine extends StatelessWidget {
  const _SignLine({required this.over, required this.label});

  final String over;
  final String label;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        over,
        style: const TextStyle(fontWeight: FontWeight.w700, color: _ink),
      ),
      const SizedBox(height: 30),
      Container(width: 130, height: 0.6, color: _muted),
      const SizedBox(height: 3),
      Text(label, style: const TextStyle(color: _muted)),
    ],
  );
}

/// The authorised signatory's line, when the template shows it.
class _Signatory extends StatelessWidget {
  const _Signatory(this.name, {this.label = 'Authorised Signatory'});

  final String name;
  final String label;

  @override
  Widget build(BuildContext context) =>
      PrintScope.of(context).on(ShowKey.signature)
      ? _SignLine(over: 'For $name', label: label)
      : const SizedBox.shrink();
}

/// The customer's line on the left (when shown), the signatory's on the
/// right.
class _SignRow extends StatelessWidget {
  const _SignRow({
    required this.name,
    this.customer,
    this.signLabel = 'Authorised Signatory',
  });

  final String name;
  final String? customer;
  final String signLabel;

  @override
  Widget build(BuildContext context) {
    final p = PrintScope.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 28),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (customer != null && p.on(ShowKey.customerSign))
            _SignLine(over: '', label: customer!),
          const Spacer(),
          _Signatory(name, label: signLabel),
        ],
      ),
    );
  }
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
    if (rows.isEmpty || !PrintScope.of(context).on(ShowKey.bank)) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text('BANK DETAILS', style: _caps),
        const SizedBox(height: 4),
        for (final (k, v) in rows)
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '$k  ',
                  style: const TextStyle(color: _muted),
                ),
                TextSpan(
                  text: v,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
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
