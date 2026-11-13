import 'dart:math' as math;
import 'dart:ui';

/// A place on a photo where the model saw the problem.
/// [box] is in photo fractions (0 to 1). [strength] is 1 for the strongest place.
class Spot {
  const Spot(this.box, this.strength);
  final Rect box;
  final double strength;
}

/// The part of the photo the crop model looks at: the centre square keeping
/// [keep] of the short side, as fractions of the photo.
Rect cropWindow({required int width, required int height, required double keep}) {
  final side = math.min(width, height) * keep;
  return Rect.fromLTWH((width - side) / 2 / width, (height - side) / 2 / height, side / width, side / height);
}

/// Turns a [grid] x [grid] map of score drops (how much hiding each square lowered
/// the model's confidence) into up to [maxSpots] boxes on the photo.
///
/// Squares dropping at least [keep] of the largest drop are kept; touching squares
/// join into one box. Boxes are placed inside [window], the area the model saw.
List<Spot> spotsFromDrops(
  List<double> drops,
  int grid, {
  required Rect window,
  int maxSpots = 3,
  double keep = 0.5,
}) {
  final peak = drops.fold<double>(0, math.max);
  if (peak <= 0) return const [];
  final hot = [for (final d in drops) d > 0 && d >= peak * keep];
  final seen = List<bool>.filled(drops.length, false);
  final spots = <Spot>[];
  for (var start = 0; start < drops.length; start++) {
    if (!hot[start] || seen[start]) continue;
    var minR = grid, minC = grid, maxR = -1, maxC = -1;
    var best = 0.0;
    final stack = [start];
    seen[start] = true;
    while (stack.isNotEmpty) {
      final i = stack.removeLast();
      final r = i ~/ grid, c = i % grid;
      minR = math.min(minR, r);
      maxR = math.max(maxR, r);
      minC = math.min(minC, c);
      maxC = math.max(maxC, c);
      best = math.max(best, drops[i]);
      for (final (dr, dc) in const [(-1, 0), (1, 0), (0, -1), (0, 1)]) {
        final nr = r + dr, nc = c + dc;
        if (nr < 0 || nc < 0 || nr >= grid || nc >= grid) continue;
        final n = nr * grid + nc;
        if (hot[n] && !seen[n]) {
          seen[n] = true;
          stack.add(n);
        }
      }
    }
    final cell = window.width / grid, cellH = window.height / grid;
    spots.add(Spot(
      Rect.fromLTWH(
        window.left + minC * cell,
        window.top + minR * cellH,
        (maxC - minC + 1) * cell,
        (maxR - minR + 1) * cellH,
      ),
      best / peak,
    ));
  }
  spots.sort((a, b) => b.strength.compareTo(a.strength));
  return spots.take(maxSpots).toList();
}
