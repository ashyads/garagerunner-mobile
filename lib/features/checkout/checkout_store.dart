import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Port of the web Checkout V2 (`store/useCheckoutV2Store.ts` and the
/// money logic in `PaymentCommandCenter.tsx`). Mock clients, catalog and
/// billing entities until the APIs are wired (`fetchTaxSetup`, customers,
/// catalog search, due invoices, lab requests, invoice generation).

const anonymousId = 'anonymous';

/// Discount / due targets besides a ledger id (as a string).
const targetSplit = 'split';
const targetCustom = 'custom';
const targetBoth = 'both';

enum BillingMode { client, clinic }

enum ItemType { product, service }

enum DiscountType { fixed, percentage }

enum FurrCrewStatus { idle, sent, paid }

/// `AppointmentChannelLabels` in `lib/content.tsx`.
const channels = ['Walk In', 'Call', 'FurrCrew', 'Social Media'];

/// Rounds to paise (`checkoutMoney`).
double money(double v) => (v * 100).roundToDouble() / 100;

/// `splitCheckoutAmount`: equal shares, capped, leftovers redistributed,
/// odd paise to the lowest ids.
Map<int, double> splitEqual(double amount, Map<int, double> caps) {
  final ids = caps.keys.toList()..sort();
  final cap = {
    for (final id in ids) id: math.max(0, (caps[id]! * 100).round()),
  };
  final share = {for (final id in ids) id: 0};
  var remaining = math.max(0, (amount * 100).round());
  var open = ids.where((id) => cap[id]! > 0).toList();
  while (remaining > 0 && open.isNotEmpty) {
    final base = remaining ~/ open.length;
    final extra = remaining % open.length;
    for (var i = 0; i < open.length; i++) {
      final id = open[i];
      final take = math.min(cap[id]! - share[id]!, base + (i < extra ? 1 : 0));
      share[id] = share[id]! + take;
      remaining -= take;
    }
    open = open.where((id) => share[id]! < cap[id]!).toList();
  }
  return {for (final id in ids) id: share[id]! / 100};
}

/// `allocateCheckoutAmount`: proportional to [weights], in paise.
Map<int, double> allocateProportional(double amount, Map<int, double> weights) {
  final ids = weights.keys.toList()..sort();
  final w = {
    for (final id in ids) id: math.max(0, (weights[id]! * 100).round()),
  };
  final total = w.values.fold(0, (a, b) => a + b);
  final requested = math.min(math.max(0, (amount * 100).round()), total);
  final out = {
    for (final id in ids) id: total == 0 ? 0 : requested * w[id]! ~/ total,
  };
  var rem = requested - out.values.fold(0, (a, b) => a + b);
  for (final id in ids) {
    if (rem > 0 && out[id]! < w[id]!) {
      out[id] = out[id]! + 1;
      rem--;
    }
  }
  return {for (final id in ids) id: out[id]! / 100};
}

class Pet {
  const Pet(this.id, this.name, this.breed, this.age);
  final int id;
  final String name;
  final String breed;
  final String age;
}

/// An unpaid earlier invoice (`DueInvoicesDrawerV2`).
class DueInvoice {
  const DueInvoice({
    required this.id,
    required this.number,
    required this.date,
    required this.balanceDue,
    this.petName,
    this.bookingNumber,
  });
  final int id;
  final String number;
  final DateTime date;
  final double balanceDue;
  final String? petName;
  final String? bookingNumber;
}

/// A completed, unbilled lab request (`LabRequestsDrawerV2`).
class LabRequest {
  const LabRequest({
    required this.id,
    required this.number,
    required this.status,
    required this.completedAt,
    required this.services,
  });
  final int id;
  final String number;
  final String status;
  final DateTime completedAt;
  final List<(String, double)> services;

  double get total => services.fold(0, (s, x) => s + x.$2);
}

class Customer {
  const Customer({
    required this.id,
    required this.name,
    required this.phone,
    this.email = '',
    this.pets = const [],
    this.advance = 0,
    this.isAppUser = false,
    this.prepaid = 0,
    this.dueInvoices = const [],
    this.labRequests = const [],
  });

  final String id;
  final String name;
  final String phone;
  final String email;
  final List<Pet> pets;
  final double advance;

  /// Uses the FurrCrew app; can pay from it and may have prepaid.
  final bool isAppUser;
  final double prepaid;
  final List<DueInvoice> dueInvoices;
  final List<LabRequest> labRequests;

  double get due => dueInvoices.fold(0, (s, i) => s + i.balanceDue);

  String get phoneDisplay => phone.length == 10
      ? '+91 ${phone.substring(0, 5)} ${phone.substring(5)}'
      : phone;
}

/// A billing entity / tax account (`LedgerCard` entity).
class Ledger {
  const Ledger(this.id, this.name, this.isGst);
  final int id;
  final String name;
  final bool isGst;

  String get title => '$name · ${isGst ? 'Taxable Ledger' : 'Exempt Ledger'}';
  String get subtitle => isGst
      ? 'For taxable products and services'
      : 'For exempt consultations and services';
}

class CatalogItem {
  const CatalogItem({
    required this.name,
    required this.type,
    required this.mrp,
    this.gst = 0,
    this.hsn = '',
    this.stock,
    this.unit = 'unit',
    this.unitsPerPack = 1,
    this.packUnit = 'pack',
  });

  final String name;
  final ItemType type;

  /// Per dispense unit.
  final double mrp;
  final double gst;
  final String hsn;
  final int? stock;
  final String unit;
  final int unitsPerPack;
  final String packUnit;
}

class StaffOption {
  const StaffOption(this.id, this.name);
  final int id;
  final String name;
}

class PaymentMode {
  const PaymentMode(this.id, this.label);
  final int id;
  final String label;
}

class CartItem {
  const CartItem({
    required this.id,
    required this.ledgerId,
    required this.type,
    required this.name,
    this.qty = 1,
    this.unitMrp = 0,
    this.rate = 0,
    this.discount = 0,
    this.discountType = DiscountType.fixed,
    this.gst = 0,
    this.hsn = '',
    this.stock,
    this.unit = 'unit',
    this.unitsPerPack = 1,
    this.packUnit = 'pack',
    this.byPack = false,
    this.staffId,
    this.labRequestId,
  });

  final String id;
  final int ledgerId;
  final ItemType type;
  final String name;
  final double qty;

  /// MRP of one dispense unit.
  final double unitMrp;

  /// Price of one selected unit (pack or unit).
  final double rate;
  final double discount;
  final DiscountType discountType;
  final double gst;
  final String hsn;
  final int? stock;
  final String unit;
  final int unitsPerPack;
  final String packUnit;
  final bool byPack;
  final int? staffId;
  final int? labRequestId;

  bool get hasPacks => type == ItemType.product && unitsPerPack > 1;
  double get mrp => byPack ? unitMrp * unitsPerPack : unitMrp;
  bool get aboveMrp => type != ItemType.service && rate > mrp + 0.004;
  String get unitLabel => byPack ? packUnit : unit;
  int? get stockInUnit =>
      stock == null ? null : (byPack ? stock! ~/ unitsPerPack : stock);

  double get gross => math.max(0, qty * rate);

  double get discountAmount {
    final d = discountType == DiscountType.fixed
        ? discount
        : gross * discount / 100;
    return d.clamp(0, gross).toDouble();
  }

  /// Line total, tax inclusive.
  double get total => gross - discountAmount;

  double gstAmount(bool isGstLedger) =>
      isGstLedger ? total * gst / (100 + gst) : 0;

  double net(bool isGstLedger) => total - gstAmount(isGstLedger);

  CartItem copyWith({
    double? qty,
    double? rate,
    double? discount,
    DiscountType? discountType,
    int? Function()? staffId,
    int? ledgerId,
    bool? byPack,
  }) => CartItem(
    id: id,
    ledgerId: ledgerId ?? this.ledgerId,
    type: type,
    name: name,
    qty: qty ?? this.qty,
    unitMrp: unitMrp,
    rate: rate ?? this.rate,
    discount: discount ?? this.discount,
    discountType: discountType ?? this.discountType,
    gst: gst,
    hsn: hsn,
    stock: stock,
    unit: unit,
    unitsPerPack: unitsPerPack,
    packUnit: packUnit,
    byPack: byPack ?? this.byPack,
    staffId: staffId == null ? this.staffId : staffId(),
    labRequestId: labRequestId,
  );
}

/// Money for one ledger, every step of the web's `finalPayments`.
class LedgerCalc {
  const LedgerCalc({
    required this.ledger,
    required this.payable,
    required this.net,
    required this.discountShare,
    required this.due,
    required this.pastDue,
    required this.prepaid,
    required this.advance,
    required this.furrcrewCover,
  });

  final Ledger ledger;

  /// Item totals before the overall discount.
  final double payable;
  final double net;
  final double discountShare;

  /// Left unpaid on this invoice.
  final double due;

  /// Earlier invoices' dues collected now.
  final double pastDue;

  /// FurrCrew app prepayment.
  final double prepaid;

  /// Client advance / credit applied.
  final double advance;

  /// Paid through a FurrCrew payment request.
  final double furrcrewCover;

  double get gst => payable - net;
  double get total => math.max(0, money(payable - discountShare));

  /// To pay before advance (the payment card amount).
  double get toPay => math.max(0, money(total + pastDue - due - prepaid));

  /// Still to collect at the desk.
  double get remainder => math.max(0, money(toPay - advance - furrcrewCover));

  bool get billed => payable > 0 || pastDue > 0;
}

class CheckoutState {
  const CheckoutState({
    required this.customers,
    required this.ledgers,
    required this.catalog,
    required this.staff,
    required this.paymentModes,
    required this.visitDate,
    this.formId = 0,
    this.rev = 0,
    this.billingMode = BillingMode.client,
    this.channel = 'Walk In',
    this.customerId = anonymousId,
    this.petId,
    this.notes = '',
    this.items = const [],
    this.overallDiscount = 0,
    this.overallDiscountType = DiscountType.fixed,
    this.discountTarget = targetSplit,
    this.customDiscount = const {},
    this.overallDue = 0,
    this.dueTarget = targetSplit,
    this.dueSplits = const {},
    this.appliedDueIds = const {},
    this.pastDueAssignments = const {},
    this.appliedLabIds = const {},
    this.prepaidApplied = true,
    this.furrcrewStatus = FurrCrewStatus.idle,
    this.useCredit = false,
    this.advanceTarget = targetBoth,
    this.requestedAdvance,
    this.customAdvance = const {},
    this.paymentModeByLedger = const {},
    this.paymentOffLedgers = const {},
    this.generating = false,
    this.breakdownOpen = false,
    this.customerQuery = '',
    this.catalogQuery = '',
  });

  final List<Customer> customers;
  final List<Ledger> ledgers;
  final List<CatalogItem> catalog;
  final List<StaffOption> staff;
  final List<PaymentMode> paymentModes;

  /// New for every fresh checkout; keys the form inputs.
  final int formId;

  /// Bumped when a typed amount gets capped, so its input shows the cap.
  final int rev;
  final BillingMode billingMode;
  final DateTime visitDate;
  final String channel;
  final String customerId;
  final int? petId;
  final String notes;
  final List<CartItem> items;

  final double overallDiscount;
  final DiscountType overallDiscountType;
  final String discountTarget;
  final Map<int, double> customDiscount;

  final double overallDue;
  final String dueTarget;
  final Map<int, double> dueSplits;

  final Set<int> appliedDueIds;

  /// Due invoice id -> ledger id.
  final Map<int, int> pastDueAssignments;
  final Set<int> appliedLabIds;

  final bool prepaidApplied;
  final FurrCrewStatus furrcrewStatus;

  final bool useCredit;
  final String advanceTarget;

  /// null = the maximum.
  final double? requestedAdvance;
  final Map<int, double> customAdvance;

  final Map<int, int> paymentModeByLedger;
  final Set<int> paymentOffLedgers;
  final bool generating;

  final bool breakdownOpen;
  final String customerQuery;
  final String catalogQuery;

  bool get isClinic => billingMode == BillingMode.clinic;

  Customer? get customer {
    if (customerId == anonymousId) return null;
    for (final c in customers) {
      if (c.id == customerId) return c;
    }
    return null;
  }

  bool get hasClient => customer != null;

  Ledger ledgerById(int id) => ledgers.firstWhere((l) => l.id == id);

  String targetLabel(String target, {required String both}) {
    if (target == targetSplit || target == targetBoth) return 'Apply to $both';
    if (target == targetCustom) return 'Set on $both';
    final id = int.tryParse(target);
    return id == null ? target : 'Apply to ${ledgerById(id).name}';
  }

  List<Customer> get filteredCustomers {
    final q = customerQuery.trim().toLowerCase();
    if (q.isEmpty) return customers;
    return customers
        .where(
          (c) =>
              c.name.toLowerCase().contains(q) ||
              c.phone.contains(q) ||
              c.email.toLowerCase().contains(q) ||
              c.pets.any((p) => p.name.toLowerCase().contains(q)),
        )
        .toList();
  }

  List<CatalogItem> get filteredCatalog {
    final q = catalogQuery.trim().toLowerCase();
    // Clinic dispense only takes products.
    final base = isClinic
        ? catalog.where((c) => c.type == ItemType.product)
        : catalog;
    return base.where((c) => c.name.toLowerCase().contains(q)).toList();
  }

  List<CartItem> itemsOf(int ledgerId) =>
      items.where((i) => i.ledgerId == ledgerId).toList();

  double subtotalOf(Ledger l) => itemsOf(l.id).fold(0, (s, i) => s + i.total);

  double netOf(Ledger l) => itemsOf(l.id).fold(0, (s, i) => s + i.net(l.isGst));

  double get itemsTotal => ledgers.fold(0, (s, l) => s + subtotalOf(l));

  List<CartItem> get aboveMrpItems => items.where((i) => i.aboveMrp).toList();

  // ── Discount ──
  Map<int, double> get discountShares {
    final payable = {for (final l in ledgers) l.id: subtotalOf(l)};
    final out = {for (final l in ledgers) l.id: 0.0};
    if (overallDiscount <= 0) return out;
    final pct = overallDiscountType == DiscountType.percentage;
    if (discountTarget == targetCustom) {
      for (final l in ledgers) {
        out[l.id] = math.min(customDiscount[l.id] ?? 0, payable[l.id]!);
      }
    } else if (discountTarget == targetSplit) {
      if (pct) {
        for (final l in ledgers) {
          out[l.id] = payable[l.id]! * overallDiscount / 100;
        }
      } else {
        out.addAll(splitEqual(overallDiscount, payable));
      }
    } else {
      final id = int.tryParse(discountTarget);
      if (id != null && payable.containsKey(id)) {
        out[id] = pct ? payable[id]! * overallDiscount / 100 : overallDiscount;
      }
    }
    return {
      for (final e in out.entries)
        e.key: money(e.value.clamp(0, payable[e.key]!).toDouble()),
    };
  }

  /// Item totals after the overall discount, per ledger.
  Map<int, double> get totals {
    final d = discountShares;
    return {
      for (final l in ledgers)
        l.id: math.max(0, money(subtotalOf(l) - d[l.id]!)),
    };
  }

  // ── Due (left unpaid now) ──
  Map<int, double> get dueShares {
    final t = totals;
    final out = {for (final l in ledgers) l.id: 0.0};
    if (!hasClient || overallDue <= 0) return out;
    if (dueTarget == targetSplit) return splitEqual(overallDue, t);
    if (dueTarget == targetCustom) {
      for (final l in ledgers) {
        out[l.id] = math.min(dueSplits[l.id] ?? 0, t[l.id]!);
      }
      return out;
    }
    final id = int.tryParse(dueTarget);
    if (id != null) out[id] = math.min(overallDue, t[id] ?? 0);
    return out;
  }

  // ── Past dues collected now ──
  List<DueInvoice> get appliedDueInvoices => [
    for (final i in customer?.dueInvoices ?? const <DueInvoice>[])
      if (appliedDueIds.contains(i.id)) i,
  ];

  double get pastDueTotal =>
      appliedDueInvoices.fold(0, (s, i) => s + i.balanceDue);

  Map<int, double> get pastDueShares {
    final out = {for (final l in ledgers) l.id: 0.0};
    for (final i in appliedDueInvoices) {
      final l = pastDueAssignments[i.id];
      if (l != null) out[l] = out[l]! + i.balanceDue;
    }
    return out;
  }

  // ── FurrCrew prepaid ──
  bool get showFurrCrew => !isClinic && (customer?.isAppUser ?? false);

  double get prepaidAvailable => customer?.prepaid ?? 0;

  /// Prepaid goes to the first service's ledger (`prepaidEntityId`).
  Map<int, double> get prepaidShares {
    final out = {for (final l in ledgers) l.id: 0.0};
    if (!showFurrCrew || !prepaidApplied || prepaidAvailable <= 0) return out;
    final t = totals;
    final service = items.where((i) => i.type == ItemType.service).firstOrNull;
    final target =
        service?.ledgerId ??
        ledgers.where((l) => (t[l.id] ?? 0) > 0).firstOrNull?.id;
    if (target != null) out[target] = math.min(t[target]!, prepaidAvailable);
    return out;
  }

  double get prepaidToApply => prepaidShares.values.fold(0, (a, b) => a + b);

  /// Before advance and FurrCrew payment.
  List<LedgerCalc> get _beforeAdvance {
    final d = discountShares, due = dueShares, past = pastDueShares;
    final pre = prepaidShares;
    return [
      for (final l in ledgers)
        LedgerCalc(
          ledger: l,
          payable: subtotalOf(l),
          net: netOf(l),
          discountShare: d[l.id]!,
          due: due[l.id]!,
          pastDue: past[l.id]!,
          prepaid: pre[l.id]!,
          advance: 0,
          furrcrewCover: 0,
        ),
    ];
  }

  // ── Advance / credit ──
  double get advanceBalance => customer?.advance ?? 0;

  /// Entities the advance can go to.
  List<LedgerCalc> get advanceEntities =>
      _beforeAdvance.where((c) => c.billed).toList();

  bool get canApplyAdvance =>
      hasClient &&
      !isClinic &&
      advanceBalance > 0 &&
      advanceEntities.fold<double>(0, (s, c) => s + c.toPay) > 0;

  /// Target actually used: falls back when the chosen entity has nothing.
  String get resolvedAdvanceTarget {
    final ents = advanceEntities.where((c) => c.toPay > 0).toList();
    if (ents.length == 1 && advanceTarget != targetCustom) {
      return '${ents.first.ledger.id}';
    }
    final id = int.tryParse(advanceTarget);
    if (id != null && !ents.any((c) => c.ledger.id == id)) return targetBoth;
    return advanceTarget;
  }

  double get maximumAdvance {
    final t = resolvedAdvanceTarget;
    final id = int.tryParse(t);
    final cap = id == null
        ? advanceEntities.fold<double>(0, (s, c) => s + c.toPay)
        : advanceEntities.firstWhere((c) => c.ledger.id == id).toPay;
    return money(math.min(advanceBalance, cap));
  }

  double get customAdvanceTotal =>
      customAdvance.values.fold(0, (a, b) => a + b);

  /// Shown when the custom split asks for more than the balance.
  String? get advanceError =>
      resolvedAdvanceTarget == targetCustom &&
          customAdvanceTotal > advanceBalance + 0.004
      ? 'Custom split exceeds the available advance balance.'
      : null;

  Map<int, double> get advanceShares {
    final out = {for (final l in ledgers) l.id: 0.0};
    if (!useCredit || !canApplyAdvance || advanceError != null) return out;
    final base = {for (final c in advanceEntities) c.ledger.id: c.toPay};
    final t = resolvedAdvanceTarget;
    if (t == targetCustom) {
      for (final e in customAdvance.entries) {
        out[e.key] = math.min(e.value, base[e.key] ?? 0);
      }
      return out;
    }
    final amount = math.min(requestedAdvance ?? maximumAdvance, maximumAdvance);
    final id = int.tryParse(t);
    if (id != null) {
      out[id] = math.min(amount, base[id] ?? 0);
      return out;
    }
    out.addAll(allocateProportional(amount, base));
    return out;
  }

  double get appliedAdvance => advanceShares.values.fold(0, (a, b) => a + b);

  // ── Final ──
  List<LedgerCalc> get calcs {
    final adv = advanceShares;
    final paid = furrcrewStatus == FurrCrewStatus.paid;
    return [
      for (final c in _beforeAdvance)
        LedgerCalc(
          ledger: c.ledger,
          payable: c.payable,
          net: c.net,
          discountShare: c.discountShare,
          due: c.due,
          pastDue: c.pastDue,
          prepaid: c.prepaid,
          advance: adv[c.ledger.id]!,
          furrcrewCover: paid ? math.max(0, c.toPay - adv[c.ledger.id]!) : 0,
        ),
    ];
  }

  /// Payment cards: only entities with something to bill.
  List<LedgerCalc> get payments => calcs.where((c) => c.billed).toList();

  double get grandTotal => calcs.fold(0, (s, c) => s + c.remainder);

  /// Before FurrCrew payment (what a FurrCrew request would ask for).
  double get toPayNow =>
      calcs.fold(0, (s, c) => s + math.max(0, c.toPay - c.advance));

  double get grandTotalBeforeDiscount => itemsTotal;

  double get totalDue => dueShares.values.fold(0, (a, b) => a + b);

  bool get anyModeSelected => paymentModeByLedger.isNotEmpty;

  bool get fullyCoveredByCredit =>
      useCredit &&
      appliedAdvance > 0 &&
      calcs.every((c) => c.toPay - c.advance <= 0.005);

  bool get paymentLocked => furrcrewStatus != FurrCrewStatus.idle;

  /// The web blocks invoicing a client visit until a pet is picked.
  bool get needsPet =>
      !isClinic &&
      customer != null &&
      customer!.pets.isNotEmpty &&
      petId == null;

  bool get canGenerate =>
      (items.isNotEmpty || pastDueTotal > 0) &&
      !needsPet &&
      !generating &&
      advanceError == null;

  CheckoutState copyWith({
    List<Customer>? customers,
    BillingMode? billingMode,
    DateTime? visitDate,
    String? channel,
    String? customerId,
    int? Function()? petId,
    String? notes,
    List<CartItem>? items,
    double? overallDiscount,
    DiscountType? overallDiscountType,
    String? discountTarget,
    Map<int, double>? customDiscount,
    double? overallDue,
    String? dueTarget,
    Map<int, double>? dueSplits,
    Set<int>? appliedDueIds,
    Map<int, int>? pastDueAssignments,
    Set<int>? appliedLabIds,
    bool? prepaidApplied,
    FurrCrewStatus? furrcrewStatus,
    bool? useCredit,
    String? advanceTarget,
    double? Function()? requestedAdvance,
    Map<int, double>? customAdvance,
    Map<int, int>? paymentModeByLedger,
    Set<int>? paymentOffLedgers,
    bool? generating,
    bool? breakdownOpen,
    String? customerQuery,
    String? catalogQuery,
    int? rev,
  }) => CheckoutState(
    formId: formId,
    rev: rev ?? this.rev,
    customers: customers ?? this.customers,
    ledgers: ledgers,
    catalog: catalog,
    staff: staff,
    paymentModes: paymentModes,
    billingMode: billingMode ?? this.billingMode,
    visitDate: visitDate ?? this.visitDate,
    channel: channel ?? this.channel,
    customerId: customerId ?? this.customerId,
    petId: petId == null ? this.petId : petId(),
    notes: notes ?? this.notes,
    items: items ?? this.items,
    overallDiscount: overallDiscount ?? this.overallDiscount,
    overallDiscountType: overallDiscountType ?? this.overallDiscountType,
    discountTarget: discountTarget ?? this.discountTarget,
    customDiscount: customDiscount ?? this.customDiscount,
    overallDue: overallDue ?? this.overallDue,
    dueTarget: dueTarget ?? this.dueTarget,
    dueSplits: dueSplits ?? this.dueSplits,
    appliedDueIds: appliedDueIds ?? this.appliedDueIds,
    pastDueAssignments: pastDueAssignments ?? this.pastDueAssignments,
    appliedLabIds: appliedLabIds ?? this.appliedLabIds,
    prepaidApplied: prepaidApplied ?? this.prepaidApplied,
    furrcrewStatus: furrcrewStatus ?? this.furrcrewStatus,
    useCredit: useCredit ?? this.useCredit,
    advanceTarget: advanceTarget ?? this.advanceTarget,
    requestedAdvance: requestedAdvance == null
        ? this.requestedAdvance
        : requestedAdvance(),
    customAdvance: customAdvance ?? this.customAdvance,
    paymentModeByLedger: paymentModeByLedger ?? this.paymentModeByLedger,
    paymentOffLedgers: paymentOffLedgers ?? this.paymentOffLedgers,
    generating: generating ?? this.generating,
    breakdownOpen: breakdownOpen ?? this.breakdownOpen,
    customerQuery: customerQuery ?? this.customerQuery,
    catalogQuery: catalogQuery ?? this.catalogQuery,
  );
}

class CheckoutStore extends Notifier<CheckoutState> {
  var _seq = 0;
  Timer? _furrcrewTimer;

  @override
  CheckoutState build() {
    ref.onDispose(() => _furrcrewTimer?.cancel());
    return _fresh();
  }

  CheckoutState _fresh() {
    final now = DateTime.now();
    DateTime ago(int days) => now.subtract(Duration(days: days));
    return CheckoutState(
      formId: ++_seq,
      visitDate: now,
      ledgers: const [
        Ledger(1, 'Happy Paws Pharmacy', true),
        Ledger(2, 'Happy Paws Vet Clinic', false),
      ],
      paymentModes: const [
        PaymentMode(1, 'UPI'),
        PaymentMode(2, 'Cash'),
        PaymentMode(3, 'Card'),
        PaymentMode(4, 'Net Banking'),
      ],
      staff: const [
        StaffOption(1, 'Dr. Meera Rao'),
        StaffOption(2, 'Sana Khan'),
        StaffOption(3, 'Dr. Arvind Shah'),
      ],
      customers: [
        Customer(
          id: '101',
          name: 'Rohan Mehta',
          phone: '9876501234',
          email: 'rohan@example.com',
          pets: const [
            Pet(1, 'Bruno', 'Labrador', '4y'),
            Pet(2, 'Mia', 'Indie', '1y'),
          ],
          isAppUser: true,
          prepaid: 300,
          dueInvoices: [
            DueInvoice(
              id: 901,
              number: 'INV-2291',
              date: ago(12),
              balanceDue: 750,
              petName: 'Bruno',
              bookingNumber: 'BK-4471',
            ),
            DueInvoice(
              id: 902,
              number: 'INV-2350',
              date: ago(4),
              balanceDue: 450,
              petName: 'Mia',
            ),
          ],
          labRequests: [
            LabRequest(
              id: 501,
              number: 'LAB-0192',
              status: 'COMPLETED',
              completedAt: ago(1),
              services: const [('CBC', 650), ('Liver Function Test', 900)],
            ),
          ],
        ),
        const Customer(
          id: '102',
          name: 'Ananya Iyer',
          phone: '9988776655',
          pets: [Pet(3, 'Luna', 'Persian Cat', '2y')],
          advance: 1500,
        ),
        Customer(
          id: '103',
          name: 'Kabir Singh',
          phone: '9123456780',
          email: 'kabir@example.com',
          pets: const [Pet(4, 'Coco', 'Shih Tzu', '3y')],
          advance: 400,
          isAppUser: true,
          dueInvoices: [
            DueInvoice(
              id: 903,
              number: 'INV-2188',
              date: ago(30),
              balanceDue: 1200,
              petName: 'Coco',
            ),
          ],
        ),
        const Customer(
          id: '104',
          name: 'Priya Nair',
          phone: '9012345678',
          pets: [
            Pet(5, 'Max', 'Beagle', '6y'),
            Pet(6, 'Kiwi', 'Cockatiel', '8m'),
          ],
        ),
      ],
      catalog: const [
        CatalogItem(
          name: 'General Consultation',
          type: ItemType.service,
          mrp: 600,
        ),
        CatalogItem(
          name: 'Vaccination – DHPPi',
          type: ItemType.service,
          mrp: 1200,
        ),
        CatalogItem(
          name: 'Full Grooming',
          type: ItemType.service,
          mrp: 1800,
          gst: 18,
          hsn: '999729',
        ),
        CatalogItem(name: 'Deworming', type: ItemType.service, mrp: 450),
        CatalogItem(
          name: 'Drontal Plus Tablet',
          type: ItemType.product,
          mrp: 45,
          gst: 12,
          hsn: '3004',
          stock: 64,
          unit: 'tab',
          unitsPerPack: 4,
          packUnit: 'strip',
        ),
        CatalogItem(
          name: 'Royal Canin Maxi Adult 4kg',
          type: ItemType.product,
          mrp: 3450,
          gst: 18,
          hsn: '2309',
          stock: 9,
          unit: 'bag',
        ),
        CatalogItem(
          name: 'NexGard Spectra M',
          type: ItemType.product,
          mrp: 520,
          gst: 12,
          hsn: '3004',
          stock: 15,
          unit: 'chew',
          unitsPerPack: 3,
          packUnit: 'pack',
        ),
        CatalogItem(
          name: 'Himalaya Erina-EP Shampoo',
          type: ItemType.product,
          mrp: 295,
          gst: 18,
          hsn: '3305',
          stock: 22,
          unit: 'bottle',
        ),
      ],
    );
  }

  // ── Context ──

  void setBillingMode(BillingMode m) {
    if (m == state.billingMode) return;
    // Switching clears the cart and payment choices, as on the web.
    final keep = state;
    state = _fresh().copyWith(
      billingMode: m,
      visitDate: keep.visitDate,
      notes: keep.notes,
    );
  }

  void setVisitDate(DateTime d) => state = state.copyWith(visitDate: d);
  void setChannel(String c) => state = state.copyWith(channel: c);
  void setNotes(String n) => state = state.copyWith(notes: n);

  /// A client just created from checkout's "New Client": add and pick it.
  void addCustomer(Customer c) {
    state = state.copyWith(customers: [c, ...state.customers]);
    selectCustomer(c.id);
  }

  void selectCustomer(String id) {
    final c = state.customers.where((x) => x.id == id).firstOrNull;
    state = state.copyWith(
      customerId: id,
      // One pet: pick it, like the web gallery does for appointments.
      petId: () => c != null && c.pets.length == 1 ? c.pets.first.id : null,
      // Client-bound choices start over.
      items: state.items.where((i) => i.labRequestId == null).toList(),
      appliedLabIds: const {},
      appliedDueIds: const {},
      pastDueAssignments: const {},
      overallDue: 0,
      dueSplits: const {},
      useCredit: false,
      requestedAdvance: () => null,
      customAdvance: const {},
      prepaidApplied: true,
      furrcrewStatus: FurrCrewStatus.idle,
    );
  }

  void togglePet(int id) =>
      state = state.copyWith(petId: () => state.petId == id ? null : id);

  // ── Items ──

  /// Adds [c] to [ledgerId], or to the ledger its tax suggests.
  void addItem(CatalogItem c, {int? ledgerId}) {
    final target =
        ledgerId ?? state.ledgers.firstWhere((l) => l.isGst == (c.gst > 0)).id;
    state = state.copyWith(
      items: [
        ...state.items,
        CartItem(
          id: 'i${++_seq}',
          ledgerId: target,
          type: c.type,
          name: c.name,
          unitMrp: c.mrp,
          rate: c.mrp,
          gst: c.gst,
          hsn: c.hsn,
          stock: c.stock,
          unit: c.unit,
          unitsPerPack: c.unitsPerPack,
          packUnit: c.packUnit,
        ),
      ],
    );
    _retarget();
  }

  void updateItem(String id, CartItem Function(CartItem) change) {
    state = state.copyWith(
      items: [for (final i in state.items) i.id == id ? change(i) : i],
    );
    _retarget();
  }

  /// Pack <-> unit: the rate follows (`unitsPerPack`).
  void setItemUnit(String id, bool byPack) => updateItem(id, (i) {
    if (i.byPack == byPack) return i;
    final rate = byPack ? i.rate * i.unitsPerPack : i.rate / i.unitsPerPack;
    return i.copyWith(byPack: byPack, rate: money(rate));
  });

  void removeItem(String id) {
    final item = state.items.where((i) => i.id == id).firstOrNull;
    final lab = item?.labRequestId;
    var items = state.items.where((i) => i.id != id).toList();
    var labs = state.appliedLabIds;
    // Removing a lab line removes the whole request, as on the web.
    if (lab != null) {
      items = items.where((i) => i.labRequestId != lab).toList();
      labs = {...labs}..remove(lab);
    }
    state = state.copyWith(items: items, appliedLabIds: labs);
    _retarget();
  }

  /// A discount target that lost its items moves to one that has them.
  void _retarget() {
    final id = int.tryParse(state.discountTarget);
    if (id == null) return;
    final l = state.ledgerById(id);
    if (state.subtotalOf(l) > 0) return;
    final valid = state.ledgers
        .where((x) => state.subtotalOf(x) > 0)
        .firstOrNull;
    if (valid != null) state = state.copyWith(discountTarget: '${valid.id}');
  }

  // ── Overall discount (`handleOverallDiscountChange` & co.) ──

  /// Returns a warning when the value had to be capped.
  String? setOverallDiscount(double v) {
    final s = state;
    var num = math.max(0.0, v);
    String? warning;
    if (s.overallDiscountType == DiscountType.percentage) {
      if (num > 100) {
        num = 100;
        warning = 'Overall discount percentage cannot exceed 100%.';
      }
    } else {
      final id = int.tryParse(s.discountTarget);
      final max = id == null ? s.itemsTotal : s.subtotalOf(s.ledgerById(id));
      if (max > 0 && num > max) {
        num = max;
        warning =
            'Overall discount amount cannot exceed the payable amount '
            '(₹${max.toStringAsFixed(2)}).';
      }
    }
    state = s.copyWith(
      overallDiscount: num,
      rev: warning == null ? null : s.rev + 1,
    );
    return warning;
  }

  String? toggleOverallDiscountType() {
    if (state.discountTarget == targetCustom) return null;
    state = state.copyWith(
      overallDiscountType: state.overallDiscountType == DiscountType.fixed
          ? DiscountType.percentage
          : DiscountType.fixed,
    );
    return setOverallDiscount(state.overallDiscount);
  }

  String? setDiscountTarget(String target) {
    if (target == targetCustom) {
      final shares = state.discountShares;
      final total = shares.values.fold<double>(0, (a, b) => a + b);
      state = state.copyWith(
        customDiscount: shares,
        overallDiscountType: DiscountType.fixed,
        overallDiscount: money(total),
        discountTarget: targetCustom,
      );
      return null;
    }
    state = state.copyWith(discountTarget: target);
    return setOverallDiscount(state.overallDiscount);
  }

  String? setCustomDiscount(int ledgerId, double v) {
    final max = state.subtotalOf(state.ledgerById(ledgerId));
    var value = math.max(0.0, v);
    String? warning;
    if (value > max) {
      value = max;
      warning =
          'Entity discount cannot exceed the payable amount '
          '(₹${max.toStringAsFixed(2)}).';
    }
    final next = {...state.customDiscount, ledgerId: value};
    final total = state.ledgers.fold<double>(
      0,
      (s, l) => s + math.min(next[l.id] ?? 0, state.subtotalOf(l)),
    );
    state = state.copyWith(
      customDiscount: next,
      overallDiscount: money(total),
      rev: warning == null ? null : state.rev + 1,
    );
    return warning;
  }

  // ── Overall due (`handleOverallDueChange`) ──

  String? setOverallDue(double v) {
    final s = state;
    var num = math.max(0.0, v);
    final id = int.tryParse(s.dueTarget);
    final t = s.totals;
    final max = id == null ? t.values.fold<double>(0, (a, b) => a + b) : t[id]!;
    String? warning;
    if (max > 0 && num > max) {
      num = max;
      warning =
          'Overall due amount cannot exceed the payable amount '
          '(₹${max.toStringAsFixed(2)}).';
    }
    state = s.copyWith(
      overallDue: num,
      rev: warning == null ? null : s.rev + 1,
    );
    return warning;
  }

  String? setDueTarget(String target) {
    if (target == targetCustom) {
      state = state.copyWith(dueSplits: state.dueShares, dueTarget: target);
      return null;
    }
    state = state.copyWith(dueTarget: target);
    return setOverallDue(state.overallDue);
  }

  String? setDueSplit(int ledgerId, double v) {
    final max = state.totals[ledgerId] ?? 0;
    var value = math.max(0.0, v);
    String? warning;
    if (value > max) {
      value = max;
      warning = 'Entity due cannot exceed ₹${max.toStringAsFixed(2)}.';
    }
    final next = {...state.dueSplits, ledgerId: value};
    state = state.copyWith(
      dueSplits: next,
      overallDue: money(next.values.fold(0, (a, b) => a + b)),
      rev: warning == null ? null : state.rev + 1,
    );
    return warning;
  }

  // ── Past dues (`DueInvoicesDrawerV2`) ──

  /// Tapping the assigned entity again removes the invoice.
  void assignPastDue(int invoiceId, int ledgerId) {
    final assigned = state.pastDueAssignments[invoiceId];
    if (assigned == ledgerId && state.appliedDueIds.contains(invoiceId)) {
      removePastDue(invoiceId);
      return;
    }
    state = state.copyWith(
      appliedDueIds: {...state.appliedDueIds, invoiceId},
      pastDueAssignments: {...state.pastDueAssignments, invoiceId: ledgerId},
    );
  }

  void removePastDue(int invoiceId) => state = state.copyWith(
    appliedDueIds: {...state.appliedDueIds}..remove(invoiceId),
    pastDueAssignments: {...state.pastDueAssignments}..remove(invoiceId),
  );

  // ── Lab requests (`handleToggleLabRequest`) ──

  void toggleLabRequest(LabRequest r) {
    if (state.appliedLabIds.contains(r.id)) {
      state = state.copyWith(
        appliedLabIds: {...state.appliedLabIds}..remove(r.id),
        items: state.items.where((i) => i.labRequestId != r.id).toList(),
      );
      return;
    }
    final exempt = state.ledgers.firstWhere((l) => !l.isGst);
    state = state.copyWith(
      appliedLabIds: {...state.appliedLabIds, r.id},
      items: [
        ...state.items,
        for (final (name, price) in r.services)
          CartItem(
            id: 'i${++_seq}',
            ledgerId: exempt.id,
            type: ItemType.service,
            name: '$name (${r.number})',
            unitMrp: price,
            rate: price,
            labRequestId: r.id,
          ),
      ],
    );
  }

  // ── FurrCrew ──

  void setPrepaidApplied(bool v) => state = state.copyWith(prepaidApplied: v);

  /// Stub for the payment request: sent, then paid by the client.
  void initiateFurrCrewPayment() {
    state = state.copyWith(
      furrcrewStatus: FurrCrewStatus.sent,
      paymentModeByLedger: const {},
    );
    _furrcrewTimer?.cancel();
    _furrcrewTimer = Timer(const Duration(seconds: 3), () {
      if (state.furrcrewStatus == FurrCrewStatus.sent) {
        state = state.copyWith(furrcrewStatus: FurrCrewStatus.paid);
      }
    });
  }

  // ── Advance / credit ──

  void setUseCredit(bool v) => state = state.copyWith(useCredit: v);

  void setAdvanceTarget(String t) {
    if (t == targetCustom) {
      state = state.copyWith(
        advanceTarget: t,
        customAdvance: state.advanceShares,
      );
      return;
    }
    state = state.copyWith(advanceTarget: t, requestedAdvance: () => null);
  }

  void setRequestedAdvance(double v) => state = state.copyWith(
    requestedAdvance: () => math.min(math.max(0, v), state.maximumAdvance),
  );

  void setCustomAdvance(int ledgerId, double v) {
    final cap =
        state.advanceEntities
            .where((c) => c.ledger.id == ledgerId)
            .map((c) => math.min(c.toPay, state.advanceBalance))
            .firstOrNull ??
        0;
    state = state.copyWith(
      customAdvance: {
        ...state.customAdvance,
        ledgerId: math.min(math.max(0, v), cap),
      },
    );
  }

  // ── Payment modes ──

  void selectPaymentMode(int ledgerId, int modeId) {
    final next = {...state.paymentModeByLedger};
    next[ledgerId] == modeId ? next.remove(ledgerId) : next[ledgerId] = modeId;
    state = state.copyWith(paymentModeByLedger: next);
  }

  void togglePayment(int ledgerId) {
    final off = {...state.paymentOffLedgers};
    off.contains(ledgerId) ? off.remove(ledgerId) : off.add(ledgerId);
    state = state.copyWith(paymentOffLedgers: off);
  }

  // ── Submit ──

  /// Stub for `handleGenerateInvoice`; returns a fake invoice number.
  Future<String?> generate({bool draft = false}) async {
    if (!draft && !state.canGenerate) return null;
    state = state.copyWith(generating: true);
    await Future.delayed(const Duration(milliseconds: 800));
    final no = 'INV-${DateTime.now().millisecondsSinceEpoch % 100000}';
    _furrcrewTimer?.cancel();
    state = _fresh();
    return no;
  }

  void clear() {
    _furrcrewTimer?.cancel();
    state = _fresh();
  }

  void toggleBreakdown() =>
      state = state.copyWith(breakdownOpen: !state.breakdownOpen);
  void setCustomerQuery(String q) => state = state.copyWith(customerQuery: q);
  void setCatalogQuery(String q) => state = state.copyWith(catalogQuery: q);
}

final checkoutStore = NotifierProvider<CheckoutStore, CheckoutState>(
  CheckoutStore.new,
);
