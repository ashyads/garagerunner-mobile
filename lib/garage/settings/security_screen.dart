import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_typography.dart';
import '../../core/widgets/page_header.dart';
import '../../features/clients/clients_widgets.dart';
import '../data/garage_api.dart';
import 'settings_api.dart';

/// Security (the dashboard's `/settings/security`): how you sign in (a
/// code by SMS or email, no passwords), new-device alerts, signed-in
/// devices and recent sign-ins: the server's in a real session, the web
/// page's sample rows otherwise. Switches save as soon as they are flipped.
class SecurityScreen extends ConsumerStatefulWidget {
  const SecurityScreen({super.key});

  @override
  ConsumerState<SecurityScreen> createState() => _SecurityState();
}

typedef _Device = ({
  String id,
  String name,
  IconData icon,
  String place,
  String when,
  bool current,
});

const _devices = <_Device>[
  (
    id: '1',
    name: 'Chrome on Windows',
    icon: LucideIcons.monitor,
    place: 'Gurgaon, Haryana',
    when: 'Active now',
    current: true,
  ),
  (
    id: '2',
    name: 'GarageRunner on Android',
    icon: LucideIcons.smartphone,
    place: 'Gurgaon, Haryana',
    when: '1 day ago',
    current: false,
  ),
  (
    id: '3',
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

IconData _deviceIcon(String name) {
  final n = name.toLowerCase();
  if (n.contains('ipad') || n.contains('tablet')) return LucideIcons.tablet;
  if (n.contains('android') || n.contains('iphone') || n.contains('ios')) {
    return LucideIcons.smartphone;
  }
  return LucideIcons.monitor;
}

class _SecurityState extends ConsumerState<SecurityScreen> {
  bool _newDeviceAlert = true;
  List<_Device> _list = [..._devices];
  var _signInRows = _signIns;

  /// The server's calls in a real session; null in a sample one.
  Future<void> _run(Future<void> Function(SettingsServer s) call) async {
    final s = ref.read(settingsServer);
    if (s == null) return;
    final failed = await serverError(() => call(s));
    if (failed != null && mounted) toast(context, failed);
  }

  @override
  Widget build(BuildContext context) {
    if (ref.watch(garageApiProvider) != null) {
      final data = ref.watch(securityProvider).value;
      _newDeviceAlert = data?.alerts ?? _newDeviceAlert;
      _list = [
        for (final d in data?.sessions ?? const [])
          (
            id: d.id,
            name: d.device,
            icon: _deviceIcon(d.device),
            place: d.place,
            when: d.when,
            current: d.current,
          ),
      ];
      _signInRows = data?.signIns ?? const [];
    }
    final others = _list.where((d) => !d.current).length;
    const gap = SizedBox(height: 14);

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
                SectionCard(
                  title: 'How You Sign In',
                  icon: LucideIcons.shieldCheck,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Every sign-in asks for a 4-digit code sent to your '
                        "mobile or email. There's no password to forget, "
                        'share or leak.',
                        style: AppText.sm.copyWith(color: Tone.body),
                      ),
                      const SizedBox(height: 12),
                      for (final (icon, text) in const [
                        (
                          LucideIcons.smartphone,
                          'By SMS to your mobile number',
                        ),
                        (LucideIcons.mail, 'By email'),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            children: [
                              Icon(icon, size: 16, color: Tone.muted),
                              const SizedBox(width: 10),
                              Flexible(
                                child: Text(
                                  text,
                                  style: AppText.sm.copyWith(color: Tone.body),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                gap,
                SectionCard(
                  title: 'New Device Alerts',
                  icon: LucideIcons.smartphone,
                  child: _switchRow(
                    'Tell The Owner',
                    "Text the owner's mobile when someone signs in on a new "
                        'device',
                    _newDeviceAlert,
                    (v) {
                      setState(() => _newDeviceAlert = v);
                      _run((s) => s.setAlerts(v));
                      toast(
                        context,
                        v
                            ? 'New-device alerts are on'
                            : 'New-device alerts are off',
                      );
                    },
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
                            _run((s) => s.endOthers());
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
                                      [
                                        d.place,
                                        d.when,
                                      ].where((x) => x.isNotEmpty).join(' · '),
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
                                    _run((s) => s.endSession(d.id));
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
                      for (final (i, s) in _signInRows.indexed) ...[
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
                                                : 'Wrong code',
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
                                      [
                                        s.when,
                                        s.place,
                                      ].where((x) => x.isNotEmpty).join(' · '),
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
