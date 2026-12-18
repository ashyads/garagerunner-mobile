import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/widgets.dart' show BuildContext;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../appointments/appointments_api.dart'
    show AppointmentChannel, AppointmentDetail, appointmentsApiProvider;
import '../auth/auth_store.dart';
import '../calendar/calendar_api.dart' show calendarApiProvider;
import '../calendar/calendar_store.dart' show StaffMember;
import '../invoices/invoice_view_store.dart' show invoiceViewFromJson;
import '../invoices/invoices_api.dart'
    show
        InvoiceActionsApi,
        InvoiceEditPreview,
        invoiceDisplayNumber,
        invoicesApiProvider;
import 'checkout_api.dart';

/// Port of the web Checkout V2 (`store/useCheckoutV2Store.ts` and the
/// money logic in `PaymentCommandCenter.tsx`). Mock clients, catalog and
/// billing entities until the APIs are wired (`fetchTaxSetup`, customers,
/// catalog search, due invoices, lab requests, invoice generation).

const anonymousId = 'anonymous';

/// What a checkout starts from when the app brings its own records (the
/// GarageRunner workshop): customers with their vehicles, billing
/// entities, catalog, team, payment modes and channels. With a seed the
/// checkout runs on it alone (no server calls) and invoices are kept on
/// the phone; without one it is the clinic checkout as before.
class CheckoutSeed {
  const CheckoutSeed({
    required this.customers,
    required this.ledgers,
    required this.catalog,
    required this.staff,
    required this.paymentModes,
    required this.channels,
    this.nextInvoiceNo = 1,
    this.onInvoice,
    this.newCustomer,
    this.newVehicle,
    this.loadEdit,
    this.reviewEdit,
    this.onEdit,
  });

  /// Edit Invoice on the seed's records: the saved bill laid out as a
  /// checkout form; null when there is no such invoice.
  final SeedInvoiceEdit? Function(int invoiceId)? loadEdit;

  /// The edit's review before it's saved (`edit-preview`): null when it
  /// can be saved as it is; unchanged, or with money paid beyond the new
  /// total to decide on, otherwise.
  final InvoiceEditPreview? Function(int invoiceId, CheckoutState s)?
  reviewEdit;

  /// Saves the edited invoice; the reason when it can't be. [excess] are
  /// the review's choices for money paid beyond the new total.
  final FutureOr<String?> Function(
    int invoiceId,
    CheckoutState s, {
    required bool draft,
    List<Map<String, dynamic>> excess,
  })?
  onEdit;

  /// "New Customer": the app's own form; the new customer's id.
  final Future<String?> Function(BuildContext context, WidgetRef ref)?
  newCustomer;

  /// "New Vehicle" for [customerId]: the app's own form; the new id.
  final Future<int?> Function(
    BuildContext context,
    WidgetRef ref,
    String customerId,
  )?
  newVehicle;

  final List<Customer> customers;
  final List<Ledger> ledgers;
  final List<CatalogItem> catalog;
  final List<StaffOption> staff;
  final List<PaymentMode> paymentModes;
  final List<String> channels;

  /// The number the next invoice gets (`CO-<n>`).
  final int nextInvoiceNo;

  /// Records a generated invoice; returns its number. Throws when the
  /// server refuses it.
  final FutureOr<String> Function(CheckoutState s, {required bool draft})?
  onInvoice;
}

final checkoutSeedProvider = Provider<CheckoutSeed?>((_) => null);

/// A saved bill as the checkout form opens it for editing.
class SeedInvoiceEdit {
  const SeedInvoiceEdit({
    required this.bill,
    required this.editing,
    this.discountByLedger = const {},
    this.dueByLedger = const {},
    this.workshopUse = false,
  });

  /// Billed to the workshop itself (Workshop Use), not a customer.
  final bool workshopUse;
  final AppointmentBill bill;
  final InvoiceEditing editing;

  /// The overall discount as saved, ledger by ledger.
  final Map<int, double> discountByLedger;

  /// A draft's saved due, ledger by ledger.
  final Map<int, double> dueByLedger;
}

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
  const Ledger(this.id, this.name, this.isGst, {List<PaymentSource>? sources})
    : _sources = sources;
  final int id;
  final String name;
  final bool isGst;

  /// Where this entity takes payments, when the clinic set them up
  /// (otherwise the plain payment modes are used).
  final List<PaymentSource>? _sources;
  List<PaymentSource> get sources => _sources ?? const [];

  String get title => '$name · ${isGst ? 'Taxable Ledger' : 'Exempt Ledger'}';
  String get subtitle => isGst
      ? 'For taxable parts and labour'
      : 'For exempt services and charges';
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
    this.price,
    this.itemId,
    this.batchId,
    this.product = '',
    this.batchCount = 0,
  });

  final String name;
  final ItemType type;

  /// The selling price, when it differs from [mrp] (`sale.price`).
  final double? price;

  /// What the line is billed at.
  double get rate => price ?? mrp;

  /// The server's product or service id; null for the offline samples.
  final int? itemId;

  /// The batch picked, for products sold by batch.
  final int? batchId;

  /// For a batch: its product's name, to group batches under it.
  final String product;

  /// For a batch: how many batches its product has.
  final int batchCount;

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
  const PaymentMode(this.id, this.label, {this.kind});
  final int id;
  final String label;

  /// The payment mode's name when [label] is a nickname (for its icon).
  final String? kind;
}

/// A billing entity's configured payment source (UPI id, bank, cash box).
class PaymentSource {
  const PaymentSource({
    required this.id,
    required this.modeId,
    required this.label,
    required this.modeName,
  });
  final int id;
  final int modeId;
  final String label;
  final String modeName;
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
    this.itemId,
    this.appointmentDetailId,
    this.batchId,
    Map<String, dynamic>? meta,
  }) : _meta = meta;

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

  /// The service or product id on the server; null for sample items.
  final int? itemId;

  /// A line the client prepaid in the FurrCrew app.
  final int? appointmentDetailId;
  final int? batchId;
  final Map<String, dynamic>? _meta;
  Map<String, dynamic> get meta => _meta ?? const {};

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
    itemId: itemId,
    appointmentDetailId: appointmentDetailId,
    batchId: batchId,
    meta: meta,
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
    this.paid = 0,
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

  /// Collected earlier on the invoice being edited.
  final double paid;

  double get gst => payable - net;
  double get total => math.max(0, money(payable - discountShare));

  /// To pay before advance (the payment card amount).
  double get toPay => math.max(0, money(total + pastDue - due - prepaid));

  /// Still to collect at the desk.
  double get remainder =>
      math.max(0, money(toPay - advance - furrcrewCover - paid));

  /// Paid earlier beyond what the edited invoice now asks for.
  double get excess =>
      math.max(0, money(paid + advance + furrcrewCover - toPay));

  bool get billed => payable > 0 || pastDue > 0;
}

/// The appointment being checked out (`?appointmentId=` on the web).
class CheckoutAppointment {
  const CheckoutAppointment({
    required this.eventId,
    this.appointmentId,
    this.bookingCode = '',
    this.loading = false,
    this.error,
  });

  final int eventId;
  final int? appointmentId;
  final String bookingCode;

  /// The API's checkout data is still on its way.
  final bool loading;

  /// Why the API's checkout data didn't load.
  final String? error;

  CheckoutAppointment copyWith({
    int? appointmentId,
    String? bookingCode,
    bool? loading,
    String? Function()? error,
  }) => CheckoutAppointment(
    eventId: eventId,
    appointmentId: appointmentId ?? this.appointmentId,
    bookingCode: bookingCode ?? this.bookingCode,
    loading: loading ?? this.loading,
    error: error == null ? this.error : error(),
  );
}

/// The invoice being edited (`/appointments/{id}/invoice/edit`).
class InvoiceEditing {
  const InvoiceEditing({
    required this.invoiceId,
    this.number = '',
    this.appointmentId,
    this.workflow = false,
    this.draft = false,
    this.paid = const {},
    this.advance = const {},
    this.priorDue = 0,
    this.issueDay = '',
    this.dueTouched = false,
    this.loading = false,
    this.error,
    this.locked = false,
  });

  /// Shown read-only (greyed out) until Edit Invoice is tapped.
  final bool locked;

  final int invoiceId;
  final String number;
  final int? appointmentId;

  /// Saved through review (`edit-preview` → `edit-confirm`); otherwise a
  /// plain `PUT /invoices/{id}`.
  final bool workflow;

  /// A draft is finished like a new invoice.
  final bool draft;

  /// Collected earlier, by ledger (after any FurrCrew prepayment).
  final Map<int, double> paid;

  /// Client advance already applied, by ledger; it stays applied.
  final Map<int, double> advance;

  /// What was left due before this edit.
  final double priorDue;

  /// The saved issue date (yyyy-mm-dd); unchanged, it isn't resent.
  final String issueDay;

  /// The due was changed here; until then the server keeps it.
  final bool dueTouched;
  final bool loading;
  final String? error;

  /// A generated invoice, edited after the fact.
  bool get finalized => !draft;

  double get paidTotal => paid.values.fold(0, (a, b) => a + b);

  InvoiceEditing copyWith({
    bool? dueTouched,
    bool? loading,
    String? Function()? error,
    bool? locked,
  }) => InvoiceEditing(
    invoiceId: invoiceId,
    number: number,
    appointmentId: appointmentId,
    workflow: workflow,
    draft: draft,
    paid: paid,
    advance: advance,
    priorDue: priorDue,
    issueDay: issueDay,
    dueTouched: dueTouched ?? this.dueTouched,
    loading: loading ?? this.loading,
    error: error == null ? this.error : error(),
    locked: locked ?? this.locked,
  );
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
    this.seeded = false,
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
    this.paymentSplits = const {},
    this.paymentOffLedgers = const {},
    this.generating = false,
    this.breakdownOpen = false,
    this.customerQuery = '',
    this.setupLoading = false,
    this.setupError,
    this.catalogQuery = '',
    this.appointment,
    this.editing,
    this.furrcrewModeId,
    Set<int>? blankHidden,
  }) : _blankHidden = blankHidden;

  final List<Customer> customers;
  final List<Ledger> ledgers;
  final List<CatalogItem> catalog;
  final List<StaffOption> staff;
  final List<PaymentMode> paymentModes;

  /// New for every fresh checkout; keys the form inputs.
  final int formId;

  /// Bumped when a typed amount gets capped, so its input shows the cap.
  final int rev;

  /// Runs on a [CheckoutSeed] (the app's own records, no server).
  final bool seeded;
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

  /// Per entity, the modes picked to collect the rest, in the order they
  /// were picked, each with its amount: null is "whatever the others
  /// leave" (the first mode picked, until its box is typed into).
  final Map<int, Map<int, double?>> paymentSplits;

  /// Per entity, the first mode picked (the one a single-mode server call
  /// sends).
  Map<int, int> get paymentModeByLedger => {
    for (final e in paymentSplits.entries)
      if (e.value.isNotEmpty) e.key: e.value.keys.first,
  };
  final Set<int> paymentOffLedgers;
  final bool generating;

  final bool breakdownOpen;
  final String customerQuery;
  final String catalogQuery;

  /// Signed in, a new checkout loads its billing entities, payment modes
  /// and team from the server first.
  final bool setupLoading;
  final String? setupError;

  /// Set when checking out an appointment: its client, pet and items are
  /// filled in and the client can't be swapped.
  final CheckoutAppointment? appointment;

  /// Set when editing a generated (or draft) invoice.
  final InvoiceEditing? editing;

  /// Editing a generated invoice: money paid earlier is kept.
  bool get editingFinalized => editing?.finalized ?? false;

  /// The client comes from an appointment and can't be swapped.
  bool get fromAppointment => appointment != null || editing != null;

  /// The "FurrCrew" payment mode, used when nothing else is picked.
  final int? furrcrewModeId;

  /// Ledgers whose always-open blank line was deleted. Nullable underneath
  /// so a state kept across a hot reload (made before the field existed)
  /// still reads as "none".
  final Set<int>? _blankHidden;
  Set<int> get blankHidden => _blankHidden ?? const {};

  /// Payment choices for [l]: its configured sources, else the modes.
  List<PaymentMode> modesFor(Ledger l) => l.sources.isEmpty
      ? paymentModes
      : [
          for (final x in l.sources)
            PaymentMode(x.id, x.label, kind: x.modeName),
        ];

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
    // An edited invoice keeps its saved due until the due is changed here.
    if (editingFinalized && !editing!.dueTouched) return out;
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
      !editingFinalized &&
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
    final edit = editingFinalized ? editing : null;
    final adv = edit == null
        ? advanceShares
        : {
            for (final c in _beforeAdvance)
              c.ledger.id: math.min(edit.advance[c.ledger.id] ?? 0, c.toPay),
          };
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
          paid: edit?.paid[c.ledger.id] ?? 0,
        ),
    ];
  }

  /// Paid earlier beyond the edited totals, by ledger.
  Map<int, double> get editExcess => {
    for (final c in calcs)
      if (c.excess > 0.005) c.ledger.id: c.excess,
  };

  /// Retained advance on an edited invoice, else the advance applied now.
  double get advanceTotal => calcs.fold(0, (s, c) => s + c.advance);

  /// Payment cards: only entities with something to bill.
  List<LedgerCalc> get payments => calcs.where((c) => c.billed).toList();

  double get grandTotal => calcs.fold(0, (s, c) => s + c.remainder);

  /// Before FurrCrew payment (what a FurrCrew request would ask for).
  double get toPayNow =>
      calcs.fold(0, (s, c) => s + math.max(0, c.toPay - c.advance));

  double get grandTotalBeforeDiscount => itemsTotal;

  double get totalDue => dueShares.values.fold(0, (a, b) => a + b);

  bool get anyModeSelected => paymentSplits.values.any((m) => m.isNotEmpty);

  /// Whether [l] can be paid in more than one mode: the app's own records
  /// keep every payment, and payment sources go up as a list; the clinic
  /// server's single payment mode can't.
  bool canSplit(Ledger l) => seeded || l.sources.isNotEmpty;

  /// What each picked mode collects on [c] (mode id → amount); empty when
  /// its payment is off or nothing is picked.
  Map<int, double> sharesOf(LedgerCalc c) {
    final picked = paymentSplits[c.ledger.id];
    if (picked == null ||
        picked.isEmpty ||
        paymentOffLedgers.contains(c.ledger.id)) {
      return const {};
    }
    final typed = picked.values.fold<double>(0, (a, v) => a + (v ?? 0));
    return {
      for (final e in picked.entries)
        e.key: e.value ?? math.max(0.0, money(c.remainder - typed)),
    };
  }

  /// All that the picked modes collect on [c].
  double collectedOf(LedgerCalc c) =>
      money(sharesOf(c).values.fold<double>(0, (a, v) => a + v));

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
      !(editing?.loading ?? false) &&
      editing?.error == null &&
      (items.isNotEmpty || pastDueTotal > 0) &&
      !needsPet &&
      !generating &&
      advanceError == null;

  CheckoutState copyWith({
    bool? setupLoading,
    String? Function()? setupError,
    List<Customer>? customers,
    List<CatalogItem>? catalog,
    List<Ledger>? ledgers,
    List<StaffOption>? staff,
    List<PaymentMode>? paymentModes,
    int? furrcrewModeId,
    Set<int>? blankHidden,
    CheckoutAppointment? Function()? appointment,
    InvoiceEditing? Function()? editing,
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
    Map<int, Map<int, double?>>? paymentSplits,
    Set<int>? paymentOffLedgers,
    bool? generating,
    bool? breakdownOpen,
    String? customerQuery,
    String? catalogQuery,
    int? rev,
  }) => CheckoutState(
    seeded: seeded,
    formId: formId,
    rev: rev ?? this.rev,
    customers: customers ?? this.customers,
    ledgers: ledgers ?? this.ledgers,
    catalog: catalog ?? this.catalog,
    staff: staff ?? this.staff,
    appointment: appointment == null ? this.appointment : appointment(),
    editing: editing == null ? this.editing : editing(),
    furrcrewModeId: furrcrewModeId ?? this.furrcrewModeId,
    blankHidden: blankHidden ?? this.blankHidden,
    paymentModes: paymentModes ?? this.paymentModes,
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
    paymentSplits: paymentSplits ?? this.paymentSplits,
    paymentOffLedgers: paymentOffLedgers ?? this.paymentOffLedgers,
    generating: generating ?? this.generating,
    breakdownOpen: breakdownOpen ?? this.breakdownOpen,
    customerQuery: customerQuery ?? this.customerQuery,
    setupLoading: setupLoading ?? this.setupLoading,
    setupError: setupError == null ? this.setupError : setupError(),
    catalogQuery: catalogQuery ?? this.catalogQuery,
  );
}

class CheckoutStore extends Notifier<CheckoutState> {
  var _seq = 0;
  Timer? _furrcrewTimer;

  @override
  CheckoutState build() {
    ref.onDispose(() => _furrcrewTimer?.cancel());
    // A seed's catalog can change under an open form (stock billed, a
    // product put on sale): the search shows the new one.
    ref.listen(checkoutSeedProvider, (_, next) {
      if (next != null) state = state.copyWith(catalog: next.catalog);
    });
    return _fresh();
  }

  /// The workspace's billing entities, payment modes and team, once
  /// loaded (`fetchTaxSetup`, `fetchPaymentModes`, `fetchWorkspaceMembers`).
  ({
    String ws,
    List<Ledger> ledgers,
    List<PaymentMode> modes,
    int? furrcrew,
    List<StaffOption> staff,
  })?
  _setup;
  bool _setupInFlight = false;

  CheckoutSeed? get _seed => ref.read(checkoutSeedProvider);

  String? get _remoteWs =>
      _seed != null || ref.read(checkoutApiProvider) == null
      ? null
      : ref.read(authStore).user?.workspaceId;

  /// An empty checkout. Signed in, nothing in it is sample data: the
  /// client is searched on the server, and the billing entities, modes and
  /// team come from [_setup] (loading it the first time).
  CheckoutState _fresh() {
    final sample = _sample();
    final ws = _remoteWs;
    if (ws == null) return sample;
    final setup = _setup?.ws == ws ? _setup : null;
    if (setup == null) Future.microtask(loadSetup);
    return sample.copyWith(
      customers: const [],
      ledgers: setup?.ledgers ?? const [],
      paymentModes: setup?.modes ?? const [],
      furrcrewModeId: setup?.furrcrew,
      staff: setup?.staff ?? const [],
      setupLoading: setup == null,
    );
  }

  /// Loads [_setup] and fills it into the checkout on screen.
  Future<void> loadSetup() async {
    final ws = _remoteWs;
    final api = ref.read(checkoutApiProvider);
    if (ws == null || api == null || _setupInFlight) return;
    _setupInFlight = true;
    if (state.setupError != null) {
      state = state.copyWith(setupLoading: true, setupError: () => null);
    }
    try {
      final calendar = ref.read(calendarApiProvider);
      final (ledgers, modes, members) = await (
        api.ledgers(ws),
        api.paymentModes(),
        calendar == null
            ? Future.value(const <StaffMember>[])
            : calendar.members(ws),
      ).wait;
      if (!ref.mounted) return;
      final setup = (
        ws: ws,
        ledgers: ledgers,
        modes: modes.modes,
        furrcrew: modes.furrcrew,
        staff: [for (final m in members) StaffOption(m.id, m.name)],
      );
      _setup = setup;
      if (!state.setupLoading) return;
      final known = {for (final o in setup.staff) o.id};
      state = state.copyWith(
        setupLoading: false,
        // An appointment that loaded first already has these.
        ledgers: state.ledgers.isEmpty ? setup.ledgers : null,
        paymentModes: state.paymentModes.isEmpty ? setup.modes : null,
        furrcrewModeId: state.paymentModes.isEmpty ? setup.furrcrew : null,
        staff: [
          ...setup.staff,
          for (final o in state.staff)
            if (!known.contains(o.id)) o,
        ],
      );
    } on ParallelWaitError<dynamic, dynamic> catch (e) {
      final err = [
        for (final x in [e.errors.$1, e.errors.$2, e.errors.$3])
          if (x is AsyncError && x.error is ApiException)
            (x.error as ApiException).message,
      ].firstOrNull;
      if (ref.mounted && state.setupLoading) {
        state = state.copyWith(
          setupLoading: false,
          setupError: () => err ?? 'Could not load checkout settings.',
        );
      }
    } finally {
      _setupInFlight = false;
    }
  }

  /// Pull to refresh on a new checkout: load the settings again.
  Future<void> reloadSetup() async {
    _setup = null;
    state = state.copyWith(setupLoading: true, setupError: () => null);
    await loadSetup();
  }

  CheckoutState _sample() {
    final now = DateTime.now();
    if (_seed case final seed?) {
      return CheckoutState(
        seeded: true,
        formId: ++_seq,
        visitDate: now,
        channel: seed.channels.isEmpty ? 'Walk In' : seed.channels.first,
        ledgers: seed.ledgers,
        paymentModes: seed.paymentModes,
        staff: seed.staff,
        customers: seed.customers,
        catalog: seed.catalog,
      );
    }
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

  /// A client picked from the server search: keep it on the form, select
  /// it, then load its advance and dues.
  void pickCustomer(Customer c) {
    state = state.copyWith(
      customers: [
        for (final x in state.customers)
          if (x.id != c.id) x,
        c,
      ],
    );
    selectCustomer(c.id);
    final ws = _remoteWs;
    if (ws != null) unawaited(_loadBalances(ws, c.id, state.formId));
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

  /// The client's pets after one was added: a pet that wasn't there
  /// before gets selected.
  void syncPets(String customerId, List<Pet> pets) {
    final c = state.customers.where((x) => x.id == customerId).firstOrNull;
    if (c == null) return;
    final before = {for (final p in c.pets) p.id};
    final added = pets.where((p) => !before.contains(p.id)).firstOrNull;
    state = state.copyWith(
      customers: [
        for (final x in state.customers)
          x.id == customerId
              ? Customer(
                  id: x.id,
                  name: x.name,
                  phone: x.phone,
                  email: x.email,
                  pets: pets,
                  advance: x.advance,
                  isAppUser: x.isAppUser,
                  prepaid: x.prepaid,
                  dueInvoices: x.dueInvoices,
                  labRequests: x.labRequests,
                )
              : x,
      ],
      petId: added == null ? null : () => added.id,
    );
  }

  /// The blank line under a ledger's items: deleted, or back again.
  void setBlankLine(int ledgerId, {required bool open}) =>
      state = state.copyWith(
        blankHidden: open
            ? ({...state.blankHidden}..remove(ledgerId))
            : {...state.blankHidden, ledgerId},
      );

  void togglePet(int id) =>
      state = state.copyWith(petId: () => state.petId == id ? null : id);

  // ── Appointment checkout (`loadAppointmentCheckoutDetails`) ──

  /// Opens checkout for the appointment behind calendar event [eventId].
  /// [detail], when the caller has it, fills the form at once; the API's
  /// checkout data (billing entities, tax, staff, dues, credit) follows.
  Future<void> loadAppointment(int eventId, {AppointmentDetail? detail}) async {
    _furrcrewTimer?.cancel();
    var next = _fresh().copyWith(
      appointment: () => CheckoutAppointment(
        eventId: eventId,
        appointmentId: detail?.appointmentId,
        bookingCode: detail?.bookingCode ?? '',
        loading: true,
      ),
    );
    if (detail != null) next = _withBill(next, _billOf(detail));
    state = next;
    final formId = state.formId;
    bool current() => ref.mounted && state.formId == formId;

    final ws = ref.read(authStore).user?.workspaceId;
    final api = ref.read(checkoutApiProvider);
    final appointments = ref.read(appointmentsApiProvider);
    if (ws == null || api == null || appointments == null) {
      _setAppointment((a) => a.copyWith(loading: false));
      return;
    }
    try {
      final d = detail ?? await appointments.detail(ws, eventId);
      if (!current()) return;
      if (detail == null) {
        state = _withBill(state, _billOf(d));
      }
      _setAppointment(
        (a) => a.copyWith(
          appointmentId: d.appointmentId,
          bookingCode: d.bookingCode,
        ),
      );
      final (ledgers, raw, modes) = await (
        api.ledgers(ws),
        api.appointment(ws, d.appointmentId),
        api.paymentModes(),
      ).wait;
      if (!current()) return;
      final bill = appointmentBillFromJson(raw);
      state = _withBill(
        state.copyWith(
          ledgers: ledgers.isEmpty ? null : ledgers,
          paymentModes: modes.modes.isEmpty ? null : modes.modes,
          furrcrewModeId: modes.furrcrew,
          // Picks made against the sample modes don't apply.
          paymentSplits: const {},
        ),
        bill,
      );
      _setAppointment((a) => a.copyWith(loading: false));
      unawaited(_loadStaff(ws, formId));
      if (bill.customer case final c?) await _loadBalances(ws, c.id, formId);
    } on ParallelWaitError<dynamic, dynamic> catch (e) {
      final err = [
        for (final x in [e.errors.$1, e.errors.$2, e.errors.$3])
          if (x is AsyncError && x.error is ApiException)
            (x.error as ApiException).message,
      ].firstOrNull;
      if (current()) {
        _setAppointment(
          (a) => a.copyWith(
            loading: false,
            error: () => err ?? 'Could not load the appointment.',
          ),
        );
      }
    } on ApiException catch (e) {
      if (current()) {
        _setAppointment(
          (a) => a.copyWith(loading: false, error: () => e.message),
        );
      }
    }
  }

  /// Every team member, for the staff on an added service
  /// (`fetchWorkspaceMembers`); the appointment only names its own.
  Future<void> _loadStaff(String ws, int formId) async {
    final calendar = ref.read(calendarApiProvider);
    if (calendar == null) return;
    try {
      final members = await calendar.members(ws);
      if (!ref.mounted || state.formId != formId || members.isEmpty) return;
      final ids = {for (final m in members) m.id};
      state = state.copyWith(
        staff: [
          for (final m in members) StaffOption(m.id, m.name),
          // Anyone on the bill who has since left the team.
          for (final o in state.staff)
            if (!ids.contains(o.id) &&
                state.items.any((i) => i.staffId == o.id))
              o,
        ],
      );
    } on Object {
      // The bill's own staff still work; only the wider list is missing.
    }
  }

  /// Leaves the appointment and starts an empty checkout.
  void exitAppointment() => clear();

  // ── Edit invoice (`loadEditInvoiceCheckoutDetails`) ──

  /// Opens invoice [invoiceId] for editing: the appointment's checkout data
  /// with the invoice's saved prices, discounts and payments laid over it.
  Future<void> loadInvoiceEdit(
    int invoiceId, {
    String number = '',
    bool locked = false,
  }) async {
    _furrcrewTimer?.cancel();
    state = _fresh().copyWith(
      items: const [],
      editing: () => InvoiceEditing(
        invoiceId: invoiceId,
        number: number,
        loading: true,
        locked: locked,
      ),
    );
    final formId = state.formId;
    bool current() => ref.mounted && state.formId == formId;
    void fail(String m) {
      final e = state.editing;
      if (current() && e != null) {
        state = state.copyWith(
          editing: () => e.copyWith(loading: false, error: () => m),
        );
      }
    }

    if (_seed case final seed?) {
      final edit = seed.loadEdit?.call(invoiceId);
      if (edit == null) return fail('This invoice could not be found.');
      var next = _withBill(state, edit.bill);
      if (edit.workshopUse) {
        next = next.copyWith(billingMode: BillingMode.clinic);
      }
      final shares = edit.discountByLedger;
      final total = shares.values.fold(0.0, (a, b) => a + b);
      final draft = edit.editing.draft;
      state = next.copyWith(
        overallDiscount: money(total),
        overallDiscountType: DiscountType.fixed,
        discountTarget: shares.length == 1 && next.ledgers.length > 1
            ? '${shares.keys.single}'
            : (next.ledgers.length > 1 ? targetCustom : targetSplit),
        customDiscount: shares,
        // A draft starts from its saved due; a generated invoice leaves
        // what isn't collected now as due.
        overallDue: draft
            ? money(edit.dueByLedger.values.fold(0.0, (a, b) => a + b))
            : 0,
        dueTarget: targetCustom,
        dueSplits: draft ? edit.dueByLedger : const {},
        editing: () => edit.editing.copyWith(locked: locked),
      );
      return;
    }

    final ws = ref.read(authStore).user?.workspaceId;
    final api = ref.read(checkoutApiProvider);
    final invoices = ref.read(invoicesApiProvider);
    if (ws == null || api == null || invoices == null) {
      return fail('Connect to the internet to edit this invoice.');
    }
    try {
      final raw = await invoices.invoice(ws, invoiceId);
      if (!current()) return;
      final view = invoiceViewFromJson(raw);
      if (view.readOnly) {
        return fail('This invoice is nullified and can no longer be edited.');
      }
      final appointmentId =
          _int(_map(raw['appointment'])['id']) ?? _int(raw['appointmentId']);
      if (appointmentId == null) {
        return fail(
          'This invoice has no appointment behind it; edit it on the web.',
        );
      }
      final (ledgers, checkoutRaw, modes) = await (
        api.ledgers(ws),
        api.appointment(ws, appointmentId),
        api.paymentModes(),
      ).wait;
      if (!current()) return;
      final draft = _str(raw['status']).toLowerCase() == 'draft';
      final edit = invoiceEditFromJson(
        raw,
        appointmentId: appointmentId,
        draft: draft,
      );
      final bill = appointmentBillFromJson(checkoutRaw);
      final overlaid = AppointmentBill(
        customer: bill.customer,
        petId: bill.petId,
        channel: bill.channel,
        visitDate: bill.visitDate,
        notes: bill.notes,
        staff: bill.staff,
        lines: [
          for (final l in bill.lines) overlayInvoiceLine(l, raw['details']),
        ],
      );
      var next = _withBill(
        state.copyWith(
          ledgers: ledgers.isEmpty ? null : ledgers,
          paymentModes: modes.modes.isEmpty ? null : modes.modes,
          furrcrewModeId: modes.furrcrew,
          paymentSplits: const {},
        ),
        overlaid,
      );
      // The overall discount as saved, ledger by ledger
      // (`deriveInvoiceDiscountState`).
      final shares = {
        for (final e in view.entities)
          if (view.discountOf(e) > 0) e.id: view.discountOf(e),
      };
      final total = shares.values.fold(0.0, (a, b) => a + b);
      next = next.copyWith(
        prepaidApplied: edit.prepaidApplied,
        overallDiscount: money(total),
        overallDiscountType: DiscountType.fixed,
        discountTarget: shares.length == 1 && next.ledgers.length > 1
            ? '${shares.keys.single}'
            : (next.ledgers.length > 1 ? targetCustom : targetSplit),
        customDiscount: shares,
        // A draft starts from its saved due; a generated invoice keeps
        // its due on the server until it's changed here.
        overallDue: draft ? money(view.due) : 0,
        dueTarget: targetCustom,
        dueSplits: draft
            ? {for (final e in view.entities) e.id: e.balanceDue}
            : const {},
        editing: () => edit.editing.copyWith(loading: false),
      );
      state = next;
      unawaited(_loadStaff(ws, state.formId));
    } on ParallelWaitError<dynamic, dynamic> catch (e) {
      final err = [
        for (final x in [e.errors.$1, e.errors.$2, e.errors.$3])
          if (x is AsyncError && x.error is ApiException)
            (x.error as ApiException).message,
      ].firstOrNull;
      fail(err ?? 'Could not load invoice details.');
    } on ApiException catch (e) {
      fail(e.message);
    } catch (_) {
      fail('Could not load invoice details.');
    }
  }

  void _setAppointment(
    CheckoutAppointment Function(CheckoutAppointment) change,
  ) {
    final a = state.appointment;
    if (a != null) state = state.copyWith(appointment: () => change(a));
  }

  /// Credit balance and past dues, like `loadCustomerDetailsAndBalance`.
  /// Either one failing leaves the bill as it is.
  Future<void> _loadBalances(String ws, String customerId, int formId) async {
    final api = ref.read(checkoutApiProvider);
    final id = int.tryParse(customerId);
    if (api == null || id == null) return;
    double? advance;
    List<DueInvoice>? dues;
    try {
      advance = await api.advance(ws, id);
    } on ApiException catch (_) {}
    try {
      dues = await api.dues(ws, id);
    } on ApiException catch (_) {}
    if (!ref.mounted || state.formId != formId) return;
    state = state.copyWith(
      customers: [
        for (final c in state.customers)
          c.id == customerId
              ? Customer(
                  id: c.id,
                  name: c.name,
                  phone: c.phone,
                  email: c.email,
                  pets: c.pets,
                  advance: advance ?? c.advance,
                  isAppUser: c.isAppUser,
                  prepaid: c.prepaid,
                  dueInvoices: dues ?? c.dueInvoices,
                  labRequests: c.labRequests,
                )
              : c,
      ],
    );
  }

  /// What the appointment screen already shows, as a bill.
  AppointmentBill _billOf(AppointmentDetail d) {
    final names = {
      for (final l in d.lines)
        if (l.staffName.isNotEmpty) l.staffName,
      if (d.staffName.isNotEmpty) d.staffName,
    }.toList();
    // No staff ids on this screen's data; the API's replace these.
    int? staffOf(String name) {
      final i = names.indexOf(name);
      return i < 0 ? null : -(i + 1);
    }

    return AppointmentBill(
      customer: d.customerId == null
          ? null
          : Customer(
              id: '${d.customerId}',
              name: d.customerName,
              phone: d.customerPhone,
              email: d.customerEmail,
              pets: [
                if (d.petId case final id?) Pet(id, d.petName, d.petBreed, ''),
              ],
            ),
      petId: d.petId,
      channel: AppointmentChannel.fromLabel(d.channelLabel)?.label ?? 'Walk In',
      visitDate: d.start,
      notes: d.notes,
      staff: [
        for (var i = 0; i < names.length; i++) StaffOption(-(i + 1), names[i]),
      ],
      lines: [
        for (final l in d.lines)
          BillLine(
            type: ItemType.service,
            name: l.serviceName,
            qty: l.quantity.toDouble(),
            rate: l.quantity > 0 ? l.amount / l.quantity : l.amount,
            staffId: staffOf(l.staffName),
          ),
        for (final p in d.products)
          BillLine(
            type: ItemType.product,
            name: p.name,
            qty: p.quantity > 0 ? p.quantity : 1,
            rate: p.price,
          ),
      ],
    );
  }

  /// [s] with the appointment's client, pet, visit and items in it.
  CheckoutState _withBill(CheckoutState s, AppointmentBill b) {
    final c = b.customer;
    final ledgers = s.ledgers;
    int ledgerFor(BillLine l) {
      if (ledgers.any((x) => x.id == l.ledgerId)) return l.ledgerId!;
      // Before the billing entities have loaded, keep the line's own.
      if (ledgers.isEmpty) return l.ledgerId ?? 0;
      return (ledgers.where((x) => x.isGst == (l.gst > 0)).firstOrNull ??
              ledgers.first)
          .id;
    }

    return s.copyWith(
      billingMode: BillingMode.client,
      customers: [
        ?c,
        for (final x in s.customers)
          if (x.id != c?.id) x,
      ],
      customerId: c?.id ?? anonymousId,
      petId: () =>
          b.petId ?? (c != null && c.pets.length == 1 ? c.pets.first.id : null),
      // A workshop bill keeps the channel it was taken on (Phone,
      // WhatsApp…), even one checkout no longer offers.
      channel:
          (_seed != null && b.channel.isNotEmpty) ||
              channels.contains(b.channel)
          ? b.channel
          : 'Walk In',
      visitDate: b.visitDate ?? s.visitDate,
      notes: b.notes,
      staff: b.staff.isEmpty ? null : b.staff,
      items: [
        for (final l in b.lines)
          CartItem(
            id: 'i${++_seq}',
            ledgerId: ledgerFor(l),
            type: l.type,
            name: l.name,
            qty: l.qty,
            unitMrp: l.mrp ?? l.rate,
            rate: l.rate,
            discount: l.discount,
            discountType: l.discountType ?? DiscountType.fixed,
            gst: l.gst,
            hsn: l.hsn,
            staffId: l.staffId,
            itemId: l.itemId,
            appointmentDetailId: l.appointmentDetailId,
            batchId: l.batchId,
            meta: l.meta,
          ),
      ],
    );
  }

  /// [id] when it's one of ours, else a taxable or exempt ledger to suit.
  int _ledgerFor(int? id, {required bool gst}) {
    final ls = state.ledgers;
    if (ls.any((l) => l.id == id)) return id!;
    return (ls.where((l) => l.isGst == gst).firstOrNull ?? ls.first).id;
  }

  // ── Items ──

  /// Adds [c] to [ledgerId], or to the ledger its tax suggests.
  void addItem(CatalogItem c, {int? ledgerId}) {
    final target = ledgerId ?? _ledgerFor(null, gst: c.gst > 0);
    state = state.copyWith(
      items: [
        ...state.items,
        CartItem(
          id: 'i${++_seq}',
          ledgerId: target,
          type: c.type,
          name: c.name,
          unitMrp: c.mrp,
          rate: c.rate,
          gst: c.gst,
          hsn: c.hsn,
          stock: c.stock,
          unit: c.unit,
          unitsPerPack: c.unitsPerPack,
          packUnit: c.packUnit,
          itemId: c.itemId,
          batchId: c.batchId,
          // A new service gets the first team member, as on the web.
          staffId: c.type == ItemType.service
              ? state.staff.firstOrNull?.id
              : null,
        ),
      ],
    );
    _retarget();
  }

  /// Whether [c] is already on the bill: the web greys it out, so the
  /// same product batch or service isn't added twice.
  bool inCart(CatalogItem c) =>
      c.itemId != null &&
      state.items.any(
        (i) =>
            i.type == c.type && i.itemId == c.itemId && i.batchId == c.batchId,
      );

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

  /// The due was changed: from now on an edited invoice uses it.
  void _touchDue() {
    final e = state.editing;
    if (e != null && !e.dueTouched) {
      state = state.copyWith(editing: () => e.copyWith(dueTouched: true));
    }
  }

  String? setOverallDue(double v) {
    _touchDue();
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
    _touchDue();
    if (target == targetCustom) {
      state = state.copyWith(dueSplits: state.dueShares, dueTarget: target);
      return null;
    }
    state = state.copyWith(dueTarget: target);
    return setOverallDue(state.overallDue);
  }

  String? setDueSplit(int ledgerId, double v) {
    _touchDue();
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
    final exempt = state.ledgerById(_ledgerFor(null, gst: false));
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
      paymentSplits: const {},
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

  /// Picks [modeId] for [ledgerId], or drops it when it is picked. Where
  /// the entity can take several modes they add up (the first one takes
  /// what the others leave); otherwise the new one replaces the old.
  void selectPaymentMode(int ledgerId, int modeId) {
    final s = state;
    final ledger = s.ledgers.where((l) => l.id == ledgerId).firstOrNull;
    final next = {...s.paymentSplits};
    final picked = <int, double?>{...?next[ledgerId]};
    if (picked.containsKey(modeId)) {
      picked.remove(modeId);
      // One mode left: it collects the rest again, as a single mode does.
      if (picked.length == 1) picked[picked.keys.first] = null;
    } else if (ledger != null && s.canSplit(ledger) && picked.isNotEmpty) {
      picked[modeId] = picked.containsValue(null) ? 0 : null;
    } else {
      picked
        ..clear()
        ..[modeId] = null;
    }
    picked.isEmpty ? next.remove(ledgerId) : next[ledgerId] = picked;
    state = s.copyWith(paymentSplits: next);
  }

  /// The amount typed for [modeId] on [ledgerId].
  void setPaymentAmount(int ledgerId, int modeId, double amount) {
    final picked = state.paymentSplits[ledgerId];
    if (picked == null || !picked.containsKey(modeId)) return;
    state = state.copyWith(
      paymentSplits: {
        ...state.paymentSplits,
        ledgerId: {...picked, modeId: math.max(0.0, money(amount))},
      },
    );
  }

  void togglePayment(int ledgerId) {
    final off = {...state.paymentOffLedgers};
    off.contains(ledgerId) ? off.remove(ledgerId) : off.add(ledgerId);
    state = state.copyWith(paymentOffLedgers: off);
  }

  // ── Submit ──

  /// Clinic dispense isn't on the API in the app yet: clears the form.
  Future<void> recordDispense() async {
    state = state.copyWith(generating: true);
    await Future.delayed(const Duration(milliseconds: 800));
    _furrcrewTimer?.cancel();
    state = _fresh();
  }

  /// `handleGenerateInvoice` for an appointment: checks the form the way
  /// the web does, then `POST /invoices`. On success the form is cleared
  /// and the new invoice id comes back; otherwise the reason.
  Future<({int? invoiceId, String? error})> generate({
    bool draft = false,
  }) async {
    ({int? invoiceId, String? error}) fail(String m) =>
        (invoiceId: null, error: m);
    final s = state;
    if (s.generating) return fail('Already generating.');
    final appointmentId = s.appointment?.appointmentId;
    // No appointment: the web's quick checkout books and bills the visit.
    final quick = s.appointment == null;
    if (_seed case final seed?) {
      if (s.isClinic && s.items.isEmpty) {
        return fail('Please add at least one item.');
      }
      final error = s.isClinic ? null : invoiceProblem(s, draft: draft);
      if (error != null) return fail(error);
      state = s.copyWith(generating: true);
      await Future<void>.delayed(const Duration(milliseconds: 400));
      try {
        lastInvoiceNo = await seed.onInvoice?.call(s, draft: draft);
      } on Object catch (e) {
        if (ref.mounted) state = state.copyWith(generating: false);
        return fail(e is ApiException ? e.message : '$e');
      }
      if (!ref.mounted) return (invoiceId: 0, error: null);
      _furrcrewTimer?.cancel();
      state = _fresh();
      return (invoiceId: 0, error: null);
    }
    if (quick && s.isClinic) {
      return fail('Clinic dispensing is not available in the app yet.');
    }
    if (!quick && appointmentId == null) {
      return fail('Wait for the appointment to finish loading.');
    }
    final ws = ref.read(authStore).user?.workspaceId;
    final api = ref.read(checkoutApiProvider);
    if (ws == null || api == null) {
      return fail('Connect to the internet to generate the invoice.');
    }
    if (s.appointment?.loading ?? false) {
      return fail('Wait for the appointment to finish loading.');
    }
    if (s.setupLoading) {
      return fail('Wait for the billing entities to finish loading.');
    }
    final error = invoiceProblem(s, draft: draft);
    if (error != null) return fail(error);

    state = s.copyWith(generating: true);
    try {
      final id = quick
          ? await api.quickCheckout(
              ws,
              quickCheckoutBody(s, draft: draft, requestId: _requestId()),
            )
          : await api.createInvoice(
              ws,
              invoiceBody(
                s,
                appointmentId: appointmentId!,
                draft: draft,
                requestId: _requestId(),
              ),
            );
      if (!ref.mounted) return (invoiceId: id, error: null);
      _furrcrewTimer?.cancel();
      state = _fresh();
      return (invoiceId: id, error: null);
    } on ApiException catch (e) {
      if (ref.mounted) state = state.copyWith(generating: false);
      final m = e.message;
      return fail(
        m.contains('Pet.getParent()')
            ? 'Please select a valid Pet to generate this invoice.'
            : m,
      );
    }
  }

  /// Saves the invoice being edited. A generated invoice goes through the
  /// server's review (`useInvoiceEditReviewStore.save`): preview, then
  /// confirm when it's ready. When the review needs a decision (money
  /// paid beyond the new total) the preview comes back to show.
  /// [excess] are the chosen resolutions for that money.
  Future<({bool saved, InvoiceEditPreview? review, String? error})> saveEdit({
    bool draft = false,
    List<Map<String, dynamic>> excess = const [],
  }) async {
    ({bool saved, InvoiceEditPreview? review, String? error}) fail(String m) =>
        (saved: false, review: null, error: m);
    final s = state;
    final e = s.editing;
    if (_seed case final seed? when e != null) {
      if (s.generating) return fail('Already saving.');
      final problem = invoiceProblem(s, draft: draft);
      if (problem != null) return fail(problem);
      if (!e.draft && excess.isEmpty) {
        final review = seed.reviewEdit?.call(e.invoiceId, s);
        if (review != null && review.unchanged) {
          return fail('Nothing has changed on this invoice.');
        }
        if (review != null && !review.readyToConfirm) {
          return (saved: false, review: review, error: null);
        }
      }
      state = s.copyWith(generating: true);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      if (!ref.mounted) return fail('Closed before saving.');
      final err = await seed.onEdit?.call(
        e.invoiceId,
        state,
        draft: draft,
        excess: excess,
      );
      if (!ref.mounted) return fail('Closed before saving.');
      if (err != null) {
        state = state.copyWith(generating: false);
        return fail(err);
      }
      _finishEdit();
      return (saved: true, review: null, error: null);
    }
    if (e == null || e.appointmentId == null) {
      return fail('Nothing to save.');
    }
    if (s.generating) return fail('Already saving.');
    final ws = ref.read(authStore).user?.workspaceId;
    final invoices = ref.read(invoicesApiProvider);
    if (ws == null || invoices == null) {
      return fail('Connect to the internet to save the invoice.');
    }
    final problem = invoiceProblem(s, draft: draft);
    if (problem != null) return fail(problem);

    final body = invoiceBody(
      s,
      appointmentId: e.appointmentId!,
      draft: draft,
      requestId: _requestId(),
    );
    if (e.finalized) {
      final v = s.visitDate;
      final day =
          '${v.year}-${'${v.month}'.padLeft(2, '0')}-'
          '${'${v.day}'.padLeft(2, '0')}';
      if (e.workflow && day == e.issueDay) body.remove('invoiceDate');
      if (e.workflow && s.petId != null) body['petId'] = s.petId;
      final advance = money(s.advanceTotal);
      body.remove('advancePayment');
      if (advance > 0) body['advancePayment'] = advance;
      if (excess.isNotEmpty) body['excessResolutions'] = excess;
    }

    state = s.copyWith(generating: true);
    try {
      if (!e.workflow || e.draft) {
        await invoices.updateInvoice(ws, e.invoiceId, body);
        _finishEdit();
        return (saved: true, review: null, error: null);
      }
      final billed = {
        for (final c in body['childInvoices'] as List)
          (c as Map)['billingEntityId'] as int,
      };
      final request = <String, dynamic>{
        'invoice': body,
        'method': 'EDIT_IN_PLACE',
        'reason': 'Invoice updated through checkout',
        'requestId': _requestId(),
        'checkoutEditor': true,
        'legacyCheckout': false,
        'paymentChanges': const <Object>[],
        'reducePaymentIdsFirst': const <Object>[],
        'explicitDueEntityIds': e.dueTouched
            ? [
                for (final l in s.ledgers)
                  if (billed.contains(l.id) && (s.dueShares[l.id] ?? 0) > 0.004)
                    l.id,
              ]
            : const <int>[],
      };
      final preview = await invoices.editPreview(ws, e.invoiceId, request);
      if (!ref.mounted) return fail('Closed before saving.');
      if (preview.unchanged) {
        state = state.copyWith(generating: false);
        return fail('Nothing has changed on this invoice.');
      }
      if (!preview.readyToConfirm) {
        state = state.copyWith(generating: false);
        return (saved: false, review: preview, error: null);
      }
      await invoices.editConfirm(ws, e.invoiceId, {
        ...request,
        'expectedVersion': preview.version,
        'previewFingerprint': preview.fingerprint,
      });
      _finishEdit();
      return (saved: true, review: null, error: null);
    } on ApiException catch (err) {
      if (ref.mounted) state = state.copyWith(generating: false);
      return fail(err.message);
    }
  }

  /// Edit Invoice on the read-only view: the form becomes editable.
  void unlockEdit() {
    final e = state.editing;
    if (e == null || !e.locked) return;
    state = state.copyWith(editing: () => e.copyWith(locked: false));
  }

  void _finishEdit() {
    if (!ref.mounted) return;
    _furrcrewTimer?.cancel();
    state = _fresh();
  }

  /// A UUID v4 for the payment plan (`crypto.randomUUID()`).
  static String _requestId() {
    final r = math.Random.secure();
    final b = [for (var i = 0; i < 16; i++) r.nextInt(256)];
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
        '${h.substring(16, 20)}-${h.substring(20)}';
  }

  void clear() {
    _furrcrewTimer?.cancel();
    state = _fresh();
  }

  /// A fresh checkout for [customerId] (and [vehicleId], a pet id here),
  /// as when Checkout is opened from a job card or a customer.
  void startFor({String? customerId, int? vehicleId}) {
    clear();
    if (customerId == null) return;
    if (!state.customers.any((c) => c.id == customerId)) return;
    selectCustomer(customerId);
    if (vehicleId != null && state.petId != vehicleId) togglePet(vehicleId);
  }

  /// After a customer or vehicle was added through the seed's forms: take
  /// the seed's customers again and pick [customerId] (and [vehicleId]).
  void adopt(String customerId, {int? vehicleId}) {
    final seed = _seed;
    if (seed == null) return;
    state = state.copyWith(customers: seed.customers);
    selectCustomer(customerId);
    if (vehicleId != null && state.petId != vehicleId) togglePet(vehicleId);
  }

  /// The invoice number the last [generate] made, with a seed.
  String? lastInvoiceNo;

  void toggleBreakdown() =>
      state = state.copyWith(breakdownOpen: !state.breakdownOpen);
  void setCustomerQuery(String q) => state = state.copyWith(customerQuery: q);
  void setCatalogQuery(String q) => state = state.copyWith(catalogQuery: q);
}

final checkoutStore = NotifierProvider<CheckoutStore, CheckoutState>(
  CheckoutStore.new,
);

// ── Invoice payload (`buildInvoicePayload`) ─────────────────

/// Why [s] can't be invoiced yet (the web's checks, in its order).
String? invoiceProblem(CheckoutState s, {required bool draft}) {
  if (s.items.isEmpty) return 'Please add at least one service or product.';
  if (s.items.any((i) => i.itemId == null) && !s.seeded) {
    return 'Remove the items added from the sample catalog; only the '
        "appointment's own services and products can be billed in the app "
        'for now.';
  }
  if (s.items.any((i) => i.qty <= 0)) {
    return 'Quantity must be more than 0 for every item.';
  }
  if (s.needsPet) return 'Select the vehicle to generate the invoice.';
  if (!draft && s.advanceError != null) return s.advanceError;
  final billed = {for (final c in s.payments) c.ledger.id};
  if (!draft &&
      s.appliedDueInvoices.any(
        (i) => !billed.contains(s.pastDueAssignments[i.id]),
      )) {
    return 'Assign every selected past-due invoice to a billed entity '
        'before checkout.';
  }
  if (!draft) {
    for (final c in s.payments) {
      if (s.sharesOf(c).length < 2) continue;
      final got = s.collectedOf(c);
      if (got > c.remainder + 0.005) {
        return 'The amounts for ${c.ledger.name} add up to more than is '
            'left to collect.';
      }
      // On an edited invoice what isn't collected now stays due.
      if (!s.editingFinalized && got < c.remainder - 0.005) {
        return 'The amounts for ${c.ledger.name} add up to less than is '
            'left to collect. Add the rest, or add it to Due.';
      }
    }
  }
  // On an edited invoice what isn't collected now stays due.
  if (draft || s.fullyCoveredByCredit || s.editingFinalized) return null;
  final unpaid = [
    for (final c in s.payments)
      if (c.remainder > 0.005 &&
          (s.paymentOffLedgers.contains(c.ledger.id) ||
              s.paymentModeByLedger[c.ledger.id] == null))
        c.ledger.name,
  ];
  if (unpaid.isEmpty) return null;
  return 'Please select a payment mode for: ${unpaid.join(', ')}. '
      'Otherwise, add this amount to Due to proceed further.';
}

/// `POST /invoices` body for [s], one child invoice per billed entity.
Map<String, dynamic> invoiceBody(
  CheckoutState s, {
  required int appointmentId,
  required bool draft,
  required String requestId,
}) {
  final visit = s.visitDate.toUtc();
  final start = visit.toIso8601String();
  final end = visit.add(const Duration(minutes: 30)).toIso8601String();
  final channel = AppointmentChannel.fromLabel(s.channel)?.api ?? 'WalkIn';
  final calcs = s.calcs;
  final payments = s.payments;
  final usesSources = payments.any((c) => c.ledger.sources.isNotEmpty);
  final covered = s.fullyCoveredByCredit;
  int? chosen;
  for (final c in payments) {
    if (s.paymentOffLedgers.contains(c.ledger.id)) continue;
    chosen ??= s.paymentModeByLedger[c.ledger.id];
  }
  int? modeOf(Ledger l) {
    final picked = s.paymentOffLedgers.contains(l.id)
        ? null
        : s.paymentModeByLedger[l.id];
    if (l.sources.isEmpty) return picked;
    return l.sources.where((x) => x.id == picked).firstOrNull?.modeId;
  }

  Map<String, dynamic> discount(CartItem i) => {
    'discountType': i.discountType == DiscountType.fixed
        ? 'fixed'
        : 'percentage',
    'appliedDiscountScale': i.discount,
    'discount': money(i.discountAmount),
  };

  final prepaidBound = s.items.any((i) => i.appointmentDetailId != null);
  final toPay = money(calcs.fold<double>(0, (a, c) => a + c.toPay));
  final prepaid = money(calcs.fold<double>(0, (a, c) => a + c.prepaid));

  return {
    'invoiceDate': start,
    'appointmentId': appointmentId,
    'channel': channel,
    'notes': s.notes,
    'paymentModeId': draft || covered || usesSources
        ? null
        : (chosen ?? (s.editingFinalized ? null : s.furrcrewModeId)),
    if (!draft && usesSources)
      'paymentPlan': {
        'strategy': 'SEPARATE',
        'pastDueAllocations': [
          for (final i in s.appliedDueInvoices)
            {
              'invoiceId': i.id,
              'billingEntityId': s.pastDueAssignments[i.id],
              'amount': i.balanceDue,
            },
        ],
        'entityPayments': [
          for (final c in payments)
            {
              'billingEntityId': c.ledger.id,
              'payments': [
                if (c.remainder > 0.005)
                  for (final e in s.sharesOf(c).entries)
                    if (e.value > 0.005)
                      {'paymentSourceId': e.key, 'amount': money(e.value)},
              ],
            },
        ],
        'requestId': requestId,
      },
    'subtotal': money(calcs.fold<double>(0, (a, c) => a + c.payable)),
    'discountTotal': money(
      calcs.fold<double>(0, (a, c) => a + c.discountShare),
    ),
    'taxTotal': money(calcs.fold<double>(0, (a, c) => a + c.gst)),
    'balanceDue': money(s.totalDue),
    'total': prepaidBound ? money(toPay + prepaid) : (covered ? 0 : toPay),
    'isDraft': draft,
    'dueInvoices': draft ? const <int>[] : [...s.appliedDueIds],
    if (s.appliedLabIds.isNotEmpty) 'labRequestIds': [...s.appliedLabIds],
    if (s.appliedAdvance > 0) 'advancePayment': money(s.appliedAdvance),
    'childInvoices': [
      for (final c in calcs)
        if (s.itemsOf(c.ledger.id) case final items when items.isNotEmpty)
          {
            'billingEntityId': c.ledger.id,
            'services': [
              for (final i in items)
                if (i.type == ItemType.service)
                  {
                    'petId': s.petId ?? 0,
                    'serviceId': i.itemId ?? 0,
                    'appointmentDetailId': ?i.appointmentDetailId,
                    'teamMemberId': (i.staffId ?? 0) > 0 ? i.staffId : 0,
                    'price': i.rate,
                    'quantity': i.qty,
                    ...discount(i),
                    'duration': 30,
                    'startDate': start,
                    'endDate': end,
                  },
            ],
            'products': [
              for (final i in items)
                if (i.type == ItemType.product)
                  {
                    'productId': i.itemId ?? 0,
                    'batchId': ?i.batchId,
                    'quantity': i.byPack ? i.qty * i.unitsPerPack : i.qty,
                    'price': i.byPack ? i.rate / i.unitsPerPack : i.rate,
                    'meta': {
                      ...i.meta,
                      'selectedUnit': i.byPack ? 'pack' : 'dispense',
                    },
                    ...discount(i),
                  },
            ],
            'invoice': {
              'invoiceDate': start,
              'channel': channel,
              'notes': s.notes,
              'paymentModeId': draft || covered
                  ? null
                  : (modeOf(c.ledger) ??
                        chosen ??
                        (s.editingFinalized ? null : s.furrcrewModeId)),
              'subtotal': money(items.fold<double>(0, (a, i) => a + i.gross)),
              'discountTotal': money(
                items.fold<double>(
                      0,
                      (a, i) =>
                          a +
                          (i.appointmentDetailId != null
                              ? 0
                              : i.discountAmount),
                    ) +
                    c.discountShare,
              ),
              'taxTotal': money(c.gst),
              'balanceDue': money(c.due),
              'total': c.total,
              'advancePayment': money(c.advance),
              'isDraft': draft,
            },
          },
    ],
  };
}

/// `quickCheckout` body for a bill with no appointment: the client and
/// pet, the visit, every line, the overall invoice and one child invoice
/// per billed entity (the invoice body, arranged as the web sends it).
Map<String, dynamic> quickCheckoutBody(
  CheckoutState s, {
  required bool draft,
  required String requestId,
}) {
  final b = invoiceBody(
    s,
    appointmentId: 0,
    draft: draft,
    requestId: requestId,
  );
  final children = [
    for (final c in b['childInvoices'] as List) c as Map<String, dynamic>,
  ];
  final visit = s.visitDate.toUtc();
  return {
    'customerId': s.customerId == anonymousId
        ? null
        : int.tryParse(s.customerId),
    'petId': s.petId,
    'startDate': visit.toIso8601String(),
    'endDate': visit.add(const Duration(minutes: 30)).toIso8601String(),
    'channel': b['channel'],
    'notes': b['notes'],
    if (b['paymentPlan'] != null) 'paymentPlan': b['paymentPlan'],
    'services': [
      for (final c in children)
        for (final x in c['services'] as List)
          {...x as Map<String, dynamic>}..remove('appointmentDetailId'),
    ],
    'products': [for (final c in children) ...c['products'] as List],
    'invoice': {
      'invoiceDate': b['invoiceDate'],
      'channel': b['channel'],
      'notes': b['notes'],
      'paymentModeId': b['paymentModeId'],
      'subtotal': b['subtotal'],
      'discountTotal': b['discountTotal'],
      'taxTotal': b['taxTotal'],
      'balanceDue': b['balanceDue'],
      'total': b['total'],
      'isDraft': draft,
      'dueInvoices': b['dueInvoices'],
      if (b['labRequestIds'] != null) 'labRequestIds': b['labRequestIds'],
      if (b['advancePayment'] != null) 'advancePayment': b['advancePayment'],
    },
    'isDraft': draft,
    'childInvoices': children,
  };
}

// ── Invoice edit seed ─────────────────────────────────────

/// [line] with the price, discount and batch the invoice saved for it
/// (matched like the web: by appointment row, else product and batch).
BillLine overlayInvoiceLine(BillLine line, Object? details) {
  final rows = _maps(details);
  final src = line.source;
  Map<String, dynamic>? row;
  if (src != null) {
    row = rows
        .where(
          (d) => d['modelType'] == src.kind && _int(d['modelId']) == src.id,
        )
        .firstOrNull;
  }
  if (row == null && line.type == ItemType.product && line.itemId != null) {
    row = rows
        .where(
          (d) =>
              d['modelType'] == 'Product' &&
              _int(d['modelId']) == line.itemId &&
              (_int(_map(d['meta'])['productBatch']) ?? 0) ==
                  (line.batchId ?? 0),
        )
        .firstOrNull;
  }
  if (row == null) return line;
  final meta = _map(row['meta']);
  final type = _str(row['discountType']).toLowerCase();
  return line.copyWith(
    rate: _num(row['unitPrice']),
    discount: line.appointmentDetailId != null
        ? 0
        : _num(row['appliedDiscountScale']),
    discountType: type == 'fixed'
        ? DiscountType.fixed
        : type == 'percentage'
        ? DiscountType.percentage
        : null,
    hsn: line.type == ItemType.product && _str(meta['hsnCode']).isNotEmpty
        ? _str(meta['hsnCode'])
        : null,
    batchId: _int(meta['productBatch']),
    meta: line.type == ItemType.product ? {...line.meta, ...meta} : null,
  );
}

/// What an invoice already holds, for editing it: money collected by
/// ledger, advance applied, and whether the FurrCrew prepayment still
/// applies (it doesn't once anything else was paid).
({InvoiceEditing editing, bool prepaidApplied}) invoiceEditFromJson(
  Map<String, dynamic> raw, {
  required int appointmentId,
  required bool draft,
}) {
  final payments = _maps(raw['payments']);
  bool furrcrew(Map<String, dynamic> p) {
    final mode = _str(p['paymentMode'] ?? p['paymentMethod']).toLowerCase();
    return mode.contains('furrcrew') || mode.contains('app');
  }

  final prepaidApplied = !payments.any(
    (p) =>
        _str(p['paymentMode'] ?? p['paymentMethod']).isNotEmpty && !furrcrew(p),
  );
  final children = _maps(raw['childInvoices']);
  final single = children.length == 1
      ? _int(_map(children.single['billingEntity'])['id'])
      : _int(_map(raw['billingEntity'])['id']);

  final paid = <int, double>{};
  void add(int? id, double v) {
    final key = id ?? single;
    if (key != null) paid[key] = money((paid[key] ?? 0) + v);
  }

  if (!draft) {
    for (final p in payments) {
      final status = _str(p['status']).toLowerCase();
      if (status.isNotEmpty && status != 'completed' && status != 'refunded') {
        continue;
      }
      // The prepayment is counted as prepaid, not as a payment.
      if (prepaidApplied && furrcrew(p)) continue;
      final sign = status == 'refunded' ? -1 : 1;
      final allocations = _maps(p['allocations']);
      if (_str(p['collectionStrategy']).toUpperCase() == 'COMBINED' &&
          allocations.isNotEmpty) {
        for (final a in allocations) {
          add(_int(a['billingEntityId']), sign * (_num(a['amount']) ?? 0));
        }
      } else {
        add(
          _int(p['billingEntityId']) ?? _int(_map(p['receivingEntity'])['id']),
          sign * (_num(p['amountPaid']) ?? 0),
        );
      }
    }
  }

  final advance = <int, double>{};
  if (!draft) {
    for (final a in _maps(raw['advanceApplications'])) {
      final id = _int(a['billingEntityId']) ?? single;
      if (id != null) {
        advance[id] = money((advance[id] ?? 0) + (_num(a['amount']) ?? 0));
      }
    }
  }

  final dues = children.isEmpty
      ? (_num(raw['balanceDue']) ?? 0)
      : children.fold<double>(0, (s, c) => s + (_num(c['balanceDue']) ?? 0));
  final issue = _str(raw['issueDate']);
  return (
    editing: InvoiceEditing(
      invoiceId: _int(raw['id']) ?? 0,
      number: invoiceDisplayNumber(raw),
      appointmentId: appointmentId,
      workflow: raw['editWorkflowAvailable'] == true,
      draft: draft,
      paid: {
        for (final e in paid.entries)
          if (e.value > 0.004) e.key: e.value,
      },
      advance: advance,
      priorDue: money(dues),
      issueDay: issue.length >= 10 ? issue.substring(0, 10) : '',
    ),
    prepaidApplied: prepaidApplied,
  );
}

Map<String, dynamic> _map(Object? v) =>
    v is Map ? Map<String, dynamic>.from(v) : const {};

List<Map<String, dynamic>> _maps(Object? v) => [
  if (v is List)
    for (final x in v)
      if (x is Map) Map<String, dynamic>.from(x),
];

String _str(Object? v) => v == null ? '' : '$v'.trim();

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');

double? _num(Object? v) =>
    v is num ? v.toDouble() : double.tryParse('${v ?? ''}');
