import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../auth/auth_store.dart';
import 'clients_api.dart';

class PetsState {
  const PetsState({
    this.loading = true,
    this.error,
    this.pets = const [],
    this.total = 0,
    this.page = 0,
    this.lastPage = 0,
    this.perPage = 20,
    this.query = '',
    this.stats = const PetStats(),
  });

  final bool loading;
  final String? error;
  final List<PetRow> pets;
  final int total;

  /// The last page loaded, zero-based.
  final int page;
  final int lastPage;
  final int perPage;
  final String query;
  final PetStats stats;

  PetsState copyWith({
    bool? loading,
    String? Function()? error,
    List<PetRow>? pets,
    int? total,
    int? page,
    int? lastPage,
    int? perPage,
    String? query,
    PetStats? stats,
  }) => PetsState(
    loading: loading ?? this.loading,
    error: error != null ? error() : this.error,
    pets: pets ?? this.pets,
    total: total ?? this.total,
    page: page ?? this.page,
    lastPage: lastPage ?? this.lastPage,
    perPage: perPage ?? this.perPage,
    query: query ?? this.query,
    stats: stats ?? this.stats,
  );
}

/// All Pets (`app/pr/customers/pets/page.tsx`): the stat tiles and the
/// searchable, paged list of every pet in the workspace.
class PetsStore extends Notifier<PetsState> {
  Timer? _debounce;
  int _request = 0;

  @override
  PetsState build() {
    ref.onDispose(() => _debounce?.cancel());
    Future.microtask(refresh);
    return const PetsState();
  }

  ({ClientsApi api, String ws})? get _remote {
    final api = ref.read(clientsApiProvider);
    final ws = ref.read(authStore).user?.workspaceId;
    return api == null || ws == null ? null : (api: api, ws: ws);
  }

  Future<void>? _first;

  /// Pull to refresh: the tiles and the list from the top.
  Future<void> refresh() async {
    unawaited(_loadStats());
    await reload();
  }

  /// The first page; a call while one is loading waits for that one.
  Future<void> reload() =>
      _first ??= _fetch(0).whenComplete(() => _first = null);

  Future<void> loadMore() async {
    if (state.loading || state.pets.length >= state.total) return;
    await _fetch(state.page + 1);
  }

  void setQuery(String q) {
    if (q.trim() == state.query.trim()) return;
    state = state.copyWith(query: q);
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), _restart);
  }

  void setPerPage(int n) {
    state = state.copyWith(perPage: n);
    _restart();
  }

  /// A new search or page size: the first page again, whatever is loading.
  Future<void> _restart() {
    _first = null;
    return reload();
  }

  Future<void> _loadStats() async {
    final r = _remote;
    if (r == null) return;
    try {
      final stats = await r.api.petStats(r.ws);
      if (ref.mounted) state = state.copyWith(stats: stats);
    } catch (_) {
      // The tiles keep their last values, like the web.
    }
  }

  Future<void> _fetch(int page) async {
    final r = _remote;
    if (r == null) {
      state = state.copyWith(
        loading: false,
        error: () => 'Connect to the internet to see your pets.',
      );
      return;
    }
    final id = ++_request;
    bool current() => ref.mounted && id == _request;
    state = state.copyWith(loading: true, error: () => null);
    try {
      final res = await r.api.petListing(
        r.ws,
        page: page,
        size: state.perPage,
        search: state.query,
      );
      if (!current()) return;
      state = state.copyWith(
        loading: false,
        pets: page == 0 ? res.pets : [...state.pets, ...res.pets],
        total: res.total,
        page: res.page,
        lastPage: res.lastPage,
      );
    } on ApiException catch (e) {
      if (!current()) return;
      state = state.copyWith(loading: false, error: () => e.message);
    } catch (_) {
      if (!current()) return;
      state = state.copyWith(
        loading: false,
        error: () => 'Could not load pets. Pull to try again.',
      );
    }
  }
}

final petsStore = NotifierProvider.autoDispose<PetsStore, PetsState>(
  PetsStore.new,
);
