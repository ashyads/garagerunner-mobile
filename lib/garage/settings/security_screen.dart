import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_input.dart';
import '../../core/widgets/page_header.dart';
import '../../core/widgets/pinned_bar.dart';
import '../../features/clients/clients_widgets.dart';

/// Security (the dashboard's `/settings/security`): protection status,
/// password, two-step login, signed-in devices and recent sign-ins. The
/// device and sign-in lists are the web page's sample rows until they
/// come from the API; switches save as soon as they are flipped.
class SecurityScreen extends StatefulWidget {
  const SecurityScreen({super.key});

  @override
  State<SecurityScreen> createState() => _SecurityState();
}

typedef _Device = ({
  int id,
  String name,
  IconData icon,
  String place,
  String when,
  bool current,
});

const _devices = <_Device>[
  (
    id: 1,
    name: 'Chrome on Windows',
    icon: LucideIcons.monitor,
    place: 'Gurgaon, Haryana',
    when: 'Active now',
    current: true,
  ),
  (
    id: 2,
    name: 'GarageRunner on Android',
    icon: LucideIcons.smartphone,
    place: 'Gurgaon, Haryana',
    when: '1 day ago',
    current: false,
  ),
  (
    id: 3,
    name: 'Safari on iPad',
    icon: LucideIcons.tablet,
    place: 'Delhi',
    when: '3 days ago',
    current: false,
  ),
];

const _signIns = [
  (
    when: 'Today, 9:12 AM',
    device: 'Chrome on Windows',
    place: 'Gurgaon',
    ok: true,
  ),
  (
    when: 'Yesterday, 6:40 PM',
    device: 'GarageRunner on Android',
    place: 'Gurgaon',
    ok: true,
  ),
  (
    when: '3 Dec, 11:05 PM',
    device: 'Firefox on Linux',
    place: 'Noida',
    ok: false,
  ),
  (when: '2 Dec, 10:21 AM', device: 'Safari on iPad', place: 'Delhi', ok: true),
];

class _SecurityState extends State<SecurityScreen> {
  String _pwChanged = '5 days ago';
  bool _twoStep = false;
  bool _newDeviceOtp = true;
  List<_Device> _list = [..._devices];

  @override
  Widget build(BuildContext context) {
    final score = (_twoStep ? 1 : 0) + (_newDeviceOtp ? 1 : 0) + 1;
    final safe = score == 3;
    final others = _list.where((d) => !d.current).length;
    const gap = SizedBox(height: 14);
    final green = (
      const Color(0xFFECFDF5),
      const Color(0xFFA7F3D0),
      const Color(0xFF047857),
    );
    final amber = (
      const Color(0xFFFFFBEB),
      const Color(0xFFFDE68A),
      const Color(0xFFB45309),
    );
    final tone = safe ? green : amber;

    return Scaffold(
      backgroundColor: Tone.canvas,
      body: Column(
        children: [
          const PageHeader(
            showBack: true,
            title: 'Security',
            subtitle: "Keep your garage's account safe",
          ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                16,
                16,
                16,
                32 + MediaQuery.paddingOf(context).bottom,
              ),
              children: [
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: tone.$1,
                    border: Border.all(color: tone.$2),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: tone.$2.withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          LucideIcons.shieldCheck,
                          size: 20,
                          color: tone.$3,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              safe
                                  ? 'Your account is well protected'
                                  : 'Turn on two-step login',
                              style: AppText.sm.copyWith(
                                color: Tone.ink,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              safe
                                  ? 'Password, two-step login and new-device '
                                        'checks are all on.'
                                  : 'A code from your phone stops anyone who '
                                        'learns your password.',
                              style: AppText.xs.copyWith(color: Tone.body),
                            ),
                          ],
                        ),
                      ),
                      if (!_twoStep) ...[
                        const SizedBox(width: 8),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: const Color(0xFFD97706),
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: () {
                            setState(() => _twoStep = true);
                            toast(context, 'Two-step login is on');
                          },
                          child: const Text('Turn On'),
                        ),
                      ],
                    ],
                  ),
                ),
                gap,
                SectionCard(
                  title: 'Password',
                  icon: LucideIcons.keyRound,
                  action: Text(
                    'Last changed $_pwChanged',
                    style: AppText.xs.copyWith(color: Tone.muted),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        "Use at least 8 characters with a number and a "
                        "symbol. Don't reuse a password from another site.",
                        style: AppText.sm.copyWith(color: Tone.body),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final done = await Navigator.of(context).push<bool>(
                            MaterialPageRoute(
                              builder: (_) => const ChangePasswordScreen(),
                            ),
                          );
                          if (done == true && context.mounted) {
                            setState(() => _pwChanged = 'just now');
                            toast(
                              context,
                              'Password changed · Other devices will need to '
                              'sign in again',
                            );
                          }
                        },
                        icon: const Icon(LucideIcons.keyRound, size: 16),
                        label: const Text('Change Password'),
                      ),
                    ],
                  ),
                ),
                gap,
                SectionCard(
                  title: 'Two-Step Login',
                  icon: LucideIcons.smartphone,
                  child: Column(
                    children: [
                      _switchRow(
                        'Authenticator App',
                        'Google Authenticator, Microsoft Authenticator or '
                            'similar',
                        _twoStep,
                        (v) {
                          setState(() => _twoStep = v);
                          toast(
                            context,
                            v
                                ? 'Two-step login is on'
                                : 'Two-step login is off',
                          );
                        },
                      ),
                      const Divider(height: 1, color: Tone.hairline),
                      _switchRow(
                        'OTP On New Devices',
                        "Text a code to the owner's mobile when someone signs "
                            'in on a new device',
                        _newDeviceOtp,
                        (v) {
                          setState(() => _newDeviceOtp = v);
                          toast(
                            context,
                            v
                                ? 'New-device OTP is on'
                                : 'New-device OTP is off',
                          );
                        },
                      ),
                    ],
                  ),
                ),
                gap,
                SectionCard(
                  title: 'Signed-In Devices · ${_list.length}',
                  icon: LucideIcons.monitor,
                  action: others > 0
                      ? TextButton(
                          style: TextButton.styleFrom(
                            foregroundColor: Tone.negative,
                          ),
                          onPressed: () {
                            setState(
                              () => _list = [
                                for (final d in _list)
                                  if (d.current) d,
                              ],
                            );
                            toast(
                              context,
                              'Signed out of $others other '
                              '${others == 1 ? 'device' : 'devices'}',
                            );
                          },
                          child: const Text('Sign Out Others'),
                        )
                      : null,
                  child: Column(
                    children: [
                      for (final (i, d) in _list.indexed) ...[
                        if (i > 0)
                          const Divider(height: 1, color: Tone.hairline),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Row(
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: Tone.wash,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Icon(d.icon, size: 20, color: Tone.body),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      d.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppText.sm.copyWith(
                                        color: Tone.ink,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                    Text(
                                      '${d.place} · ${d.when}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppText.xs.copyWith(
                                        color: Tone.muted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              if (d.current)
                                const Pill(
                                  'This Device',
                                  fg: Color(0xFF047857),
                                  bg: Color(0xFFECFDF5),
                                )
                              else
                                OutlinedButton.icon(
                                  style: OutlinedButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                  ),
                                  onPressed: () {
                                    setState(
                                      () => _list = [
                                        for (final x in _list)
                                          if (x.id != d.id) x,
                                      ],
                                    );
                                    toast(context, 'Signed out of ${d.name}');
                                  },
                                  icon: const Icon(
                                    LucideIcons.logOut,
                                    size: 14,
                                  ),
                                  label: const Text('Sign Out'),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                gap,
                SectionCard(
                  title: 'Recent Sign-Ins',
                  icon: LucideIcons.shieldCheck,
                  action: Text(
                    'Last 7 days',
                    style: AppText.xs.copyWith(color: Tone.muted),
                  ),
                  child: Column(
                    children: [
                      for (final (i, s) in _signIns.indexed) ...[
                        if (i > 0)
                          const Divider(height: 1, color: Tone.hairline),
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Row(
                            children: [
                              Container(
                                width: 28,
                                height: 28,
                                decoration: BoxDecoration(
                                  color: s.ok
                                      ? const Color(0xFFECFDF5)
                                      : Tone.negativeWash,
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  s.ok ? LucideIcons.check : LucideIcons.x,
                                  size: 16,
                                  color: s.ok
                                      ? const Color(0xFF059669)
                                      : Tone.negative,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text.rich(
                                      TextSpan(
                                        children: [
                                          TextSpan(
                                            text: s.ok
                                                ? 'Signed in'
                                                : 'Wrong password',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                          TextSpan(text: ' · ${s.device}'),
                                        ],
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppText.sm.copyWith(
                                        color: Tone.ink,
                                      ),
                                    ),
                                    Text(
                                      '${s.when} · ${s.place}',
                                      style: AppText.xs.copyWith(
                                        color: Tone.muted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _switchRow(
    String title,
    String hint,
    bool value,
    ValueChanged<bool> onChanged,
  ) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: AppText.sm.copyWith(
                  color: Tone.ink,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 2),
              Text(hint, style: AppText.xs.copyWith(color: Tone.muted)),
            ],
          ),
        ),
        const SizedBox(width: 10),
        Switch.adaptive(value: value, onChanged: onChanged),
      ],
    ),
  );
}

const _rules = <(String, bool Function(String))>[
  ('At least 8 characters', _long),
  ('A number', _digit),
  ('A capital letter', _capital),
  ('A symbol', _symbol),
];
bool _long(String p) => p.length >= 8;
bool _digit(String p) => RegExp(r'\d').hasMatch(p);
bool _capital(String p) => RegExp('[A-Z]').hasMatch(p);
bool _symbol(String p) => RegExp('[^A-Za-z0-9]').hasMatch(p);

/// Change Password (the web's `PasswordDrawer`): current, new with the
/// four rules and a strength bar, and confirm. Pops `true` once changed.
class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordState();
}

class _ChangePasswordState extends State<ChangePasswordScreen> {
  String _cur = '';
  String _next = '';
  String _again = '';
  bool _show = false;
  bool _saving = false;

  @override
  Widget build(BuildContext context) {
    final passed = _rules.where((r) => r.$2(_next)).length;
    final mismatch = _again.isNotEmpty && _again != _next;
    final same = _next.isNotEmpty && _next == _cur;
    final ready =
        _cur.isNotEmpty && passed == _rules.length && _again == _next && !same;
    final missing = _cur.isEmpty
        ? 'Enter your current password'
        : passed < _rules.length
        ? 'Meet all the password rules'
        : _again != _next
        ? "Passwords don't match"
        : same
        ? 'Pick a new password'
        : null;
    final bar = const [
      Color(0xFFEF4444),
      Color(0xFFEF4444),
      Color(0xFFF59E0B),
      Color(0xFFF59E0B),
      Color(0xFF10B981),
    ][passed];
    final eye = IconButton(
      tooltip: _show ? 'Hide passwords' : 'Show passwords',
      onPressed: () => setState(() => _show = !_show),
      icon: Icon(
        _show ? LucideIcons.eyeOff : LucideIcons.eye,
        size: 16,
        color: Tone.faint,
      ),
    );

    return PinnedBarLayout(
      background: Tone.canvas,
      body: Column(
        children: [
          const PageHeader(
            showBack: true,
            title: 'Change Password',
            subtitle: "You'll stay signed in on this device",
          ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                16,
                16,
                16,
                pinnedBarInset(context, 96),
              ),
              children: [
                FormCard(
                  title: 'Password',
                  icon: LucideIcons.keyRound,
                  children: [
                    AppInput(
                      label: 'Current Password',
                      required: true,
                      hint: 'Enter current password',
                      obscure: !_show,
                      suffix: eye,
                      onChanged: (v) => setState(() => _cur = v),
                    ),
                    const SizedBox(height: 14),
                    AppInput(
                      label: 'New Password',
                      required: true,
                      hint: 'Enter new password',
                      obscure: !_show,
                      suffix: eye,
                      error: same
                          ? 'Must be different from the current password'
                          : null,
                      onChanged: (v) => setState(() => _next = v),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        for (var i = 0; i < _rules.length; i++) ...[
                          if (i > 0) const SizedBox(width: 4),
                          Expanded(
                            child: Container(
                              height: 4,
                              decoration: BoxDecoration(
                                color: i < passed ? bar : Tone.hairline,
                                borderRadius: BorderRadius.circular(99),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 14,
                      runSpacing: 6,
                      children: [
                        for (final (label, test) in _rules)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                LucideIcons.check,
                                size: 14,
                                color: test(_next)
                                    ? const Color(0xFF047857)
                                    : Tone.faint,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                label,
                                style: AppText.xs.copyWith(
                                  color: test(_next)
                                      ? const Color(0xFF047857)
                                      : Tone.muted,
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    AppInput(
                      label: 'Confirm New Password',
                      required: true,
                      hint: 'Type it again',
                      obscure: !_show,
                      error: mismatch ? "Doesn't match the new password" : null,
                      onChanged: (v) => setState(() => _again = v),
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
              ready ? 'Ready to save' : missing ?? '',
              style: AppText.xs.copyWith(
                color: ready ? Tone.positive : Tone.muted,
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
                    label: _saving ? 'Changing…' : 'Change Password',
                    expand: true,
                    onPressed: !ready || _saving
                        ? null
                        : () {
                            setState(() => _saving = true);
                            Future<void>.delayed(
                              const Duration(milliseconds: 500),
                              () {
                                if (context.mounted) {
                                  Navigator.of(context).pop(true);
                                }
                              },
                            );
                          },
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
