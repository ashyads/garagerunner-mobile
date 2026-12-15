import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_dropdown.dart';
import '../../core/widgets/app_input.dart';
import '../../features/clients/clients_widgets.dart';
import '../../features/documents/pdf_store.dart';
import '../../features/documents/pdf_viewer_screen.dart';
import '../data/garage_data.dart';
import '../data/garage_models.dart';
import '../data/garage_stores.dart';
import '../data/job_board_store.dart';
import '../invoices/garage_pdf.dart';
import '../widgets/garage_widgets.dart';
import 'estimate_data.dart';

/// Send Estimate (`EstimateDrawer.tsx`): opens when a job lands in
/// Estimate Ready. Check the estimate (filled from the job's work),
/// preview the PDF, and send it to the customer on WhatsApp or email for
/// approval. Skip For Now leaves the job where it is.

enum _Channel { whatsapp, email }

class _EstimateForm extends ChangeNotifier {
  _EstimateForm(this.lines, this.phone, this.email);

  List<EstimateLine> lines;
  int validDays = 7;
  String phone;
  String email;
  Set<_Channel> channels = {_Channel.whatsapp};

  /// Someone typed in the message: it no longer follows the estimate.
  bool edited = false;

  void set(void Function() f) {
    f();
    notifyListeners();
  }
}

/// True when the estimate was sent, false for Skip For Now.
Future<bool> openSendEstimate(
  BuildContext context,
  WidgetRef ref,
  WorkshopJob job,
) async {
  final data = ref.read(garageDataProvider);
  final firm = GarageFirm.of(data);
  final garage = firm.ledger(1).name.isEmpty ? firm.name : firm.ledger(1).name;
  final customer = ref
      .read(customersStore)
      .customers
      .where((c) => c.name.toLowerCase() == job.customer.toLowerCase())
      .firstOrNull;
  final digits = (customer?.phone ?? '').replaceAll(RegExp(r'\D'), '');
  final f = _EstimateForm(
    suggestLines(job.service, ref.read(workshopCatalogProvider)),
    digits.length > 10 ? digits.substring(digits.length - 10) : digits,
    customer?.email ?? '',
  );
  final no = estimateNo(job);
  EstimateDoc doc() => EstimateDoc(
    no: no,
    job: job,
    lines: f.lines,
    date: DateTime.now(),
    validDays: f.validDays,
    phone: f.phone,
    email: f.email,
  );
  String draft() => estimateMessage(doc(), garage, firm.phone);
  final message = TextEditingController(text: draft());
  f.addListener(() {
    if (!f.edited && message.text != draft()) message.text = draft();
  });

  String problem() {
    if (f.lines.isEmpty) return 'Add at least one item';
    if (f.channels.isEmpty) return 'Pick WhatsApp or Email';
    if (f.channels.contains(_Channel.whatsapp) && f.phone.length != 10) {
      return 'Enter the 10-digit mobile number';
    }
    if (f.channels.contains(_Channel.email) &&
        !RegExp(r'^\S+@\S+\.\S+$').hasMatch(f.email)) {
      return 'Enter a valid email';
    }
    return '';
  }

  final sent = await showFormSheet<bool>(
    context,
    title: 'Send Estimate',
    subtitle: '${job.jobNo} is now in Estimate Ready',
    icon: LucideIcons.fileText,
    canvas: true,
    body: (_) => ListenableBuilder(
      listenable: f,
      builder: (context, _) => _Body(
        f: f,
        job: job,
        no: no,
        phone: customer?.phone ?? '',
        catalog: ref.read(workshopCatalogProvider),
        message: message,
        validTill: doc().validTillText,
        onReset: () => f.set(() {
          f.edited = false;
          message.text = draft();
        }),
      ),
    ),
    footer: (sheet) => ListenableBuilder(
      listenable: f,
      builder: (context, _) {
        final p = problem();
        final t = estimateTotals(f.lines);
        final emailOnly =
            f.channels.length == 1 && f.channels.contains(_Channel.email);
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (p.isEmpty)
                  const Icon(LucideIcons.check, size: 14, color: Tone.positive)
                else
                  Container(
                    width: 6,
                    height: 6,
                    decoration: const BoxDecoration(
                      color: Color(0xFFF59E0B),
                      shape: BoxShape.circle,
                    ),
                  ),
                const SizedBox(width: 6),
                Text(
                  p.isEmpty ? 'Ready to send ${formatInr(t.total)}' : p,
                  style: AppText.xs.copyWith(
                    fontWeight: FontWeight.w600,
                    color: p.isEmpty ? Tone.positive : Tone.muted,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            AppButton.positive(
              label: 'Send Estimate',
              icon: emailOnly ? LucideIcons.mail : LucideIcons.messageCircle,
              expand: true,
              onPressed: p.isNotEmpty
                  ? null
                  : () async {
                      final d = doc();
                      ref.read(estimatesStore.notifier).put(d);
                      final tools = ref.read(pdfToolsProvider);
                      final text = message.text;
                      final sent = <String>[];
                      if (f.channels.contains(_Channel.whatsapp)) {
                        sent.add('WhatsApp');
                        await tools.openLink(
                          'https://wa.me/91${f.phone}'
                          '?text=${Uri.encodeComponent(text)}',
                        );
                      }
                      if (f.channels.contains(_Channel.email)) {
                        sent.add('Email');
                        final subject =
                            'Estimate $no for your ${job.vehicle} – $garage';
                        await tools.openLink(
                          'mailto:${f.email}'
                          '?subject=${Uri.encodeComponent(subject)}'
                          '&body=${Uri.encodeComponent(text)}',
                        );
                      }
                      ref
                          .read(jobBoardStore.notifier)
                          .setNote(
                            job.id,
                            'Estimate ${formatInr(t.total)} sent on '
                            '${sent.map((s) => s == 'Email' ? 'email' : s).join(' and ')}',
                          );
                      if (!sheet.mounted) return;
                      toast(
                        sheet,
                        'Estimate ${formatInr(t.total)} sent to '
                        '${job.customer}\n$no · ${sent.join(' and ')}',
                      );
                      Navigator.of(sheet).pop(true);
                    },
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: AppButton.negative(
                    label: 'Skip For Now',
                    expand: true,
                    onPressed: () => Navigator.of(sheet).pop(),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: AppButton.negative(
                    label: 'View PDF',
                    icon: LucideIcons.fileText,
                    expand: true,
                    onPressed: f.lines.isEmpty
                        ? null
                        : () {
                            ref.read(estimatesStore.notifier).put(doc());
                            openPdf(sheet, garageEstimatePdfUrl(no), title: no);
                          },
                  ),
                ),
              ],
            ),
          ],
        );
      },
    ),
  );
  f.dispose();
  message.dispose();
  return sent ?? false;
}

class _Body extends StatelessWidget {
  const _Body({
    required this.f,
    required this.job,
    required this.no,
    required this.phone,
    required this.catalog,
    required this.message,
    required this.validTill,
    required this.onReset,
  });

  final _EstimateForm f;
  final WorkshopJob job;
  final String no;
  final String phone;
  final List<CatalogItem> catalog;
  final TextEditingController message;
  final String validTill;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final t = estimateTotals(f.lines);
    final addable = [
      for (final c in catalog)
        if (c.active && !f.lines.any((l) => l.item.id == c.id)) c,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _WhoCard(job: job, no: no, phone: phone),
        const SizedBox(height: 12),
        FormCard(
          title: 'Estimate',
          icon: LucideIcons.receiptText,
          children: [
            Text(
              "Filled from the job's work. Change anything before sending.",
              style: AppText.xs.copyWith(color: Tone.muted),
            ),
            const SizedBox(height: 12),
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Tone.hairline),
              ),
              child: f.lines.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(vertical: 22),
                      child: Text(
                        'No items yet. Add a service or part below.',
                        textAlign: TextAlign.center,
                        style: AppText.sm.copyWith(color: Tone.faint),
                      ),
                    )
                  : Column(
                      children: [
                        for (final (i, l) in f.lines.indexed)
                          _LineRow(
                            key: ValueKey(l.item.id),
                            line: l,
                            first: i == 0,
                            onChanged: (n) => f.set(
                              () => f.lines = [
                                for (final x in f.lines)
                                  x.item.id == l.item.id ? n : x,
                              ],
                            ),
                            onRemove: () => f.set(
                              () => f.lines = [
                                for (final x in f.lines)
                                  if (x.item.id != l.item.id) x,
                              ],
                            ),
                          ),
                      ],
                    ),
            ),
            const SizedBox(height: 14),
            AppDropdown<String>(
              label: 'Add Service Or Part',
              hint: 'Search the catalogue',
              icon: LucideIcons.plus,
              searchable: true,
              value: null,
              emptyText: 'Everything is already on the estimate',
              options: [
                for (final c in addable)
                  DropOption(
                    c.id,
                    c.name,
                    icon: c.kind == 'labour'
                        ? LucideIcons.wrench
                        : LucideIcons.package,
                    subtitle:
                        '${c.kind == 'labour' ? 'Labour' : 'Part'} · '
                        '${formatInr(c.rate)}',
                  ),
              ],
              onChanged: (id) {
                final c = catalog.firstWhere((c) => c.id == id);
                f.set(
                  () => f.lines = [
                    ...f.lines,
                    EstimateLine(c, rate: c.rate.toDouble()),
                  ],
                );
              },
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                const Icon(
                  LucideIcons.calendarClock,
                  size: 14,
                  color: Tone.body,
                ),
                const SizedBox(width: 6),
                Text(
                  'Valid For',
                  style: AppText.xs.copyWith(
                    fontWeight: FontWeight.w600,
                    color: Tone.body,
                  ),
                ),
                const Spacer(),
                Text(
                  'till $validTill',
                  style: AppText.xs.copyWith(color: Tone.muted),
                ),
              ],
            ),
            const SizedBox(height: 6),
            _Segments(
              options: const [3, 7, 15],
              value: f.validDays,
              onTap: (d) => f.set(() => f.validDays = d),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Tone.wash,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Tone.hairline),
              ),
              child: Column(
                children: [
                  _Sum('Subtotal', formatInr(t.subtotal)),
                  const SizedBox(height: 4),
                  _Sum('GST', formatInr(t.gst)),
                  const Divider(height: 18, color: Tone.hairline),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Text(
                          'Estimate Total',
                          style: AppText.sm.copyWith(
                            fontWeight: FontWeight.w700,
                            color: Tone.ink,
                          ),
                        ),
                      ),
                      Text(
                        formatInr(t.total),
                        style: AppText.xl.copyWith(
                          fontWeight: FontWeight.w800,
                          color: Tone.accent,
                          fontFeatures: tabular,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        FormCard(
          title: 'Send To Customer',
          icon: LucideIcons.send,
          children: [
            Text(
              'They can reply on WhatsApp to approve',
              style: AppText.xs.copyWith(color: Tone.muted),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                for (final (i, c) in _Channel.values.indexed) ...[
                  if (i > 0) const SizedBox(width: 10),
                  Expanded(
                    child: _ChannelCard(
                      channel: c,
                      on: f.channels.contains(c),
                      onTap: () => f.set(
                        () => f.channels = f.channels.contains(c)
                            ? ({...f.channels}..remove(c))
                            : {...f.channels, c},
                      ),
                    ),
                  ),
                ],
              ],
            ),
            if (f.channels.contains(_Channel.whatsapp)) ...[
              const SizedBox(height: 14),
              AppInput(
                label: 'Mobile',
                required: true,
                keyboardType: TextInputType.phone,
                prefixText: '+91 ',
                hint: '10-digit mobile',
                initialValue: f.phone,
                onChanged: (v) => f.set(() {
                  final d = v.replaceAll(RegExp(r'\D'), '');
                  f.phone = d.length > 10 ? d.substring(0, 10) : d;
                }),
              ),
            ],
            if (f.channels.contains(_Channel.email)) ...[
              const SizedBox(height: 14),
              AppInput(
                label: 'Email',
                required: true,
                keyboardType: TextInputType.emailAddress,
                hint: 'name@example.com',
                initialValue: f.email,
                onChanged: (v) => f.set(() => f.email = v.trim()),
              ),
            ],
            const SizedBox(height: 14),
            AppInput(
              label: 'Message',
              maxLines: 12,
              controller: message,
              onChanged: (_) {
                if (!f.edited) f.set(() => f.edited = true);
              },
            ),
            if (f.edited)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: onReset,
                  icon: const Icon(LucideIcons.sparkles, size: 13),
                  label: const Text('Reset To Suggested Message'),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

/// Customer, plate and vehicle, the estimate number and the work.
class _WhoCard extends StatelessWidget {
  const _WhoCard({required this.job, required this.no, required this.phone});

  final WorkshopJob job;
  final String no;
  final String phone;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFF5F6FF), Colors.white],
      ),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: Tone.hairline),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            ClientAvatar(name: job.customer, size: 40),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    job.customer,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.sm.copyWith(
                      fontWeight: FontWeight.w700,
                      color: Tone.ink,
                    ),
                  ),
                  Text(
                    phone.isEmpty ? 'No mobile on file' : phone,
                    style: AppText.xs.copyWith(color: Tone.muted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                NumberPlate(job.plate),
                const SizedBox(height: 4),
                Text(
                  job.vehicle,
                  style: AppText.xs.copyWith(color: Tone.muted),
                ),
              ],
            ),
          ],
        ),
        const Divider(height: 22, color: Tone.hairline),
        Text(
          no,
          style: AppText.xs.copyWith(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.6,
            color: Tone.faint,
          ),
        ),
        Text(
          job.service,
          style: AppText.sm.copyWith(
            fontWeight: FontWeight.w600,
            color: Tone.ink,
          ),
        ),
        if (job.manager case final m?)
          Text('Manager: $m', style: AppText.xs.copyWith(color: Tone.muted)),
      ],
    ),
  );
}

/// One line: name, kind · code · GST, remove; quantity, rate, amount.
class _LineRow extends StatelessWidget {
  const _LineRow({
    super.key,
    required this.line,
    required this.first,
    required this.onChanged,
    required this.onRemove,
  });

  final EstimateLine line;
  final bool first;
  final ValueChanged<EstimateLine> onChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final c = line.item;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 12),
      decoration: BoxDecoration(
        border: first
            ? null
            : const Border(top: BorderSide(color: Tone.hairline)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      c.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.sm.copyWith(
                        fontWeight: FontWeight.w600,
                        color: Tone.ink,
                      ),
                    ),
                    Text(
                      '${c.kind == 'labour' ? 'Labour' : 'Part'} · ${c.code} '
                      '· GST ${c.gst}%',
                      style: AppText.xs.copyWith(
                        fontSize: 11,
                        color: Tone.muted,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Remove ${c.name}',
                visualDensity: VisualDensity.compact,
                icon: const Icon(LucideIcons.x, size: 16, color: Tone.faint),
                onPressed: onRemove,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Row(
              children: [
                _Stepper(
                  qty: line.qty,
                  onChanged: (q) => onChanged(line.copyWith(qty: q)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: AppInput(
                    label: 'Rate for ${c.name}',
                    hideLabel: true,
                    numeric: true,
                    prefixText: '₹ ',
                    initialValue: line.rate == 0
                        ? ''
                        : line.rate.toStringAsFixed(line.rate % 1 == 0 ? 0 : 2),
                    onChanged: (v) =>
                        onChanged(line.copyWith(rate: double.tryParse(v) ?? 0)),
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: 84,
                  child: Text(
                    formatInr(line.amount),
                    textAlign: TextAlign.right,
                    style: AppText.sm.copyWith(
                      fontWeight: FontWeight.w700,
                      color: Tone.ink,
                      fontFeatures: tabular,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper({required this.qty, required this.onChanged});

  final int qty;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget button(IconData icon, String tip, VoidCallback onTap) => SizedBox(
      width: 34,
      height: 40,
      child: IconButton(
        tooltip: tip,
        padding: EdgeInsets.zero,
        icon: Icon(icon, size: 14, color: Tone.body),
        onPressed: onTap,
      ),
    );
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Tone.hairline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          button(
            LucideIcons.minus,
            'Less',
            () => onChanged(qty > 1 ? qty - 1 : 1),
          ),
          SizedBox(
            width: 26,
            child: Text(
              '$qty',
              textAlign: TextAlign.center,
              style: AppText.sm.copyWith(
                fontWeight: FontWeight.w700,
                color: Tone.ink,
                fontFeatures: tabular,
              ),
            ),
          ),
          button(LucideIcons.plus, 'More', () => onChanged(qty + 1)),
        ],
      ),
    );
  }
}

/// 3 Days / 7 Days / 15 Days.
class _Segments extends StatelessWidget {
  const _Segments({
    required this.options,
    required this.value,
    required this.onTap,
  });

  final List<int> options;
  final int value;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: const Color(0xFFECEEF2),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        for (final d in options)
          Expanded(
            child: GestureDetector(
              onTap: () => onTap(d),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: d == value ? Colors.white : Colors.transparent,
                  borderRadius: BorderRadius.circular(9),
                  boxShadow: d == value
                      ? const [
                          BoxShadow(
                            color: Color(0x14000000),
                            blurRadius: 4,
                            offset: Offset(0, 1),
                          ),
                        ]
                      : null,
                ),
                alignment: Alignment.center,
                child: Text(
                  '$d Days',
                  style: AppText.sm.copyWith(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: d == value ? Tone.accent : Tone.muted,
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

class _Sum extends StatelessWidget {
  const _Sum(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(label, style: AppText.sm.copyWith(color: Tone.body)),
      ),
      Text(
        value,
        style: AppText.sm.copyWith(color: Tone.body, fontFeatures: tabular),
      ),
    ],
  );
}

/// WhatsApp or Email, as a tick card.
class _ChannelCard extends StatelessWidget {
  const _ChannelCard({
    required this.channel,
    required this.on,
    required this.onTap,
  });

  final _Channel channel;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final wa = channel == _Channel.whatsapp;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      decoration: pickDecoration(on),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: wa
                        ? const Color(0xFFECFDF3)
                        : const Color(0xFFF0F9FF),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(
                    wa ? LucideIcons.messageCircle : LucideIcons.mail,
                    size: 16,
                    color: wa
                        ? const Color(0xFF067647)
                        : const Color(0xFF026AA2),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    wa ? 'WhatsApp' : 'Email',
                    style: AppText.sm.copyWith(
                      fontWeight: FontWeight.w700,
                      color: Tone.ink,
                    ),
                  ),
                ),
                Icon(
                  on ? LucideIcons.squareCheck : LucideIcons.square,
                  size: 18,
                  color: on ? Tone.accent : Tone.faint,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
