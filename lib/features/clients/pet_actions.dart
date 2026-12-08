import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../auth/auth_store.dart';
import 'clients_api.dart';
import 'clients_store.dart';

/// Pet add / edit / delete / life status against the API (the web's
/// `customersApi` pet calls). Offline, or in tests, they change the local
/// list instead. Each returns an error message, or null.

// ── Master data (breeds, coat colours, sexes, Yes/No) ─────

class PetMasters {
  const PetMasters({this.items = const [], this.loading = false, this.error});

  final List<MasterType> items;
  final bool loading;
  final String? error;

  bool get ready => items.isNotEmpty;

  List<String> _names(String type) => [
    for (final m in items)
      if (m.type == type) m.name,
  ];

  List<String> breeds(String species) => _names('$species Breed Type');
  List<String> colors(String species) => _names('$species Coat Color Type');
  List<String> get sexes => _names('Pet Gender Type');

  /// Client genders (`Gender Type`).
  List<String> get clientGenders => _names('Gender Type');

  int? idOf(String type, String name) {
    final n = name.trim().toLowerCase();
    if (n.isEmpty) return null;
    return items
        .where((m) => m.type == type && m.name.toLowerCase() == n)
        .firstOrNull
        ?.id;
  }
}

class PetMastersStore extends Notifier<PetMasters> {
  @override
  PetMasters build() => const PetMasters();

  /// Loads once per session; call again after an error to retry.
  Future<void> ensure() async {
    if (state.ready || state.loading) return;
    final api = ref.read(clientsApiProvider);
    if (api == null) return;
    state = const PetMasters(loading: true);
    try {
      final items = await api.petMasters();
      if (ref.mounted) state = PetMasters(items: items);
    } on ApiException catch (e) {
      if (ref.mounted) state = PetMasters(error: e.message);
    }
  }
}

final petMastersStore = NotifierProvider<PetMastersStore, PetMasters>(
  PetMastersStore.new,
);

// ── Actions ───────────────────────────────────────────────

/// The Add / Edit Pet form's fields.
class PetFields {
  const PetFields({
    required this.name,
    required this.species,
    required this.breed,
    required this.sex,
    required this.dob,
    required this.weightKg,
    required this.color,
    required this.neutered,
    required this.microchip,
  });

  final String name;
  final String species;
  final String breed;
  final String sex;
  final DateTime? dob;
  final double? weightKg;
  final String color;
  final bool neutered;
  final String microchip;
}

({ClientsApi api, String ws})? _remote(WidgetRef ref) {
  final api = ref.read(clientsApiProvider);
  final ws = ref.read(authStore).user?.workspaceId;
  return api == null || ws == null ? null : (api: api, ws: ws);
}

/// Creates a pet for [clientId], or updates [existing].
Future<String?> savePet(
  WidgetRef ref,
  int clientId,
  PetFields f, {
  Pet? existing,
}) async {
  final store = ref.read(clientsStore.notifier);
  final remote = _remote(ref);
  if (remote == null) {
    _saveLocally(ref, clientId, f, existing);
    return null;
  }
  final body = petBody(f, ref.read(petMastersStore), base: existing?.raw);
  try {
    if (existing == null) {
      await remote.api.createPet(remote.ws, clientId, body);
    } else {
      await remote.api.updatePet(remote.ws, clientId, existing.id, body);
    }
  } on ApiException catch (e) {
    return e.message;
  }
  return store.loadDetail(clientId);
}

Future<String?> deletePet(WidgetRef ref, int clientId, int petId) async {
  final store = ref.read(clientsStore.notifier);
  final remote = _remote(ref);
  if (remote == null) {
    store.deletePet(clientId, petId);
    return null;
  }
  try {
    await remote.api.deletePet(remote.ws, clientId, petId);
  } on ApiException catch (e) {
    return e.message;
  }
  return store.loadDetail(clientId);
}

/// What marking the pet deceased would cancel; null offline (nothing to
/// check). Throws [ApiException] when the check fails.
Future<DeceasedImpact?> deceasedImpact(
  WidgetRef ref,
  int clientId,
  int petId,
) async {
  final remote = _remote(ref);
  if (remote == null) return null;
  return remote.api.deceasedImpact(remote.ws, clientId, petId);
}

Future<String?> setPetLifeStatus(
  WidgetRef ref,
  int clientId,
  int petId, {
  required bool deceased,
  DateTime? on,
  String notes = '',
  String? token,
}) async {
  final store = ref.read(clientsStore.notifier);
  final remote = _remote(ref);
  if (remote == null) {
    store.setDeceased(
      clientId,
      petId,
      deceased: deceased,
      on: on,
      notes: notes,
    );
    return null;
  }
  try {
    await remote.api.setLifeStatus(
      remote.ws,
      clientId,
      petId,
      deceased: deceased,
      on: on,
      notes: notes,
      token: token,
    );
  } on ApiException catch (e) {
    return e.message;
  }
  return store.loadDetail(clientId);
}

void _saveLocally(WidgetRef ref, int clientId, PetFields f, Pet? existing) {
  final store = ref.read(clientsStore.notifier);
  if (existing != null) {
    store.updatePet(
      clientId,
      existing.edited(
        name: f.name,
        species: f.species,
        breed: f.breed,
        sex: f.sex,
        dob: f.dob ?? existing.dob,
        weightKg: f.weightKg ?? 0,
        color: f.color,
        neutered: f.neutered,
        microchip: f.microchip,
      ),
    );
    return;
  }
  final petId = store.newId();
  store.addPet(
    clientId,
    Pet(
      id: petId,
      name: f.name,
      species: f.species,
      breed: f.breed,
      sex: f.sex,
      dob: f.dob ?? DateTime.now(),
      dobKnown: f.dob != null,
      weightKg: f.weightKg ?? 0,
      color: f.color,
      avatar: avatarColors[petId % avatarColors.length],
      neutered: f.neutered,
      microchip: f.microchip,
    ),
  );
}

/// `UpdatePetPayload`. Editing starts from the pet as the API sent it
/// ([base]) so fields this form doesn't show go back unchanged.
Map<String, dynamic> petBody(
  PetFields f,
  PetMasters m, {
  Map<String, dynamic>? base,
}) {
  final b = base ?? const <String, dynamic>{};
  int? idIn(String key) {
    final v = b[key];
    return v is Map && v['id'] is num ? (v['id'] as num).toInt() : null;
  }

  // Raw metrics come as a list of {name, value, unit}.
  final raw = <String, Map<String, dynamic>>{
    for (final e in (b['metrics'] is List ? b['metrics'] as List : const []))
      if (e is Map && e['name'] != null)
        '${e['name']}': Map<String, dynamic>.from(e),
  };
  Map<String, dynamic>? measured(String name, String unit) {
    final e = raw[name];
    final v = double.tryParse('${e?['value'] ?? ''}');
    if (v == null) return null;
    return {'value': v, 'unit': '${e?['unit'] ?? unit}'};
  }

  int? whole(String name) =>
      double.tryParse('${raw[name]?['value'] ?? ''}')?.round();
  String text(String name) => '${raw[name]?['value'] ?? ''}';

  final weight = f.weightKg != null && f.weightKg! > 0
      ? {'value': f.weightKg, 'unit': '${raw['weight']?['unit'] ?? 'kg'}'}
      : measured('weight', 'kg');
  final type = f.species.isEmpty
      ? 'Dog'
      : f.species[0].toUpperCase() + f.species.substring(1).toLowerCase();

  return {
    'name': f.name,
    'type': type,
    'dob': f.dob?.toUtc().toIso8601String(),
    'marks': '${b['marks'] ?? ''}',
    'microchipId': f.microchip,
    'behaviorId': idIn('behavior'),
    'bloodTypeId': idIn('bloodType'),
    'breedId':
        m.idOf('$type Breed Type', f.breed) ?? _keep(b, 'breed', f.breed),
    'colorId':
        m.idOf('$type Coat Color Type', f.color) ?? _keep(b, 'color', f.color),
    'genderId': m.idOf('Pet Gender Type', f.sex) ?? _keep(b, 'gender', f.sex),
    'neuteredId':
        m.idOf('Boolean Type', f.neutered ? 'Yes' : 'No') ??
        _keep(b, 'neutered', f.neutered ? 'Yes' : 'No'),
    'meta': {
      'vaccinated': false,
      if (b['meta'] is Map) ...Map<String, dynamic>.from(b['meta'] as Map),
    },
    'metrics': {
      'weight': ?weight,
      'height': ?measured('height', 'cm'),
      'temperature': ?measured('temperature', 'degC'),
      'respiratoryRate': ?whole('respiratoryRate'),
      'heartRate': ?whole('heartRate'),
      'mucousMembraneColor': text('mucousMembraneColor'),
      'activityLevel': text('activityLevel'),
      'mentation': text('mentation'),
    },
    'petParents': [
      for (final p in (b['petParents'] is List ? b['petParents'] as List : []))
        if (p is Map)
          {
            'name': '${p['name'] ?? ''}',
            'phone': '${p['phone'] ?? ''}',
            'email': '${p['email'] ?? ''}',
            if (p['countryCode'] != null) 'countryCode': '${p['countryCode']}',
            'relation': p['relation'] is Map
                ? (p['relation'] as Map)['id']
                : p['relation'],
          },
    ],
  };
}

/// The pet's current id for [key] when its name didn't change (so an
/// unknown master list doesn't wipe it).
int? _keep(Map<String, dynamic> base, String key, String name) {
  final v = base[key];
  if (v is! Map || v['id'] is! num) return null;
  final current = '${v['name'] ?? ''}'.trim().toLowerCase();
  return current == name.trim().toLowerCase() ? (v['id'] as num).toInt() : null;
}

/// Creates a client on the server (the web's `createCustomer`, without
/// address or pets) and refreshes the list. Returns the new id, or the
/// error to show.
Future<(int?, String?)> createClientRemote(
  WidgetRef ref, {
  required String name,
  required String countryCode,
  required String phone,
  String altPhone = '',
  String email = '',
  String gender = '',
  Set<int> groupIds = const {},
}) async {
  final remote = _remote(ref);
  if (remote == null) return (null, 'Connect to the internet to add a client.');
  await ref.read(petMastersStore.notifier).ensure();
  final genderId = ref.read(petMastersStore).idOf('Gender Type', gender);
  final groups = groupIds.toList();
  try {
    final id = await remote.api.createClient(remote.ws, {
      'name': name,
      'email': email.isEmpty ? null : email,
      'phone': phone,
      'altPhone': altPhone,
      'countryCode': countryCode,
      'genderId': genderId,
      'notes': '',
      'clientGroupId': groups.isEmpty ? null : groups.first,
      'categories': groups,
      'meta': {
        'altPhones': [if (altPhone.isNotEmpty) altPhone],
      },
      'address': null,
      'pets': const [],
    });
    ref.read(clientsStore.notifier).reload();
    return (id, null);
  } on ApiException catch (e) {
    return (null, e.message);
  }
}
