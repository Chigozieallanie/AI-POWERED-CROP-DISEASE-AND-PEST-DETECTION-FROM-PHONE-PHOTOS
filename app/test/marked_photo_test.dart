
import 'package:crop_check/domain/spots.dart';
import 'package:crop_check/widgets/spot_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _pumpPhoto(WidgetTester tester, Spot spot, {Size frame = const Size(360, 240), Size photo = const Size(1000, 1000)}) async {
  await tester.pumpWidget(MaterialApp(
    home: Center(
      child: SizedBox(
        width: frame.width,
        height: frame.height,
        child: MarkedPhoto(path: '/missing.jpg', spots: [spot], label: 'Fall armyworm', fallbackSize: photo),
      ),
    ),
  ));
  for (var i = 0; i < 20 && find.byKey(const Key('spot-label')).evaluate().isEmpty; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
  }
}

void main() {
  for (final (name, spot) in [
    ('top', const Spot(Rect.fromLTWH(0.35, 0.2, 0.2, 0.1), 1)),
    ('bottom', const Spot(Rect.fromLTWH(0.4, 0.72, 0.2, 0.1), 1)),
    ('left', const Spot(Rect.fromLTWH(0.0, 0.45, 0.15, 0.1), 1)),
    ('right', const Spot(Rect.fromLTWH(0.85, 0.45, 0.15, 0.1), 1)),
  ]) {
    testWidgets('label stays fully inside the visible frame: $name', (tester) async {
      await _pumpPhoto(tester, spot);
      final frame = tester.getRect(find.byType(MarkedPhoto));
      final label = tester.getRect(find.byKey(const Key('spot-label')));
      expect(frame.contains(label.topLeft), isTrue, reason: '$label in $frame');
      expect(frame.contains(label.bottomRight - const Offset(0.5, 0.5)), isTrue, reason: '$label in $frame');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('label text is shown in full, not cut', (tester) async {
    await _pumpPhoto(tester, const Spot(Rect.fromLTWH(0.35, 0.3, 0.2, 0.1), 1));
    final text = tester.renderObject<RenderParagraph>(find.text('Fall armyworm'));
    expect(text.didExceedMaxLines, isFalse);
  });

  testWidgets('a spot in the part the frame crops off is not drawn', (tester) async {
    // Square photo in a wide frame: the top and bottom sixth are cropped away.
    await _pumpPhoto(tester, const Spot(Rect.fromLTWH(0.4, 0.0, 0.2, 0.1), 1));
    expect(find.byKey(const Key('spot-label')), findsNothing);
  });
}
