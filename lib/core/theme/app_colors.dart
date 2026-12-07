import 'package:flutter/painting.dart';

/// Colour tokens copied from the web portal.
///
/// Sources:
/// * `app/globals.css` (`:root` custom properties)
/// * Tailwind v4 palette values the portal uses directly (gray-*, slate-*,
///   green-600, ...), converted from oklch to sRGB hex.
/// * Hard-coded hex values in `AppSidebar.tsx`, `WorkspaceSwitcher.tsx`,
///   `CalendarSimple.tsx` and `BookingListView.tsx`.
abstract final class AppColors {
  // ── Brand ──────────────────────────────────────────────
  /// `--primary`. Active nav, links (and positive buttons before [action]).
  static const primary = Color(0xFF3244F9);

  /// Brand colour for filled action buttons (Generate Invoice, Save, the
  /// calendar Create button...): `lab(44.06 29.03 -86.04)` = #155DFC
  /// (Tailwind blue-600). Those buttons used [primary] (#3244F9) before; to
  /// revert, restore the commented lines marked "REVERT (action colour)" in
  /// `app_button.dart` and `calendar_screen.dart`.
  static const action = Color(0xFF155DFC);

  /// `--background` (dark brand blue; desktop sidebar dividers).
  static const brandBlue = Color(0xFF0514A7);

  /// `--color-bg-dark-blue` / `--selection-bg`.
  static const darkBlue = Color(0xFF030D6E);

  /// `--sidebar` (desktop sidebar background).
  static const sidebar = Color(0xFF020A52);

  // ── Text (globals.css) ─────────────────────────────────
  static const textPrimary = Color(0xFF2F3349);
  static const textSecondary = Color(0xFF404563);
  static const textTertiary = Color(0xFF626A97);
  static const textMuted = Color(0xFF83899F);
  static const textLight = Color(0xFF969BBB);
  static const textDark = Color(0xFF0A0A0B);
  static const textGray = Color(0xFF726C6C);
  static const textInactive = Color(0xFF898384);

  // ── Surfaces (globals.css) ─────────────────────────────
  static const white = Color(0xFFFFFFFF);

  /// `--color-bg-light`: search fields, active nav pill, workspace card.
  static const bgLight = Color(0xFFE5E6EE);

  /// `--color-bg-lighter`: filled inputs, zebra rows.
  static const bgLighter = Color(0xFFFAFAFA);
  static const bgSuccess = Color(0xFFCFFAD1);
  static const bgError = Color(0xFFFFCCD8);
  static const bgSelected = Color(0xFFD6DAFE);
  static const bgAvatar = Color(0xFF433E3F);
  static const bgPet = Color(0xFFBEE1CC);

  // ── Borders ────────────────────────────────────────────
  static const borderLight = Color(0xFFE3E3E3);
  static const borderMedium = Color(0xFFCCCBCB);
  static const borderSuccess = Color(0xFF006F2C);

  /// `--input`.
  static const input = Color(0xFFCACDDD);

  /// Cards (`border-[#E5E6EE]`).
  static const cardBorder = Color(0xFFE5E6EE);

  /// `--color-disabled` (disabled button fill).
  static const disabled = Color(0xFFCCCBCB);

  // ── Navigation (mobile sidebar in AppSidebar.tsx) ──────
  static const navText = Color(0xFF433E3F);
  static const navIcon = Color(0xFF2B2829);
  static const navHover = Color(0xFFF5F5F5);
  static const navDivider = Color(0xFFCACDDD);
  static const workspaceMeta = Color(0xFF707070);

  // ── Tailwind v4 neutrals used across the portal ────────
  static const gray50 = Color(0xFFF9FAFB);
  static const gray100 = Color(0xFFF3F4F6);
  static const gray200 = Color(0xFFE5E7EB);
  static const gray300 = Color(0xFFD1D5DC);
  static const gray400 = Color(0xFF99A1AF);
  static const gray500 = Color(0xFF6A7282);
  static const gray600 = Color(0xFF4A5565);
  static const gray700 = Color(0xFF364153);
  static const gray800 = Color(0xFF1E2939);
  static const gray900 = Color(0xFF101828);
  static const slate50 = Color(0xFFF8FAFC);
  static const slate100 = Color(0xFFF1F5F9);
  static const slate200 = Color(0xFFE2E8F0);
  static const slate300 = Color(0xFFCAD5E2);
  static const slate400 = Color(0xFF90A1B9);
  static const slate500 = Color(0xFF62748E);
  static const slate600 = Color(0xFF45556C);
  static const slate700 = Color(0xFF314158);
  static const slate800 = Color(0xFF1D293D);
  static const slate900 = Color(0xFF0F172B);

  // ── Checkout (`components/checkout-v2`) ────────────────
  /// Taxable (GST) ledger header.
  static const ledgerGst = Color(0xFF0D945A);

  /// Exempt ledger header.
  static const ledgerExempt = Color(0xFF0074C7);

  /// Selected pet chip.
  static const petSelected = Color(0xFF004B8C);

  /// Payment Command Center banner (`from-blue-700 to-indigo-900`).
  static const blue700 = Color(0xFF1447E6);
  static const indigo900 = Color(0xFF312C85);
  static const blue200 = Color(0xFFBEDBFF);
  static const blue50 = Color(0xFFEFF6FF);
  static const emerald50 = Color(0xFFECFDF5);
  static const emerald500 = Color(0xFF00BC7D);
  static const emerald600 = Color(0xFF009966);
  static const emerald700 = Color(0xFF007A55);
  static const sky500 = Color(0xFF00A6F4);
  static const amber600 = Color(0xFFE17100);
  static const red50 = Color(0xFFFEF2F2);

  // ── Feedback ───────────────────────────────────────────
  static const green600 = Color(0xFF00A63E);
  static const red500 = Color(0xFFFB2C36);
  static const red600 = Color(0xFFE7000B);
  static const blue600 = Color(0xFF155DFC);

  /// Focus ring on checkout inputs (`focus:border-blue-500`).
  static const blue500 = Color(0xFF2B7FFF);
  static const green50 = Color(0xFFF0FDF4);

  /// Page background behind cards (`bg-gray-100`, e.g. Workspace Dashboard).
  static const pageBackground = gray100;
}

/// Booking status badge colours (`BookingListView.tsx`).
class StatusColors {
  const StatusColors(this.background, this.foreground, this.border);
  final Color background;
  final Color foreground;
  final Color border;

  static const booked = StatusColors(
    Color(0xFFEEF4FF),
    Color(0xFF3538CD),
    Color(0xFFC7D7FE),
  );
  static const confirmed = StatusColors(
    Color(0xFFDBEAFE),
    Color(0xFF193CB8),
    Color(0xFFBEDBFF),
  );
  static const checkedIn = StatusColors(
    Color(0xFFF3E8FF),
    Color(0xFF6E11B0),
    Color(0xFFE9D4FF),
  );
  static const completed = StatusColors(
    Color(0xFFECFDF3),
    Color(0xFF027A48),
    Color(0xFFABEFC6),
  );
  static const cancelled = StatusColors(
    Color(0xFFFEF3F2),
    Color(0xFFB42318),
    Color(0xFFFECDCA),
  );
  static const notVisited = StatusColors(
    Color(0xFFF3F4F6),
    Color(0xFF1E2939),
    Color(0xFFE5E7EB),
  );

  /// Purple, as the web's appointment history shows it.
  static const recordedVisit = StatusColors(
    Color(0xFFF5F3FF),
    Color(0xFF7C3AED),
    Color(0xFFDDD6FE),
  );
  static const rescheduled = StatusColors(
    Color(0xFFFEF9C2),
    Color(0xFF894B00),
    Color(0xFFFFF085),
  );
}
