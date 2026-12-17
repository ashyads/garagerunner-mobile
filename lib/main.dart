import 'features/checkout/checkout_store.dart' show checkoutSeedProvider;
import 'features/invoices/invoice_view_store.dart'
    show invoiceEditHistorySeedProvider, invoiceViewSeedProvider;
import 'garage/invoices/bill_edit.dart' show billHistoryStore;
import 'features/invoices/invoices_store.dart'
    show invoicesSeedProvider, receivePaymentProvider;
import 'garage/payments/payment_sheets.dart' show openRecordPayment;
import 'features/clients/clients_screen.dart' show profileLinksProvider;
import 'features/documents/pdf_store.dart'
    show httpPdfDownloader, pdfDownloaderProvider;
import 'features/invoices/receipt_view_store.dart'
    show ShareChannel, receiptViewSeedProvider, shareChannelsProvider;
import 'garage/customers/customer_detail_screen.dart' show openCustomer;
import 'features/returns/returns_api.dart' show returnsApiProvider;
import 'garage/invoices/garage_pdf.dart' show garagePdfDownloader;
import 'garage/returns/garage_returns.dart' show garageReturnsApi;
import 'garage/vehicles/vehicle_detail_screen.dart' show openVehicle;
import 'garage/invoices/garage_invoices.dart';
import 'garage/checkout/garage_checkout.dart' show garageCheckoutSeed;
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
import 'features/auth/auth_api.dart' show demoUserProvider;
import 'features/auth/auth_store.dart';
import 'features/auth/login_screen.dart';
import 'features/shell/app_shell.dart';
import 'garage/data/garage_data.dart';
import 'garage/data/garage_owner.dart';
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
  final garage = await GarageData.load();
  // The API session is cookie-based, like the web; keep the cookies
  // across launches in the app's private storage.
  // Only when a backend is given (ApiConfig): otherwise every screen
  // runs on the sample data and sign-in stays on the phone.
  final support = await getApplicationSupportDirectory();
  final api = ApiConfig.connected
      ? ApiClient(
          baseUrl: ApiConfig.baseUrl,
          jar: PersistCookieJar(
            storage: FileStorage('${support.path}/cookies/'),
          ),
        )
      : null;
  runApp(
    ProviderScope(
      overrides: [
        prefsProvider.overrideWithValue(prefs),
        appVersionProvider.overrideWithValue(version),
        apiClientProvider.overrideWithValue(api),
        demoUserProvider.overrideWithValue(garageOwner(garage)),
        garageDataProvider.overrideWithValue(garage),
        // Checkout runs on the workshop's own records.
        // Invoices too, until the GarageRunner backend is in.
        // Invoice and receipt PDFs are made on the phone.
        pdfDownloaderProvider.overrideWith(
          (ref) => garagePdfDownloader(ref, httpPdfDownloader()),
        ),
        // Customer and vehicle links open GarageRunner's own pages.
        profileLinksProvider.overrideWithValue((
          client: openCustomer,
          pet: (context, _, vehicleId) => openVehicle(context, vehicleId),
        )),
        // Customers have no GarageRunner app to send to.
        shareChannelsProvider.overrideWithValue(const [
          ShareChannel.sms,
          ShareChannel.email,
          ShareChannel.whatsApp,
        ]),
        // Returns run on the workshop's records too.
        returnsApiProvider.overrideWith((ref) => ref.watch(garageReturnsApi)),
        invoicesSeedProvider.overrideWith(
          (ref) => ref.watch(garageInvoicesSeed),
        ),
        // Receive Payment opens Record Payment for the invoice's customer.
        receivePaymentProvider.overrideWithValue((context, ref, {invoiceId}) {
          final bill = invoiceId == null
              ? null
              : ref
                    .read(garageBillsProvider)
                    .where((b) => b.id == invoiceId)
                    .firstOrNull;
          return openRecordPayment(context, ref, customerId: bill?.customerId);
        }),
        invoiceViewSeedProvider.overrideWith(
          (ref) => ref.watch(garageInvoiceViewSeed),
        ),
        invoiceEditHistorySeedProvider.overrideWith((ref) {
          final history = ref.watch(billHistoryStore);
          return (id) => history[id] ?? const [];
        }),
        receiptViewSeedProvider.overrideWith(
          (ref) => ref.watch(garageReceiptViewSeed),
        ),
        checkoutSeedProvider.overrideWith(
          (ref) => ref.watch(garageCheckoutSeed),
        ),
      ],
      child: const GarageRunnerApp(),
    ),
  );
}

class GarageRunnerApp extends ConsumerWidget {
  const GarageRunnerApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final signedIn = ref.watch(authStore.select((s) => s.signedIn));
    return MaterialApp(
      title: 'GarageRunner',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      // Default: dark status-bar icons on the white screens.
      builder: (_, child) => StatusBarStyle(child: child!),
      home: signedIn ? const AppShell() : const LoginScreen(),
    );
  }
}
