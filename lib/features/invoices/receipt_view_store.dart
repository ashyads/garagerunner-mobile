import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/api/api_time.dart';
import '../../core/names.dart';
import '../auth/auth_store.dart';
import 'invoices_api.dart';

/// Which receipt to open: by id and record type, or by number.
typedef ReceiptKey = ({int id, String recordType, String number});

ReceiptKey receiptKeyOf(ReceiptRow r) =>
    (id: r.id, recordType: r.recordType, number: r.number);

class ReceiptPet {
  const ReceiptPet({
    required this.name,
    this.id,
    this.breed = '',
    this.species = '',
    this.sex = '',
    this.dob,
  });

  final int? id;
  final String name;
  final String breed;
  final String species;
  final String sex;
  final DateTime? dob;

  /// The web's `formatSpecies`: "Canine (Dog)", "Feline (Cat)", else as is.
  String get speciesLabel => switch (species.toLowerCase().trim()) {
    'dog' || 'canine' => 'Canine (Dog)',
    'cat' || 'feline' => 'Feline (Cat)',
    _ => species,
  };

  /// The web's `calculatePetAge`: "2 yr. 3 mn.", "2 yr.", "5 mn." or "".
  String get age => petAge(dob);
}

/// "2 yr. 3 mn." from a date of birth, as the receipt page shows it.
String petAge(DateTime? dob, {DateTime? now}) {
  if (dob == null) return '';
  final t = now ?? DateTime.now();
  var months = (t.year - dob.year) * 12 + t.month - dob.month;
  if (t.day < dob.day) months--;
  if (months < 0) return '';
  final y = months ~/ 12, m = months % 12;
  if (y > 0 && m > 0) return '$y yr. $m mn.';
  if (y > 0) return '$y yr.';
  if (m > 0) return '$m mn.';
  return '';
}

/// Money from this receipt applied to one invoice.
class ReceiptAllocation {
  const ReceiptAllocation({
    required this.number,
    required this.amount,
    this.invoiceId,
    this.entity = '',
  });

  final int? invoiceId;
  final String number;
  final String entity;
  final double amount;
}

/// A way to send the receipt to the client.
enum ShareChannel {
  sms('SMS', 'Send on SMS'),
  email('EMAIL', 'Send on Email'),
  whatsApp('WHATSAPP', 'Send on WhatsApp'),
  push('PUSH', 'Send on FurrCrew App');

  const ShareChannel(this.api, this.label);
  final String api;
  final String label;
}

/// The channels a "Share to Client" sheet offers (GarageRunner's
/// customers have no app, so no push).
final shareChannelsProvider = Provider<List<ShareChannel>>(
  (_) => ShareChannel.values,
);

class ShareOption {
  const ShareOption({
    required this.available,
    this.recipient = '',
    this.reason = '',
  });

  final bool available;
  final String recipient;
  final String reason;
}

/// `ReceiptDetail`: the receipt, where its money went and how to share it.
class ReceiptView {
  const ReceiptView({
    required this.row,
    this.clientId,
    this.clientPhone = '',
    this.pets = const [],
    this.showPets = false,
    this.allocations = const [],
    this.reference = '',
    this.refundReason = '',
    this.internalNote = '',
    this.cashReturned = 0,
    this.advanceBooked = 0,
    this.replaces = '',
    this.replacedBy = '',
    this.reissued = false,
    this.voidedAt,
    this.voidReason = '',
    this.pdf = '',
    this.sharing = const {},
    this.invoiceId,
    this.generatedOn,
  });

  /// The invoice behind the receipt, for the visit's date and time.
  final int? invoiceId;
  final DateTime? generatedOn;

  /// The list fields (number, kind, amount, date, method, client, ...).
  final ReceiptRow row;
  final int? clientId;
  final String clientPhone;
  final List<ReceiptPet> pets;

  /// `displayContext == "PETS"`: the receipt is about a visit, so the pet
  /// shows; otherwise only the client does.
  final bool showPets;
  final List<ReceiptAllocation> allocations;
  final String reference;
  final String refundReason;
  final String internalNote;
  final double cashReturned;
  final double advanceBooked;
  final String replaces;
  final String replacedBy;
  final bool reissued;
  final DateTime? voidedAt;
  final String voidReason;

  /// Public link to the receipt PDF (`downloadUrl`).
  final String pdf;

  /// Per channel; empty on older servers, where every channel is offered.
  final Map<ShareChannel, ShareOption> sharing;

  bool get refund => row.isRefund;
  String get title => refund ? 'Refund Receipt' : 'Payment Receipt';
  bool get hasClient => !row.anonymous;
  bool get canShare => hasClient && !row.voided;

  ShareOption shareOption(ShareChannel c) => sharing.isEmpty
      ? const ShareOption(available: true)
      : (sharing[c] ?? const ShareOption(available: false));
}

extension on ReceiptRow {
  bool get anonymous =>
      clientName.isEmpty || clientName.toLowerCase() == 'anonymous';
}

/// Parses `GET /pos-receipts/{id}` or `/pos-receipts/management/{number}`.
ReceiptView? receiptViewFromJson(Map<String, dynamic> d) {
  final receipt = _map(d['receipt']);
  final details = _map(d['clientDetails']);
  final legacy = _map(receipt['client']);
  final client = details.isNotEmpty ? details : legacy;
  final name = _str(client['name']);
  final row = receiptRowFromJson({
    ...receipt,
    if (name.isNotEmpty) 'client': {'name': name},
  });
  if (row == null) return null;

  final phone = _str(client['phone']);
  final code = _str(client['countryCode']);
  final apiPets = _maps(d['petDetails']);
  final pets = [
    for (final p in apiPets.isNotEmpty ? apiPets : _maps(receipt['pets']))
      if (_str(p['name']).isNotEmpty)
        ReceiptPet(
          id: _int(p['id']),
          name: titleName(_str(p['name'])),
          breed: titleName(_named(p['breed'])),
          species: titleName(_named(p['species'] ?? p['type'])),
          sex: titleName(_named(p['sex'] ?? p['gender'])),
          dob: parseApiTime(p['dateOfBirth'] ?? p['dob']),
        ),
  ];

  final kind = _str(receipt['receiptKind']);
  final refund = _map(d['refund']);
  final context = _str(d['displayContext']).toUpperCase();
  final ownerOnly = context.isNotEmpty
      ? context == 'CLIENT'
      : (kind == 'REFUND' && _str(refund['target']) == 'ADVANCE') ||
            kind == 'ADVANCE' ||
            (pets.isEmpty && name.isNotEmpty);

  return ReceiptView(
    row: row,
    clientId: _int(client['id']),
    clientPhone: phone.isEmpty
        ? ''
        : [code, phone].where((x) => x.isNotEmpty).join(' '),
    pets: pets,
    showPets: context.isNotEmpty
        ? context == 'PETS' && pets.isNotEmpty
        : !ownerOnly && pets.isNotEmpty,
    allocations: [
      for (final a in _maps(d['allocations']))
        ReceiptAllocation(
          invoiceId: _int(a['invoiceId']),
          number: _str(a['billingInvoiceNumber']).isNotEmpty
              ? _str(a['billingInvoiceNumber'])
              : _str(a['invoiceNumber']),
          entity: _str(a['billingEntityName']),
          amount: (_num(a['amount']) ?? 0).abs(),
        ),
    ],
    reference: _str(d['transactionReference']),
    refundReason: _str(refund['reason']),
    internalNote: _str(d['internalNote']),
    cashReturned: _num(receipt['cashReturnedAmount']) ?? 0,
    advanceBooked: _num(receipt['advanceBookedAmount']) ?? 0,
    replaces: _str(receipt['replacesReceiptNumber']),
    replacedBy: _str(receipt['replacedByReceiptNumber']),
    reissued: receipt['reissuedAt'] != null,
    voidedAt: parseApiTime(receipt['voidedAt']),
    voidReason: _str(receipt['voidReason']),
    pdf: _str(d['downloadUrl']).isNotEmpty
        ? _str(d['downloadUrl'])
        : _str(receipt['downloadUrl']),
    invoiceId:
        _int(receipt['invoiceId']) ??
        _int(_maps(d['allocations']).firstOrNull?['invoiceId']),
    generatedOn: parseApiTime(receipt['generatedOn']),
    sharing: {
      for (final s in _maps(d['sharing']))
        for (final c in ShareChannel.values)
          if (c.api == _str(s['channel']).toUpperCase())
            c: ShareOption(
              available: s['available'] == true,
              recipient: _str(s['recipient']),
              reason: _str(s['reason']),
            ),
    },
  );
}

// ── Store ────────────────────────────────────────────────

class ReceiptViewState {
  const ReceiptViewState({
    this.loading = true,
    this.error,
    this.receipt,
    this.sharing,
    this.shared = const {},
    this.visitStart,
    this.visitEnd,
    this.invoicePet,
  });

  /// From the invoice's appointment (else the receipt's date), for the
  /// pet card's "07 Dec 2026 | 10:30 AM - 11:00 AM".
  final DateTime? visitStart;
  final DateTime? visitEnd;

  /// The invoice's pet, filling gaps (sex, birth date) in the receipt's.
  final ReceiptPet? invoicePet;

  /// The receipt's first pet, completed from the invoice when it's the same.
  ReceiptPet? get pet {
    final p = receipt?.pets.firstOrNull;
    if (p == null) return null;
    final i = invoicePet;
    if (i == null || (p.id != null && i.id != null && p.id != i.id)) return p;
    return ReceiptPet(
      id: p.id ?? i.id,
      name: p.name,
      breed: p.breed.isEmpty ? i.breed : p.breed,
      species: p.species.isEmpty ? i.species : p.species,
      sex: p.sex.isEmpty ? i.sex : p.sex,
      dob: p.dob ?? i.dob,
    );
  }

  final bool loading;
  final String? error;
  final ReceiptView? receipt;

  /// The channel being sent on.
  final ShareChannel? sharing;

  /// Channels sent on since the page opened.
  final Set<ShareChannel> shared;

  ReceiptViewState copyWith({
    bool? loading,
    String? Function()? error,
    ReceiptView? receipt,
    ShareChannel? Function()? sharing,
    Set<ShareChannel>? shared,
    DateTime? visitStart,
    DateTime? visitEnd,
    ReceiptPet? invoicePet,
  }) => ReceiptViewState(
    loading: loading ?? this.loading,
    error: error == null ? this.error : error(),
    receipt: receipt ?? this.receipt,
    sharing: sharing == null ? this.sharing : sharing(),
    shared: shared ?? this.shared,
    visitStart: visitStart ?? this.visitStart,
    visitEnd: visitEnd ?? this.visitEnd,
    invoicePet: invoicePet ?? this.invoicePet,
  );
}

/// Receipts the app keeps itself (see `InvoicesSeed`).
final receiptViewSeedProvider = Provider<ReceiptView? Function(ReceiptKey)?>(
  (_) => null,
);

class ReceiptViewStore extends Notifier<ReceiptViewState> {
  ReceiptViewStore(this.key);

  final ReceiptKey key;
  int _request = 0;
  Future<void>? _loading;

  @override
  ReceiptViewState build() {
    Future.microtask(load);
    return const ReceiptViewState();
  }

  ({InvoicesApi api, String ws})? get _remote {
    final api = ref.read(invoicesApiProvider);
    final ws = ref.read(authStore).user?.workspaceId;
    return api == null || ws == null ? null : (api: api, ws: ws);
  }

  /// Loads the receipt; a call while one is running waits for that one.
  Future<void> load() =>
      _loading ??= _load().whenComplete(() => _loading = null);

  Future<void> _load() async {
    if (ref.read(receiptViewSeedProvider) case final seed?) {
      final receipt = seed(key);
      state = ReceiptViewState(
        loading: false,
        receipt: receipt,
        visitStart: receipt?.row.date,
        error: receipt == null ? 'This receipt is no longer on file.' : null,
      );
      return;
    }
    final r = _remote;
    if (r == null) {
      state = const ReceiptViewState(
        loading: false,
        error: 'Connect to the internet to view this receipt.',
      );
      return;
    }
    final request = ++_request;
    bool current() => ref.mounted && request == _request;
    state = state.copyWith(loading: true, error: () => null);
    try {
      final raw = await r.api.receiptDetail(
        r.ws,
        id: key.id,
        recordType: key.recordType,
        number: key.number,
      );
      final receipt = receiptViewFromJson(raw);
      if (!current()) return;
      state = receipt == null
          ? state.copyWith(loading: false, error: () => 'Receipt not found.')
          : state.copyWith(
              loading: false,
              receipt: receipt,
              visitStart: receipt.generatedOn,
            );
      if (receipt?.invoiceId case final id?) await _enrich(r, id, current);
    } on ApiException catch (e) {
      if (!current()) return;
      state = state.copyWith(loading: false, error: () => e.message);
    } catch (_) {
      if (!current()) return;
      state = state.copyWith(
        loading: false,
        error: () => 'The receipts request could not be completed.',
      );
    }
  }

  /// The visit's times and the pet's details from the invoice. Optional:
  /// a failure keeps the receipt's own date.
  Future<void> _enrich(
    ({InvoicesApi api, String ws}) r,
    int invoiceId,
    bool Function() current,
  ) async {
    try {
      final d = await r.api.invoice(r.ws, invoiceId);
      if (!current()) return;
      final apt = _map(d['appointment']);
      final pet = _map(d['pet']).isNotEmpty ? _map(d['pet']) : _map(apt['pet']);
      state = state.copyWith(
        visitStart: parseApiTime(apt['startDate'] ?? d['appointmentDate']),
        visitEnd: parseApiTime(apt['endDate']),
        invoicePet: pet.isEmpty
            ? null
            : ReceiptPet(
                id: _int(pet['id']),
                name: titleName(_str(pet['name'])),
                breed: titleName(_named(pet['breed'])),
                species: titleName(_named(pet['type'] ?? pet['species'])),
                sex: titleName(_named(pet['gender'] ?? pet['sex'])),
                dob: parseApiTime(pet['dob'] ?? pet['dateOfBirth']),
              ),
      );
    } catch (_) {}
  }

  /// Sends the receipt on [c]. Returns an error message, or null.
  Future<String?> share(ShareChannel c) async {
    // Kept on the phone: recorded as sent until the backend sends it.
    if (ref.read(receiptViewSeedProvider) != null) {
      if (state.receipt == null || state.sharing != null) return null;
      state = state.copyWith(sharing: () => c);
      await Future<void>.delayed(const Duration(milliseconds: 600));
      if (ref.mounted) {
        state = state.copyWith(
          sharing: () => null,
          shared: {...state.shared, c},
        );
      }
      return null;
    }
    final r = _remote;
    final receipt = state.receipt;
    if (r == null) return 'Connect to the internet to share this receipt.';
    if (receipt == null || state.sharing != null) return null;
    state = state.copyWith(sharing: () => c);
    try {
      await r.api.shareReceipt(
        r.ws,
        receipt.row.number,
        sms: c == ShareChannel.sms,
        email: c == ShareChannel.email,
        whatsApp: c == ShareChannel.whatsApp,
        push: c == ShareChannel.push,
      );
    } on ApiException catch (e) {
      if (ref.mounted) state = state.copyWith(sharing: () => null);
      return e.message;
    } catch (_) {
      if (ref.mounted) state = state.copyWith(sharing: () => null);
      return 'Failed to share via ${c.label.replaceFirst('Send on ', '')}';
    }
    if (ref.mounted) {
      state = state.copyWith(sharing: () => null, shared: {...state.shared, c});
    }
    return null;
  }
}

final receiptViewStore = NotifierProvider.autoDispose
    .family<ReceiptViewStore, ReceiptViewState, ReceiptKey>(
      ReceiptViewStore.new,
    );

Map<String, dynamic> _map(Object? v) =>
    v is Map ? Map<String, dynamic>.from(v) : const {};

List<Map<String, dynamic>> _maps(Object? v) => [
  if (v is List)
    for (final x in v)
      if (x is Map) Map<String, dynamic>.from(x),
];

String _str(Object? v) => v == null ? '' : '$v'.trim();

String _named(Object? v) => v is Map ? _str(v['name']) : _str(v);

int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');

double? _num(Object? v) =>
    v is num ? v.toDouble() : double.tryParse('${v ?? ''}');
