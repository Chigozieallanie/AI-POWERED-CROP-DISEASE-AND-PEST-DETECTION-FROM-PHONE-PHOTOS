import 'package:flutter/material.dart';

/// PlatCare colours, taken from Joel's logo (assets/brand/src).
abstract final class BrandColors {
  static const ink = Color(0xFF003B2C);
  static const leaf = Color(0xFF3FC404);
  static const leafLight = Color(0xFF7DF200);
  static const leafDark = Color(0xFF198F10);
  static const mint = Color(0xFFF1F8EE);
  /// Darker green for text and buttons: readable on white and mint (about 6:1).
  static const leafText = Color(0xFF13691E);
}

abstract final class BrandAssets {
  static const mark = 'assets/brand/platcare_mark.png';
  static const logo = 'assets/brand/platcare_logo.png';
}

/// "Plat" in dark ink and "Care" in leaf green, as in the logo.
class BrandWordmark extends StatelessWidget {
  const BrandWordmark({super.key, this.fontSize = 28, this.onDark});

  final double fontSize;

  /// Forces light text. By default it follows the theme's brightness.
  final bool? onDark;

  @override
  Widget build(BuildContext context) {
    final dark = onDark ?? Theme.of(context).brightness == Brightness.dark;
    final style = TextStyle(fontSize: fontSize, fontWeight: FontWeight.w800, letterSpacing: -0.5, height: 1.1);
    return Text.rich(
      TextSpan(children: [
        TextSpan(text: 'Plat', style: style.copyWith(color: dark ? Colors.white : BrandColors.ink)),
        TextSpan(text: 'Care', style: style.copyWith(color: BrandColors.leaf)),
      ]),
      semanticsLabel: 'PlatCare',
    );
  }
}
