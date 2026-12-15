import 'package:garagerunner_mobile/core/api/api_client.dart';
import 'package:garagerunner_mobile/core/storage/local_session.dart';
import 'package:garagerunner_mobile/core/theme/app_theme.dart';
import 'package:garagerunner_mobile/features/invoices/invoice_edit_history_screen.dart';
import 'package:garagerunner_mobile/features/invoices/invoice_view_store.dart';
import 'package:garagerunner_mobile/features/invoices/invoices_api.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'live_data_test.dart' show userJson;
import 'support/fake_server.dart';

/// An edit that made the pharmacy cheaper (refunded in cash), voided one
/// receipt for a replacement and issued a credit note.
final _entry = {
  'id': 4,
  'method': 'CREDIT_DEBIT_NOTE',
  'reason': 'Wrong shampoo billed',
  'actorId': 12,
  'postedAt': '2026-12-07T10:30:00Z',
  'resultingInvoiceNumbers': ['INV-70'],
  'preview': {
    'entities': [
      {
        'billingEntityId': 30,
        'name': 'Paws Pharmacy',
        'previousTotal': 180,
        'total': 150,
        'advanceApplied': 0,
        'advanceRestored': 0,
        'due': 0,
        'excess': 30,
        'disposition': 'CASH_REFUND',
      },
    ],
    'receipts': [
      {'paymentId': 2, 'receiptNumber': 'R-2', 'documentAction': 'REPLACE'},
      {'paymentId': 1, 'receiptNumber': 'R-1', 'action': 'KEEP'},
    ],
  },
  'result': {
    'replacedReceiptNumbers': ['R-9'],
    'adjustmentNumbers': ['CN-1'],
  },
};

Future<ProviderContainer> _setUp(List<Object> entries) async {
  final server = FakeServer({
    'GET /api/auth/csrf': csrf,
    'GET /api/auth/me': (_) => ok({'success': true, 'data': userJson()}),
    'GET /api/workspaces/3/invoices/70/edit-history': (_) =>
        ok({'success': true, 'data': entries}),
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
  addTearDown(container.dispose);
  return container;
}

void main() {
  test('an edit history entry reads like the web dialog', () {
    final e = invoiceEditRecordFromJson(_entry);
    expect(e.methodLabel, 'Credit Debit Note');
    expect(
      invoiceEditRecordFromJson({'method': 'CANCEL_AND_REISSUE'}).methodLabel,
      'Cancel and Reissue',
    );
    expect(
      invoiceEditRecordFromJson({'method': 'EDIT_IN_PLACE'}).methodLabel,
      'Edit in Place',
    );
    expect(e.reason, 'Wrong shampoo billed');
    expect(e.actorId, 12);
    expect(
      e.postedAt!.isAtSameMomentAs(DateTime.utc(2026, 12, 7, 10, 30)),
      isTrue,
    );
    expect(e.entities.single.excess, 30);
    expect(e.entities.single.disposition, 'CASH_REFUND');
    expect(e.receipts, [
      (number: 'R-2', replaced: true),
      (number: 'R-1', replaced: false),
    ]);
    expect(e.replacements, ['R-9']);
    expect(e.adjustments, ['CN-1']);
    expect(e.resultingInvoices, ['INV-70']);
  });

  test('an invoice shows its child numbers, not the parent number', () {
    Map<String, dynamic> parent(List<Map<String, dynamic>> children) => {
      'id': 50,
      'invoiceNumber': 'NVC/2026/00050',
      'childInvoices': children,
    };
    expect(
      invoiceDisplayNumber(
        parent([
          {'id': 51, 'invoiceNumber': 'NVC/2026/00026'},
        ]),
      ),
      'NVC/2026/00026',
    );
    // Two billing entities: "#A, #B" once prefixed.
    expect(
      invoiceDisplayNumber(
        parent([
          {'id': 51, 'invoiceNumber': 'A-1'},
          {'id': 52, 'invoiceNumber': 'B-1'},
        ]),
      ),
      'A-1, #B-1',
    );
    // A nullified child gives way to its replacement.
    expect(
      invoiceDisplayNumber(
        parent([
          {'id': 51, 'invoiceNumber': 'A-1', 'status': 'Nullified'},
          {'id': 53, 'invoiceNumber': 'A-2'},
        ]),
      ),
      'A-2',
    );
    // No children: the invoice's own number.
    expect(invoiceDisplayNumber(parent(const [])), 'NVC/2026/00050');
  });

  test('the store loads the history', () async {
    final container = await _setUp([_entry]);
    final sub = container.listen(invoiceEditHistoryStore(70), (_, _) {});
    addTearDown(sub.close);
    await container.read(invoiceEditHistoryStore(70).notifier).load();
    final s = container.read(invoiceEditHistoryStore(70));
    expect(s.loading, isFalse);
    expect(s.error, isNull);
    expect(s.entries.single.id, 4);
  });

  Future<void> pumpHistory(WidgetTester tester, List<Object> entries) async {
    tester.view.physicalSize = const Size(1084, 2412);
    tester.view.devicePixelRatio = 2.8;
    addTearDown(tester.view.reset);
    late ProviderContainer container;
    await tester.runAsync(() async => container = await _setUp(entries));
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          theme: AppTheme.light,
          home: const InvoiceEditHistoryScreen(invoiceId: 70, number: 'INV-70'),
        ),
      ),
    );
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump(const Duration(milliseconds: 1));
    }
  }

  testWidgets('the history fits a phone', (tester) async {
    await pumpHistory(tester, [_entry]);
    expect(tester.takeException(), isNull);
    expect(find.text('Edit History · #INV-70'), findsOneWidget);
    expect(find.text('Credit Debit Note'), findsOneWidget);
    expect(find.text('Wrong shampoo billed'), findsOneWidget);
    expect(find.text('Recorded by User #12'), findsOneWidget);
    expect(find.text('PAWS PHARMACY'), findsOneWidget);
    expect(find.text('Cash Refunded'), findsOneWidget);
    expect(find.text('#R-2 · Voided'), findsOneWidget);
    expect(find.text('#R-1 · Kept'), findsOneWidget);
    expect(find.text('Replacement #R-9'), findsOneWidget);
    expect(find.text('CN-1'), findsOneWidget);
    expect(find.text('#INV-70'), findsOneWidget);
  });

  testWidgets('no edits says so', (tester) async {
    await pumpHistory(tester, const []);
    expect(
      find.text('No edits recorded through invoice review.'),
      findsOneWidget,
    );
  });
}
