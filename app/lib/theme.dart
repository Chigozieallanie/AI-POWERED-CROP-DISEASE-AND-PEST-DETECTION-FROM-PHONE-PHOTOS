import 'package:flutter/material.dart';

import 'widgets/brand.dart';

/// PlatCare look: soft mint pages, white rounded cards, deep green pill buttons.
ThemeData platCareTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(seedColor: BrandColors.leafDark, brightness: brightness).copyWith(
    // Both pairs keep button text above 4.5:1 contrast.
    primary: dark ? BrandColors.leaf : BrandColors.leafText,
    onPrimary: dark ? BrandColors.ink : Colors.white,
    surface: dark ? const Color(0xFF16241C) : Colors.white,
  );
  final background = dark ? const Color(0xFF0F1A14) : BrandColors.mint;
  const pill = StadiumBorder();
  final buttonSize = WidgetStatePropertyAll(const Size(64, 52));
  final base = ThemeData(colorScheme: scheme, useMaterial3: true, brightness: brightness);

  return base.copyWith(
    scaffoldBackgroundColor: background,
    appBarTheme: AppBarTheme(
      backgroundColor: background,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: base.textTheme.headlineSmall?.copyWith(
        fontWeight: FontWeight.w800,
        color: dark ? Colors.white : BrandColors.ink,
      ),
    ),
    cardTheme: CardThemeData(
      color: scheme.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        shape: const WidgetStatePropertyAll(pill),
        minimumSize: buttonSize,
        textStyle: const WidgetStatePropertyAll(TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ButtonStyle(shape: const WidgetStatePropertyAll(pill), minimumSize: buttonSize),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(shape: const WidgetStatePropertyAll(pill), minimumSize: buttonSize),
    ),
    listTileTheme: ListTileThemeData(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surface,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(28), borderSide: BorderSide.none),
    ),
    chipTheme: base.chipTheme.copyWith(shape: pill),
  );
}

/// Green for text and icons that must stay readable on the page in both modes.
Color accentText(ThemeData theme) =>
    theme.brightness == Brightness.dark ? BrandColors.leafLight : BrandColors.leafText;
