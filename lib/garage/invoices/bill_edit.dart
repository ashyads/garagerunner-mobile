import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/auth/auth_store.dart';
import '../../features/checkout/checkout_api.dart'
    as co
    show AppointmentBill, BillLine;
import '../../features/checkout/checkout_store.dart';
import '../../features/invoices/invoices_api.dart'
    show
        InvoiceEditChange,
        InvoiceEditEntity,
        InvoiceEditPreview,
        InvoiceEditRecord;
import '../checkout/garage_checkout.dart'
    show garageCheckoutSeed, labourItemBase;
import '../data/garage_models.dart' show formatInr;
import '../inventory/inventory_data.dart' show inventoryStore, partItemId;
import '../payments/garage_payments.dart' show paymentsStore;
import '../returns/garage_returns.dart' show GarageReturns, garageReturnsStore;
import '../services/services_data.dart' show servicesStore;
import '../data/garage_api.dart' show garageApiProvider;
import 'bills_api.dart';
import 'garage_invoices.dart';

// Edit Invoice on the workshop's own bills, as Furcrew's checkout edits an
// invoice: the saved bill opens in checkout, read-only until Edit Invoice;
// Update Invoice saves it under the same number, puts back the stock the
// old lines took and takes it again for the new ones, and keeps an entry
// in the edit history. Kept on the phone until the backend is in.

double _r2(num x) => (x * 100).roundToDouble() / 100;

/// Why bill [b] can't be edited, or null when it can. The rules for showing
/// Edit Invoice (with the staff member's "edit invoices" permission):
/// - a return already recorded against the bill (its stock and money
///   moved) keeps it as it is; further changes go through Returns.
String? editBlockOf(GarageBill b, GarageReturns returns) {
  final returned = returns.client.any(
    (r) =>
        (r['invoiceId'] as num?)?.toInt() == b.id && r['status'] != 'CANCELLED',
  );
  if (returned) {
    return 'A return is recorded against this invoice, so it can no longer '
        'be edited. Record further changes as a return.';
  }
  return null;
}

/// Each bill's saved edits, newest first.
class BillHistory extends Notifier<Map<int, List<InvoiceEditRecord>>> {
  @override
  Map<int, List<InvoiceEditRecord>> build() => const {};

  void add(int billId, InvoiceEditRecord r) => state = {
    ...state,
    billId: [r, ...?state[billId]],
  };
}

final billHistoryStore =
    NotifierProvider<BillHistory, Map<int, List<InvoiceEditRecord>>>(
      BillHistory.new,
    );

typedef _Plan = ({
  GarageBill old,
  List<InvoiceEditChange> changes,
  List<InvoiceEditEntity> entities,
  Map<int, double> collect,
  Map<int, double> due,
});

/// Opens, reviews and saves edits of the workshop's bills.
class BillEditor {
  BillEditor(this.ref);

  final Ref ref;

  GarageBillsStore get _store => ref.read(garageBillsStore.notifier);

  /// The bill as the lists show it (with payments recorded later).
  GarageBill? _current(int id) =>
      ref.read(garageBillsProvider).where((b) => b.id == id).firstOrNull;

  /// Why bill [id] can't be edited now, or null.
  String? blockOf(int id) {
    final b = _current(id);
    if (b == null) return 'This invoice could not be found.';
    return editBlockOf(b, ref.read(garageReturnsStore));
  }

  /// Bill [id] laid out as a checkout form.
  SeedInvoiceEdit? load(int id) {
    final b = _current(id);
    if (b == null) return null;
    final seed = ref.read(garageCheckoutSeed);
    final inv = ref.read(inventoryStore);
    final services = ref.read(servicesStore);
    final staff = {for (final x in seed.staff) x.name: x.id};
    final server = ref.read(garageApiProvider) == null
        ? null
        : ref.read(serverBillingProvider).value;
    int? itemOf(BillLine l) {
      if (server != null) return server.itemIdOf(l.itemId);
      if (l.product) {
        final p = inv.product(l.itemId);
        return p == null ? null : partItemId(p);
      }
      final at = services.indexWhere((x) => '${x['id']}' == l.itemId);
      return at < 0 ? null : labourItemBase + at;
    }

    // A part that came off one batch stays on it.
    int? batchOf(BillLine l) {
      if (l.batches.length != 1) return null;
      final batch = inv.batch(l.batches.single.batchId);
      return batch == null ? null : inv.keyOf(batch);
    }

    final shares = b.shares;
    final advance = <int, double>{};
    for (final p in b.payments) {
      if (p.fromAdvance.isEmpty && p.mode != 'Advance') continue;
      final l = p.ledger ?? shares.first.id;
      advance[l] = _r2((advance[l] ?? 0) + p.amount);
    }
    final day = b.at;
    return SeedInvoiceEdit(
      workshopUse: b.channel == 'Workshop Use',
      bill: co.AppointmentBill(
        customer: seed.customers
            .where((c) => c.id == '${b.customerId}')
            .firstOrNull,
        petId: b.vehicleId,
        channel: b.channel,
        visitDate: b.at,
        notes: b.notes,
        staff: seed.staff,
        lines: [
          for (final l in b.lines)
            co.BillLine(
              type: l.product ? ItemType.product : ItemType.service,
              name: l.name,
              qty: l.qty,
              rate: l.rate,
              mrp: l.mrp,
              discount: l.discount,
              discountType: l.pct
                  ? DiscountType.percentage
                  : DiscountType.fixed,
              gst: l.gst,
              hsn: l.hsn,
              ledgerId: l.ledger,
              staffId: staff[l.mechanic],
              itemId: itemOf(l),
              batchId: batchOf(l),
            ),
        ],
      ),
      editing: InvoiceEditing(
        invoiceId: b.id,
        number: b.no,
        draft: b.draft,
        paid: {
          for (final s in shares)
            if (s.paid - (advance[s.id] ?? 0) > 0.004)
              s.id: _r2(s.paid - (advance[s.id] ?? 0)),
        },
        advance: advance,
        priorDue: b.balance,
        issueDay:
            '${day.year}-${'${day.month}'.padLeft(2, '0')}-'
            '${'${day.day}'.padLeft(2, '0')}',
      ),
      discountByLedger: {
        for (final s in shares)
          if (s.discount > 0) s.id: s.discount,
      },
      dueByLedger: {
        for (final s in shares)
          if (s.due > 0) s.id: s.due,
      },
    );
  }

  /// What saving form [s] over bill [id] would do: the changes, each
  /// entity's figures, and what is collected now or left due.
  _Plan? _plan(int id, CheckoutState s) {
    final old = _current(id);
    if (old == null) return null;
    final collect = <int, double>{};
    final due = <int, double>{};
    for (final c in s.calcs) {
      // What isn't collected now stays due, as on Furcrew's edit.
      final now = math.min(c.remainder, s.collectedOf(c));
      collect[c.ledger.id] = _r2(now);
      due[c.ledger.id] = _r2(c.due + c.remainder - now);
    }
    final before = {for (final x in old.shares) x.id: x};
    final lines = _store.linesOf(s, const []);
    final discount = _r2(s.calcs.fold(0.0, (a, c) => a + c.discountShare));
    final grand = _r2(lines.fold(0.0, (a, l) => a + l.total) - discount);
    return (
      old: old,
      changes: _changes(old, lines, s, discount, grand),
      entities: [
        for (final c in s.calcs)
          if (c.billed || (before[c.ledger.id]?.total ?? 0) > 0)
            InvoiceEditEntity(
              id: c.ledger.id,
              name: c.ledger.name,
              previousTotal: before[c.ledger.id]?.afterDiscount ?? 0,
              total: c.total,
              advanceApplied: c.advance,
              paymentsKept: c.paid,
              newPayment: collect[c.ledger.id] ?? 0,
              due: due[c.ledger.id] ?? 0,
              excess: c.excess,
            ),
      ],
      collect: collect,
      due: due,
    );
  }

  /// The review before saving: unchanged; money paid beyond the new total
  /// to give back; or null when it can be saved as it is.
  InvoiceEditPreview? review(int id, CheckoutState s) {
    final plan = _plan(id, s);
    if (plan == null) return null;
    final excess = plan.entities.any((e) => e.excess > 0.005);
    final collected = plan.collect.values.any((x) => x > 0.004);
    if (plan.changes.isEmpty && !excess && !collected) {
      return const InvoiceEditPreview(
        version: '',
        fingerprint: '',
        changeCategory: 'NONE',
      );
    }
    if (!excess) return null;
    return InvoiceEditPreview(
      version: '',
      fingerprint: '',
      validationMessages: const [
        'More was paid earlier than the new total. Choose how to give the '
            'difference back.',
      ],
      entities: plan.entities,
      changes: plan.changes,
    );
  }

  /// Saves form [s] over bill [id]; the reason when it can't.
  FutureOr<String?> save(
    int id,
    CheckoutState s, {
    required bool draft,
    List<Map<String, dynamic>> excess = const [],
  }) {
    final current = _current(id);
    final kept = _store.saved(id);
    if (current == null || kept == null) {
      return 'This invoice could not be found.';
    }
    if (editBlockOf(current, ref.read(garageReturnsStore)) case final b?) {
      return b;
    }
    if (ref.read(garageApiProvider) != null) {
      return _saveOnServer(kept, s, draft: draft);
    }
    // A draft is finished (or saved again) like a new bill, under its own
    // number; drafts have no edit history.
    if (kept.draft) {
      _store.replace(
        _store.billFrom(s, draft: draft, id: kept.id, no: kept.no),
      );
      return null;
    }

    final plan = _plan(id, s)!;
    final choice = {
      for (final x in excess)
        (x['billingEntityId'] as num).toInt(): '${x['disposition']}',
    };
    final over = [
      for (final e in plan.entities)
        if (e.excess > 0.005) e,
    ];
    if (over.any((e) => choice[e.id] == null)) {
      return 'Choose how to give back the money paid beyond the new total.';
    }

    // The old lines give their stock back; the new ones take it again.
    final inv = ref.read(inventoryStore.notifier);
    for (final l in kept.lines) {
      for (final b in l.batches) {
        inv.adjustBatch(b.batchId, b.qty);
      }
    }
    final taken = _store.takeStock(s);
    final now = DateTime.now();
    final modes = {for (final m in s.paymentModes) m.id: m.label};
    final probe = _store.billFrom(
      s,
      draft: true,
      id: kept.id,
      no: kept.no,
      at: kept.at,
    );
    final payments = <BillPayment>[
      ...kept.payments,
      for (final c in s.calcs)
        if ((plan.collect[c.ledger.id] ?? 0) > 0.004)
          for (final e in s.sharesOf(c).entries)
            if (e.value > 0.004)
              BillPayment(
                modes[e.key] ?? 'Cash',
                _r2(e.value),
                ledger: c.ledger.id,
                at: now,
              ),
      for (final e in over)
        BillPayment(
          choice[e.id] == 'CLIENT_ADVANCE' ? 'To Advance' : 'Refund',
          -e.excess,
          ledger: e.id,
          at: now,
          note: 'Paid beyond the edited total',
        ),
    ];
    final pays = ref.read(paymentsStore.notifier);
    for (final e in over) {
      if (choice[e.id] == 'CLIENT_ADVANCE' && probe.customerId != null) {
        pays.takeAdvance(
          customerId: probe.customerId!,
          amount: e.excess,
          mode: 'Invoice Edit',
          ledger: e.id,
          note: 'Paid beyond edited invoice #${kept.no}',
        );
      } else {
        pays.recordRefund(
          customerId: probe.customerId,
          amount: e.excess,
          ledger: e.id,
          reason: 'Paid beyond edited invoice',
          against: kept.no,
        );
      }
    }
    _store.replace(
      GarageBill(
        id: kept.id,
        no: kept.no,
        at: kept.at,
        channel: probe.channel,
        customerId: probe.customerId,
        vehicleId: probe.vehicleId,
        customerName: probe.customerName,
        customerPhone: probe.customerPhone,
        vehicleName: probe.vehicleName,
        vehiclePlate: probe.vehiclePlate,
        vehicleType: probe.vehicleType,
        lines: _store.linesOf(s, taken),
        overallDiscount: probe.overallDiscount,
        due: _r2(plan.due.values.fold(0.0, (a, b) => a + b)),
        payments: payments,
        notes: s.notes,
      ),
    );
    final history = ref.read(billHistoryStore);
    ref
        .read(billHistoryStore.notifier)
        .add(
          id,
          InvoiceEditRecord(
            id: (history[id]?.length ?? 0) + 1,
            method: 'EDIT_IN_PLACE',
            reason: 'Invoice updated through checkout',
            actorName: ref.read(authStore).user?.name ?? '',
            postedAt: now,
            changes: plan.changes,
            entities: [
              for (final e in plan.entities)
                InvoiceEditEntity(
                  id: e.id,
                  name: e.name,
                  previousTotal: e.previousTotal,
                  total: e.total,
                  advanceApplied: e.advanceApplied,
                  paymentsKept: e.paymentsKept,
                  newPayment: e.newPayment,
                  due: e.due,
                  excess: e.excess,
                  disposition: choice[e.id],
                ),
            ],
          ),
        );
    return null;
  }
}

extension on BillEditor {
  /// A real session: the edit goes to the server, with the money taken
  /// now (a draft's payments when it's finished, else what's collected).
  Future<String?> _saveOnServer(
    GarageBill kept,
    CheckoutState s, {
    required bool draft,
  }) async {
    final now = DateTime.now();
    final modes = {for (final m in s.paymentModes) m.id: m.label};
    GarageBill bill;
    List<BillPayment> payments;
    if (kept.draft) {
      bill = _store.billFrom(
        s,
        draft: draft,
        id: kept.id,
        no: kept.no,
        stock: false,
      );
      payments = bill.payments;
    } else {
      final plan = _plan(kept.id, s)!;
      final probe = _store.billFrom(
        s,
        draft: true,
        id: kept.id,
        no: kept.no,
        stock: false,
      );
      bill = GarageBill(
        id: kept.id,
        no: kept.no,
        at: kept.at,
        channel: probe.channel,
        customerId: probe.customerId,
        vehicleId: probe.vehicleId,
        lines: probe.lines,
        overallDiscount: probe.overallDiscount,
        due: _r2(plan.due.values.fold(0.0, (a, b) => a + b)),
        notes: s.notes,
      );
      payments = [
        for (final c in s.calcs)
          if ((plan.collect[c.ledger.id] ?? 0) > 0.004)
            for (final e in s.sharesOf(c).entries)
              if (e.value > 0.004)
                BillPayment(
                  modes[e.key] ?? 'Cash',
                  _r2(e.value),
                  ledger: c.ledger.id,
                  at: now,
                ),
      ];
    }
    try {
      await ref
          .read(billsServer)
          .editBill(
            kept.no,
            bill,
            wasDraft: kept.draft,
            draft: draft,
            payments: payments,
          );
      return null;
    } on Object catch (e) {
      return apiError(e);
    }
  }
}

final billEditor = Provider<BillEditor>(BillEditor.new);

/// What changed between bill [old] and the new [lines], line by line.
List<InvoiceEditChange> _changes(
  GarageBill old,
  List<BillLine> lines,
  CheckoutState s,
  double discount,
  double grand,
) {
  String q(double x) =>
      x == x.roundToDouble() ? '${x.toInt()}' : x.toStringAsFixed(2);
  String line(BillLine l) => '${l.name} × ${q(l.qty)} · ${formatInr(l.total)}';
  final out = <InvoiceEditChange>[];
  final after = {for (final l in lines) l.name: l};
  final before = {for (final l in old.lines) l.name: l};
  for (final l in old.lines) {
    if (!after.containsKey(l.name)) {
      out.add((label: 'Removed', before: line(l), after: ''));
    }
  }
  for (final l in lines) {
    final b = before[l.name];
    if (b == null) {
      out.add((label: 'Added', before: '', after: line(l)));
      continue;
    }
    if ((b.qty - l.qty).abs() > 0.001 || (b.total - l.total).abs() > 0.005) {
      out.add((label: 'Changed', before: line(b), after: line(l)));
    }
    if (b.mechanic != l.mechanic) {
      out.add((
        label: 'Mechanic · ${l.name}',
        before: b.mechanic,
        after: l.mechanic,
      ));
    }
  }
  if ((old.overallDiscount - discount).abs() > 0.005) {
    out.add((
      label: 'Discount',
      before: formatInr(old.overallDiscount),
      after: formatInr(discount),
    ));
  }
  final vehicle = s.customer?.pets
      .where((p) => p.id == s.petId)
      .firstOrNull
      ?.name;
  if (old.vehicleId != s.petId) {
    out.add((label: 'Vehicle', before: old.vehicleName, after: vehicle ?? ''));
  }
  final channel = s.isClinic ? 'Workshop Use' : s.channel;
  if (old.channel != channel) {
    out.add((label: 'Channel', before: old.channel, after: channel));
  }
  if (old.notes.trim() != s.notes.trim()) {
    out.add((label: 'Notes', before: old.notes.trim(), after: s.notes.trim()));
  }
  if ((old.grand - grand).abs() > 0.005) {
    out.add((
      label: 'Total',
      before: formatInr(old.grand),
      after: formatInr(grand),
    ));
  }
  return out;
}
