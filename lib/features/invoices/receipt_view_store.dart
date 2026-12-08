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
  const ReceiptPet({required this.name, this.breed = '', this.species = ''});

  final String name;
  final String breed;
  final String species;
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
    this.sharing = const {},
  });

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
          name: titleName(_str(p['name'])),
          breed: titleName(_named(p['breed'])),
          species: titleName(_named(p['species'] ?? p['type'])),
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
  });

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
  }) => ReceiptViewState(
    loading: loading ?? this.loading,
    error: error == null ? this.error : error(),
    receipt: receipt ?? this.receipt,
    sharing: sharing == null ? this.sharing : sharing(),
    shared: shared ?? this.shared,
  );
}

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
          : state.copyWith(loading: false, receipt: receipt);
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

  /// Sends the receipt on [c]. Returns an error message, or null.
  Future<String?> share(ShareChannel c) async {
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
