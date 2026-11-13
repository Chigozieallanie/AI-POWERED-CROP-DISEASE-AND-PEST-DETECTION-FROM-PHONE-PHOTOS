import 'package:flutter/material.dart';

/// A picture for an advice step, so farmers who read little still see what to do.
/// Checked in order: the first matching word wins.
const _rules = <(List<String>, IconData)>[
  (['do not', "don't", 'never'], Icons.do_not_disturb_on_rounded),
  (['dealer', 'extension officer', 'ask '], Icons.storefront_rounded),
  (['by hand', 'pick off', 'pick '], Icons.back_hand_rounded),
  (['pull out', 'uproot', 'destroy plant', 'remove'], Icons.delete_outline_rounded),
  (['wear', 'protective', 'gloves', 'mask'], Icons.masks_rounded),
  (['label', 'read'], Icons.menu_book_rounded),
  (['children', 'food and water', 'keep chemicals'], Icons.child_care_rounded),
  (['weed'], Icons.grass_rounded),
  (['plant ', 'variet', 'cuttings', 'seed'], Icons.spa_rounded),
  (['check', 'look', 'inspect', 'scout'], Icons.search_rounded),
  (['spray', 'apply'], Icons.water_drop_rounded),
  (['burn', 'bury'], Icons.local_fire_department_rounded),
  (['rotate', 'next season'], Icons.autorenew_rounded),
];

IconData stepIcon(String step) {
  final text = step.toLowerCase();
  for (final (words, icon) in _rules) {
    if (words.any(text.contains)) return icon;
  }
  return Icons.check_circle_outline_rounded;
}
