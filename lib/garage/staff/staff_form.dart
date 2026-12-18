import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_dropdown.dart';
import '../../core/widgets/app_input.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/pinned_bar.dart';
import '../../features/clients/clients_widgets.dart';
import '../../features/settings/settings_widgets.dart' show Segmented;
import '../services/services_data.dart' show serviceOptionsProvider;
import '../../core/api/api_client.dart';
import 'staff_api.dart';
import 'staff_data.dart';
import 'staff_profile_screen.dart' show openStaffProfile;

/// Add Staff, or Edit Staff for [staff] (the dashboard's `StaffEditor`):
/// Basic Details, Role, Shift, Skills for mechanics, and App Access for
/// someone new.
Future<void> openStaffForm(BuildContext context, {Staff? staff}) =>
    Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => StaffFormScreen(staff: staff)),
    );

final _emailRe = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$');

String _title(String v) => v.replaceAllMapped(
  RegExp(r'(^|\s)(\S)'),
  (m) => '${m[1]}${m[2]!.toUpperCase()}',
);

class StaffFormScreen extends ConsumerStatefulWidget {
  const StaffFormScreen({super.key, this.staff});

  final Staff? staff;

  @override
  ConsumerState<StaffFormScreen> createState() => _StaffFormState();
}

class _StaffFormState extends ConsumerState<StaffFormScreen> {
  bool _saving = false;
  String _name = '';
  String _phone = '';
  String _email = '';
  String _gender = 'Male';
  String _role = 'Mechanic';
  String _shift = staffShifts.first;
  String _weeklyOff = 'Sunday';
  String _experience = '';
  List<String> _skills = [];
  bool _invite = true;
  bool _tried = false;

  @override
  void initState() {
    super.initState();
    final s = widget.staff;
    if (s == null) return;
    _name = s.name;
    _phone = s.digits;
    _email = s.email;
    _gender = s.gender.isEmpty ? 'Male' : s.gender;
    _role = s.role;
    _shift = s.shift;
    _weeklyOff = s.weeklyOff;
    _experience = '${s.experience}';
    _skills = s.skills;
    _invite = false;
  }

  @override
  Widget build(BuildContext context) {
    final staff = ref.watch(staffStore);
    final old = widget.staff;
    final phone = _phone.replaceAll(RegExp(r'\D'), '');
    final taken =
        phone.length == 10 &&
        staff.any((s) => s.id != old?.id && s.digits == phone);
    final errors = {
      if (_name.trim().isEmpty) 'name': 'Enter the name',
      if (phone.length != 10)
        'phone': 'Enter a 10-digit mobile number'
      else if (taken)
        'phone': 'Already used by another staff member',
      if (_email.trim().isNotEmpty && !_emailRe.hasMatch(_email.trim()))
        'email': 'Enter a valid email',
    };
    String? show(String k) =>
        _tried || (k == 'phone' && taken) ? errors[k] : null;
    final missing = [
      if (_name.trim().isEmpty) 'name',
      if (phone.length != 10) 'mobile number',
    ];
    final lastOwner =
        old?.role == 'Owner' &&
        staff.where((s) => s.role == 'Owner').length == 1;
    final mechanic = _role == 'Mechanic';
    final skillOptions = [
      for (final c in ref.watch(serviceOptionsProvider).categories)
        if (c != 'Other') c,
    ];
    const gap = SizedBox(height: 14);

    return PinnedBarLayout(
      background: Tone.canvas,
      body: Column(
        children: [
          PageHeader(
            showBack: true,
            title: old != null ? 'Edit Staff' : 'Add Staff',
            subtitle:
                old?.name ?? 'Add a mechanic, advisor or manager to your team',
          ),
          Expanded(
            child: ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: EdgeInsets.fromLTRB(
                16,
                16,
                16,
                pinnedBarInset(context, 96),
              ),
              children: [
                FormCard(
                  title: 'Basic Details',
                  icon: LucideIcons.user,
                  children: [
                    AppInput(
                      label: 'Full Name',
                      required: true,
                      hint: 'e.g. Ravi Shankar',
                      initialValue: _name,
                      error: show('name'),
                      onChanged: (v) => setState(() => _name = _title(v)),
                    ),
                    gap,
                    AppInput(
                      label: 'Mobile Number',
                      required: true,
                      hint: '_ _ _ _ _  _ _ _ _ _',
                      prefixText: '+91 ',
                      keyboardType: TextInputType.phone,
                      maxLength: 10,
                      initialValue: _phone,
                      error: show('phone'),
                      onChanged: (v) => setState(() => _phone = v),
                    ),
                    gap,
                    AppInput(
                      label: 'Email',
                      hint: 'name@garage.in',
                      keyboardType: TextInputType.emailAddress,
                      initialValue: _email,
                      error: show('email'),
                      onChanged: (v) => setState(() => _email = v),
                    ),
                    gap,
                    const AppFieldLabel('Gender'),
                    Segmented(
                      options: const ['Male', 'Female'],
                      index: _gender == 'Female' ? 1 : 0,
                      onChanged: (i) =>
                          setState(() => _gender = i == 1 ? 'Female' : 'Male'),
                    ),
                    gap,
                    AppInput(
                      label: 'Experience (Years)',
                      hint: '0',
                      keyboardType: TextInputType.number,
                      maxLength: 2,
                      initialValue: _experience,
                      onChanged: (v) => _experience = v,
                    ),
                  ],
                ),
                FormCard(
                  title: 'Role',
                  icon: LucideIcons.userCog,
                  children: [
                    Text(
                      'Decides what they can see and do in the app',
                      style: AppText.xs.copyWith(color: Tone.muted),
                    ),
                    gap,
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final r in staffRoles)
                          ChoiceChipX(
                            label: r,
                            selected: _role == r,
                            onTap: () {
                              if (!lastOwner) setState(() => _role = r);
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: roleInfo(_role).dot,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            lastOwner
                                ? "The only owner can't change role. Add "
                                      'another owner first.'
                                : roleInfo(_role).description,
                            style: AppText.xs.copyWith(color: Tone.body),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                FormCard(
                  title: 'Shift',
                  icon: LucideIcons.clock,
                  children: [
                    AppDropdown<String>(
                      label: 'Shift Timing',
                      icon: LucideIcons.clock,
                      hint: 'Select Shift',
                      value: staffShifts.contains(_shift) ? _shift : null,
                      options: [for (final s in staffShifts) DropOption(s, s)],
                      onChanged: (v) => setState(() => _shift = v),
                    ),
                    gap,
                    AppDropdown<String>(
                      label: 'Weekly Off',
                      icon: LucideIcons.calendarOff,
                      hint: 'Select Day',
                      value: _weeklyOff,
                      options: [for (final d in staffDays) DropOption(d, d)],
                      onChanged: (v) => setState(() => _weeklyOff = v),
                    ),
                  ],
                ),
                if (mechanic)
                  FormCard(
                    title: 'Skills',
                    icon: LucideIcons.wrench,
                    children: [
                      Text(
                        'Helps assign the right jobs',
                        style: AppText.xs.copyWith(color: Tone.muted),
                      ),
                      gap,
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final c in skillOptions)
                            ChoiceChipX(
                              label: c,
                              selected: _skills.contains(c),
                              onTap: () => setState(
                                () => _skills = _skills.contains(c)
                                    ? [
                                        for (final x in _skills)
                                          if (x != c) x,
                                      ]
                                    : [..._skills, c],
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                if (old == null)
                  FormCard(
                    title: 'App Access',
                    icon: LucideIcons.smartphone,
                    children: [
                      const AppFieldLabel('Send App Invite By SMS'),
                      Segmented(
                        options: const ['Yes', 'Not Now'],
                        index: _invite ? 0 : 1,
                        onChanged: (i) => setState(() => _invite = i == 0),
                      ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
      bar: PinnedActionBar(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              missing.isNotEmpty
                  ? 'Add the ${missing.join(' and ')}'
                  : errors.isNotEmpty
                  ? 'Fix the highlighted fields'
                  : 'Ready to save',
              style: AppText.xs.copyWith(
                color: errors.isEmpty ? Tone.positive : Tone.muted,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: AppButton.negative(
                    label: 'Cancel',
                    expand: true,
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: AppButton.positive(
                    label: _saving
                        ? 'Saving…'
                        : old != null
                        ? 'Save Changes'
                        : 'Add Staff',
                    icon: LucideIcons.check,
                    expand: true,
                    onPressed: _saving ? null : () => _submit(errors, phone),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _submit(Map<String, String> errors, String phone) async {
    setState(() => _tried = true);
    if (errors.isNotEmpty) {
      toast(context, errors.values.first);
      return;
    }
    final old = widget.staff;
    final name = _name.trim();
    final fields = <String, dynamic>{
      'name': name,
      'shortName': name.split(RegExp(r'\s+')).first,
      'phone': staffPhone(phone),
      'email': _email.trim(),
      'gender': _gender,
      'role': _role,
      'shift': _shift,
      'weeklyOff': _weeklyOff,
      'experience': int.tryParse(_experience.trim()) ?? 0,
      'skills': _role == 'Mechanic' ? _skills : <String>[],
      if (old == null) 'invite': _invite,
    };
    final server = ref.read(staffServer);
    final Staff saved;
    if (server != null) {
      setState(() => _saving = true);
      try {
        saved = await server.save(fields..remove('invite'), code: old?.id);
      } on ApiException catch (e) {
        if (mounted) toast(context, e.message);
        return;
      } finally {
        if (mounted) setState(() => _saving = false);
      }
      if (!mounted) return;
    } else {
      saved = ref.read(staffStore.notifier).save(fields, id: old?.id);
    }
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    nav.pop();
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            old != null
                ? '${saved.name} saved'
                : '${saved.name} added · ${saved.role} · ${saved.phone}',
          ),
          action: old == null
              ? SnackBarAction(
                  label: 'View',
                  onPressed: () => openStaffProfile(nav.context, saved.id),
                )
              : null,
        ),
      );
  }
}

/// Invite User (the web's `InviteDrawer`): send by mobile or email, and
/// the role they join as.
Future<void> openInviteSheet(BuildContext context) {
  var byPhone = true;
  var phone = '';
  var email = '';
  var role = 'Mechanic';
  return showFormSheet<void>(
    context,
    title: 'Invite User',
    subtitle: 'They get a link to set up their login',
    icon: LucideIcons.mailPlus,
    tall: false,
    footer: (sheet) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
      child: Row(
        children: [
          Expanded(
            child: AppButton.negative(
              label: 'Cancel',
              expand: true,
              onPressed: () => Navigator.of(sheet).pop(),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: AppButton.positive(
              label: 'Send Invite',
              icon: LucideIcons.send,
              expand: true,
              onPressed: () {
                final d = phone.replaceAll(RegExp(r'\D'), '');
                final ok = byPhone
                    ? d.length == 10
                    : _emailRe.hasMatch(email.trim());
                if (!ok) {
                  toast(
                    sheet,
                    byPhone
                        ? 'Enter a 10-digit mobile number'
                        : 'Enter a valid email',
                  );
                  return;
                }
                toast(
                  sheet,
                  'Invite sent · ${byPhone ? staffPhone(d) : email.trim()} '
                  'can join as $role',
                );
                Navigator.of(sheet).pop();
              },
            ),
          ),
        ],
      ),
    ),
    body: (sheet) => StatefulBuilder(
      builder: (_, set) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AppFieldLabel('Send By'),
          Segmented(
            options: const ['Mobile', 'Email'],
            index: byPhone ? 0 : 1,
            onChanged: (i) => set(() => byPhone = i == 0),
          ),
          const SizedBox(height: 14),
          if (byPhone)
            AppInput(
              key: const ValueKey('phone'),
              label: 'Mobile Number',
              required: true,
              hint: '_ _ _ _ _  _ _ _ _ _',
              prefixText: '+91 ',
              keyboardType: TextInputType.phone,
              maxLength: 10,
              initialValue: phone,
              onChanged: (v) => phone = v,
            )
          else
            AppInput(
              key: const ValueKey('email'),
              label: 'Email',
              required: true,
              hint: 'name@garage.in',
              keyboardType: TextInputType.emailAddress,
              initialValue: email,
              onChanged: (v) => email = v,
            ),
          const SizedBox(height: 14),
          const AppFieldLabel('Role'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final r in staffRoles)
                ChoiceChipX(
                  label: r,
                  selected: role == r,
                  onTap: () => set(() => role = r),
                ),
            ],
          ),
        ],
      ),
    ),
  );
}
