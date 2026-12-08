import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/api/api_config.dart';
import '../../core/api/api_time.dart';
import '../../core/names.dart';
import '../auth/auth_store.dart';
import 'clients_api.dart';
import 'clients_store.dart';

/// Pet ownership transfer and pet merge, as the web's
/// `useTransferOwnershipStore` / `useCustomerPetMergeStore` run them:
/// every step is checked by the server and confirmed with the preview's
/// fingerprint.

// ── Models ──────────────────────────────────────────────────────────────

class Blocker {
  const Blocker(this.code, this.message);
  final String code;
  final String message;
}

class TransferAppointment {
  const TransferAppointment({
    required this.id,
    required this.bookingNumber,
    required this.start,
    required this.status,
    required this.completes,
  });
  final int id;
  final String bookingNumber;
  final DateTime? start;
  final String status;

  /// Marked Completed (in progress) rather than Cancelled (not started).
  final bool completes;
}

class AppointmentReview {
  const AppointmentReview(this.appointments, this.fingerprint);
  final List<TransferAppointment> appointments;
  final String fingerprint;
}

/// The compared pet details (`TransferProfileField`), in the web's order.
const petCompareFields = [
  ('species', 'Species'),
  ('breed', 'Breed'),
  ('sex', 'Sex'),
  ('dob', 'Date of Birth'),
  ('color', 'Color'),
  ('neutered', 'Neutered/Spayed'),
  ('behaviour', 'Behaviour'),
  ('bloodType', 'Blood Type'),
  ('microchip', 'Microchip ID'),
  ('marks', 'Distinctive Marks'),
  ('status', 'Status'),
];

class PetProfile {
  const PetProfile({
    required this.petId,
    required this.name,
    required this.fields,
    required this.recordCount,
    required this.canMerge,
    this.mergeBlockers = const [],
  });
  final int petId;
  final String name;
  final Map<String, String> fields;
  final int recordCount;
  final bool canMerge;
  final List<Blocker> mergeBlockers;

  /// A field's value; "name" is the pet's name.
  String value(String field) => field == 'name' ? name : (fields[field] ?? '');
}

class TransferPreview {
  const TransferPreview({
    required this.petName,
    required this.counts,
    required this.canTransfer,
    required this.blockers,
    required this.warnings,
    required this.removesFurrcrewLink,
    required this.matchingPets,
    this.sourceProfile,
    this.fingerprint,
  });
  final String petName;
  final Map<String, int> counts;
  final bool canTransfer;
  final List<Blocker> blockers;
  final List<String> warnings;
  final bool removesFurrcrewLink;
  final PetProfile? sourceProfile;
  final List<PetProfile> matchingPets;
  final String? fingerprint;

  /// Blockers that stop the move (a duplicate name is handled by choice).
  List<Blocker> get hardBlockers =>
      blockers.where((b) => b.code != 'DUPLICATE_PET_NAME').toList();
}

/// What moves with the pet (`transferCountLabels`).
const transferCountLabels = [
  ('appointments', 'Appointments'),
  ('visits', 'Visits'),
  ('soap', 'SOAP Records'),
  ('prescriptions', 'Prescriptions'),
  ('events', 'Timeline Events'),
  ('vitals', 'Vitals'),
  ('allergies', 'Allergies'),
  ('labRecords', 'Lab Records'),
  ('documents', 'Documents'),
  ('labRequests', 'Lab Requests'),
  ('invoices', 'Invoices'),
  ('uploadedFiles', 'Uploaded Files'),
];

class MergePreview {
  const MergePreview({
    required this.survivor,
    required this.candidates,
    required this.fingerprint,
    this.activityBlockers = const {},
  });
  final PetProfile survivor;
  final List<PetProfile> candidates;
  final String fingerprint;
  final Map<int, List<Blocker>> activityBlockers;
}

/// Whether two pet names look like the same pet: one starts the other,
/// or they are at most two edits apart (`similarPetName`).
bool similarPetName(String a, String b) {
  final x = a.trim().toLowerCase(), y = b.trim().toLowerCase();
  if (x.isEmpty || y.isEmpty) return false;
  if (x.startsWith(y) || y.startsWith(x)) return true;
  var prev = List<int>.generate(y.length + 1, (i) => i);
  for (var i = 1; i <= x.length; i++) {
    final cur = [i];
    for (var j = 1; j <= y.length; j++) {
      cur.add(
        [
          cur[j - 1] + 1,
          prev[j] + 1,
          prev[j - 1] + (x[i - 1] == y[j - 1] ? 0 : 1),
        ].reduce(math.min),
      );
    }
    prev = cur;
  }
  return prev[y.length] <= 2;
}

/// The default side for a differing field: keep the existing value,
/// unless only the other side has one.
String defaultSide(String from, String to) =>
    to.trim().isEmpty && from.trim().isNotEmpty ? 'source' : 'destination';

bool _same(String a, String b) =>
    a.trim().toLowerCase() == b.trim().toLowerCase();

String _requestId() {
  final r = math.Random.secure();
  String hex(int n) =>
      List.generate(n, (_) => r.nextInt(16).toRadixString(16)).join();
  return '${hex(8)}-${hex(4)}-4${hex(3)}-a${hex(3)}-${hex(12)}';
}

// ── API ─────────────────────────────────────────────────────────────────

class PetTransferApi {
  const PetTransferApi(this._api);
  final ApiClient _api;

  static String _transfer(String ws, int clientId, int petId) =>
      '${Endpoints.pet(ws, clientId, petId)}/ownership-transfer';

  Future<List<Blocker>> blockers(String ws, int clientId, int petId) async {
    final res = await _api.get('${_transfer(ws, clientId, petId)}/blockers');
    final data = res is Map ? res['data'] : null;
    if (res is! Map || res['success'] == false || data is! List) {
      throw ApiException(_msg(res, 'Could not check transfer eligibility'));
    }
    return _blockers(data);
  }

  Future<AppointmentReview> appointments(
    String ws,
    int clientId,
    int petId,
  ) async => _review(
    await _api.get('${_transfer(ws, clientId, petId)}/appointments'),
    'Could not check appointments',
  );

  Future<AppointmentReview> resolveAppointments(
    String ws,
    int clientId,
    int petId,
    String fingerprint,
  ) async => _review(
    await _api.post(
      '${_transfer(ws, clientId, petId)}/appointments/resolve',
      data: {'expectedFingerprint': fingerprint},
    ),
    'Could not resolve appointments',
  );

  Future<TransferPreview> preview(
    String ws,
    int clientId,
    int petId,
    int destinationId,
  ) async {
    final d = _data(
      await _api.get(
        '${_transfer(ws, clientId, petId)}/preview',
        query: {'destinationCustomerId': destinationId},
      ),
      'Could not preview the pet transfer',
    );
    final counts = d['counts'] is Map ? d['counts'] as Map : const {};
    return TransferPreview(
      petName: _str(d['petName']),
      counts: {
        for (final (k, _) in transferCountLabels) k: _int(counts[k]) ?? 0,
      },
      canTransfer: d['canTransfer'] == true,
      blockers: _blockers(d['blockers']),
      warnings: [for (final w in (d['warnings'] as List? ?? [])) '$w'],
      removesFurrcrewLink: d['removesFurrcrewLink'] == true,
      sourceProfile: d['sourceProfile'] is Map
          ? _profile(Map<String, dynamic>.from(d['sourceProfile'] as Map))
          : null,
      matchingPets: [for (final p in _maps(d['matchingPets'])) _profile(p)],
      fingerprint: d['fingerprint'] == null ? null : _str(d['fingerprint']),
    );
  }

  /// Returns the pet's id with its new owner and that owner's id.
  Future<({int petId, int destinationId, String petName, String ownerName})>
  confirm(String ws, int clientId, int petId, Map<String, Object?> body) async {
    final d = _data(
      await _api.post(_transfer(ws, clientId, petId), data: body),
      'Could not transfer ownership',
    );
    return (
      petId: _int(d['petId']) ?? petId,
      destinationId: _int(d['destinationCustomerId']) ?? 0,
      petName: _str(d['petName']),
      ownerName: _str(d['destinationCustomerName']),
    );
  }

  static String _merge(String ws, int clientId, int petId) =>
      '${Endpoints.pet(ws, clientId, petId)}/merge';

  Future<MergePreview> mergePreview(String ws, int clientId, int petId) async {
    final d = _data(
      await _api.get('${_merge(ws, clientId, petId)}/preview'),
      'Could not load pets for merging',
    );
    final act = d['activityBlockers'] is Map
        ? d['activityBlockers'] as Map
        : const {};
    return MergePreview(
      survivor: _profile(Map<String, dynamic>.from(d['survivor'] as Map)),
      candidates: [for (final p in _maps(d['candidates'])) _profile(p)],
      fingerprint: _str(d['fingerprint']),
      activityBlockers: {
        for (final e in act.entries)
          ?int.tryParse('${e.key}'): _blockers(e.value),
      },
    );
  }

  Future<({int petId, String name})> merge(
    String ws,
    int clientId,
    int petId, {
    required int duplicatePetId,
    required Map<String, String> choices,
    required String fingerprint,
  }) async {
    final d = _data(
      await _api.post(
        _merge(ws, clientId, petId),
        data: {
          'duplicatePetId': duplicatePetId,
          'fieldChoices': choices,
          'expectedFingerprint': fingerprint,
        },
      ),
      'Could not merge pets',
    );
    return (petId: _int(d['petId']) ?? petId, name: _str(d['name']));
  }

  static AppointmentReview _review(Object? res, String fallback) {
    final d = _data(res, fallback);
    return AppointmentReview([
      for (final a in _maps(d['appointments']))
        TransferAppointment(
          id: _int(a['id']) ?? 0,
          bookingNumber: _str(a['bookingNumber']),
          start: parseApiTime(a['startDate']),
          status: _str(a['status']),
          completes: a['action'] == 'Completed',
        ),
    ], _str(d['fingerprint']));
  }

  static PetProfile _profile(Map<String, dynamic> p) {
    final f = p['fields'] is Map ? p['fields'] as Map : const {};
    return PetProfile(
      petId: _int(p['petId']) ?? 0,
      name: titleName(_str(p['name'])),
      fields: {
        for (final e in f.entries)
          '${e.key}': e.value == null ? '' : '${e.value}',
      },
      recordCount: _int(p['recordCount']) ?? 0,
      canMerge: p['canMerge'] == true,
      mergeBlockers: _blockers(p['mergeBlockers']),
    );
  }

  static List<Blocker> _blockers(Object? v) => [
    for (final b in _maps(v)) Blocker(_str(b['code']), _str(b['message'])),
  ];

  static Map<String, dynamic> _data(Object? res, String fallback) {
    final d = res is Map ? res['data'] : null;
    if (res is! Map || res['success'] == false || d is! Map) {
      throw ApiException(_msg(res, fallback));
    }
    return Map<String, dynamic>.from(d);
  }

  static String _msg(Object? res, String fallback) {
    final m = res is Map ? _str(res['message']) : '';
    return m.isEmpty ? fallback : m;
  }
}

List<Map<String, dynamic>> _maps(Object? v) => [
  for (final e in (v is List ? v : const []))
    if (e is Map) Map<String, dynamic>.from(e),
];
int? _int(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');
String _str(Object? v) => v == null ? '' : '$v';

final petTransferApiProvider = Provider<PetTransferApi?>((ref) {
  final api = ref.watch(apiClientProvider);
  return api == null ? null : PetTransferApi(api);
});

// ── Transfer store ──────────────────────────────────────────────────────

enum TransferStep { gate, select, confirm }

enum TransferAction { merge, transferNew }

/// The client a pet moves to.
class TransferTarget {
  const TransferTarget({
    required this.id,
    required this.name,
    this.phone = '',
    this.isNew = false,
  });
  final int id;
  final String name;
  final String phone;
  final bool isNew;
}

class TransferState {
  const TransferState({
    this.step = TransferStep.gate,
    this.checking = true,
    this.gateError,
    this.blockers = const [],
    this.review,
    this.resolving = false,
    this.newClient = false,
    this.query = '',
    this.searching = false,
    this.results = const [],
    this.selected,
    this.target,
    this.loadingPreview = false,
    this.preview,
    this.action,
    this.mergeTargetId,
    this.choices = const {},
    this.newName = '',
    this.requestId = '',
    this.transferring = false,
    this.error,
  });

  final TransferStep step;

  /// Checking blockers and unfinished appointments.
  final bool checking;
  final String? gateError;
  final List<Blocker> blockers;
  final AppointmentReview? review;
  final bool resolving;
  final bool newClient;
  final String query;
  final bool searching;
  final List<Client> results;
  final Client? selected;
  final TransferTarget? target;
  final bool loadingPreview;
  final TransferPreview? preview;
  final TransferAction? action;
  final int? mergeTargetId;
  final Map<String, String> choices;
  final String newName;
  final String requestId;
  final bool transferring;
  final String? error;

  List<PetProfile> get matching => preview?.matchingPets ?? const [];

  PetProfile? get mergeTarget =>
      matching.where((p) => p.petId == mergeTargetId).firstOrNull;

  bool get duplicateNewName => matching.any((p) => _same(p.name, newName));

  /// Blocked from moving on to the confirm step.
  bool get selectBlocked =>
      checking || gateError != null || blockers.isNotEmpty;

  bool get canConfirm =>
      !loadingPreview &&
      !transferring &&
      preview != null &&
      preview!.hardBlockers.isEmpty &&
      action != null &&
      (action != TransferAction.merge ||
          (mergeTarget != null && mergeTarget!.canMerge)) &&
      (action != TransferAction.transferNew ||
          (newName.trim().isNotEmpty &&
              newName.trim().length <= 255 &&
              !duplicateNewName));

  String get confirmLabel => action == TransferAction.merge
      ? 'Merge & Transfer Ownership'
      : matching.isNotEmpty && action == TransferAction.transferNew
      ? 'Transfer as New Pet'
      : 'Confirm Transfer';

  TransferState copyWith({
    TransferStep? step,
    bool? checking,
    String? Function()? gateError,
    List<Blocker>? blockers,
    AppointmentReview? Function()? review,
    bool? resolving,
    bool? newClient,
    String? query,
    bool? searching,
    List<Client>? results,
    Client? Function()? selected,
    TransferTarget? Function()? target,
    bool? loadingPreview,
    TransferPreview? Function()? preview,
    TransferAction? Function()? action,
    int? Function()? mergeTargetId,
    Map<String, String>? choices,
    String? newName,
    String? requestId,
    bool? transferring,
    String? Function()? error,
  }) => TransferState(
    step: step ?? this.step,
    checking: checking ?? this.checking,
    gateError: gateError == null ? this.gateError : gateError(),
    blockers: blockers ?? this.blockers,
    review: review == null ? this.review : review(),
    resolving: resolving ?? this.resolving,
    newClient: newClient ?? this.newClient,
    query: query ?? this.query,
    searching: searching ?? this.searching,
    results: results ?? this.results,
    selected: selected == null ? this.selected : selected(),
    target: target == null ? this.target : target(),
    loadingPreview: loadingPreview ?? this.loadingPreview,
    preview: preview == null ? this.preview : preview(),
    action: action == null ? this.action : action(),
    mergeTargetId: mergeTargetId == null ? this.mergeTargetId : mergeTargetId(),
    choices: choices ?? this.choices,
    newName: newName ?? this.newName,
    requestId: requestId ?? this.requestId,
    transferring: transferring ?? this.transferring,
    error: error == null ? this.error : error(),
  );
}

/// Key: (source client id, pet id).
class TransferStore extends Notifier<TransferState> {
  TransferStore(this.key);
  final (int, int) key;
  int get _clientId => key.$1;
  int get _petId => key.$2;

  Timer? _debounce;
  int _search = 0;
  int _check = 0;

  @override
  TransferState build() {
    ref.onDispose(() => _debounce?.cancel());
    return const TransferState();
  }

  String? get _ws => ref.read(authStore).user?.workspaceId;
  PetTransferApi? get _api => ref.read(petTransferApiProvider);

  /// Starts over: eligibility first, then picking the new owner.
  void open() {
    _debounce?.cancel();
    _search++;
    state = TransferState(requestId: _requestId());
    checkEligibility();
  }

  Future<void> checkEligibility() async {
    final api = _api, ws = _ws;
    if (api == null || ws == null) {
      state = state.copyWith(
        checking: false,
        gateError: () => 'Transfer details are incomplete',
      );
      return;
    }
    final n = ++_check;
    state = state.copyWith(checking: true, gateError: () => null);
    try {
      final r = await (
        api.blockers(ws, _clientId, _petId),
        api.appointments(ws, _clientId, _petId),
      ).wait;
      if (!ref.mounted || n != _check) return;
      state = state.copyWith(
        checking: false,
        blockers: r.$1,
        review: () => r.$2,
        step: r.$2.appointments.isNotEmpty
            ? TransferStep.gate
            : (state.step == TransferStep.gate
                  ? TransferStep.select
                  : state.step),
      );
    } on ParallelWaitError<
      (List<Blocker>?, AppointmentReview?),
      (AsyncError?, AsyncError?)
    > catch (e) {
      if (!ref.mounted || n != _check) return;
      final err = e.errors.$1?.error ?? e.errors.$2?.error;
      state = state.copyWith(
        checking: false,
        step: TransferStep.gate,
        gateError: () => err is ApiException
            ? err.message
            : 'Could not check transfer eligibility',
      );
    }
  }

  /// Completes in-progress and cancels unstarted appointments, then
  /// checks again. It takes effect even if the transfer isn't finished.
  Future<void> resolveAppointments() async {
    final api = _api, ws = _ws, review = state.review;
    if (api == null || ws == null || review == null || state.resolving) {
      return;
    }
    state = state.copyWith(resolving: true, gateError: () => null);
    String? err;
    try {
      await api.resolveAppointments(ws, _clientId, _petId, review.fingerprint);
    } on ApiException catch (e) {
      err = e.message;
    }
    if (!ref.mounted) return;
    await checkEligibility();
    if (!ref.mounted) return;
    state = state.copyWith(
      resolving: false,
      gateError: err == null ? null : () => err,
      step: err == null ? null : TransferStep.gate,
    );
  }

  void setNewClient(bool v) {
    if (state.transferring) return;
    _search++;
    state = state.copyWith(
      newClient: v,
      selected: () => null,
      searching: false,
      error: () => null,
    );
  }

  /// Search clients (not this one), 350ms after typing stops.
  void setQuery(String q) {
    _search++;
    _debounce?.cancel();
    state = state.copyWith(query: q, selected: () => null, error: () => null);
    if (q.trim().isEmpty) {
      state = state.copyWith(results: const [], searching: false);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () => _find(q));
  }

  Future<void> _find(String q) async {
    final api = ref.read(clientsApiProvider), ws = _ws;
    if (api == null || ws == null) return;
    final n = ++_search;
    state = state.copyWith(searching: true);
    try {
      final page = await api.list(ws, page: 0, size: 50, search: q.trim());
      if (!ref.mounted || n != _search) return;
      state = state.copyWith(
        searching: false,
        results: page.clients.where((c) => c.id != _clientId).toList(),
      );
    } on ApiException catch (e) {
      if (!ref.mounted || n != _search) return;
      state = state.copyWith(searching: false, error: () => e.message);
    }
  }

  void select(Client c) =>
      state = state.copyWith(selected: () => c, error: () => null);

  void setError(String? e) => state = state.copyWith(error: () => e);

  /// Moves to the confirm step for [target] and loads the preview.
  Future<void> prepare(TransferTarget target) async {
    final api = _api, ws = _ws;
    if (state.selectBlocked) return;
    if (api == null || ws == null) {
      setError('Transfer details are incomplete');
      return;
    }
    final session = _requestId();
    state = state.copyWith(
      target: () => target,
      step: TransferStep.confirm,
      preview: () => null,
      action: () => null,
      mergeTargetId: () => null,
      choices: const {},
      newName: '',
      requestId: session,
      loadingPreview: true,
      error: () => null,
    );
    try {
      final p = await api.preview(ws, _clientId, _petId, target.id);
      if (!ref.mounted || state.requestId != session) return;
      final m = p.matchingPets;
      state = state.copyWith(
        preview: () => p,
        loadingPreview: false,
        action: () => m.isEmpty ? TransferAction.transferNew : null,
        mergeTargetId: () => m.length == 1 ? m.first.petId : null,
        newName: p.petName,
      );
    } on ApiException catch (e) {
      if (!ref.mounted || state.requestId != session) return;
      state = state.copyWith(loadingPreview: false, error: () => e.message);
    }
  }

  void chooseAction(TransferAction a) {
    if (state.transferring) return;
    final target = state.mergeTarget;
    if (a == TransferAction.merge && target != null && !target.canMerge) {
      return;
    }
    final choices = <String, String>{};
    final source = state.preview?.sourceProfile;
    if (a == TransferAction.merge && target != null && source != null) {
      for (final (f, _) in petCompareFields) {
        final from = source.value(f), to = target.value(f);
        if (!_same(from, to)) choices[f] = defaultSide(from, to);
      }
    }
    state = state.copyWith(
      action: () => a,
      choices: choices,
      error: () => null,
      requestId: _requestId(),
    );
  }

  void chooseMergeTarget(int id) {
    if (state.transferring) return;
    state = state.copyWith(
      mergeTargetId: () => id,
      action: () => null,
      choices: const {},
      error: () => null,
      requestId: _requestId(),
    );
  }

  void chooseField(String field, String side) {
    if (state.transferring) return;
    state = state.copyWith(
      choices: {...state.choices, field: side},
      error: () => null,
      requestId: _requestId(),
    );
  }

  void setNewName(String v) {
    if (state.transferring) return;
    state = state.copyWith(
      newName: v,
      error: () => null,
      requestId: _requestId(),
    );
  }

  void back() {
    if (state.transferring) return;
    state = state.copyWith(
      step: TransferStep.select,
      target: () => null,
      preview: () => null,
      action: () => null,
      mergeTargetId: () => null,
      choices: const {},
      newName: '',
      requestId: _requestId(),
      loadingPreview: false,
      error: () => null,
    );
    checkEligibility();
  }

  /// Returns where the pet went, or null (the reason is in [TransferState.error]).
  Future<({int petId, int destinationId, String petName, String ownerName})?>
  confirm() async {
    final s = state, api = _api, ws = _ws, target = s.target;
    if (s.transferring) return null;
    if (api == null || ws == null || target == null) {
      setError('Transfer details are incomplete');
      return null;
    }
    final p = s.preview;
    if (p == null || s.action == null || p.hardBlockers.isNotEmpty) {
      setError('Review the transfer and choose how to transfer this pet.');
      return null;
    }
    if (s.action == TransferAction.merge &&
        (s.mergeTarget == null || !s.mergeTarget!.canMerge)) {
      setError('Select an eligible existing pet profile to merge.');
      return null;
    }
    final name = s.newName.trim();
    if (s.action == TransferAction.transferNew &&
        (name.isEmpty || name.length > 255 || s.duplicateNewName)) {
      setError(
        'Enter a distinct name for the transferred pet (maximum 255 '
        'characters).',
      );
      return null;
    }
    state = state.copyWith(transferring: true, error: () => null);
    try {
      final r = await api.confirm(ws, _clientId, _petId, {
        'destinationCustomerId': target.id,
        'action': s.action == TransferAction.merge ? 'MERGE' : 'TRANSFER_NEW',
        if (s.action == TransferAction.merge) ...{
          'destinationPetId': s.mergeTargetId,
          'fieldChoices': s.choices,
        } else
          'transferredPetName': name,
        'expectedFingerprint': p.fingerprint,
        'requestId': s.requestId,
      });
      if (ref.mounted) state = state.copyWith(transferring: false);
      return r;
    } on ApiException catch (e) {
      if (ref.mounted) {
        state = state.copyWith(transferring: false, error: () => e.message);
      }
      return null;
    }
  }
}

final transferStore =
    NotifierProvider.family<TransferStore, TransferState, (int, int)>(
      TransferStore.new,
    );

// ── Merge store ─────────────────────────────────────────────────────────

class MergeState {
  const MergeState({
    this.loading = true,
    this.merging = false,
    this.step = 1,
    this.error,
    this.preview,
    this.selectedId,
    this.choices = const {},
  });

  final bool loading;
  final bool merging;
  final int step;
  final String? error;
  final MergePreview? preview;
  final int? selectedId;
  final Map<String, String> choices;

  PetProfile? get other =>
      preview?.candidates.where((p) => p.petId == selectedId).firstOrNull;

  /// Open work on either pet that must be finished first.
  List<(String, Blocker)> get activityBlockers => [
    for (final pet in [preview?.survivor, other])
      if (pet != null)
        for (final b
            in preview?.activityBlockers[pet.petId] ?? const <Blocker>[])
          (pet.name, b),
  ];

  /// Candidates, similar names first, then by name.
  List<PetProfile> get candidates {
    final name = preview?.survivor.name ?? '';
    int sim(PetProfile p) => similarPetName(name, p.name) ? 0 : 1;
    return [...?preview?.candidates]..sort(
      (a, b) => sim(a) != sim(b) ? sim(a) - sim(b) : a.name.compareTo(b.name),
    );
  }

  /// The side kept for [field] (the default when not chosen).
  String sideOf(String field) {
    final o = other, s = preview?.survivor;
    if (choices[field] case final c?) return c;
    if (o == null || s == null) return 'destination';
    return defaultSide(s.value(field), o.value(field));
  }

  MergeState copyWith({
    bool? loading,
    bool? merging,
    int? step,
    String? Function()? error,
    MergePreview? Function()? preview,
    int? Function()? selectedId,
    Map<String, String>? choices,
  }) => MergeState(
    loading: loading ?? this.loading,
    merging: merging ?? this.merging,
    step: step ?? this.step,
    error: error == null ? this.error : error(),
    preview: preview == null ? this.preview : preview(),
    selectedId: selectedId == null ? this.selectedId : selectedId(),
    choices: choices ?? this.choices,
  );
}

/// Key: (client id, pet id).
class MergeStore extends Notifier<MergeState> {
  MergeStore(this.key);
  final (int, int) key;
  int _gen = 0;

  @override
  MergeState build() => const MergeState();

  Future<void> open() async {
    final api = ref.read(petTransferApiProvider);
    final ws = ref.read(authStore).user?.workspaceId;
    final n = ++_gen;
    state = const MergeState();
    if (api == null || ws == null) {
      state = state.copyWith(loading: false, error: () => 'Not signed in.');
      return;
    }
    try {
      final p = await api.mergePreview(ws, key.$1, key.$2);
      if (ref.mounted && n == _gen) {
        state = state.copyWith(loading: false, preview: () => p);
      }
    } on ApiException catch (e) {
      if (ref.mounted && n == _gen) {
        state = state.copyWith(loading: false, error: () => e.message);
      }
    }
  }

  void select(int id) {
    final p = state.preview?.candidates.where((x) => x.petId == id).firstOrNull;
    if (state.merging || p == null || !p.canMerge) return;
    if (state.selectedId != id) {
      state = state.copyWith(
        selectedId: () => id,
        choices: const {},
        error: () => null,
      );
    }
  }

  void next() {
    if (state.selectedId != null &&
        !state.merging &&
        state.activityBlockers.isEmpty) {
      state = state.copyWith(step: 2);
    }
  }

  void back() {
    if (!state.merging) state = state.copyWith(step: 1);
  }

  void choose(String field, String side) {
    if (!state.merging) {
      state = state.copyWith(choices: {...state.choices, field: side});
    }
  }

  /// Merges the picked duplicate into this pet. Returns the kept pet, or
  /// null (the reason is in [MergeState.error]).
  Future<({int petId, String name})?> confirm() async {
    final s = state, p = s.preview, other = s.selectedId;
    final api = ref.read(petTransferApiProvider);
    final ws = ref.read(authStore).user?.workspaceId;
    if (s.merging || p == null || other == null || s.step != 2) return null;
    if (s.activityBlockers.isNotEmpty || api == null || ws == null) {
      return null;
    }
    state = state.copyWith(merging: true, error: () => null);
    try {
      final r = await api.merge(
        ws,
        key.$1,
        key.$2,
        duplicatePetId: other,
        choices: s.choices,
        fingerprint: p.fingerprint,
      );
      if (ref.mounted) state = state.copyWith(merging: false);
      return r;
    } on ApiException catch (e) {
      if (ref.mounted) {
        state = state.copyWith(merging: false, error: () => e.message);
      }
      return null;
    }
  }
}

final mergeStore = NotifierProvider.family<MergeStore, MergeState, (int, int)>(
  MergeStore.new,
);
