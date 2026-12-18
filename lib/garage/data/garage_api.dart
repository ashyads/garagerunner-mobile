import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../features/auth/auth_api.dart';
import '../../features/auth/auth_store.dart';

/// One page of a list (`{items, total, skip, limit}` from the backend).
class ApiPage<T> {
  const ApiPage(
    this.items, {
    required this.total,
    this.skip = 0,
    this.limit = 0,
  });

  final List<T> items;
  final int total;
  final int skip;
  final int limit;

  bool get hasMore => skip + items.length < total;
}

/// The garage screens' way to the GarageRunner backend, over the app's
/// [ApiClient] (cookie session, XSRF, one refresh-and-retry, readable
/// [ApiException]s). Answers are unwrapped: sign-in style
/// `{success, message, data}` gives `data`; everything else is the record.
class GarageApi {
  const GarageApi(this._client);

  final ApiClient _client;

  /// `data` from `{success, message, data}`, else the body itself.
  static Object? unwrap(Object? body) =>
      body is Map && body.containsKey('success') && body.containsKey('data')
      ? body['data']
      : body;

  Future<T> get<T>(
    String path,
    T Function(Object? json) parse, {
    Map<String, dynamic>? query,
  }) async => parse(unwrap(await _client.get(path, query: _clean(query))));

  /// A list endpoint that answers a page; [item] reads one row.
  Future<ApiPage<T>> page<T>(
    String path,
    T Function(Map<String, dynamic> json) item, {
    Map<String, dynamic>? query,
  }) => get(path, (json) {
    final m = json is Map ? json : const {};
    final rows = (m['items'] as List? ?? const [])
        .whereType<Map>()
        .map((r) => item(Map<String, dynamic>.from(r)))
        .toList();
    return ApiPage(
      rows,
      total: (m['total'] as num?)?.toInt() ?? rows.length,
      skip: (m['skip'] as num?)?.toInt() ?? 0,
      limit: (m['limit'] as num?)?.toInt() ?? rows.length,
    );
  }, query: query);

  Future<T> post<T>(
    String path,
    Object? body,
    T Function(Object? json) parse,
  ) async => parse(unwrap(await _client.post(path, data: body)));

  Future<T> patch<T>(
    String path,
    Object? body,
    T Function(Object? json) parse,
  ) async => parse(unwrap(await _client.patch(path, data: body)));

  Future<T> put<T>(
    String path,
    Object? body,
    T Function(Object? json) parse,
  ) async => parse(unwrap(await _client.put(path, data: body)));

  Future<void> delete(String path) => _client.delete(path);

  /// Drops empty values, so `?q=` isn't sent.
  static Map<String, dynamic>? _clean(Map<String, dynamic>? q) {
    if (q == null) return null;
    bool empty(Object? v) =>
        v == null || v == '' || (v is Iterable && v.isEmpty);
    return {
      for (final e in q.entries)
        if (!empty(e.value)) e.key: e.value,
    };
  }
}

/// Signed in with a sample-data test login ([sampleLogins]): the screens
/// show sample data and nothing is sent to the server.
final sampleSessionProvider = Provider<bool>((ref) {
  final s = ref.watch(authStore);
  return s.signedIn && !s.viaEmail && isSampleLogin(s.phone);
});

/// The garage API, or null when the screens show sample data: a sample
/// session, or no backend (widget tests).
final garageApiProvider = Provider<GarageApi?>((ref) {
  final client = ref.watch(apiClientProvider);
  if (client == null || ref.watch(sampleSessionProvider)) return null;
  return GarageApi(client);
});

/// Reads from the backend when signed in to real data and the area is
/// wired ([live]), else gives the screen its sample data, so areas switch
/// over one at a time and tests keep running on sample data.
Future<T> garageRead<T>(
  Ref ref, {
  required Future<T> Function(GarageApi api) read,
  required T Function() sample,
  bool live = true,
}) {
  final api = ref.watch(garageApiProvider);
  return api != null && live ? read(api) : Future.value(sample());
}
