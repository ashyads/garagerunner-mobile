import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// The GarageRunner logo: the speedometer-G mark on its blue tile, then the
/// "GarageRunner" wordmark outlined in Sora Bold (the website's heading
/// font), "Runner" in blue. The same SVGs are used by the dashboard and the
/// website.
class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.size = 36, this.onDark = true});

  /// Height of the logo, which is the side of the blue tile.
  final double size;

  /// White wordmark for navy grounds; navy for light ones.
  final bool onDark;

  /// Width over height of the lockup SVGs (9198.5 x 1533).
  static const aspect = 9198.5 / 1533;

  @override
  Widget build(BuildContext context) {
    return SvgPicture.asset(
      onDark ? 'assets/images/logo_dark.svg' : 'assets/images/logo_light.svg',
      height: size,
      width: size * aspect,
      semanticsLabel: 'GarageRunner',
    );
  }
}

/// The mark alone, on its blue tile.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 36});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SvgPicture.asset(
      'assets/images/logo_mark.svg',
      width: size,
      height: size,
      semanticsLabel: 'GarageRunner',
    );
  }
}
