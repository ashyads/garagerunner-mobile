import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../appointments/appointments_api.dart' show AppointmentDetail;
import 'checkout_screen.dart';
import 'checkout_store.dart';

/// Route name of a pushed checkout, so a second one isn't stacked on it.
const checkoutRouteName = 'checkout';

/// Opens checkout as a page over the current screen, so Back returns to
/// where it was opened from (Invoices +, an appointment, Home's quick
/// actions). Only the bottom bar and side menu switch to the Checkout tab.
void openCheckout(BuildContext context) {
  final nav = Navigator.of(context, rootNavigator: true);
  var onTop = false;
  // Peek at the top route (returning true pops nothing).
  nav.popUntil((r) {
    onTop = r.settings.name == checkoutRouteName;
    return true;
  });
  if (onTop) return;
  nav.push(
    MaterialPageRoute<void>(
      settings: const RouteSettings(name: checkoutRouteName),
      builder: (_) => Consumer(
        builder: (context, ref, _) => PopScope(
          // Leaving an invoice that was only viewed: checkout is empty again.
          onPopInvokedWithResult: (didPop, _) {
            if (didPop && (ref.read(checkoutStore).editing?.locked ?? false)) {
              ref.read(checkoutStore.notifier).clear();
            }
          },
          child: const Scaffold(body: CheckoutScreen(pushed: true)),
        ),
      ),
    ),
  );
}

/// A fresh checkout (Invoices +, New Product Sale).
void openNewCheckout(BuildContext context, WidgetRef ref) {
  ref.read(checkoutStore.notifier).clear();
  openCheckout(context);
}

/// Checkout for the appointment behind calendar event [eventId], filled in
/// with its client, pet, services and products (the web's
/// `/checkout?appointmentId=`). Pass [detail] when it's already loaded.
void openAppointmentCheckout(
  BuildContext context,
  WidgetRef ref,
  int eventId, {
  AppointmentDetail? detail,
}) {
  ref.read(checkoutStore.notifier).loadAppointment(eventId, detail: detail);
  openCheckout(context);
}
