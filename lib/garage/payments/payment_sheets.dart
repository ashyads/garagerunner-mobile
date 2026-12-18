import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_dropdown.dart';
import '../../core/widgets/app_input.dart';
import '../../features/clients/clients_widgets.dart';
import '../../features/documents/pdf_store.dart';
import '../../features/documents/pdf_viewer_screen.dart';
import '../../features/invoices/invoice_view_screen.dart' show openInvoiceView;
import '../data/garage_models.dart';
import '../data/garage_stores.dart';
import '../data/garage_api.dart' show garageApiProvider;
import '../invoices/bills_api.dart';
import '../invoices/garage_invoices.dart';
import '../invoices/garage_pdf.dart';
import '../widgets/garage_widgets.dart';
import 'garage_payments.dart';
import '../settings/business_data.dart' show garageFirmProvider;

/// Payments' sheets (`PaymentDrawers.tsx`): Record Payment (money in
/// against unpaid bills, the rest kept as an advance), Take Advance,
/// Refund Advance, a receipt, and a dues reminder.

const _gap = SizedBox(height: 16);
final _dayFmt = DateFormat('dd MMM yyyy');
final _clockFmt = DateFormat('h:mm a');
String fmtDay(DateTime d) => _dayFmt.format(d);
String fmtClock(DateTime d) => _clockFmt.format(d);
double _r2(num x) => (x * 100).roundToDouble() / 100;
double _num(String v) => double.tryParse(v.trim()) ?? 0;

/// UPI, Cash, Card, Bank as icons (`MODE_ICON`).
IconData modeIcon(String mode) => switch (mode) {
  'UPI' => LucideIcons.smartphone,
  'Cash' => LucideIcons.banknote,
  'Card' => LucideIcons.creditCard,
  'Credit Note' => LucideIcons.receiptText,
  _ => LucideIcons.landmark,
};

/// What the reference field asks for, by mode (`REF_LABEL`).
String _refLabel(String mode) => switch (mode) {
  'UPI' => 'UPI Transaction ID',
  'Cash' => 'Note Or Slip No.',
  'Card' => 'Card Slip No.',
  _ => 'UTR / Cheque No.',
};

/// The four modes as big tiles.
class _ModePicker extends StatelessWidget {
  const _ModePicker({required this.value, required this.onChanged});

  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (final (i, m) in payModes.indexed) ...[
        if (i > 0) const SizedBox(width: 8),
        Expanded(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            height: 64,
            decoration: pickDecoration(m == value),
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => onChanged(m),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      modeIcon(m),
                      size: 20,
                      color: m == value ? Tone.accent : Tone.muted,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      m,
                      style: AppText.sm.copyWith(
                        fontWeight: m == value
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: m == value ? Tone.accent : Tone.body,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    ],
  );
}

/// An outlined date field.
class _DateButton extends StatelessWidget {
  const _DateButton({
    required this.label,
    required this.day,
    required this.onPicked,
  });

  final String label;
  final DateTime day;
  final ValueChanged<DateTime> onPicked;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      AppFieldLabel(label),
      OutlinedButton.icon(
        onPressed: () async {
          final today = DateTime.now();
          final d = await showDatePicker(
            context: context,
            initialDate: day.isAfter(today) ? today : day,
            firstDate: DateTime(today.year - 2),
            lastDate: today,
          );
          if (d != null) onPicked(d);
        },
        icon: const Icon(LucideIcons.calendarDays, size: 16),
        label: Align(alignment: Alignment.centerLeft, child: Text(fmtDay(day))),
        style: OutlinedButton.styleFrom(
          alignment: Alignment.centerLeft,
          foregroundColor: AppColors.slate900,
          minimumSize: const Size.fromHeight(46),
          side: const BorderSide(color: AppColors.gray300),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    ],
  );
}

/// Customers to pick, with what they owe or hold (`customerSelectOptions`).
List<DropOption<int>> _customerOptions(WidgetRef ref) {
  final people = ref.read(customersStore);
  final bills = ref.read(garageBillsProvider);
  final book = ref.read(paymentsStore);
  return [
    for (final c in people.customers)
      () {
        final owed = _r2(
          openBills(
            bills,
            customerId: c.id,
          ).fold(0.0, (a, b) => a + b.outstanding),
        );
        final adv = book.advanceOf(c.id);
        return DropOption(
          c.id,
          c.name,
          icon: LucideIcons.user,
          subtitle: owed > 0
              ? 'Owes ${formatInr(owed)}'
              : adv > 0
              ? 'Advance ${formatInr(adv)}'
              : c.phone,
        );
      }(),
  ];
}

Widget _customerField(WidgetRef ref, int? value, ValueChanged<int> onChanged) =>
    AppDropdown<int>(
      label: 'Customer',
      required: true,
      hint: 'Search customer',
      icon: LucideIcons.user,
      searchable: true,
      value: value,
      options: _customerOptions(ref),
      onChanged: onChanged,
    );

/// "Ready to save" over Cancel / [label].
Widget _footer(
  BuildContext sheet, {
  required String hint,
  required bool ready,
  required String label,
  required VoidCallback onSubmit,
  IconData icon = LucideIcons.check,
}) => Column(
  mainAxisSize: MainAxisSize.min,
  children: [
    Text(
      hint,
      textAlign: TextAlign.center,
      style: AppText.xs.copyWith(
        fontWeight: FontWeight.w600,
        color: ready ? Tone.positive : Tone.muted,
      ),
    ),
    const SizedBox(height: 8),
    Row(
      children: [
        Expanded(
          child: AppButton.negative(
            label: 'Cancel',
            expand: true,
            onPressed: () => Navigator.of(sheet).pop(),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: AppButton.positive(
            label: label,
            icon: icon,
            expand: true,
            onPressed: ready ? onSubmit : null,
          ),
        ),
      ],
    ),
  ],
);

/// A tinted note box.
Widget _box(String text, {bool good = true}) => Container(
  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
  decoration: BoxDecoration(
    color: good ? const Color(0xFFECFDF3) : Tone.wash,
    borderRadius: BorderRadius.circular(12),
  ),
  child: Text(
    text,
    style: AppText.sm.copyWith(
      color: good ? const Color(0xFF067647) : Tone.body,
    ),
  ),
);

// ── Record Payment ──────────────────────────────────────────────────────

class _PayForm extends ChangeNotifier {
  _PayForm(this.customerId);

  int? customerId;
  String amount = '';

  /// Bumped when the amount is set from a button, to refill the field.
  int amountVersion = 0;
  String mode = 'UPI';
  String reference = '';
  DateTime date = DateTime.now();
  String note = '';
  Map<int, String> alloc = {};
  bool manual = false;

  void set(void Function() f) {
    f();
    notifyListeners();
  }
}

/// Record Payment: money received from a customer against their unpaid
/// bills, oldest first; anything more is kept as an advance. The receipt
/// opens after.
Future<void> openRecordPayment(
  BuildContext context,
  WidgetRef ref, {
  int? customerId,
}) async {
  final f = _PayForm(customerId);
  final nav = Navigator.of(context);
  final done = await showFormSheet<String>(
    context,
    title: 'Record Payment',
    subtitle: 'Money received against unpaid bills',
    icon: LucideIcons.handCoins,
    canvas: true,
    body: (_) => ListenableBuilder(
      listenable: f,
      builder: (context, _) => _RecordBody(f: f),
    ),
    footer: (sheet) => Consumer(
      builder: (context, ref, _) => ListenableBuilder(
        listenable: f,
        builder: (context, _) {
          final p = _plan(ref, f);
          final missing = [
            if (f.customerId == null) 'customer',
            if (p.amount <= 0) 'amount',
          ];
          // A real session saves to the server; money beyond the bills
          // becomes an advance there too
          final real = ref.watch(garageApiProvider) != null;
          final ready = missing.isEmpty && !p.over;
          return _footer(
            sheet,
            ready: ready,
            hint: ready
                ? p.extra > 0.5
                      ? '${formatInr(p.extra)} will be kept as advance'
                      : 'Ready to save'
                : p.over
                ? 'Bill amounts add up to more than received'
                : 'Add the ${missing.join(' and ')}',
            label: p.amount > 0
                ? 'Receive ${formatInr(p.amount)}'
                : 'Receive Payment',
            icon: LucideIcons.indianRupee,
            onSubmit: () async {
              if (real) {
                final bills = ref.read(garageBillsProvider);
                String noOf(int id) => bills.firstWhere((b) => b.id == id).no;
                final server = ref.read(billsServer);
                try {
                  final receipts = await server.collect(
                    {
                      for (final e in p.allocation.entries)
                        noOf(e.key): e.value,
                    },
                    mode: f.mode,
                    reference: f.reference.trim(),
                    note: f.note.trim(),
                  );
                  final kept = p.extra > 0.5
                      ? await server.takeAdvance(
                          customerId: f.customerId!,
                          amount: p.extra,
                          mode: f.mode,
                          reference: f.reference.trim(),
                          note: f.note.trim(),
                        )
                      : null;
                  final nos = [...receipts, ?kept?.no];
                  if (!sheet.mounted) return;
                  toast(
                    sheet,
                    '${formatInr(p.amount)} received · ${nos.join(', ')}'
                    '${kept == null ? '' : '. ${formatInr(kept.amount)} kept as advance'}',
                  );
                  Navigator.of(sheet).pop(nos.firstOrNull);
                } on Object catch (e) {
                  if (sheet.mounted) toast(sheet, apiError(e));
                }
                return;
              }
              final res = ref
                  .read(paymentsStore.notifier)
                  .recordPayment(
                    bills: ref.read(garageBillsProvider),
                    customerId: f.customerId!,
                    amount: p.amount,
                    mode: f.mode,
                    at: _withNow(f.date),
                    allocations: p.allocation,
                    reference: f.reference.trim(),
                    note: f.note.trim(),
                  );
              toast(
                sheet,
                '${formatInr(p.amount)} received · ${res.receiptNo}. '
                '${res.advance == null
                    ? 'Settled against ${p.allocation.values.where((a) => a > 0).length} bill(s)'
                    : p.allocated > 0
                    ? '${formatInr(p.allocated)} against bills, ${formatInr(res.advance!.amount)} kept as advance'
                    : 'Kept as advance for the next bill'}',
              );
              Navigator.of(sheet).pop(res.receiptNo);
            },
          );
        },
      ),
    ),
  );
  f.dispose();
  if (done == null) return;
  final after = nav.context;
  if (after.mounted) openMoneyReceipt(after, ref, receiptNo: done);
}

/// [date] at the time now (the day picker gives midnight).
DateTime _withNow(DateTime date) {
  final now = DateTime.now();
  return DateTime(date.year, date.month, date.day, now.hour, now.minute);
}

/// What the form will do: the amount, how it goes over the bills, and
/// what is left over.
({
  double amount,
  List<OpenBill> bills,
  Map<int, double> allocation,
  double allocated,
  double extra,
  bool over,
  double owed,
  double advance,
})
_plan(WidgetRef ref, _PayForm f) {
  final bills = f.customerId == null
      ? const <OpenBill>[]
      : openBills(ref.watch(garageBillsProvider), customerId: f.customerId);
  final amount = _num(f.amount);
  var rest = amount;
  final allocation = <int, double>{};
  for (final b in bills) {
    if (f.manual) {
      final typed = _num(f.alloc[b.bill.id] ?? '');
      allocation[b.bill.id] = typed > b.outstanding ? b.outstanding : typed;
    } else {
      final take = rest < b.outstanding ? rest : b.outstanding;
      allocation[b.bill.id] = take;
      rest = _r2(rest - take);
    }
  }
  final allocated = _r2(allocation.values.fold(0.0, (a, b) => a + b));
  return (
    amount: amount,
    bills: bills,
    allocation: allocation,
    allocated: allocated,
    extra: _r2(amount - allocated),
    over: f.manual && allocated > amount + 0.5,
    owed: _r2(bills.fold(0.0, (a, b) => a + b.outstanding)),
    advance: f.customerId == null
        ? 0
        : ref.watch(paymentsStore).advanceOf(f.customerId!),
  );
}

class _RecordBody extends ConsumerWidget {
  const _RecordBody({required this.f});

  final _PayForm f;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = _plan(ref, f);
    final cid = f.customerId;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FormCard(
          title: 'Customer',
          icon: LucideIcons.user,
          children: [
            _customerField(
              ref,
              cid,
              (v) => f.set(() {
                f.customerId = v;
                f.alloc = {};
                f.manual = false;
              }),
            ),
            if (cid != null) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _Fact(
                      'Owes',
                      formatInr(p.owed),
                      bg: Tone.negativeWash,
                      fg: Tone.negative,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _Fact(
                      'Advance Held',
                      formatInr(p.advance),
                      bg: const Color(0xFFECFDF3),
                      fg: const Color(0xFF067647),
                    ),
                  ),
                ],
              ),
            ],
            if (p.advance > 0 && p.owed > 0) ...[
              const SizedBox(height: 12),
              AppButton.negative(
                label:
                    'Use ${formatInr(p.advance < p.owed ? p.advance : p.owed)} '
                    'From Advance First',
                icon: LucideIcons.wallet,
                expand: true,
                onPressed: () async {
                  final used = await payFromAdvance(
                    context,
                    ref,
                    cid!,
                    at: _withNow(f.date),
                  );
                  if (used == null || !context.mounted) return;
                  f.set(() => f.alloc = {});
                  toast(
                    context,
                    '${formatInr(used)} of advance set against bills',
                  );
                },
              ),
            ],
          ],
        ),
        FormCard(
          title: 'Payment',
          icon: LucideIcons.indianRupee,
          trailing: p.owed > 0 && p.amount != p.owed
              ? TextButton(
                  onPressed: () => f.set(() {
                    f.amount = p.owed.toStringAsFixed(p.owed % 1 == 0 ? 0 : 2);
                    f.amountVersion++;
                  }),
                  child: Text('Full ${formatInr(p.owed)}'),
                )
              : null,
          children: [
            AppInput(
              key: ValueKey('amount-${f.amountVersion}'),
              label: 'Amount Received',
              required: true,
              numeric: true,
              prefixText: '₹ ',
              hint: '0',
              initialValue: f.amount,
              onChanged: (v) => f.set(() => f.amount = v),
            ),
            _gap,
            _DateButton(
              label: 'Date',
              day: f.date,
              onPicked: (d) => f.set(() => f.date = d),
            ),
            _gap,
            _ModePicker(
              value: f.mode,
              onChanged: (m) => f.set(() => f.mode = m),
            ),
            _gap,
            AppInput(
              key: ValueKey('ref-${f.mode}'),
              label: _refLabel(f.mode),
              hint: 'Optional',
              initialValue: f.reference,
              onChanged: (v) => f.reference = v,
            ),
          ],
        ),
        if (cid != null)
          FormCard(
            title: 'Against Bills',
            icon: LucideIcons.receiptText,
            children: [
              Text(
                p.bills.isEmpty
                    ? 'No unpaid bills. The whole amount is kept as advance.'
                    : f.manual
                    ? 'Type how much goes to each bill'
                    : 'Filled oldest first',
                style: AppText.xs.copyWith(color: Tone.muted),
              ),
              if (p.bills.isNotEmpty) ...[
                const SizedBox(height: 10),
                for (final b in p.bills)
                  _AllocRow(
                    bill: b,
                    amount: p.allocation[b.bill.id] ?? 0,
                    manual: f.manual,
                    typed: f.alloc[b.bill.id] ?? '',
                    onTyped: (v) => f.set(() => f.alloc[b.bill.id] = v),
                  ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => f.set(() {
                      if (!f.manual) {
                        f.alloc = {
                          for (final e in p.allocation.entries)
                            e.key: e.value > 0 ? _plain(e.value) : '',
                        };
                      }
                      f.manual = !f.manual;
                    }),
                    child: Text(
                      f.manual
                          ? 'Fill Oldest First Instead'
                          : 'Choose Amounts Per Bill',
                    ),
                  ),
                ),
              ],
              if (p.amount > 0 && p.extra > 0.5) ...[
                const SizedBox(height: 8),
                _box(
                  '${formatInr(p.extra)} more than the bills. It will be '
                  'kept as an advance for the next visit.',
                ),
              ],
            ],
          ),
        FormCard(
          title: 'Note',
          icon: LucideIcons.stickyNote,
          children: [
            AppInput(
              label: 'Note',
              hideLabel: true,
              maxLines: 3,
              hint: 'Optional, e.g. paid by son',
              initialValue: f.note,
              onChanged: (v) => f.note = v,
            ),
          ],
        ),
      ],
    );
  }
}

String _plain(double v) => v.toStringAsFixed(v % 1 == 0 ? 0 : 2);

class _Fact extends StatelessWidget {
  const _Fact(this.label, this.value, {required this.bg, required this.fg});

  final String label;
  final String value;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: AppText.xs.copyWith(color: fg)),
        Text(
          value,
          style: AppText.base.copyWith(fontWeight: FontWeight.w700, color: fg),
        ),
      ],
    ),
  );
}

/// One unpaid bill and what this payment puts on it.
class _AllocRow extends StatelessWidget {
  const _AllocRow({
    required this.bill,
    required this.amount,
    required this.manual,
    required this.typed,
    required this.onTyped,
  });

  final OpenBill bill;
  final double amount;
  final bool manual;
  final String typed;
  final ValueChanged<String> onTyped;

  @override
  Widget build(BuildContext context) {
    final b = bill.bill;
    final on = amount > 0;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: pickDecoration(on),
      child: Row(
        children: [
          Icon(
            on ? LucideIcons.circleCheck : LucideIcons.circle,
            size: 18,
            color: on ? Tone.accent : Tone.faint,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${b.no}  ·  ${fmtDay(b.at)}',
                  style: AppText.sm.copyWith(
                    fontWeight: FontWeight.w700,
                    color: Tone.ink,
                  ),
                ),
                Text(
                  [
                    if (b.vehicleName.isNotEmpty) b.vehicleName,
                    '${bill.age} days old',
                    'Owes ${formatInr(bill.outstanding)}',
                  ].join(' · '),
                  maxLines: 2,
                  style: AppText.xs.copyWith(color: Tone.muted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (manual)
            SizedBox(
              width: 92,
              child: AppInput(
                label: 'Amount for ${b.no}',
                hideLabel: true,
                numeric: true,
                hint: '0',
                initialValue: typed,
                onChanged: onTyped,
              ),
            )
          else
            Text(
              formatInr(amount),
              style: AppText.sm.copyWith(
                fontWeight: FontWeight.w700,
                color: on ? Tone.ink : Tone.faint,
                fontFeatures: tabular,
              ),
            ),
        ],
      ),
    );
  }
}

// ── Take Advance ────────────────────────────────────────────────────────

class _AdvanceForm extends ChangeNotifier {
  int? customerId;
  String amount = '';
  String mode = 'UPI';
  int ledger = 1;
  String reference = '';
  String note = '';

  void set(void Function() f) {
    f();
    notifyListeners();
  }
}

/// Take Advance: money paid before the work, held for the next bill. The
/// receipt opens after.
Future<void> openTakeAdvance(BuildContext context, WidgetRef ref) async {
  final f = _AdvanceForm();
  final nav = Navigator.of(context);
  final firm = ref.read(garageFirmProvider);
  final done = await showFormSheet<String>(
    context,
    title: 'Take Advance',
    subtitle: 'Money paid before the work, held for the next bill',
    icon: LucideIcons.wallet,
    canvas: true,
    body: (_) => Consumer(
      builder: (context, ref, _) => ListenableBuilder(
        listenable: f,
        builder: (context, _) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FormCard(
              title: 'Customer',
              icon: LucideIcons.user,
              children: [
                _customerField(
                  ref,
                  f.customerId,
                  (v) => f.set(() => f.customerId = v),
                ),
              ],
            ),
            FormCard(
              title: 'Payment',
              icon: LucideIcons.indianRupee,
              children: [
                AppInput(
                  label: 'Advance Amount',
                  required: true,
                  numeric: true,
                  prefixText: '₹ ',
                  hint: '0',
                  initialValue: f.amount,
                  onChanged: (v) => f.set(() => f.amount = v),
                ),
                _gap,
                _ModePicker(
                  value: f.mode,
                  onChanged: (m) => f.set(() => f.mode = m),
                ),
                _gap,
                AppInput(
                  key: ValueKey('ref-${f.mode}'),
                  label: _refLabel(f.mode),
                  hint: 'Optional',
                  initialValue: f.reference,
                  onChanged: (v) => f.reference = v,
                ),
                if (firm.ledgers.length > 1) ...[
                  _gap,
                  AppDropdown<int>(
                    label: 'Received In',
                    icon: LucideIcons.building2,
                    value: f.ledger,
                    options: [
                      for (final l in firm.ledgers)
                        DropOption(
                          l.id,
                          l.name,
                          subtitle: l.bank['bankName'] ?? '',
                        ),
                    ],
                    onChanged: (v) => f.set(() => f.ledger = v),
                  ),
                ],
                _gap,
                AppInput(
                  label: "What It's For",
                  maxLines: 3,
                  hint: 'e.g. Clutch kit to be ordered',
                  initialValue: f.note,
                  onChanged: (v) => f.note = v,
                ),
              ],
            ),
          ],
        ),
      ),
    ),
    footer: (sheet) => Consumer(
      builder: (context, ref, _) => ListenableBuilder(
        listenable: f,
        builder: (context, _) {
          final amt = _num(f.amount);
          final ready = f.customerId != null && amt > 0;
          return _footer(
            sheet,
            ready: ready,
            hint: ready
                ? 'Ready to save'
                : f.customerId == null
                ? 'Pick the customer'
                : 'Enter the amount',
            label: amt > 0 ? 'Take ${formatInr(amt)}' : 'Take Advance',
            icon: LucideIcons.wallet,
            onSubmit: () async {
              final Advance a;
              if (ref.read(garageApiProvider) != null) {
                try {
                  a = await ref
                      .read(billsServer)
                      .takeAdvance(
                        customerId: f.customerId!,
                        amount: amt,
                        mode: f.mode,
                        ledger: f.ledger,
                        reference: f.reference.trim(),
                        note: f.note.trim(),
                      );
                } on Object catch (e) {
                  if (sheet.mounted) toast(sheet, apiError(e));
                  return;
                }
              } else {
                a = ref
                    .read(paymentsStore.notifier)
                    .takeAdvance(
                      customerId: f.customerId!,
                      amount: amt,
                      mode: f.mode,
                      ledger: f.ledger,
                      reference: f.reference.trim(),
                      note: f.note.trim(),
                    );
              }
              if (!sheet.mounted) return;
              toast(
                sheet,
                'Advance ${formatInr(amt)} received · ${a.no}. It will be '
                "used on this customer's next bill",
              );
              Navigator.of(sheet).pop(a.no);
            },
          );
        },
      ),
    ),
  );
  f.dispose();
  if (done == null) return;
  final after = nav.context;
  if (after.mounted) openMoneyReceipt(after, ref, receiptNo: done);
}

// ── Refund Advance ──────────────────────────────────────────────────────

/// Refund Advance: pays back what is left on an advance, or part of it.
Future<void> openRefundAdvance(
  BuildContext context,
  WidgetRef ref,
  Advance a,
) async {
  final customer = ref.read(customersStore).customer(a.customerId);
  var amount = _plain(a.left);
  var mode = a.mode == 'Credit Note' ? 'Cash' : a.mode;
  var reason = '';
  var reference = '';
  final changed = ValueNotifier(0);
  void set(void Function() f) {
    f();
    changed.value++;
  }

  await showFormSheet<void>(
    context,
    title: 'Refund Advance',
    subtitle: '${a.no} · ${customer?.name ?? ''}',
    icon: LucideIcons.undo2,
    canvas: true,
    body: (_) => ValueListenableBuilder(
      valueListenable: changed,
      builder: (context, _, _) {
        final amt = _num(amount);
        return FormCard(
          title: 'Refund',
          icon: LucideIcons.undo2,
          children: [
            _box(
              'Advance ${formatInr(a.amount)} · Used ${formatInr(a.used)} · '
              'Left ${formatInr(a.left)}',
              good: false,
            ),
            _gap,
            AppInput(
              label: 'Refund Amount',
              required: true,
              numeric: true,
              prefixText: '₹ ',
              initialValue: amount,
              error: amt > a.left + 0.001
                  ? 'Only ${formatInr(a.left)} is left'
                  : null,
              onChanged: (v) => set(() => amount = v),
            ),
            _gap,
            _ModePicker(value: mode, onChanged: (m) => set(() => mode = m)),
            _gap,
            AppInput(
              key: ValueKey('ref-$mode'),
              label: _refLabel(mode),
              hint: 'Optional',
              initialValue: reference,
              onChanged: (v) => reference = v,
            ),
            _gap,
            AppInput(
              label: 'Reason',
              required: true,
              maxLines: 3,
              hint: 'e.g. Customer cancelled the job',
              initialValue: reason,
              onChanged: (v) => set(() => reason = v),
            ),
          ],
        );
      },
    ),
    footer: (sheet) => ValueListenableBuilder(
      valueListenable: changed,
      builder: (context, _, _) {
        final amt = _num(amount);
        final tooMuch = amt > a.left + 0.001;
        final ready = amt > 0 && !tooMuch && reason.trim().isNotEmpty;
        return _footer(
          sheet,
          ready: ready,
          hint: ready
              ? 'Ready to refund'
              : tooMuch
              ? 'Only ${formatInr(a.left)} is left'
              : amt <= 0
              ? 'Enter the amount'
              : 'Add a reason',
          label: amt > 0 ? 'Refund ${formatInr(amt)}' : 'Refund',
          icon: LucideIcons.undo2,
          onSubmit: () async {
            final Refund f;
            if (ref.read(garageApiProvider) != null) {
              try {
                f = await ref
                    .read(billsServer)
                    .refundAdvance(
                      a,
                      amt,
                      mode,
                      reason.trim(),
                      reference: reference.trim(),
                    );
              } on Object catch (e) {
                if (sheet.mounted) toast(sheet, apiError(e));
                return;
              }
            } else {
              f = ref
                  .read(paymentsStore.notifier)
                  .refundAdvance(
                    a,
                    amt,
                    mode,
                    reason.trim(),
                    reference: reference.trim(),
                  );
            }
            if (!sheet.mounted) return;
            toast(sheet, '${formatInr(amt)} refunded · ${f.no}');
            Navigator.of(sheet).pop();
          },
        );
      },
    ),
  );
  changed.dispose();
}

/// Pays customer [customerId]'s open bills from their advances, oldest
/// first: on the server in a real session. What was used, or null when the
/// server refused (the reason is shown).
Future<double?> payFromAdvance(
  BuildContext context,
  WidgetRef ref,
  int customerId, {
  DateTime? at,
}) async {
  if (ref.read(garageApiProvider) == null) {
    return ref
        .read(paymentsStore.notifier)
        .applyAdvances(ref.read(garageBillsProvider), customerId, at: at);
  }
  try {
    return await ref.read(billsServer).payFromAdvances(customerId);
  } on Object catch (e) {
    if (context.mounted) toast(context, apiError(e));
    return null;
  }
}

// ── Receipt ─────────────────────────────────────────────────────────────

String _kindTitle(MoneyKind k) => switch (k) {
  MoneyKind.payment => 'Payment Receipt',
  MoneyKind.advance => 'Advance Receipt',
  MoneyKind.refund => 'Refund Voucher',
  MoneyKind.adjusted => 'Advance Adjusted',
};

/// A receipt, by [row] or by number (the first row with it).
void openMoneyReceipt(
  BuildContext context,
  WidgetRef ref, {
  MoneyRow? row,
  String? receiptNo,
}) {
  final r =
      row ??
      ref.read(moneyRowsProvider).where((x) => x.no == receiptNo).firstOrNull;
  if (r == null) return;
  final firm = ref.read(garageFirmProvider);
  final ledger = firm.ledger(r.ledger);
  final out = r.kind == MoneyKind.refund;
  final details = <(String, String, VoidCallback?)>[
    (out ? 'Paid To' : 'From', r.customer, null),
    if (r.phone.isNotEmpty) ('Mobile', r.phone, null),
    if (r.vehicle.isNotEmpty || r.plate.isNotEmpty)
      (
        'Vehicle',
        [r.vehicle, r.plate].where((x) => x.isNotEmpty).join(' · '),
        null,
      ),
    (
      'Against',
      r.against,
      r.billId == null || r.kind == MoneyKind.refund
          ? null
          : () => openInvoiceView(context, r.billId!, number: r.against),
    ),
    if (r.reference.isNotEmpty) ('Reference', r.reference, null),
    ('Received In', '${ledger.name} · ${ledger.gst ? 'GST' : 'No GST'}', null),
    if (r.note.isNotEmpty) ('Note', r.note, null),
  ];
  showFormSheet<void>(
    context,
    title: _kindTitle(r.kind),
    subtitle: '${r.no} · ${fmtDay(r.at)}, ${fmtClock(r.at)}',
    icon: LucideIcons.receipt,
    tall: false,
    body: (_) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: out ? Tone.negativeWash : const Color(0xFFECFDF3),
              shape: BoxShape.circle,
            ),
            child: Icon(
              modeIcon(r.mode),
              size: 24,
              color: out ? Tone.negative : const Color(0xFF067647),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          '${out ? '− ' : ''}${formatInr(r.value)}',
          textAlign: TextAlign.center,
          style: AppText.xxl.copyWith(
            fontSize: 30,
            fontWeight: FontWeight.w800,
            color: out ? Tone.negative : Tone.ink,
            fontFeatures: tabular,
          ),
        ),
        Text(
          r.kind == MoneyKind.adjusted
              ? 'Set against the bill from an advance'
              : '${out ? 'Paid out' : 'Received'} by ${r.mode}',
          textAlign: TextAlign.center,
          style: AppText.sm.copyWith(color: Tone.muted),
        ),
        const SizedBox(height: 18),
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Tone.hairline),
          ),
          child: Column(
            children: [
              for (final (i, (k, v, tap)) in details.indexed)
                InkWell(
                  onTap: tap,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                    decoration: BoxDecoration(
                      border: i == 0
                          ? null
                          : const Border(top: BorderSide(color: Tone.hairline)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 96,
                          child: Text(
                            k,
                            style: AppText.sm.copyWith(color: Tone.muted),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            v,
                            textAlign: TextAlign.right,
                            style: AppText.sm.copyWith(
                              fontWeight: FontWeight.w600,
                              color: tap == null ? Tone.ink : Tone.accent,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
    footer: (sheet) => Row(
      children: [
        Expanded(
          child: AppButton.negative(
            label: 'WhatsApp',
            icon: LucideIcons.messageCircle,
            expand: true,
            onPressed: () => sendOnWhatsApp(
              sheet,
              ref,
              phone: r.phone,
              text: _receiptMessage(r, ledger.name),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: AppButton.positive(
            label: 'Preview',
            icon: LucideIcons.fileText,
            expand: true,
            onPressed: () => openPdf(sheet, garageMoneyPdfUrl(r), title: r.no),
          ),
        ),
      ],
    ),
  );
}

String _receiptMessage(MoneyRow r, String business) =>
    r.kind == MoneyKind.refund
    ? 'Hi ${r.customer}, we have refunded ${formatInr(r.value)} by ${r.mode} '
          '(${r.no}). – $business'
    : 'Hi ${r.customer}, thank you! We received ${formatInr(r.value)} by '
          '${r.mode} against ${r.against}. Receipt ${r.no}, ${fmtDay(r.at)}. '
          '– $business';

/// Opens WhatsApp with [text] to [phone]; without WhatsApp (or before the
/// app is rebuilt with link support) the message is copied instead.
Future<void> sendOnWhatsApp(
  BuildContext context,
  WidgetRef ref, {
  required String phone,
  required String text,
}) async {
  final digits = phone.replaceAll(RegExp(r'\D'), '');
  if (digits.length < 10) {
    toast(context, 'No mobile number for this customer');
    return;
  }
  final to = digits.substring(digits.length - 10);
  final opened = await ref
      .read(pdfToolsProvider)
      .openLink('https://wa.me/91$to?text=${Uri.encodeComponent(text)}');
  if (opened || !context.mounted) return;
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) {
    toast(context, "Couldn't open WhatsApp. The message is copied.");
  }
}

/// The dues reminder (`remind`): what is pending, bill by bill, and a UPI
/// link to pay.
String duesReminder(CustomerDue d, WidgetRef ref) {
  final firm = ref.read(garageFirmProvider);
  final ledger = firm.ledger(1);
  final upi = ledger.bank['upi'] ?? '';
  final bills = d.bills.map((b) => b.bill.no).join(', ');
  final link = upi.isEmpty
      ? ''
      : 'upi://pay?pa=${Uri.encodeComponent(upi)}'
            '&pn=${Uri.encodeComponent(ledger.name)}'
            '&am=${d.total.toStringAsFixed(2)}&cu=INR'
            '&tn=${Uri.encodeComponent(bills)}';
  final lines = d.bills
      .map(
        (b) =>
            '• ${b.bill.no} (${fmtDay(b.bill.at)}): '
            '${formatInr(b.outstanding)}',
      )
      .join('\n');
  return 'Hi ${d.customer}, a gentle reminder that ${formatInr(d.total)} is '
      'pending at ${ledger.name}:\n$lines'
      '${link.isEmpty ? '' : '\n\nPay by UPI: $link'}\n\nThank you!';
}
