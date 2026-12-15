import 'package:garagerunner_mobile/features/invoices/invoices_api.dart';
import 'package:garagerunner_mobile/core/theme/app_theme.dart';
import 'package:garagerunner_mobile/features/invoices/invoice_view_screen.dart';
import 'package:garagerunner_mobile/features/invoices/invoices_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('an invoice row reads the receipts list fields', () {
    final r = invoiceRowFromJson({
      'id': 7,
      'invoiceNumber': 'INV-0007',
      'statusLabel': 'Partially Paid',
      'salePrice': 1250.5,
      'appointmentBookingId': 'AP-1042',
      'createdAt': '2026-12-07 10:30:00',
      'customer': {'name': 'Meera Iyer', 'phone': '9000000001'},
      'pet': {
        'name': 'Bruno',
        'breed': {'name': 'Akita'},
      },
      'paymentModes': ['UPI', 'Cash'],
    })!;
    expect(r.number, 'INV-0007');
    expect(r.status, 'Partially Paid');
    expect(r.amount, 1250.5);
    expect(r.petBreed, 'Akita');
    expect(r.bookingId, 'AP-1042');
    expect(r.createdAt!.toUtc(), DateTime.utc(2026, 12, 7, 10, 30));
    expect(r.paymentModes, 'UPI, Cash');
  });

  test('client credit shows as Advance Amount first', () {
    expect(
      paymentModesLabel({
        'paymentModeName': 'Cash',
        'paymentBreakup': {'creditApplied': 100, 'paidAmount': 50},
      }),
      'Advance Amount, Cash',
    );
    expect(
      paymentModesLabel({
        'paymentModes': ['Advance'],
        'paymentBreakup': {'creditApplied': 100, 'paidAmount': 0},
      }),
      'Advance Amount',
    );
    expect(paymentModesLabel({}), '-');
  });

  test('a receipt row reads type, invoices, refund and void', () {
    final r = receiptRowFromJson({
      'id': 3,
      'receiptNumber': 'RC-0003',
      'amount': -400,
      'receiptKind': 'REFUND',
      'invoiceNumbers': ['INV-1', 'INV-2'],
      'client': {'name': 'Meera Iyer'},
      'method': 'Cash',
      'documentStatus': 'Voided',
    })!;
    expect(r.kind, 'Refund');
    expect(r.isRefund, isTrue);
    expect(r.invoices, '#INV-1, #INV-2');
    expect(r.voided, isTrue);
    expect(
      receiptRowFromJson({'id': 4, 'receiptType': 'PAYMENT'})!.kind,
      'Invoice',
    );
    expect(receiptRowFromJson({'receiptNumber': 'x'}), isNull);
  });

  testWidgets(
    'invoice and receipt cards fit a phone with long names and amounts',
    (tester) async {
      tester.view.physicalSize = const Size(1084, 2412);
      tester.view.devicePixelRatio = 2.8;
      addTearDown(tester.view.reset);
      final rows = [
        invoiceRowFromJson({
          'id': 1,
          'invoiceNumber': 'INV-2026-000123456',
          'statusLabel': 'Partially Due',
          'salePrice': 1234567.5,
          'appointmentBookingId': 'AP-104299',
          'appointmentDate': '2026-12-07 10:30:00',
          'customer': {
            'name': 'Meenakshi Sundaram Venkataraman',
            'phone': '9000000001',
          },
          'pet': {
            'name': 'Sir Bruno Maximilian',
            'type': 'DOG',
            'breed': {'name': 'Bernese Mountain Dog'},
          },
          'paymentModes': ['UPI', 'Cash', 'Card'],
          'paymentBreakup': {
            'paidAmount': 1000000,
            'dueAmount': 234567.5,
            'creditApplied': 500,
          },
        })!,
        invoiceRowFromJson({'id': 2, 'statusLabel': 'Draft'})!,
      ];
      final receipts = [
        receiptRowFromJson({
          'id': 3,
          'receiptNumber': 'RCPT-2026-000987654',
          'amount': -1234567.5,
          'receiptKind': 'REFUND',
          'invoiceNumbers': ['INV-2026-000123456', 'INV-2026-000123457'],
          'client': {'name': 'Meenakshi Sundaram Venkataraman'},
          'method': 'Bank transfer (NEFT)',
          'receivedIn': 'HDFC Current Account 0042',
          'documentStatus': 'Voided',
          'generatedOn': '2026-12-07 10:30:00',
        })!,
        receiptRowFromJson({'id': 4, 'receiptType': 'PAYMENT'})!,
      ];
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.light,
            home: Scaffold(
              body: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  for (final r in rows) InvoiceCard(row: r),
                  for (final r in receipts) ReceiptCard(row: r),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('#INV-2026-000123456'), findsOneWidget);
      expect(find.text('Anonymous'), findsNWidgets(2));
      expect(find.text('- ₹12,34,567.50'), findsOneWidget);
    },
  );

  testWidgets('tapping an invoice card opens the invoice', (tester) async {
    final row = invoiceRowFromJson({
      'id': 55,
      'invoiceNumber': 'INV-55',
      'statusLabel': 'Paid',
      'customer': {'name': 'Meera Iyer'},
    })!;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(body: InvoiceCard(row: row)),
        ),
      ),
    );
    await tester.tap(find.text('Meera Iyer'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(InvoiceViewScreen), findsOneWidget);
    expect(find.text('Invoice #INV-55'), findsOneWidget);
  });
}
