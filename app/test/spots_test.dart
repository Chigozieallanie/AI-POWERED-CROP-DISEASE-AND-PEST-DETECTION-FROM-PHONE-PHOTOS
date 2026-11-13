import 'dart:ui';

import 'package:crop_check/domain/spots.dart';
import 'package:flutter_test/flutter_test.dart';

List<double> grid(int n, Map<(int, int), double> hot) =>
    [for (var r = 0; r < n; r++) for (var c = 0; c < n; c++) hot[(r, c)] ?? 0.0];

void main() {
  const whole = Rect.fromLTWH(0, 0, 1, 1);

  test('one hot cell becomes one spot in the right place', () {
    final spots = spotsFromDrops(grid(4, {(1, 2): 0.6}), 4, window: whole);
    expect(spots, hasLength(1));
    expect(spots.single.box, const Rect.fromLTWH(0.5, 0.25, 0.25, 0.25));
    expect(spots.single.strength, closeTo(1.0, 1e-9));
  });

  test('touching hot cells merge into one box', () {
    final spots = spotsFromDrops(grid(4, {(0, 0): 0.5, (0, 1): 0.4, (1, 1): 0.45}), 4, window: whole);
    expect(spots, hasLength(1));
    expect(spots.single.box, const Rect.fromLTWH(0, 0, 0.5, 0.5));
  });

  test('separate patches stay separate, strongest first, at most three', () {
    final spots = spotsFromDrops(
      grid(6, {(0, 0): 0.3, (0, 5): 0.9, (5, 0): 0.5, (5, 5): 0.6}),
      6,
      window: whole,
      keep: 0.3,
    );
    expect(spots, hasLength(3));
    expect(spots.map((s) => s.strength).toList(), [closeTo(1.0, 1e-9), closeTo(0.6 / 0.9, 1e-9), closeTo(0.5 / 0.9, 1e-9)]);
  });

  test('weak cells below the keep share are ignored', () {
    final spots = spotsFromDrops(grid(4, {(0, 0): 1.0, (3, 3): 0.2}), 4, window: whole);
    expect(spots, hasLength(1));
  });

  test('no drop anywhere means no spots', () {
    expect(spotsFromDrops(grid(4, {}), 4, window: whole), isEmpty);
    expect(spotsFromDrops(grid(4, {(1, 1): -0.3}), 4, window: whole), isEmpty);
  });

  test('boxes map into the centre-crop window of the photo', () {
    // Centre 60% of a square photo: window from 0.2 to 0.8.
    final spots = spotsFromDrops(grid(2, {(0, 0): 0.5}), 2, window: const Rect.fromLTWH(0.2, 0.2, 0.6, 0.6));
    expect(spots.single.box.left, closeTo(0.2, 1e-9));
    expect(spots.single.box.width, closeTo(0.3, 1e-9));
  });

  test('window for a landscape photo keeps the centre square', () {
    final w = cropWindow(width: 400, height: 200, keep: 0.5);
    expect(w.left, closeTo(0.375, 1e-9));
    expect(w.top, closeTo(0.25, 1e-9));
    expect(w.width, closeTo(0.25, 1e-9));
    expect(w.height, closeTo(0.5, 1e-9));
  });
}
