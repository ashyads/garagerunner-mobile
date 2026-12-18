import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/garage_api.dart';
import '../data/garage_data.dart';
import '../invoices/bills_api.dart' show serverBillingProvider;
import '../settings/settings_api.dart'
    show serverError, serviceFromApi, settingsServer;
import '../settings/business_data.dart' show businessStore;

/// The workshop's rate card, as the dashboard's `CATALOG`: labour lines
/// (and the old part rows the sample keeps beside them). Service
/// Management edits it; checkout, estimates, bills and returns read it.
/// A line's place in the list is its checkout item id
/// (`labourItemBase + index`), so new services go on the end and nothing
/// is ever removed.
class ServicesStore extends Notifier<List<Map<String, dynamic>>> {
  @override
  List<Map<String, dynamic>> build() {
    // A real session's rate card is the server's catalog, in its order.
    if (ref.watch(garageApiProvider) != null) {
      return [
        for (final c
            in ref.watch(serverBillingProvider).value?.catalog ??
                const <Map<String, dynamic>>[])
          serviceFromApi(c),
      ];
    }
    final raw = ref.watch(garageDataProvider).raw['checkout'] as Map?;
    return [
      for (final x in raw?['CATALOG'] as List? ?? const [])
        Map<String, dynamic>.from(x as Map),
    ];
  }

  /// "L-08": one more than the highest labour id.
  String nextId() {
    final n = state
        .where((c) => c['kind'] == 'labour')
        .map((c) => int.tryParse('${c['id']}'.replaceAll(RegExp(r'\D'), '')))
        .fold(0, (a, b) => b != null && b > a ? b : a);
    return 'L-${'${n + 1}'.padLeft(2, '0')}';
  }

  /// Saves [item]: replaces the line with its id, or adds it at the end.
  /// Saves on the server in a real session; returns its error, if any.
  Future<String?> save(Map<String, dynamic> item, {required bool isNew}) async {
    final s = ref.read(settingsServer);
    if (s != null) return serverError(() => s.saveService(item, isNew: isNew));
    final at = state.indexWhere((c) => c['id'] == item['id']);
    state = at < 0
        ? [...state, item]
        : [for (final (i, c) in state.indexed) i == at ? item : c];
    return null;
  }

  /// Active ⇄ Inactive; inactive services stay on old bills but are hidden
  /// from checkout.
  Future<String?> toggle(String id) async {
    final s = ref.read(settingsServer);
    if (s != null) {
      final c = state.firstWhere((c) => c['id'] == id);
      return serverError(() => s.setServiceActive(id, c['active'] == false));
    }
    state = [
      for (final c in state)
        c['id'] == id ? {...c, 'active': c['active'] == false} : c,
    ];
    return null;
  }
}

final servicesStore =
    NotifierProvider<ServicesStore, List<Map<String, dynamic>>>(
      ServicesStore.new,
    );

/// Labour lines only.
final labourProvider = Provider<List<Map<String, dynamic>>>(
  (ref) => [
    for (final c in ref.watch(servicesStore))
      if (c['kind'] == 'labour') c,
  ],
);

List<String> _strs(Object? v) => [for (final x in v as List? ?? const []) '$x'];

/// Business lists the service form picks from.
final serviceOptionsProvider =
    Provider<
      ({
        List<String> categories,
        List<String> durations,
        List<String> vehicleTypes,
        List<({String slot, String name, bool gst})> entities,
      })
    >((ref) {
      final biz = ref.watch(businessStore);
      return (
        categories: _strs(biz['SERVICE_CATEGORIES']),
        durations: _strs(biz['DURATIONS']),
        vehicleTypes: _strs(biz['VEHICLE_TYPES']),
        entities: [
          for (final e in biz['ENTITIES'] as List? ?? const [])
            if ((e as Map)['active'] != false)
              (
                slot: '${e['slot']}',
                name: '${e['displayName'] ?? e['legalName'] ?? ''}',
                gst: e['gstRegistered'] == true,
              ),
        ],
      );
    });
