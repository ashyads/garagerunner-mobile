import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Signed-in user and current workspace. Mock data until the API is wired.
class Session {
  const Session({
    required this.userName,
    required this.phone,
    required this.workspaceName,
    required this.workspacePending,
  });

  final String userName;
  final String phone;
  final String workspaceName;
  final bool workspacePending;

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
  Session build() => const Session(
    userName: 'Dr. Meera Rao',
    phone: '9876543210',
    workspaceName: 'Happy Paws Vet Clinic',
    workspacePending: false,
  );
}

final sessionStore = NotifierProvider<SessionStore, Session>(SessionStore.new);
