import 'dart:convert';

import 'package:garagerunner_mobile/core/api/api_client.dart';
import 'package:garagerunner_mobile/core/storage/local_session.dart';
import 'package:garagerunner_mobile/core/theme/app_theme.dart';
import 'package:garagerunner_mobile/features/invoices/receipt_view_screen.dart';
import 'package:garagerunner_mobile/features/invoices/receipt_view_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'live_data_test.dart' show userJson;
import 'support/fake_server.dart';

Map<String, dynamic> receiptJson({
  String kind = 'DUES',
  String type = 'PAYMENT',
  String? status,
  String? context = 'PETS',
}) => {
  'receipt': {
    'id': 12,
    'receiptNumber': 'RCPT-2026-000987654',
    'receiptType': type,
    'receiptKind': kind,
    'receiptLabel': 'Invoice',
    'generatedOn': '2026-12-07 10:30:00',
    'method': 'Counter UPI · UPI',
    'receivedIn': 'Paws Clinic',
    'amount': 1500,
    'advanceBookedAmount': 200,
    'cashReturnedAmount': 0,
    'documentStatus': ?status,
    'replacedByReceiptNumber': status == null ? null : 'RCPT-13',
    'voidReason': status == null ? null : 'Wrong till',
    'client': {'id': 2, 'name': 'meera iyer'},
    'pets': [
      {'id': 9, 'name': 'bruno'},
    ],
  },
  'allocations': [
    {
      'invoiceId': 55,
      'invoiceNumber': 'INV-55',
      'billingInvoiceNumber': 'INV-56',
      'billingEntityName': 'Paws Clinic',
      'amount': 1300,
    },
  ],
  'transactionReference': 'UTR123',
  'displayContext': ?context,
  'clientDetails': {
    'id': 2,
    'name': 'Meera Iyer',
    'phone': '9000000001',
    'countryCode': '+91',
  },
  'petDetails': [
    {
      'id': 9,
      'name': 'Bruno',
      'species': 'DOG',
      'breed': 'labrador retriever',
      'sex': 'male',
    },
  ],
  'sharing': [
    {'channel': 'SMS', 'available': true, 'recipient': '+91 9000000001'},
    {'channel': 'EMAIL', 'available': false, 'reason': 'No email on file'},
    {'channel': 'WHATSAPP', 'available': true},
    {'channel': 'PUSH', 'available': false, 'reason': 'No app account'},
  ],
};

void main() {
  test('a receipt reads the client, pets, allocations and sharing', () {
    final r = receiptViewFromJson(receiptJson())!;
    expect(r.row.number, 'RCPT-2026-000987654');
    expect(r.row.kind, 'Invoice');
    expect(r.title, 'Payment Receipt');
    expect(r.row.clientName, 'Meera Iyer');
    expect(r.clientPhone, '+91 9000000001');
    expect(r.showPets, isTrue);
    expect(r.pets.single.breed, 'Labrador Retriever');
    expect(r.allocations.single.number, 'INV-56');
    expect(r.allocations.single.invoiceId, 55);
    expect(r.reference, 'UTR123');
    expect(r.advanceBooked, 200);
    expect(r.canShare, isTrue);
    expect(r.shareOption(ShareChannel.sms).available, isTrue);
    expect(r.shareOption(ShareChannel.email).reason, 'No email on file');
  });

  test('refund and advance receipts show the client only', () {
    final refund = receiptViewFromJson(
      receiptJson(kind: 'REFUND', type: 'REFUND', context: null)
        ..['refund'] = {'target': 'ADVANCE', 'reason': 'Overpaid'},
    )!;
    expect(refund.title, 'Refund Receipt');
    expect(refund.refundReason, 'Overpaid');
    expect(refund.showPets, isFalse);

    final client = receiptViewFromJson(receiptJson(context: 'CLIENT'))!;
    expect(client.showPets, isFalse);
  });

  test('pet age reads like the web', () {
    final now = DateTime(2026, 12, 8);
    expect(petAge(DateTime(2024, 9, 1), now: now), '2 yr. 3 mn.');
    expect(petAge(DateTime(2024, 12, 1), now: now), '2 yr.');
    expect(petAge(DateTime(2026, 7, 20), now: now), '4 mn.');
    expect(petAge(DateTime(2026, 12, 1), now: now), '');
    expect(petAge(null), '');
  });

  test('a voided receipt cannot be shared', () {
    final r = receiptViewFromJson(receiptJson(status: 'Voided'))!;
    expect(r.row.voided, isTrue);
    expect(r.canShare, isFalse);
    expect(r.replacedBy, 'RCPT-13');
  });

  Future<(ProviderContainer, FakeServer)> setUp() async {
    final server = FakeServer({
      'GET /api/auth/csrf': csrf,
      'GET /api/workspaces/3/pos-receipts/12': (_) =>
          ok({'success': true, 'data': receiptJson()}),
      'GET /api/workspaces/3/pos-receipts/management/RCPT-1': (_) =>
          ok({'success': true, 'data': receiptJson()}),
      'POST /api/workspaces/3/pos-receipts/management/RCPT-2026-000987654/share':
          (_) => ok({'success': true, 'data': {}}),
    });
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await LocalSession(prefs).save('9876543210', user: userJson());
    final container = ProviderContainer(
      overrides: [
        prefsProvider.overrideWithValue(prefs),
        apiClientProvider.overrideWithValue(client(server)),
      ],
    );
    return (container, server);
  }

  test('loads by id and type, else by number; shares one channel', () async {
    final (container, server) = await setUp();
    addTearDown(container.dispose);

    const byId = (id: 12, recordType: 'PAYMENT', number: 'RCPT-x');
    final sub = container.listen(receiptViewStore(byId), (_, _) {});
    addTearDown(sub.close);
    await container.read(receiptViewStore(byId).notifier).load();
    expect(container.read(receiptViewStore(byId)).receipt, isNotNull);
    final get = server.calls.firstWhere(
      (c) => c.path == '/api/workspaces/3/pos-receipts/12',
    );
    expect(get.queryParameters, {'receiptType': 'PAYMENT'});

    const byNumber = (id: 1, recordType: '', number: 'RCPT-1');
    final sub2 = container.listen(receiptViewStore(byNumber), (_, _) {});
    addTearDown(sub2.close);
    await container.read(receiptViewStore(byNumber).notifier).load();
    expect(container.read(receiptViewStore(byNumber)).error, isNull);

    final store = container.read(receiptViewStore(byId).notifier);
    expect(await store.share(ShareChannel.whatsApp), isNull);
    expect(container.read(receiptViewStore(byId)).shared, {
      ShareChannel.whatsApp,
    });
    final sent = server.calls.singleWhere((c) => c.path.endsWith('/share'));
    final body = sent.data is String
        ? jsonDecode(sent.data as String)
        : sent.data;
    expect(body, {
      'sendOnSMS': false,
      'sendOnEmail': false,
      'sendOnWhatsApp': true,
      'sendOnPush': false,
    });
  });

  testWidgets('the receipt view fits a phone', (tester) async {
    tester.view.physicalSize = const Size(1084, 2412);
    tester.view.devicePixelRatio = 2.8;
    addTearDown(tester.view.reset);
    final user = userJson();
    final server = FakeServer({
      'GET /api/auth/csrf': csrf,
      'GET /api/auth/me': (_) => ok({'success': true, 'data': user}),
      'GET /api/workspaces/3/pos-receipts/12': (_) =>
          ok({'success': true, 'data': receiptJson()}),
      'GET /api/workspaces/3/invoices/55': (_) => ok({
        'success': true,
        'data': {
          'id': 55,
          'appointment': {
            'startDate': '2026-12-07 10:30:00',
            'endDate': '2026-12-07 11:00:00',
          },
          'pet': {'id': 9, 'name': 'Bruno', 'dob': '2024-01-15'},
        },
      }),
    });
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    await LocalSession(prefs).save('9876543210', user: user);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          prefsProvider.overrideWithValue(prefs),
          apiClientProvider.overrideWithValue(client(server)),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const ReceiptViewScreen(
            receipt: (id: 12, recordType: 'PAYMENT', number: ''),
          ),
        ),
      ),
    );
    for (var i = 0; i < 40; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pump(const Duration(milliseconds: 1));
      if (find.text('#RCPT-2026-000987654').evaluate().isNotEmpty) break;
    }

    expect(tester.takeException(), isNull);
    expect(find.text('#RCPT-2026-000987654'), findsOneWidget);
    expect(find.text('Payment Receipt'), findsOneWidget);
    // Share and Print live in the PDF preview now: one Preview button.
    expect(find.text('Preview'), findsOneWidget);
    expect(find.byTooltip('Print Receipt'), findsNothing);
    expect(find.text('Bruno'), findsWidgets);
    expect(find.text('Canine (Dog)'), findsOneWidget);
    expect(find.text('Labrador Retriever'), findsOneWidget);
    expect(find.text('Male'), findsOneWidget);
    // The visit's time range and the age come from the invoice.
    expect(find.textContaining('07 Dec 2026 | '), findsOneWidget);
    expect(find.textContaining(' yr.'), findsOneWidget);
    expect(find.text('View Profile →'), findsNWidgets(2));

    // The preview's Share opens this sheet.
    openReceiptShare(tester.element(find.text('Preview')), (
      id: 12,
      recordType: 'PAYMENT',
      number: '',
    ));
    await tester.pumpAndSettle();
    expect(find.text('Share to Client'), findsOneWidget);
    expect(find.text('No email on file'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
