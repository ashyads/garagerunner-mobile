import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/app_typography.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_input.dart';
import '../../core/widgets/brand_logo.dart';
import 'auth_store.dart';

/// App-style sign in: brand story on the deep blue at the top, and a white
/// sheet anchored to the bottom (thumb reach) for the number and the code.
/// Colours, copy and flow come from the web `/login` page; the layout does
/// not.
class LoginScreen extends ConsumerWidget {
  const LoginScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    // Offer the SIM numbers as soon as the app opens (runs once per launch).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (ref.read(authStore.notifier).takeLaunchOffer()) {
        openSimPicker(context, ref);
      }
    });

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: AppColors.white,
        systemNavigationBarIconBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: AppColors.brandBlue,
        resizeToAvoidBottomInset: true,
        body: Stack(
          children: [
            const Positioned.fill(child: _BrandBackground()),
            // Fills the screen, and scrolls instead of overflowing when the
            // sheet plus the story are taller (small phones, keyboard up).
            CustomScrollView(
              physics: const ClampingScrollPhysics(),
              slivers: [
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Column(
                    children: [
                      Expanded(
                        child: SafeArea(
                          bottom: false,
                          child: _BrandStory(compact: keyboardOpen),
                        ),
                      ),
                      const _AuthSheet(),
                    ],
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

/// The web login background (`bg_new.webp`) is a flat #0514A7 texture.
/// Here it gets depth: a darker base and two soft primary glows.
class _BrandBackground extends StatelessWidget {
  const _BrandBackground();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.brandBlue, AppColors.darkBlue],
        ),
      ),
      child: Stack(
        children: [
          _glow(top: -120, right: -100, size: 320, opacity: 0.55),
          _glow(top: 220, left: -140, size: 280, opacity: 0.35),
          // Faint workshop tools, the GarageRunner motif.
          const Positioned(
            top: 96,
            right: 28,
            child: _Motif(
              LucideIcons.wrench,
              size: 56,
              angle: 0.35,
              opacity: 0.10,
            ),
          ),
          const Positioned(
            top: 168,
            right: 92,
            child: _Motif(
              LucideIcons.carFront,
              size: 34,
              angle: 0.15,
              opacity: 0.07,
            ),
          ),
        ],
      ),
    );
  }

  Widget _glow({
    double? top,
    double? left,
    double? right,
    required double size,
    required double opacity,
  }) {
    return Positioned(
      top: top,
      left: left,
      right: right,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [
              AppColors.primary.withValues(alpha: opacity),
              AppColors.primary.withValues(alpha: 0),
            ],
          ),
        ),
      ),
    );
  }
}

class _Motif extends StatelessWidget {
  const _Motif(
    this.icon, {
    required this.size,
    required this.angle,
    required this.opacity,
  });

  final IconData icon;
  final double size;
  final double angle;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: angle,
      child: Icon(
        icon,
        size: size,
        color: AppColors.white.withValues(alpha: opacity),
      ),
    );
  }
}

/// Logo, headline and the three web feature highlights.
class _BrandStory extends StatelessWidget {
  const _BrandStory({required this.compact});

  /// True while the keyboard is up: keep only the logo and headline.
  final bool compact;

  static const _features = [
    (LucideIcons.clipboardList, 'Job Cards'),
    (LucideIcons.indianRupee, 'GST Billing'),
    (LucideIcons.messageCircle, 'WhatsApp Updates'),
  ];

  @override
  Widget build(BuildContext context) {
    final white70 = AppColors.white.withValues(alpha: 0.72);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const BrandLogo(size: 40),
          // Story sits centred in the space between the logo and the
          // sheet, so there is no big empty band under the logo.
          Expanded(
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!compact) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.white.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(
                          color: AppColors.white.withValues(alpha: 0.18),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            LucideIcons.sparkles,
                            size: 14,
                            color: AppColors.white,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Built for Indian workshops',
                            style: AppText.xs.copyWith(
                              color: AppColors.white,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  AnimatedDefaultTextStyle(
                    duration: const Duration(milliseconds: 200),
                    style: TextStyle(
                      fontSize: compact ? 24 : 32,
                      height: compact ? 30 / 24 : 38 / 32,
                      fontWeight: FontWeight.w700,
                      color: AppColors.white,
                      letterSpacing: -0.5,
                    ),
                    child: const Text(
                      'Run your whole workshop from one screen.',
                    ),
                  ),
                  if (!compact) ...[
                    const SizedBox(height: 12),
                    Text(
                      'Check Cars in, Send Estimates on WhatsApp, Bill with GST and see every rupee that comes in.',
                      style: AppText.base.copyWith(color: white70),
                    ),
                    const SizedBox(height: 24),
                    // One row: the three chips share the width and their text
                    // scales down a touch on narrow phones instead of wrapping.
                    Row(
                      children: [
                        for (var i = 0; i < _features.length; i++) ...[
                          if (i > 0) const SizedBox(width: 6),
                          Expanded(
                            // Width follows the label length (+ icon), so all
                            // three scale by the same amount and text sizes match.
                            flex: _features[i].$2.length + 5,
                            child: Container(
                              height: 36,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.darkBlue.withValues(
                                  alpha: 0.55,
                                ),
                                borderRadius: BorderRadius.circular(
                                  AppRadius.lg,
                                ),
                                border: Border.all(color: AppColors.primary),
                              ),
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      _features[i].$1,
                                      size: 14,
                                      color: AppColors.white,
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      _features[i].$2,
                                      maxLines: 1,
                                      style: AppText.xs.copyWith(
                                        color: AppColors.white,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// White bottom sheet that switches between the number and the code.
class _AuthSheet extends ConsumerWidget {
  const _AuthSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final step = ref.watch(authStore.select((s) => s.step));
    final bottom = MediaQuery.paddingOf(context).bottom;

    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 24,
            offset: Offset(0, -4),
          ),
        ],
      ),
      padding: EdgeInsets.fromLTRB(20, 10, 20, 12 + bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.gray200,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (step != AuthStep.otp) ...[
            const _ModeTabs(),
            const SizedBox(height: 16),
          ],
          AnimatedSize(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topCenter,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              transitionBuilder: (child, anim) => FadeTransition(
                opacity: anim,
                child: SlideTransition(
                  position: Tween(
                    begin: const Offset(0.08, 0),
                    end: Offset.zero,
                  ).animate(anim),
                  child: child,
                ),
              ),
              child: switch (step) {
                AuthStep.phone => const _PhoneStep(key: ValueKey('phone')),
                AuthStep.otp => const _OtpStep(key: ValueKey('otp')),
                AuthStep.email => const _EmailStep(key: ValueKey('email')),
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Mobile Number | Email, as on the dashboard's sign-in page.
class _ModeTabs extends ConsumerWidget {
  const _ModeTabs();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final email = ref.watch(authStore.select((s) => s.step == AuthStep.email));
    final store = ref.read(authStore.notifier);
    Widget tab(String label, bool on, bool toEmail) => Expanded(
      child: GestureDetector(
        onTap: () => store.useEmail(toEmail),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            boxShadow: on
                ? const [
                    BoxShadow(
                      color: Color(0x14000000),
                      blurRadius: 4,
                      offset: Offset(0, 1),
                    ),
                  ]
                : null,
          ),
          child: Text(
            label,
            style: AppText.sm.copyWith(
              fontWeight: FontWeight.w600,
              color: on ? AppColors.gray900 : AppColors.gray500,
            ),
          ),
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.gray100,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          tab('Mobile Number', !email, false),
          const SizedBox(width: 4),
          tab('Email', email, true),
        ],
      ),
    );
  }
}

/// Email: a code is sent to it, the same as for a mobile number.
class _EmailStep extends ConsumerWidget {
  const _EmailStep({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(authStore);
    final store = ref.read(authStore.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppInput(
          label: 'Email',
          hint: 'you@yourgarage.com',
          initialValue: s.email,
          keyboardType: TextInputType.emailAddress,
          onChanged: store.setEmail,
        ),
        const SizedBox(height: 6),
        Text(
          "We'll send a $otpLength-digit code to this email.",
          style: AppText.xs.copyWith(color: AppColors.gray500),
        ),
        if (s.error != null) ...[
          const SizedBox(height: 8),
          Text(s.error!, style: AppText.sm.copyWith(color: AppColors.red600)),
        ],
        const SizedBox(height: 12),
        AppButton.positive(
          label: s.busy ? 'Please wait...' : 'Get Verification Code',
          size: AppButtonSize.large,
          expand: true,
          onPressed: s.emailValid && !s.busy ? store.requestCode : null,
        ),
        const SizedBox(height: 12),
        const _Terms(),
      ],
    );
  }
}

class _PhoneStep extends ConsumerWidget {
  const _PhoneStep({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(authStore);
    final store = ref.read(authStore.notifier);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _PhoneField(
          value: s.phone,
          valid: s.phoneValid,
          onChanged: store.setPhone,
          onSubmit: store.requestCode,
          onPickSim: () => openSimPicker(context, ref),
        ),
        if (s.error != null) ...[
          const SizedBox(height: 8),
          Text(s.error!, style: AppText.sm.copyWith(color: AppColors.red600)),
        ],
        const SizedBox(height: 12),
        AppButton.positive(
          label: s.busy ? 'Please wait...' : 'Get Verification Code',
          size: AppButtonSize.large,
          expand: true,
          onPressed: s.phoneValid && !s.busy ? store.requestCode : null,
        ),
        const SizedBox(height: 12),
        const _Terms(),
      ],
    );
  }
}

/// Mobile number box: flag and +91 prefix, large digits, a SIM button
/// while empty and a tick when valid.
class _PhoneField extends StatefulWidget {
  const _PhoneField({
    required this.value,
    required this.valid,
    required this.onChanged,
    required this.onSubmit,
    required this.onPickSim,
  });

  final String value;
  final bool valid;
  final ValueChanged<String> onChanged;
  final VoidCallback onSubmit;
  final VoidCallback onPickSim;

  @override
  State<_PhoneField> createState() => _PhoneFieldState();
}

class _PhoneFieldState extends State<_PhoneField> {
  // Focus and the text controller are view-only; the number lives in AuthStore.
  final _focus = FocusNode();
  late final _controller = TextEditingController(text: widget.value);

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
  }

  @override
  void didUpdateWidget(_PhoneField old) {
    super.didUpdateWidget(old);
    // A number picked from the SIM sheet arrives through the store.
    if (widget.value != _controller.text) {
      _controller.value = TextEditingValue(
        text: widget.value,
        selection: TextSelection.collapsed(offset: widget.value.length),
      );
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final focused = _focus.hasFocus;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      height: 52,
      decoration: BoxDecoration(
        color: focused ? AppColors.white : AppColors.bgLighter,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(
          color: focused ? AppColors.primary : AppColors.input,
          width: focused ? 1.5 : 1,
        ),
      ),
      child: Row(
        children: [
          const SizedBox(width: 16),
          const Text('🇮🇳', style: TextStyle(fontSize: 20)),
          const SizedBox(width: 8),
          Text(
            '+91',
            style: AppText.base.copyWith(
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          Container(
            width: 1,
            height: 24,
            margin: const EdgeInsets.symmetric(horizontal: 12),
            color: AppColors.textLight,
          ),
          Expanded(
            child: TextField(
              controller: _controller,
              focusNode: _focus,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.telephoneNumberNational],
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(10),
              ],
              onChanged: widget.onChanged,
              onSubmitted: (_) => widget.onSubmit(),
              style: AppText.lg.copyWith(
                fontWeight: FontWeight.w600,
                color: AppColors.textDark,
                letterSpacing: 1.5,
              ),
              cursorColor: AppColors.primary,
              decoration: InputDecoration(
                hintText: 'Mobile number',
                hintStyle: AppText.base.copyWith(color: AppColors.textMuted),
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: EdgeInsets.zero,
                isCollapsed: true,
              ),
            ),
          ),
          if (widget.valid)
            const Icon(
              LucideIcons.circleCheck,
              size: 22,
              color: AppColors.green600,
            )
          else if (widget.value.isEmpty)
            IconButton(
              tooltip: 'Use a number on this phone',
              onPressed: widget.onPickSim,
              icon: const Icon(
                LucideIcons.smartphone,
                size: 20,
                color: AppColors.primary,
              ),
            ),
          SizedBox(width: widget.valid ? 16 : 4),
        ],
      ),
    );
  }
}

class _OtpStep extends ConsumerWidget {
  const _OtpStep({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(authStore);
    final store = ref.read(authStore.notifier);
    final mm = (s.resendIn ~/ 60).toString();
    final ss = (s.resendIn % 60).toString().padLeft(2, '0');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            InkWell(
              onTap: store.editNumber,
              borderRadius: BorderRadius.circular(AppRadius.md),
              child: const Padding(
                padding: EdgeInsets.all(4),
                child: Icon(
                  LucideIcons.arrowLeft,
                  size: 22,
                  color: AppColors.textDark,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Verify your number',
                style: AppText.xl.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.textDark,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text.rich(
          TextSpan(
            style: AppText.sm.copyWith(color: AppColors.textSecondary),
            children: [
              const TextSpan(text: 'Code sent to '),
              TextSpan(
                text: s.displayTarget,
                style: AppText.sm.copyWith(
                  fontWeight: FontWeight.w600,
                  color: AppColors.textDark,
                ),
              ),
              const TextSpan(text: '  '),
              WidgetSpan(
                alignment: PlaceholderAlignment.baseline,
                baseline: TextBaseline.alphabetic,
                child: GestureDetector(
                  onTap: store.editNumber,
                  child: Text(
                    'Change',
                    style: AppText.sm.copyWith(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _OtpBoxes(
          value: s.otp,
          hasError: s.error != null,
          onChanged: (v) {
            store.setOtp(v);
            if (v.length == otpLength) store.verify();
          },
        ),
        if (s.error != null) ...[
          const SizedBox(height: 8),
          Text(s.error!, style: AppText.sm.copyWith(color: AppColors.red600)),
        ],
        const SizedBox(height: 12),
        AppButton.positive(
          label: s.busy ? 'Logging in...' : 'Verify OTP',
          size: AppButtonSize.large,
          expand: true,
          onPressed: s.otpComplete && !s.busy ? store.verify : null,
        ),
        const SizedBox(height: 12),
        Center(
          child: s.resendIn > 0
              ? Text(
                  'Resend code in $mm:$ss',
                  style: AppText.sm.copyWith(color: AppColors.gray500),
                )
              : Text.rich(
                  TextSpan(
                    style: AppText.sm.copyWith(color: AppColors.gray500),
                    children: [
                      const TextSpan(text: "Didn't get the code? "),
                      WidgetSpan(
                        alignment: PlaceholderAlignment.baseline,
                        baseline: TextBaseline.alphabetic,
                        child: GestureDetector(
                          onTap: store.resend,
                          child: Text(
                            'Resend Code',
                            style: AppText.sm.copyWith(
                              color: AppColors.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
        ),
        const SizedBox(height: 12),
        const _Terms(),
      ],
    );
  }
}

/// Four code boxes over one hidden text field (keeps paste and SMS
/// autofill working).
class _OtpBoxes extends StatefulWidget {
  const _OtpBoxes({
    required this.value,
    required this.hasError,
    required this.onChanged,
  });

  final String value;
  final bool hasError;
  final ValueChanged<String> onChanged;

  @override
  State<_OtpBoxes> createState() => _OtpBoxesState();
}

class _OtpBoxesState extends State<_OtpBoxes> {
  final _controller = TextEditingController();
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(() => setState(() {}));
    WidgetsBinding.instance.addPostFrameCallback((_) => _focus.requestFocus());
  }

  @override
  void didUpdateWidget(_OtpBoxes old) {
    super.didUpdateWidget(old);
    // The store clears the code after a wrong attempt.
    if (widget.value != _controller.text) {
      _controller.value = TextEditingValue(
        text: widget.value,
        selection: TextSelection.collapsed(offset: widget.value.length),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.value;
    return GestureDetector(
      onTap: _focus.requestFocus,
      child: Stack(
        children: [
          Row(
            children: [
              for (var i = 0; i < otpLength; i++) ...[
                if (i > 0) const SizedBox(width: 12),
                Expanded(child: _box(i, v)),
              ],
            ],
          ),
          Positioned.fill(
            child: Opacity(
              opacity: 0,
              child: TextField(
                controller: _controller,
                focusNode: _focus,
                keyboardType: TextInputType.number,
                autofillHints: const [AutofillHints.oneTimeCode],
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(otpLength),
                ],
                showCursor: false,
                enableInteractiveSelection: false,
                onChanged: widget.onChanged,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _box(int i, String v) {
    final filled = i < v.length;
    final current =
        _focus.hasFocus &&
        (i == v.length || (v.length == otpLength && i == otpLength - 1));
    final Color border = widget.hasError
        ? AppColors.red600
        : current
        ? AppColors.primary
        : filled
        ? AppColors.textLight
        : AppColors.input;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      height: 52,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: filled || current ? AppColors.white : AppColors.bgLighter,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: border, width: current ? 1.5 : 1),
      ),
      child: Text(
        filled ? v[i] : '',
        style: const TextStyle(
          fontSize: 24,
          height: 1,
          fontWeight: FontWeight.w700,
          color: AppColors.textDark,
        ),
      ),
    );
  }
}

class _Terms extends StatelessWidget {
  const _Terms();

  @override
  Widget build(BuildContext context) {
    final style = AppText.xs.copyWith(color: AppColors.gray500);
    final link = style.copyWith(
      color: AppColors.primary,
      fontWeight: FontWeight.w500,
    );
    // One line on every width: shrinks slightly on narrow phones.
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Text.rich(
        TextSpan(
          style: style,
          children: [
            const TextSpan(text: 'By continuing you agree to our '),
            TextSpan(text: 'Terms & Conditions', style: link),
            const TextSpan(text: ' & '),
            TextSpan(text: 'Privacy Policy', style: link),
          ],
        ),
        maxLines: 1,
        softWrap: false,
      ),
    );
  }
}

/// Asks for phone access (Android's own prompt, under the app's name),
/// then shows the SIM numbers in the app's bottom sheet. When access is
/// denied or the SIMs do not store their numbers, falls back to Google's
/// phone-number sheet, which needs no permission. Picking a number goes
/// straight to the code screen; the code is requested in the background.
Future<void> openSimPicker(BuildContext context, WidgetRef ref) async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
  final store = ref.read(authStore.notifier);
  await store.loadSimNumbers();
  if (!context.mounted) return;
  final numbers = ref.read(authStore).simNumbers;
  if (numbers.isEmpty) {
    if (await store.useGoogleHint()) store.requestCode();
    return;
  }
  final picked = await showModalBottomSheet<String>(
    context: context,
    backgroundColor: AppColors.white,
    builder: (_) => _SimSheet(numbers: numbers),
  );
  if (picked == null) return;
  // A picked number skips the button: straight to the code screen.
  store.setPhone(picked);
  store.requestCode();
}

class _SimSheet extends StatelessWidget {
  const _SimSheet({required this.numbers});

  final List<SimNumber> numbers;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.gray200,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Continue with',
              style: AppText.lg.copyWith(
                fontWeight: FontWeight.w700,
                color: AppColors.textDark,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              'Pick the number on this phone',
              style: AppText.sm.copyWith(color: AppColors.gray500),
            ),
            const SizedBox(height: 12),
            for (final n in numbers)
              _SheetOption(
                icon: LucideIcons.smartphone,
                title: n.display,
                subtitle: [
                  'SIM ${n.slot}',
                  if (n.carrier?.isNotEmpty ?? false) n.carrier!,
                ].join(' · '),
                onTap: () => Navigator.of(context).pop(n.number),
              ),
            const Divider(height: 16),
            _SheetOption(
              icon: LucideIcons.pencil,
              title: 'Use another number',
              onTap: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }
}

class _SheetOption extends StatelessWidget {
  const _SheetOption({
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: AppColors.bgLight,
                borderRadius: BorderRadius.circular(AppRadius.lg),
              ),
              child: Icon(icon, size: 20, color: AppColors.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppText.base.copyWith(
                      fontWeight: FontWeight.w600,
                      color: AppColors.textDark,
                    ),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      style: AppText.xs.copyWith(color: AppColors.gray500),
                    ),
                ],
              ),
            ),
            const Icon(
              LucideIcons.chevronRight,
              size: 18,
              color: AppColors.gray400,
            ),
          ],
        ),
      ),
    );
  }
}
