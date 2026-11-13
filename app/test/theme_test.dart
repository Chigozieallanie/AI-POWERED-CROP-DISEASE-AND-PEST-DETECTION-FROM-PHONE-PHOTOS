import 'package:crop_check/theme.dart';
import 'package:crop_check/widgets/brand.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('light theme uses brand colours', () {
    final theme = platCareTheme(Brightness.light);
    expect(theme.colorScheme.primary, BrandColors.leafDark);
    expect(theme.scaffoldBackgroundColor, BrandColors.mint);
    expect(theme.filledButtonTheme.style!.shape!.resolve({}), isA<StadiumBorder>());
  });

  test('cards are large and rounded', () {
    final card = platCareTheme(Brightness.light).cardTheme;
    expect(card.elevation, 0);
    final shape = card.shape! as RoundedRectangleBorder;
    expect(shape.borderRadius, BorderRadius.circular(24));
  });

  test('dark theme keeps contrast', () {
    final dark = platCareTheme(Brightness.dark);
    expect(ThemeData.estimateBrightnessForColor(dark.scaffoldBackgroundColor), Brightness.dark);
    expect(ThemeData.estimateBrightnessForColor(dark.colorScheme.onSurface), Brightness.light);
  });
}
