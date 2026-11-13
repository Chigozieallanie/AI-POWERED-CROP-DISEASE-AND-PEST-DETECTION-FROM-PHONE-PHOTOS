import 'package:crop_check/widgets/step_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final cases = {
    'Check the leaves and funnel of the plants for caterpillars.': Icons.search_rounded,
    'Pick off and destroy caterpillars by hand where you can.': Icons.back_hand_rounded,
    'Ask a certified dealer or extension officer which product is approved and how to use it.': Icons.storefront_rounded,
    'Pull out and destroy plants with streaks.': Icons.delete_outline_rounded,
    'Weed regularly.': Icons.grass_rounded,
    'Plant tolerant varieties.': Icons.spa_rounded,
    'Wear protective clothing when spraying.': Icons.masks_rounded,
    'Read the product label before use.': Icons.menu_book_rounded,
    'Keep chemicals away from children, food and water.': Icons.child_care_rounded,
    'Do not use more product, or spray more often, than the label says.': Icons.do_not_disturb_on_rounded,
    'Something the app has no picture for.': Icons.check_circle_outline_rounded,
  };
  cases.forEach((step, icon) {
    test('picture for: $step', () => expect(stepIcon(step), icon));
  });
}
