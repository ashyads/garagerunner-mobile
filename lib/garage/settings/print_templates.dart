import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'settings_api.dart'
    show serverError, serverSettingsProvider, settingsServer;

/// How the garage's documents print (the dashboard's `printTemplates.ts`):
/// job cards, estimates, invoices, receipts, GRNs and purchase orders. Each
/// has a layout (Classic is free on every plan; the others come with
/// Premium), an accent colour, a paper size, what it shows (logo, GSTIN,
/// bank details, a UPI QR code to pay, ...), up to four fields of the
/// garage's own, its terms and the footer note. Set in Settings > Print
/// Templates; kept in memory, as the rest of the garage's settings.
enum DocKind {
  jobcard(
    'Job Card',
    'The workshop\'s sheet for the job',
    LucideIcons.clipboardList,
  ),
  estimate('Estimate', 'The quote the customer approves', LucideIcons.fileText),
  invoice('Invoice', 'The bill the customer pays', LucideIcons.receiptText),
  receipt('Receipt', 'Proof of a payment', LucideIcons.wallet),
  grn('GRN', 'Stock received from a supplier', LucideIcons.packageCheck),
  po(
    'Purchase Order',
    'The order sent to a supplier',
    LucideIcons.shoppingCart,
  );

  const DocKind(this.label, this.hint, this.icon);
  final String label;
  final String hint;
  final IconData icon;
}

enum PrintLayout {
  classic('Classic', 'A thin colour bar, name left, title right', false),
  modern('Modern', 'A full colour band across the top', true),
  minimal('Minimal', 'Fine lines and plenty of white space', true),
  bold('Bold', 'A big title, dark table and a strong total', true),
  compact('Compact', 'Tighter, so more lines fit on a page', true),
  elegant('Elegant', 'Serif type, centred, with a ruled border', true);

  const PrintLayout(this.label, this.hint, this.premium);
  final String label;
  final String hint;
  final bool premium;
}

enum ShowKey {
  logo(
    'Garage Logo',
    'Beside the name at the top; your initials when no logo is set',
    DocKind.values,
  ),
  gstin('GSTIN and PAN', "Under the billing entity's address", [
    DocKind.estimate,
    DocKind.invoice,
    DocKind.receipt,
    DocKind.grn,
    DocKind.po,
  ]),
  vehicle('Vehicle and Odometer', 'Make, model, number and reading', [
    DocKind.jobcard,
    DocKind.estimate,
    DocKind.invoice,
  ]),
  hsn('HSN / SAC Codes', 'A column beside each item', [
    DocKind.estimate,
    DocKind.invoice,
    DocKind.grn,
    DocKind.po,
  ]),
  batch('Batch and Expiry', 'Columns for each batch received', [DocKind.grn]),
  amountWords('Amount in Words', 'Rupees ... Only, under the total', [
    DocKind.estimate,
    DocKind.invoice,
    DocKind.receipt,
    DocKind.po,
  ]),
  bank('Bank Details', "The entity's account, IFSC and UPI ID", [
    DocKind.invoice,
  ]),
  upiQr('UPI QR Code', 'To pay the balance; only when something is due', [
    DocKind.invoice,
  ]),
  signature(
    'Signature Line',
    "For the garage's authorised signatory",
    DocKind.values,
  ),
  customerSign(
    'Customer Signature',
    'For the customer to approve or hand over',
    [DocKind.jobcard, DocKind.estimate],
  );

  const ShowKey(this.label, this.hint, this.on);
  final String label;
  final String hint;
  final List<DocKind> on;
}

List<ShowKey> optionsFor(DocKind kind) => [
  for (final k in ShowKey.values)
    if (k.on.contains(kind)) k,
];

const maxPrintFields = 4;

/// The accent colours to pick from.
const printAccents = <(Color, String)>[
  (Color(0xFF2563EB), 'Blue'),
  (Color(0xFF0A1238), 'Navy'),
  (Color(0xFF0E8A55), 'Green'),
  (Color(0xFFC2410C), 'Orange'),
  (Color(0xFFB91C1C), 'Red'),
  (Color(0xFF7C3AED), 'Purple'),
];

typedef PrintField = ({String label, String value});

@immutable
class PrintTemplate {
  const PrintTemplate({
    this.layout = PrintLayout.classic,
    this.accent = const Color(0xFF2563EB),
    this.a5 = false,
    this.show = const {},
    this.fields = const [],
    this.terms = '',
    this.footer = '',
  });

  final PrintLayout layout;
  final Color accent;

  /// A5 (half page) rather than A4.
  final bool a5;

  /// Switches turned off (everything is on unless listed here).
  final Set<ShowKey> show;
  final List<PrintField> fields;
  final String terms;
  final String footer;

  /// Whether [key] is on for [kind] (switches that don't apply are off).
  bool shows(DocKind kind, ShowKey key) =>
      key.on.contains(kind) && !show.contains(key);

  PrintTemplate copyWith({
    PrintLayout? layout,
    Color? accent,
    bool? a5,
    Set<ShowKey>? show,
    List<PrintField>? fields,
    String? terms,
    String? footer,
  }) => PrintTemplate(
    layout: layout ?? this.layout,
    accent: accent ?? this.accent,
    a5: a5 ?? this.a5,
    show: show ?? this.show,
    fields: fields ?? this.fields,
    terms: terms ?? this.terms,
    footer: footer ?? this.footer,
  );

  PrintTemplate toggled(ShowKey key, bool on) =>
      copyWith(show: on ? ({...show}..remove(key)) : {...show, key});

  @override
  bool operator ==(Object other) =>
      other is PrintTemplate &&
      other.layout == layout &&
      other.accent.toARGB32() == accent.toARGB32() &&
      other.a5 == a5 &&
      other.show.length == show.length &&
      other.show.containsAll(show) &&
      other.fields.length == fields.length &&
      [
        for (var i = 0; i < fields.length; i++) other.fields[i] == fields[i],
      ].every((x) => x) &&
      other.terms == terms &&
      other.footer == footer;

  @override
  int get hashCode => Object.hash(
    layout,
    accent.toARGB32(),
    a5,
    show.length,
    fields.length,
    terms,
    footer,
  );
}

const _computerMade =
    'This is a computer-generated document and needs no signature.';
const _thanks = 'Thank you for choosing us.';

const defaultPrintTemplates = <DocKind, PrintTemplate>{
  DocKind.jobcard: PrintTemplate(
    terms:
        'Please take your valuables out of the vehicle. We will ask you before doing any work not listed here.',
    footer: _thanks,
  ),
  DocKind.estimate: PrintTemplate(
    terms:
        'This is an estimate, not a bill. The final amount may change if more work is found once the job starts; we will ask you before doing any extra work. Parts are subject to availability.',
    footer: _thanks,
  ),
  DocKind.invoice: PrintTemplate(footer: _computerMade),
  DocKind.receipt: PrintTemplate(footer: _computerMade),
  DocKind.grn: PrintTemplate(footer: _computerMade),
  DocKind.po: PrintTemplate(
    terms: 'Please quote the PO number on your invoice.',
    footer: _computerMade,
  ),
};

/// The saved templates, as the PDFs read them.
Map<DocKind, PrintTemplate> printTemplatesNow = {...defaultPrintTemplates};

/// The garage's plan: Premium unlocks every layout. It is bought from
/// Subscription, which isn't built yet.
bool premiumPlan = false;

class PrintTemplatesStore extends Notifier<Map<DocKind, PrintTemplate>> {
  @override
  Map<DocKind, PrintTemplate> build() {
    // A real session's templates are on the server.
    final server = ref.watch(serverSettingsProvider).value;
    return {...server?.templates ?? printTemplatesNow};
  }

  /// Saves on the server in a real session; returns its error, if any.
  Future<String?> saveAll(Map<DocKind, PrintTemplate> next) async {
    final clean = {
      for (final MapEntry(:key, :value) in next.entries)
        key: value.copyWith(
          fields: [
            for (final f in value.fields)
              if (f.label.trim().isNotEmpty) f,
          ],
        ),
    };
    final s = ref.read(settingsServer);
    if (s != null) return serverError(() => s.saveTemplates(clean));
    printTemplatesNow = clean;
    state = {...clean};
    return null;
  }
}

final printTemplatesStore =
    NotifierProvider<PrintTemplatesStore, Map<DocKind, PrintTemplate>>(
      PrintTemplatesStore.new,
    );

/// The UPI pay link a QR code carries: pays [upi] the [amount], with the
/// document number as the note.
String upiPayLink(String upi, String name, double amount, String note) => Uri(
  scheme: 'upi',
  host: 'pay',
  queryParameters: {
    'pa': upi,
    'pn': name,
    'am': amount.toStringAsFixed(2),
    'cu': 'INR',
    'tn': note,
  },
).toString();
