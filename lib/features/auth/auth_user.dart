import '../../core/names.dart';

/// A workspace the user belongs to (`user.workspaces[]` on the web).
class Workspace {
  const Workspace({
    required this.id,
    required this.name,
    this.status,
    this.roles = const [],
    this.permissions = const [],
    this.profileName,
    this.planName,
    this.features = const {},
  });

  factory Workspace.fromJson(Map<String, dynamic> j) => Workspace(
    id: '${j['id'] ?? ''}',
    name: _str(j['name']) ?? '',
    status: _str(j['status']),
    roles: _strings(j['roles']),
    permissions: _strings(j['permissions']),
    profileName: _str(_map(j['profile'])?['name']),
    planName: _str(_map(j['subscription'])?['planName']),
    features: _map(_map(j['subscription'])?['features']) ?? const {},
  );

  final String id;
  final String name;
  final String? status;
  final List<String> roles;
  final List<String> permissions;

  /// Business type, e.g. "Vet Clinic".
  final String? profileName;
  final String? planName;

  /// Plan switches (`subscription.features`), e.g. `inventoryManagement`.
  final Map<String, dynamic> features;

  /// The web shows a "pending" badge until the workspace is approved.
  bool get pending {
    final s = status?.toLowerCase();
    return s != null && s != 'active' && s != 'approved';
  }
}

/// The signed-in user, as `/api/auth/me` and `/api/auth/verify/code`
/// return it. [raw] is kept so it can be saved and read back unchanged.
class AuthUser {
  const AuthUser({
    required this.id,
    required this.name,
    this.email,
    this.phone,
    this.roles = const [],
    this.permissions = const [],
    this.workspaceId,
    this.workspaces = const [],
    this.isAdmin = false,
    this.profiles = const [],
    this.raw = const {},
  });

  factory AuthUser.fromJson(Map<String, dynamic> j) => AuthUser(
    id: '${j['id'] ?? ''}',
    name: titleName(_str(j['name']) ?? ''),
    email: _str(j['email']),
    phone: _str(j['phone']),
    roles: _strings(j['roles']),
    permissions: _strings(j['permissions']),
    workspaceId: j['workspaceId'] == null ? null : '${j['workspaceId']}',
    workspaces: [
      for (final w in (j['workspaces'] as List?) ?? const [])
        if (_map(w) case final m?) Workspace.fromJson(m),
    ],
    isAdmin: j['isAdmin'] == true,
    profiles: _strings(j['profiles']),
    raw: j,
  );

  final String id;
  final String name;
  final String? email;
  final String? phone;
  final List<String> roles;
  final List<String> permissions;
  final String? workspaceId;
  final List<Workspace> workspaces;
  final bool isAdmin;

  /// Business types, e.g. "Veterinary" (`user.profiles[].name`).
  final List<String> profiles;
  final Map<String, dynamic> raw;

  /// The workspace's business type, else the user's first.
  String? get businessType =>
      workspace?.profileName ?? (profiles.isEmpty ? null : profiles.first);

  /// The workspace the session is in (the first one when none is set).
  Workspace? get workspace {
    for (final w in workspaces) {
      if (w.id == workspaceId) return w;
    }
    return workspaces.isEmpty ? null : workspaces.first;
  }

  /// Same rule as the web: the workspace's permissions, else the user's.
  List<String> get effectivePermissions {
    final w = workspace?.permissions;
    return w != null && w.isNotEmpty ? w : permissions;
  }

  bool can(String permission) =>
      isAdmin || effectivePermissions.contains(permission);

  /// True when any of [permissions] is granted (none listed = open).
  bool canAny(List<String> permissions) =>
      permissions.isEmpty || permissions.any(can);

  /// The user's own logo, used when the workspace has none.
  String? get logoDocumentId =>
      raw['logoDocumentId'] == null ? null : '${raw['logoDocumentId']}';

  /// A plan feature of the current workspace; null when not set.
  Object? feature(String key) => workspace?.features[key];
}

/// Where the user goes after verifying, from `current_stage`. Anything
/// else (e.g. "profile_completion", "dashboard") opens the app, as on
/// the web.
enum SignInStage { ready, onboarding, workspaceSetup }

class SignIn {
  const SignIn(this.user, this.stage);

  final AuthUser user;
  final SignInStage stage;

  static SignInStage stageOf(Object? value) => switch (value) {
    'onboarding' => SignInStage.onboarding,
    'workspace_setup' => SignInStage.workspaceSetup,
    _ => SignInStage.ready,
  };
}

String? _str(Object? v) => v is String ? v : v?.toString();

Map<String, dynamic>? _map(Object? v) =>
    v is Map ? v.map((k, v) => MapEntry('$k', v)) : null;

List<String> _strings(Object? v) => [
  for (final e in (v is List ? v : const []))
    if (e is String) e else if (_map(e)?['name'] case final String n) n,
];
