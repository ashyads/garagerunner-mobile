import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_client.dart';
import '../auth/auth_api.dart';
import '../auth/auth_store.dart';
import '../auth/auth_user.dart';

/// Signed-in user and current workspace, from the auth API's user.
class Session {
  const Session({
    required this.userName,
    required this.phone,
    required this.workspaceName,
    required this.workspacePending,
    this.roles = const [],
    this.permissions = const [],
    this.isAdmin = false,
  });

  final String userName;
  final String phone;
  final String workspaceName;
  final bool workspacePending;
  final List<String> roles;

  /// The current workspace's permissions (the user's when it has none).
  final List<String> permissions;
  final bool isAdmin;

  bool can(String permission) => isAdmin || permissions.contains(permission);

  /// First name for greetings ("Dr. Meera Rao" → "Dr. Meera").
  String get shortName {
    final parts = userName.split(' ');
    return parts.length > 2 ? '${parts[0]} ${parts[1]}' : userName;
  }

  /// The web shows 10-digit numbers with a +91 prefix.
  String get displayPhone =>
      phone.length == 10 && !phone.startsWith('+') ? '+91 $phone' : phone;
}

class SessionStore extends Notifier<Session> {
  @override
  Session build() {
    final auth = ref.watch(authStore);
    // Without a backend (and in widget tests): the sample account.
    final AuthUser? user =
        auth.user ??
        (ref.watch(apiClientProvider) == null
            ? ref.watch(demoUserProvider)
            : null);
    final phone = (user?.phone?.isNotEmpty ?? false)
        ? user!.phone!
        : auth.phone;
    final workspace = user?.workspace;
    final name = user?.name.trim() ?? '';
    return Session(
      userName: name.isNotEmpty ? name : _withCode(phone),
      phone: phone,
      workspaceName: workspace?.name ?? '',
      workspacePending: workspace?.pending ?? false,
      roles: (workspace?.roles.isNotEmpty ?? false)
          ? workspace!.roles
          : user?.roles ?? const [],
      permissions: user?.effectivePermissions ?? const [],
      isAdmin: user?.isAdmin ?? false,
    );
  }

  static String _withCode(String phone) =>
      phone.length == 10 ? '+91 $phone' : phone;
}

final sessionStore = NotifierProvider<SessionStore, Session>(SessionStore.new);
