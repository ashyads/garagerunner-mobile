import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_config.dart';
import '../../core/api/api_client.dart';
import '../auth/auth_store.dart';

/// Workspace endpoints behind the menu's workspace card
/// (`WorkspaceSwitcher.tsx`, `workspacesApi.ts`).
class WorkspaceApi {
  const WorkspaceApi(this._api);

  final ApiClient _api;

  /// The workspace's "Logo" document, else the user's logo.
  Future<Uint8List?> logo(String workspaceId, String? userLogoId) async {
    try {
      final res = await _api.get(Endpoints.workspace(workspaceId));
      final data = res is Map ? res['data'] : null;
      final docs = data is Map ? data['documents'] : null;
      for (final d in (docs is List ? docs : const [])) {
        if (d is Map && '${d['name']}'.toLowerCase() == 'logo') {
          return _api.bytes(Endpoints.documentPreview(d['id']));
        }
      }
    } on ApiException {
      // Fall back to the user's logo.
    }
    return userLogoId == null
        ? null
        : _api.bytes(Endpoints.document(userLogoId));
  }

  /// Makes [workspaceId] the one the session works in.
  Future<void> setPrimary(String workspaceId) =>
      _api.post(Endpoints.workspacePrimary(workspaceId));
}

final workspaceApiProvider = Provider<WorkspaceApi?>((ref) {
  final api = ref.watch(apiClientProvider);
  return api == null ? null : WorkspaceApi(api);
});

/// The current workspace's logo; null while loading or when there is none.
final workspaceLogoProvider = FutureProvider<ImageProvider?>((ref) async {
  final api = ref.watch(workspaceApiProvider);
  final ws = ref.watch(authStore.select((s) => s.user?.workspaceId));
  final own = ref.watch(authStore.select((s) => s.user?.logoDocumentId));
  if (api == null || ws == null) return null;
  final bytes = await api.logo(ws, own);
  // Logos can be large photos; decode at badge size.
  return bytes == null ? null : ResizeImage(MemoryImage(bytes), width: 160);
});
