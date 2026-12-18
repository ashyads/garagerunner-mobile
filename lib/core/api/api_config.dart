/// Where the app talks to, and every path it calls there. This file is the
/// one place for base URLs and endpoints: API classes build requests from
/// [Endpoints] and never spell out a path themselves.
library;

/// Base URLs.
///
/// GarageRunner has no backend yet, so by default the app runs on its own
/// sample data and signs in on the phone (no OTP is sent). Connect a build
/// to a server with `--dart-define=API_BASE_URL=https://…`.
abstract final class ApiConfig {
  static const baseUrl = String.fromEnvironment('API_BASE_URL');

  /// Whether a backend was given at build time.
  static const connected = baseUrl != '';
}

/// Every backend path the app uses, grouped by area. `ws` is the workspace
/// id; other ids are ints or strings, whichever the caller holds.
abstract final class Endpoints {
  // ── Auth ──
  static const csrf = '/api/auth/csrf';
  static const refresh = '/api/auth/refresh';
  static const loginPhone = '/api/auth/login/phone';
  static const loginEmail = '/api/auth/login/email';
  static const resendCode = '/api/auth/resend/code';
  static const verifyCode = '/api/auth/verify/code';
  static const me = '/api/auth/me';
  static const logout = '/api/auth/logout';

  /// Auth calls that must not trigger a token refresh on a 401.
  static const noRefresh = {
    csrf,
    refresh,
    loginPhone,
    loginEmail,
    resendCode,
    verifyCode,
    logout,
  };

  // ── Public ──
  static const masters = '/api/public/masters';

  /// The signed-in user's calendar preferences (`profileApi.updateViewMeta`).
  static const viewMeta = '/api/profile/view-meta';

  // ── Documents ──
  static String document(Object id) => '/api/documents/$id';
  static String documentPreview(Object id) => '/api/documents/$id/preview';

  // ── Workspace ──
  static String workspace(String ws) => '/api/workspaces/$ws';
  static String workspacePrimary(String ws) => '${workspace(ws)}/primary';
  static String members(String ws) => '${workspace(ws)}/members';
  static String notificationsCount(String ws) =>
      '${workspace(ws)}/notifications/count';
  static String categories(String ws) => '${workspace(ws)}/categories';
  static String services(String ws) => '${workspace(ws)}/services';
  static String consentForms(String ws) => '${workspace(ws)}/consent-forms';
  static String taxAccounts(String ws) => '${workspace(ws)}/tax-accounts';
  static String products(String ws) => '${workspace(ws)}/products';
  static String productServices(String ws) =>
      '${workspace(ws)}/product-services';

  // ── Calendar and appointments ──
  static String events(String ws) => '${workspace(ws)}/events';
  static String event(String ws, Object id) => '${events(ws)}/$id';
  static String appointments(String ws) => '${workspace(ws)}/appointments';
  static String checkAvailability(String ws) =>
      '${appointments(ws)}/check-availability';
  static String appointment(String ws, Object id) => '${appointments(ws)}/$id';
  static String appointmentStatus(String ws, Object id) =>
      '${appointment(ws, id)}/status';
  static String appointmentUndoCheckin(String ws, Object id) =>
      '${appointment(ws, id)}/undo-checkin';
  static String appointmentVisitReopen(String ws, Object id) =>
      '${appointment(ws, id)}/visit/reopen';
  static String appointmentNotes(String ws, Object id) =>
      '${appointment(ws, id)}/notes';
  static String appointmentEdit(String ws, Object id) =>
      '${appointment(ws, id)}/edit';
  static String quickCheckout(String ws) =>
      '${appointments(ws)}/quick-checkout';
  static String appointmentCheckout(String ws, Object id) =>
      '${appointment(ws, id)}/checkout';

  // ── Clients and pets ──
  static String customers(String ws) => '${workspace(ws)}/customers';
  static String customer(String ws, Object id) => '${customers(ws)}/$id';
  static String petListing(String ws) => '${customers(ws)}/pets/listing';
  static String petStats(String ws) => '${customers(ws)}/pets/stats';
  static String customerStats(String ws, String type) =>
      '${customers(ws)}/stats/$type';
  static String customerDueInvoices(String ws, Object id) =>
      '${customer(ws, id)}/due-invoices';
  static String customerAdvanceBalance(String ws, Object id) =>
      '/api/v1/workspaces/$ws/customers/$id/advances/balance';
  static String pets(String ws, Object clientId) =>
      '${customer(ws, clientId)}/pets';
  static String pet(String ws, Object clientId, Object petId) =>
      '${pets(ws, clientId)}/$petId';
  static String petLifeStatus(String ws, Object clientId, Object petId) =>
      '${pet(ws, clientId, petId)}/life-status';
  static String petLifeStatusImpact(String ws, Object clientId, Object petId) =>
      '${petLifeStatus(ws, clientId, petId)}/impact';
  static String petMedicalAlerts(Object petId) =>
      '/api/pets/services/$petId/medical-alerts';

  // ── Invoices and receipts ──
  static String invoices(String ws) => '${workspace(ws)}/invoices';
  static String invoice(String ws, Object id) => '${invoices(ws)}/$id';
  static String invoiceReceipts(String ws) => '${invoices(ws)}/receipts';
  static String invoiceNullify(String ws, Object id) =>
      '${invoice(ws, id)}/nullify';
  static String invoiceNullifyPreview(String ws, Object id) =>
      '${invoiceNullify(ws, id)}/preview';
  static String invoiceEditPreview(String ws, Object id) =>
      '${invoice(ws, id)}/edit-preview';
  static String invoiceEditConfirm(String ws, Object id) =>
      '${invoice(ws, id)}/edit-confirm';
  static String invoiceEditHistory(String ws, Object id) =>
      '${invoice(ws, id)}/edit-history';
  static String shareInvoice(String ws, Object id) =>
      '${invoice(ws, id)}/share';
  static String voidAndReplacePayment(
    String ws,
    Object invoiceId,
    Object paymentId,
  ) => '${invoice(ws, invoiceId)}/payments/$paymentId/void-and-replace';
  static String posReceipts(String ws) =>
      '${workspace(ws)}/pos-receipts/management';

  /// A receipt by id; send `receiptType` as a query parameter.
  static String receipt(String ws, Object id) =>
      '${workspace(ws)}/pos-receipts/$id';

  /// A receipt by its number, for receipts without a record type.
  static String receiptByNumber(String ws, String number) =>
      '${posReceipts(ws)}/${Uri.encodeComponent(number)}';
  static String shareReceipt(String ws, String number) =>
      '${receiptByNumber(ws, number)}/share';

  // ── Attendance ──
  static String attendance(String ws) => '${workspace(ws)}/attendance';
  static String attendanceCheckIn(String ws) => '${attendance(ws)}/check-in';
  static String attendanceCheckOut(String ws, Object recordId) =>
      '${attendance(ws)}/$recordId/check-out';
}

/// The GarageRunner backend's paths (`garagerunner_backend`, see its
/// `docs/api-map.md`), for the garage screens. Ids are MongoDB id strings.
abstract final class GarageEndpoints {
  // ── Workspace ──
  static const garage = '/api/garage';
  static const billingEntities = '/api/garage/billing-entities';
  static const today = '/api/dashboard/today';
  static const referenceLists = '/api/reference/lists';
  static const vehicleModels = '/api/reference/vehicle-models';

  // ── Staff and attendance ──
  static const staff = '/api/staff';
  static const staffOptions = '/api/staff/options';
  static String staffMember(String id) => '$staff/$id';
  static const attendance = '/api/attendance';
  static const attendanceMe = '/api/attendance/me';
  static const checkIn = '/api/attendance/check-in';
  static const checkOut = '/api/attendance/check-out';

  // ── Job cards ──
  static const jobCards = '/api/job-cards';
  static const jobBoard = '/api/job-cards/board';
  static String jobCard(String id) => '$jobCards/$id';
  static String jobCardMove(String id) => '${jobCard(id)}/move';

  // ── Customers and vehicles ──
  static const customers = '/api/customers';
  static String customer(String id) => '$customers/$id';
  static String customerSummary(String id) => '${customer(id)}/summary';
  static String customerActivity(String id) => '${customer(id)}/activity';
  static const vehicles = '/api/vehicles';
  static String vehicle(String id) => '$vehicles/$id';
  static String vehicleHistory(String id) => '${vehicle(id)}/history';

  // ── Catalog ──
  static const catalog = '/api/catalog';
  static String catalogItem(String id) => '$catalog/$id';

  // ── Checkout, invoices and receipts ──
  static const checkoutOptions = '/api/checkout/options';
  static String checkoutCustomer(String id) => '/api/checkout/customers/$id';
  static const invoices = '/api/invoices';
  static String invoice(String id) => '$invoices/$id';
  static String invoiceFinalize(String id) => '${invoice(id)}/finalize';
  static String invoicePayments(String id) => '${invoice(id)}/payments';
  static String invoiceReturnable(String id) => '${invoice(id)}/returnable';
  static String invoiceNullify(String id) => '${invoice(id)}/nullify';
  static const receipts = '/api/receipts';
  static String receipt(String id) => '$receipts/$id';

  // ── Money ──
  static const advances = '/api/advances';
  static String advanceRefund(String id) => '$advances/$id/refund';
  static const refunds = '/api/refunds';
  static const collections = '/api/payments/collections';

  // ── Returns ──
  static const returns = '/api/returns';
  static String returnOf(String id) => '$returns/$id';
  static String returnCancel(String id) => '${returnOf(id)}/cancel';
}
