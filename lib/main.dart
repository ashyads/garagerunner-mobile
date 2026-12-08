import 'package:cookie_jar/cookie_jar.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/api/api_client.dart';
import 'core/api/api_config.dart';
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
  // Portrait only: the screens are laid out for a phone held upright.
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  // Read the saved sign-in before the first frame, so a signed-in
  // relaunch opens on Home without flashing the login screen.
  final prefs = await SharedPreferences.getInstance();
  final version = await AppVersion.load();
  // The API session is cookie-based, like the web; keep the cookies
  // across launches in the app's private storage.
  final support = await getApplicationSupportDirectory();
  final api = ApiClient(
    baseUrl: ApiConfig.baseUrl,
    jar: PersistCookieJar(storage: FileStorage('${support.path}/cookies/')),
  );
  runApp(
    ProviderScope(
      overrides: [
        prefsProvider.overrideWithValue(prefs),
        appVersionProvider.overrideWithValue(version),
        apiClientProvider.overrideWithValue(api),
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
