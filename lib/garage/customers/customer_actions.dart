import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../features/clients/clients_widgets.dart';
import '../checkout/garage_checkout.dart';
import '../data/garage_models.dart';
import '../data/garage_stores.dart';
import '../job_cards/job_card_form.dart';
import 'customer_form.dart';

/// A customer's ⋮ menu (the dashboard's row menu and profile Options):
/// Edit Customer, New Job Card, Checkout, Add Advance, Delete. [onDeleted]
/// runs after a delete (the profile closes itself).
void customerActions(
  BuildContext context,
  WidgetRef ref,
  Customer c, {
  VoidCallback? onDeleted,
}) => showActionMenu(
  context,
  title: c.name,
  subtitle: c.phone.isEmpty ? null : c.phone,
  actions: [
    MenuAction(
      'Edit Customer',
      LucideIcons.pencil,
      () => openCustomerForm(context, editing: c),
    ),
    MenuAction(
      'New Job Card',
      LucideIcons.clipboardPlus,
      () => openJobCardForm(context, customerId: c.id),
    ),
    MenuAction(
      'Checkout',
      LucideIcons.shoppingCart,
      () => openGarageCheckout(context, ref, customerId: c.id),
    ),
    MenuAction(
      'Add Advance Amount',
      LucideIcons.wallet,
      () => notConnected(context, 'Advance payments'),
    ),
    MenuAction('Delete Customer', LucideIcons.trash2, () async {
      final ok = await confirmAction(
        context,
        title: 'Delete Customer',
        message: '${c.name} and their vehicles will be removed.',
      );
      if (!ok || !context.mounted) return;
      try {
        await ref.read(customersStore.notifier).deleteCustomer(c.id);
      } on Exception catch (e) {
        if (context.mounted) toast(context, '$e');
        return;
      }
      if (!context.mounted) return;
      toast(context, '${c.name} deleted');
      onDeleted?.call();
    }, danger: true),
  ],
);
