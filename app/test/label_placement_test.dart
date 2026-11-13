import 'dart:ui';

import 'package:crop_check/widgets/spot_overlay.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const canvas = Size(1000, 1000);
  const label = Size(300, 80);

  test('label sits beside the spot, inside the photo, not covering it', () {
    const spot = Rect.fromLTWH(100, 400, 200, 150);
    final p = placeLabel(spot, canvas, label);
    expect(p.label.overlaps(spot), isFalse);
    expect((Offset.zero & canvas).contains(p.label.topLeft), isTrue);
    expect((Offset.zero & canvas).contains(p.label.bottomRight - const Offset(1, 1)), isTrue);
  });

  test('the line ends exactly on the spot centre', () {
    const spot = Rect.fromLTWH(600, 100, 120, 120);
    final p = placeLabel(spot, canvas, label);
    expect(p.anchor, spot.center);
  });

  test('the line starts on the label edge nearest the spot', () {
    const spot = Rect.fromLTWH(100, 400, 200, 150);
    final p = placeLabel(spot, canvas, label);
    final d = (p.start - p.anchor).distance;
    for (final corner in [p.label.topLeft, p.label.topRight, p.label.bottomLeft, p.label.bottomRight]) {
      expect(d, lessThanOrEqualTo((corner - p.anchor).distance + 1));
    }
    expect(p.label.inflate(1).contains(p.start), isTrue);
  });

  test('a spot near the right edge gets its label on the left', () {
    const spot = Rect.fromLTWH(820, 450, 150, 100);
    final p = placeLabel(spot, canvas, label);
    expect(p.label.right, lessThanOrEqualTo(spot.left));
  });

  test('a huge spot still gets a label inside the photo', () {
    const spot = Rect.fromLTWH(0, 0, 1000, 900);
    final p = placeLabel(spot, canvas, label);
    expect((Offset.zero & canvas).contains(p.label.center), isTrue);
  });

  test('dots trace the edge of the spot', () {
    const spot = Rect.fromLTWH(100, 100, 200, 100);
    final dots = outlineDots(spot, 8);
    expect(dots, hasLength(8));
    for (final d in dots) {
      final nx = (d.dx - spot.center.dx) / (spot.width / 2), ny = (d.dy - spot.center.dy) / (spot.height / 2);
      expect(nx * nx + ny * ny, closeTo(1, 0.15)); // On an oval around the spot.
    }
  });

  test('label wider than the room beside the spot stays next to it, not at the top', () {
    // Narrow phone frame; the label cannot fit left or right of the spot.
    const frame = Size(340, 340);
    const wide = Size(240, 44);
    const spot = Rect.fromLTWH(50, 40, 40, 36); // Near the left edge.
    final p = placeLabel(spot, frame, wide);
    expect(p.label.overlaps(spot), isFalse);
    // Close to the spot: the line from label to spot centre stays short.
    expect((p.start - p.anchor).distance, lessThan(90));
    expect((Offset.zero & frame).contains(p.label.bottomRight - const Offset(1, 1)), isTrue);
  });
}
