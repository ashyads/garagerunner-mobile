import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_tone.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_dropdown.dart';
import '../../core/widgets/app_input.dart';
import '../../core/widgets/app_refresh.dart';
import '../../core/widgets/pinned_bar.dart';
import '../clients/clients_store.dart' show draftStore;
import '../clients/clients_widgets.dart' show FormCard, toast;
import 'settings_store.dart';
import 'settings_widgets.dart';

/// Tax Rate Management (`/pr/settings/taxes`): an intro the first time,
/// then the billing entities (tax accounts) with Edit and Mark Active.
class TaxAccountsScreen extends ConsumerWidget {
  const TaxAccountsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsStore);
    final store = ref.read(settingsStore.notifier);
    void openEditor([int? id]) => Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => EntityEditorScreen(entityId: id)),
    );

    if (s.taxStep == TaxStep.splash || s.entities.isEmpty) {
      return SettingsPage(
        title: 'Tax Rate Management',
        bottom: AppButton.positive(
          label: 'Setup Taxation  →',
          expand: true,
          onPressed: () {
            store.startTaxSetup();
            openEditor();
          },
        ),
        body: const _Splash(),
      );
    }

    final canAdd = s.entities.length < s.maxEntities;
    return SettingsPage(
      title: 'Tax Rate Management',
      bottom: canAdd
          ? AppButton.positive(
              label: 'Add Entity',
              icon: LucideIcons.plus,
              expand: true,
              onPressed: openEditor,
            )
          : null,
      body: Builder(
        builder: (context) => AppRefresh(
          onRefresh: mockRefresh,
          child: ListView(
            padding: EdgeInsets.fromLTRB(16, 16, 16, pinnedBarInset(context)),
            children: [
              Text(
                'Tax Accounts',
                style: AppText.lg.copyWith(
                  color: Tone.ink,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                'Manage your billing entities and tax registrations',
                style: AppText.xs.copyWith(color: Tone.muted),
              ),
              const SizedBox(height: 14),
              for (final e in s.entities) ...[
                _EntityCard(
                  entity: e,
                  onEdit: () => openEditor(e.id),
                  onToggle: () => store.toggleEntityActive(e.id),
                ),
                const SizedBox(height: 12),
              ],
              if (!canAdd)
                Text(
                  'Your plan allows ${s.maxEntities} billing '
                  '${s.maxEntities == 1 ? 'entity' : 'entities'}.',
                  textAlign: TextAlign.center,
                  style: AppText.xs.copyWith(color: Tone.muted),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) {
    const points = [
      "Set your organization's tax status once to handle all billing "
          'scenarios effortlessly.',
      'Intelligent Automated Tax Calculations',
      'Easily assign specific tax rates and HSN codes to services and '
          'inventory items.',
    ];
    return ListView(
      padding: EdgeInsets.fromLTRB(20, 32, 20, pinnedBarInset(context)),
      children: [
        Center(
          child: Container(
            width: 88,
            height: 88,
            decoration: BoxDecoration(
              gradient: Tone.navyGradient,
              borderRadius: BorderRadius.circular(26),
              boxShadow: [
                BoxShadow(
                  color: Tone.navy.withValues(alpha: 0.25),
                  blurRadius: 24,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: const Icon(
              LucideIcons.receiptIndianRupee,
              size: 38,
              color: Colors.white,
            ),
          ),
        ),
        const SizedBox(height: 28),
        Text(
          'Configure Smart Taxation,\nAutomate Compliance',
          textAlign: TextAlign.center,
          style: AppText.xxl.copyWith(
            color: Tone.ink,
            fontWeight: FontWeight.w700,
            height: 1.25,
          ),
        ),
        const SizedBox(height: 24),
        for (final p in points)
          Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 1),
                  child: Icon(
                    LucideIcons.circleCheck,
                    size: 18,
                    color: Tone.accent,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    p,
                    style: AppText.sm.copyWith(color: Tone.body, height: 1.45),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _EntityCard extends StatelessWidget {
  const _EntityCard({
    required this.entity,
    required this.onEdit,
    required this.onToggle,
  });

  final BillingEntity entity;
  final VoidCallback onEdit;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final e = entity;
    String dash(String v) => v.isEmpty ? '—' : v;
    final acct = e.accountNumber.length > 4
        ? '•••• ${e.accountNumber.substring(e.accountNumber.length - 4)}'
        : dash(e.accountNumber);
    return Opacity(
      opacity: e.active ? 1 : 0.6,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: surface(radius: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    e.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.base.copyWith(
                      color: Tone.ink,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                StatusPill(
                  e.gst ? 'GST' : 'Exempt',
                  color: e.gst ? Tone.accent : Tone.muted,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (e.tag.isNotEmpty) StatusPill(e.tag, color: Tone.body),
                StatusPill(
                  e.active ? 'Active' : 'Inactive',
                  color: e.active ? Tone.positive : Tone.muted,
                ),
                if (e.sources.isNotEmpty)
                  StatusPill(
                    '${e.sources.where((x) => x.active).length} payment '
                    'sources',
                    color: Tone.navy,
                    icon: LucideIcons.wallet,
                  ),
              ],
            ),
            const SizedBox(height: 14),
            _Kv('Legal Name', dash(e.legalName)),
            _Kv('PAN', dash(e.pan.toUpperCase())),
            if (e.gst) _Kv('GSTIN', dash(e.gstin.toUpperCase())),
            _Kv('Bank Details', '${dash(e.bankName)} · $acct'),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: AppButton.negative(
                    label: 'Edit',
                    icon: LucideIcons.pencil,
                    expand: true,
                    onPressed: onEdit,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: AppButton.negative(
                    label: e.active ? 'Mark Inactive' : 'Mark Active',
                    icon: e.active ? LucideIcons.circlePause : LucideIcons.play,
                    expand: true,
                    onPressed: onToggle,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Kv extends StatelessWidget {
  const _Kv(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(label, style: AppText.xs.copyWith(color: Tone.muted)),
          ),
          Expanded(
            child: Text(
              value,
              style: AppText.sm.copyWith(
                color: Tone.ink,
                fontWeight: FontWeight.w500,
                fontFeatures: tabular,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Add or edit a billing entity: identity, registration, invoice, bank
/// account and payment sources, validated like the web form.
class EntityEditorScreen extends ConsumerStatefulWidget {
  const EntityEditorScreen({super.key, this.entityId});

  /// Null adds a new entity.
  final int? entityId;

  @override
  ConsumerState<EntityEditorScreen> createState() => _EntityEditorState();
}

class _EntityEditorState extends ConsumerState<EntityEditorScreen> {
  /// A fresh draft per opening, so unsaved edits never linger.
  late final _key =
      'entity-${widget.entityId ?? 'new'}-'
      '${DateTime.now().microsecondsSinceEpoch}';
  late final _newId = ref.read(settingsStore.notifier).newId();

  @override
  Widget build(BuildContext context) {
    final stored = widget.entityId == null
        ? null
        : ref.watch(settingsStore).entityById(widget.entityId!);
    final draft = ref.read(draftStore(_key).notifier);
    final d = ref.watch(draftStore(_key));
    final e = (d['e'] as BillingEntity?) ?? stored ?? BillingEntity(id: _newId);
    final tried = (d['tried'] as bool?) ?? false;
    final touched = (d['touched'] as Set<String>?) ?? const <String>{};
    final errors = e.validate();

    void update(BillingEntity next, [String? field]) => draft.setAll({
      'e': next,
      if (field != null) 'touched': {...touched, field},
    });
    String? err(String k) => tried || touched.contains(k) ? errors[k] : null;

    Widget field(
      String label,
      String key,
      String value,
      BillingEntity Function(String v) apply, {
      bool required = false,
      String? hint,
      TextInputType? keyboard,
      int maxLines = 1,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: AppInput(
        label: label,
        required: required,
        hint: hint,
        initialValue: value,
        keyboardType: keyboard,
        maxLines: maxLines,
        error: err(key),
        onChanged: (v) => update(apply(v.trim()), key),
      ),
    );

    void save() {
      if (errors.isNotEmpty) {
        draft.set('tried', true);
        toast(context, 'Fix the highlighted fields to continue');
        return;
      }
      ref.read(settingsStore.notifier).saveEntity(e);
      Navigator.of(context).pop();
    }

    return SettingsPage(
      title: widget.entityId == null ? 'Add Entity' : 'Entity details',
      bottom: Row(
        children: [
          Expanded(
            child: AppButton.negative(
              label: 'Cancel',
              expand: true,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: AppButton.positive(
              label: 'Save & Finish',
              expand: true,
              onPressed: save,
            ),
          ),
        ],
      ),
      body: Builder(
        builder: (context) => ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: EdgeInsets.fromLTRB(16, 16, 16, pinnedBarInset(context)),
          children: [
            if (tried && errors.isNotEmpty)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Tone.negativeWash,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Tone.negativeBorder),
                ),
                child: Text(
                  '${errors.length} field${errors.length == 1 ? '' : 's'} '
                  'need attention.',
                  style: AppText.sm.copyWith(color: Tone.negative),
                ),
              ),
            FormCard(
              title: 'Entity',
              icon: LucideIcons.building2,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            e.gst ? 'GST entity' : 'Exempt / Non-GST',
                            style: AppText.sm.copyWith(
                              color: Tone.ink,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            e.gst
                                ? 'Invoices carry GST and your GSTIN'
                                : 'No GST on invoices from this entity',
                            style: AppText.xs.copyWith(color: Tone.muted),
                          ),
                        ],
                      ),
                    ),
                    Switch(
                      value: e.gst,
                      activeTrackColor: Tone.accent,
                      onChanged: (v) => update(e.copyWith(gst: v)),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                field(
                  'Tag',
                  'tag',
                  e.tag,
                  (v) => e.copyWith(tag: v),
                  hint: 'Add a tag (e.g. Clinic, Pharmacy)',
                ),
                field(
                  'Legal name',
                  'legalName',
                  e.legalName,
                  (v) => e.copyWith(legalName: v),
                  required: true,
                  hint: 'VetCare',
                ),
                field(
                  'Trade / brand name',
                  'tradeName',
                  e.tradeName,
                  (v) => e.copyWith(tradeName: v),
                  hint: 'VetCare',
                ),
              ],
            ),
            FormCard(
              title: 'Registration',
              icon: LucideIcons.fileBadge,
              children: [
                field(
                  'PAN',
                  'pan',
                  e.pan,
                  (v) => e.copyWith(pan: v.toUpperCase()),
                  required: true,
                  hint: 'ABCDE1234F',
                ),
                if (e.gst)
                  field(
                    'GSTIN',
                    'gstin',
                    e.gstin,
                    (v) => e.copyWith(gstin: v.toUpperCase()),
                    required: true,
                    hint: '27ABCDE1234F1Z5',
                  ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: field(
                        'PIN code',
                        'pinCode',
                        e.pinCode,
                        (v) => e.copyWith(pinCode: v, state: stateForPin(v)),
                        required: true,
                        hint: '560001',
                        keyboard: TextInputType.number,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: AppInput(
                          // Re-created when the PIN fills it in.
                          key: ValueKey('state-${e.state}'),
                          label: 'State',
                          required: true,
                          hint: 'Auto-detected from PIN',
                          initialValue: e.state,
                          enabled: false,
                        ),
                      ),
                    ),
                  ],
                ),
                field(
                  'Registered address',
                  'address',
                  e.address,
                  (v) => e.copyWith(address: v),
                  required: true,
                  hint: 'Street, area, city',
                  maxLines: 3,
                ),
              ],
            ),
            FormCard(
              title: 'Invoice',
              icon: LucideIcons.receipt,
              children: [
                field(
                  'Invoice prefix',
                  'invoicePrefix',
                  e.invoicePrefix,
                  (v) => e.copyWith(invoicePrefix: v),
                  hint: 'PA-',
                ),
                AppDropdown<InvoiceName>(
                  label: 'Show on invoice & Rx',
                  icon: LucideIcons.fileText,
                  value: e.showOnInvoice,
                  options: const [
                    DropOption(InvoiceName.trade, 'Trade / brand name'),
                    DropOption(InvoiceName.legal, 'Legal name'),
                  ],
                  onChanged: (v) => update(e.copyWith(showOnInvoice: v)),
                ),
              ],
            ),
            FormCard(
              title: 'Bank account',
              icon: LucideIcons.landmark,
              children: [
                field(
                  'Account holder',
                  'holder',
                  e.holder,
                  (v) => e.copyWith(holder: v),
                  required: true,
                  hint: 'VetCare',
                ),
                field(
                  'Bank name',
                  'bankName',
                  e.bankName,
                  (v) => e.copyWith(bankName: v),
                  required: true,
                  hint: 'HDFC Bank',
                ),
                field(
                  'Account number',
                  'accountNumber',
                  e.accountNumber,
                  (v) => e.copyWith(accountNumber: v),
                  required: true,
                  hint: '50100123456789',
                  keyboard: TextInputType.number,
                ),
                field(
                  'IFSC',
                  'ifsc',
                  e.ifsc,
                  (v) => e.copyWith(ifsc: v.toUpperCase()),
                  required: true,
                  hint: 'HDFC0001234',
                ),
              ],
            ),
            _SourcesCard(
              sources: e.sources,
              nextId: () => ref.read(settingsStore.notifier).newId(),
              onChanged: (list) => update(e.copyWith(sources: list)),
            ),
          ],
        ),
      ),
    );
  }
}

/// Payment sources (`PaymentSourcesEditor`): where money for this entity
/// lands. After saving only the nickname and visibility can change.
class _SourcesCard extends StatelessWidget {
  const _SourcesCard({
    required this.sources,
    required this.nextId,
    required this.onChanged,
  });

  final List<PaymentSource> sources;
  final int Function() nextId;
  final ValueChanged<List<PaymentSource>> onChanged;

  @override
  Widget build(BuildContext context) {
    void patch(PaymentSource s) =>
        onChanged([for (final x in sources) x.id == s.id ? s : x]);

    return FormCard(
      title: 'Payment sources',
      icon: LucideIcons.wallet,
      trailing: GestureDetector(
        onTap: () => onChanged([
          ...sources,
          PaymentSource(id: nextId(), type: SourceType.upi),
        ]),
        child: Row(
          children: [
            const Icon(LucideIcons.plus, size: 14, color: Tone.accent),
            const SizedBox(width: 4),
            Text(
              'Add source',
              style: AppText.xs.copyWith(
                color: Tone.accent,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: Tone.wash,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(LucideIcons.lockKeyhole, size: 14, color: Tone.muted),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'After saving, only the nickname and active status can '
                  'change. Financial details cannot be deleted or edited.',
                  style: AppText.xs.copyWith(color: Tone.body, height: 1.4),
                ),
              ),
            ],
          ),
        ),
        if (sources.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              'No payment sources yet. Add UPI, card, cash and more so '
              'checkout knows where money lands.',
              style: AppText.xs.copyWith(color: Tone.muted),
            ),
          ),
        for (final src in sources) ...[
          const SizedBox(height: 12),
          _SourceTile(
            source: src,
            onChanged: patch,
            onRemove: () => onChanged([
              for (final x in sources)
                if (x.id != src.id) x,
            ]),
          ),
        ],
      ],
    );
  }
}

class _SourceTile extends StatelessWidget {
  const _SourceTile({
    required this.source,
    required this.onChanged,
    required this.onRemove,
  });

  final PaymentSource source;
  final ValueChanged<PaymentSource> onChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final s = source;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Tone.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppDropdown<SourceType>(
            // Re-created when the type changes so details reset cleanly.
            key: ValueKey('type-${s.id}'),
            label: 'Payment mode',
            hideLabel: true,
            icon: LucideIcons.wallet,
            enabled: !s.saved,
            value: s.type,
            options: [
              for (final t in SourceType.values) DropOption(t, t.label),
            ],
            onChanged: (t) => onChanged(s.copyWith(type: t, details: {})),
          ),
          const SizedBox(height: 10),
          AppInput(
            label: 'Label',
            hideLabel: true,
            hint: 'Label (optional) e.g. HDFC QR – Front desk',
            initialValue: s.nickname,
            onChanged: (v) => onChanged(s.copyWith(nickname: v.trim())),
          ),
          for (final (key, hint) in s.type.fields) ...[
            const SizedBox(height: 10),
            AppInput(
              key: ValueKey('${s.id}-${s.type.name}-$key'),
              label: hint,
              hideLabel: true,
              hint: '$hint (optional)',
              initialValue: s.details[key] ?? '',
              enabled: !s.saved,
              onChanged: (v) =>
                  onChanged(s.copyWith(details: {...s.details, key: v.trim()})),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              if (s.saved) ...[
                Icon(
                  s.active ? LucideIcons.eye : LucideIcons.eyeOff,
                  size: 14,
                  color: s.active ? Tone.positive : Tone.muted,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    s.active ? 'Shown in checkout' : 'Hidden from checkout',
                    style: AppText.xs.copyWith(
                      color: s.active ? Tone.positive : Tone.muted,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                Switch(
                  value: s.active,
                  activeTrackColor: Tone.positive,
                  onChanged: (v) => onChanged(s.copyWith(active: v)),
                ),
              ] else ...[
                Expanded(
                  child: Text(
                    'New · saved with the entity',
                    style: AppText.xs.copyWith(color: Tone.muted),
                  ),
                ),
                TextButton.icon(
                  onPressed: onRemove,
                  icon: const Icon(
                    LucideIcons.trash2,
                    size: 14,
                    color: AppColors.red500,
                  ),
                  label: Text(
                    'Remove',
                    style: AppText.xs.copyWith(
                      color: AppColors.red500,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
