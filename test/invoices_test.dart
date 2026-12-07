import 'package:crew_mobile/features/invoices/invoices_api.dart';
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
}
