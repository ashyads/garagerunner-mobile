import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/app_info.dart';
import 'core/storage/local_session.dart';
import 'core/theme/app_theme.dart';
import 'features/auth/auth_store.dart';
import 'features/auth/login_screen.dart';
import 'features/shell/app_shell.dart';
import 'core/widgets/status_bar.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('en_IN');
  // Draw behind the status and navigation bars; each screen picks the
  // icon colour with [StatusBarStyle].
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  // Read the saved sign-in before the first frame, so a signed-in
  // relaunch opens on Home without flashing the login screen.
  final prefs = await SharedPreferences.getInstance();
  final version = await AppVersion.load();
  runApp(
    ProviderScope(
      overrides: [
        prefsProvider.overrideWithValue(prefs),
        appVersionProvider.overrideWithValue(version),
      ],
      child: const CrewApp(),
    ),
  );
}

class CrewApp extends ConsumerWidget {
  const CrewApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final signedIn = ref.watch(authStore.select((s) => s.signedIn));
    return MaterialApp(
      title: 'FurrPartner',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      // Default: dark status-bar icons on the white screens.
      builder: (_, child) => StatusBarStyle(child: child!),
      home: signedIn ? const AppShell() : const LoginScreen(),
    );
  }
}
