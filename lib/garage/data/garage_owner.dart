import '../../features/auth/auth_user.dart';
import '../invoices/garage_pdf.dart' show GarageFirm;
import 'garage_data.dart';

/// Who signs in while GarageRunner has no backend: the workshop's owner
/// from the sample staff list, an admin of the sample workshop. Built from
/// JSON so the saved sign-in survives a relaunch.
AuthUser garageOwner(GarageData data) {
  final staff = (data.raw['staff'] as Map?)?['STAFF'] as List? ?? const [];
  final owner =
      staff.cast<Map>().where((s) => s['role'] == 'Owner').firstOrNull ??
      const {};
  final digits = '${owner['phone'] ?? ''}'.replaceAll(RegExp(r'\D'), '');
  final firm = GarageFirm.of(data).name;
  return AuthUser.fromJson({
    'id': 'owner',
    'name': '${owner['name'] ?? 'Workshop Owner'}',
    'phone': digits.length > 10 ? digits.substring(digits.length - 10) : digits,
    'workspaceId': 'garage',
    'isAdmin': true,
    'roles': ['Owner'],
    'workspaces': [
      {
        'id': 'garage',
        'name': firm,
        'status': 'active',
        'profile': {'name': 'Workshop'},
      },
    ],
  });
}
