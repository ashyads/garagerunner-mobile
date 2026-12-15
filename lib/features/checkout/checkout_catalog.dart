import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../../core/names.dart';
import '../auth/auth_store.dart';
import '../clients/clients_api.dart' show clientsApiProvider;
import '../clients/clients_store.dart' show Client;
import 'checkout_api.dart';
import 'checkout_store.dart';

/// The add-item search (`LedgerItemRow`'s catalog combobox): what was
/// typed, and the server's results for it.
class CatalogSearch {
  const CatalogSearch({
    this.query = '',
    this.items = const [],
    this.loading = false,
    this.error,
  });

  final String query;
  final List<CatalogItem> items;
  final bool loading;
  final String? error;

  CatalogSearch copyWith({
    String? query,
    List<CatalogItem>? items,
    bool? loading,
    String? error,
    bool clearError = false,
  }) => CatalogSearch(
    query: query ?? this.query,
    items: items ?? this.items,
    loading: loading ?? this.loading,
    error: clearError ? null : error ?? this.error,
  );
}

/// Searches the workspace's catalog as the user types, 300 ms after the
/// last key, like the web. A newer search wins: an older reply that lands
/// late is dropped (the web aborts it).
class CatalogSearchStore extends Notifier<CatalogSearch> {
  Timer? _debounce;
  int _seq = 0;

  @override
  CatalogSearch build() {
    ref.onDispose(() => _debounce?.cancel());
    return const CatalogSearch();
  }

  /// Signed in to a workspace with the API: results come from the server.
  /// Otherwise the offline sample catalog is filtered instead.
  bool get remote =>
      ref.read(checkoutSeedProvider) == null &&
      ref.read(checkoutApiProvider) != null &&
      ref.read(authStore).user?.workspaceId != null;

  /// Clinic dispensing and walk-in customers only get products.
  bool get productsOnly {
    final s = ref.read(checkoutStore);
    return s.isClinic || s.customerId == anonymousId;
  }

  /// The sheet opened: start from an empty search.
  void open() {
    _debounce?.cancel();
    state = const CatalogSearch();
    ref.read(checkoutStore.notifier).setCatalogQuery('');
    if (remote) search('', immediate: true);
  }

  void search(String q, {bool immediate = false}) {
    ref.read(checkoutStore.notifier).setCatalogQuery(q);
    state = state.copyWith(query: q);
    if (!remote) return;
    _debounce?.cancel();
    final seq = ++_seq;
    state = state.copyWith(loading: true, clearError: true);
    if (immediate) {
      _load(q, seq);
    } else {
      _debounce = Timer(const Duration(milliseconds: 300), () => _load(q, seq));
    }
  }

  void retry() => search(state.query, immediate: true);

  Future<void> _load(String q, int seq) async {
    final api = ref.read(checkoutApiProvider);
    final ws = ref.read(authStore).user?.workspaceId;
    if (api == null || ws == null) return;
    try {
      final items = await api.catalog(ws, q.trim(), productsOnly: productsOnly);
      if (!ref.mounted || seq != _seq) return;
      state = state.copyWith(items: items, loading: false);
    } catch (e) {
      if (!ref.mounted || seq != _seq) return;
      state = state.copyWith(
        items: const [],
        loading: false,
        error: e is ApiException ? e.message : 'Could not load the catalog.',
      );
    }
  }
}

final catalogSearchStore = NotifierProvider<CatalogSearchStore, CatalogSearch>(
  CatalogSearchStore.new,
);

/// The client combobox's server search (`useCustomersStore`, 50 a page
/// on checkout): what was typed, and the clients found.
class ClientSearch {
  const ClientSearch({
    this.query = '',
    this.clients = const [],
    this.loading = false,
    this.error,
  });

  final String query;
  final List<Customer> clients;
  final bool loading;
  final String? error;
}

/// A client from the Clients list, as checkout bills them. Advance and
/// dues load once the client is picked.
Customer customerOf(Client c) => Customer(
  id: '${c.id}',
  name: c.name,
  phone: c.phone,
  email: c.email,
  isAppUser: c.isAppUser,
  pets: [
    for (final p in c.pets)
      if (!p.deceased)
        Pet(p.id, p.name, titleName(p.breed), p.dobKnown ? p.age : ''),
  ],
);

class ClientSearchStore extends Notifier<ClientSearch> {
  Timer? _debounce;
  int _seq = 0;

  @override
  ClientSearch build() {
    ref.onDispose(() => _debounce?.cancel());
    return const ClientSearch();
  }

  bool get remote =>
      ref.read(checkoutSeedProvider) == null &&
      ref.read(clientsApiProvider) != null &&
      ref.read(authStore).user?.workspaceId != null;

  void open() {
    _debounce?.cancel();
    state = const ClientSearch();
    ref.read(checkoutStore.notifier).setCustomerQuery('');
    if (remote) search('', immediate: true);
  }

  void search(String q, {bool immediate = false}) {
    ref.read(checkoutStore.notifier).setCustomerQuery(q);
    if (!remote) {
      state = ClientSearch(query: q);
      return;
    }
    _debounce?.cancel();
    final seq = ++_seq;
    state = ClientSearch(query: q, clients: state.clients, loading: true);
    if (immediate) {
      _load(q, seq);
    } else {
      _debounce = Timer(const Duration(milliseconds: 300), () => _load(q, seq));
    }
  }

  void retry() => search(state.query, immediate: true);

  Future<void> _load(String q, int seq) async {
    final api = ref.read(clientsApiProvider);
    final ws = ref.read(authStore).user?.workspaceId;
    if (api == null || ws == null) return;
    try {
      final page = await api.list(ws, page: 0, size: 50, search: q.trim());
      if (!ref.mounted || seq != _seq) return;
      state = ClientSearch(
        query: q,
        clients: [for (final c in page.clients) customerOf(c)],
      );
    } catch (e) {
      if (!ref.mounted || seq != _seq) return;
      state = ClientSearch(
        query: q,
        error: e is ApiException ? e.message : 'Could not load clients.',
      );
    }
  }
}

final clientSearchStore = NotifierProvider<ClientSearchStore, ClientSearch>(
  ClientSearchStore.new,
);
