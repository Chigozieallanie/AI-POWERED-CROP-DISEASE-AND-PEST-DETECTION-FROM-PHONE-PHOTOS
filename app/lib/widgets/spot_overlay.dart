import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../domain/spots.dart';
import 'brand.dart';

/// A leaf photo filling its box (cropped to fill, like a cover photo), with marks on
/// each spot and a label beside the strongest. Everything is placed in the visible
/// frame, so labels never fall off the edge.
class MarkedPhoto extends StatefulWidget {
  const MarkedPhoto({
    super.key,
    required this.path,
    required this.spots,
    this.label,
    this.keyPrefix = 'spot',
    this.onInfo,
    this.fallbackSize = const Size(1000, 1000),
  });

  final String path;

  /// Spots as photo fractions (0 to 1).
  final List<Spot> spots;

  /// Text beside the strongest spot, such as "Maize streak". No marks when null.
  final String? label;
  final String keyPrefix;

  /// Tapping the label's (i) button.
  final VoidCallback? onInfo;

  /// Photo size assumed when the file cannot be read.
  final Size fallbackSize;

  @override
  State<MarkedPhoto> createState() => _MarkedPhotoState();
}

class _MarkedPhotoState extends State<MarkedPhoto> {
  Size? _size;
  bool _failed = false;
  ImageStream? _stream;
  late final ImageStreamListener _listener = ImageStreamListener(
    (info, _) {
      if (mounted) {
        setState(
          () => _size = Size(
            info.image.width.toDouble(),
            info.image.height.toDouble(),
          ),
        );
      }
    },
    onError: (_, _) {
      if (mounted) setState(() => _failed = true);
    },
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _stream?.removeListener(_listener);
    _stream = FileImage(
      File(widget.path),
    ).resolve(createLocalImageConfiguration(context))..addListener(_listener);
  }

  @override
  void dispose() {
    _stream?.removeListener(_listener);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final photo = _size ?? (_failed ? widget.fallbackSize : null);
    return LayoutBuilder(
      builder: (context, box) {
        final frame = Size(box.maxWidth, box.maxHeight);
        return Stack(
          fit: StackFit.expand,
          children: [
            if (_failed)
              const ColoredBox(
                color: BrandColors.ink,
                child: Center(
                  child: Icon(
                    Icons.eco_rounded,
                    color: Colors.white38,
                    size: 72,
                  ),
                ),
              )
            else
              Image.file(File(widget.path), fit: BoxFit.cover),
            if (photo != null && widget.label != null)
              SpotOverlay(
                rects: visibleSpotRects(widget.spots, photo, frame),
                label: widget.label!,
                keyPrefix: widget.keyPrefix,
                onInfo: widget.onInfo,
              ),
          ],
        );
      },
    );
  }
}

/// Where [spots] (photo fractions) appear in a [frame] showing a [photo] cropped to
/// fill it. Spots mostly cropped away are dropped.
List<Rect> visibleSpotRects(List<Spot> spots, Size photo, Size frame) {
  final scale = math.max(
    frame.width / photo.width,
    frame.height / photo.height,
  );
  final dx = (frame.width - photo.width * scale) / 2,
      dy = (frame.height - photo.height * scale) / 2;
  final view = Offset.zero & frame;
  final rects = <Rect>[];
  for (final spot in spots) {
    final r = Rect.fromLTWH(
      spot.box.left * photo.width * scale + dx,
      spot.box.top * photo.height * scale + dy,
      spot.box.width * photo.width * scale,
      spot.box.height * photo.height * scale,
    );
    final shown = r.intersect(view);
    if (shown.width <= 0 || shown.height <= 0) continue;
    if (shown.width * shown.height < 0.4 * r.width * r.height) continue;
    rects.add(shown);
  }
  return rects;
}

/// Where a label goes and the line that joins it to its spot.
class LabelPlacement {
  const LabelPlacement(this.label, this.start, this.anchor);

  /// The label box.
  final Rect label;

  /// Where the line leaves the label: its edge point nearest the spot.
  final Offset start;

  /// Where the line ends: the centre of the spot.
  final Offset anchor;
}

/// Puts a [label] beside [spot] inside [canvas]: right, then left, above, below,
/// whichever fits without covering the spot. A spot too big for that gets the
/// label at the top of the photo.
LabelPlacement placeLabel(Rect spot, Size canvas, Size label) {
  final gap = label.height * 0.8;
  Rect clampIn(Rect r) => Rect.fromLTWH(
    r.left.clamp(0.0, math.max(0.0, canvas.width - r.width)),
    r.top.clamp(0.0, math.max(0.0, canvas.height - r.height)),
    r.width,
    r.height,
  );
  final candidates = [
    Rect.fromLTWH(
      spot.right + gap,
      spot.center.dy - label.height / 2,
      label.width,
      label.height,
    ),
    Rect.fromLTWH(
      spot.left - gap - label.width,
      spot.center.dy - label.height / 2,
      label.width,
      label.height,
    ),
    Rect.fromLTWH(
      spot.center.dx - label.width / 2,
      spot.top - gap - label.height,
      label.width,
      label.height,
    ),
    Rect.fromLTWH(
      spot.center.dx - label.width / 2,
      spot.bottom + gap,
      label.width,
      label.height,
    ),
  ];
  var chosen = clampIn(
    Rect.fromLTWH(
      spot.center.dx - label.width / 2,
      label.height * 0.3,
      label.width,
      label.height,
    ),
  );
  // Slide each choice inside the photo; keep the first that still leaves the spot visible.
  for (final c in candidates) {
    final placed = clampIn(c);
    if (!placed.overlaps(spot)) {
      chosen = placed;
      break;
    }
  }
  final anchor = spot.center;
  final start = Offset(
    anchor.dx.clamp(chosen.left, chosen.right),
    anchor.dy.clamp(chosen.top, chosen.bottom),
  );
  return LabelPlacement(chosen, start, anchor);
}

/// [count] points on the oval around [spot], for the dotted outline.
List<Offset> outlineDots(Rect spot, int count) => [
  for (var i = 0; i < count; i++)
    Offset(
      spot.center.dx +
          spot.width / 2 * math.cos(2 * math.pi * i / count - math.pi / 2),
      spot.center.dy +
          spot.height / 2 * math.sin(2 * math.pi * i / count - math.pi / 2),
    ),
];

/// Glowing white dots around each spot, joined by thin lines, and a frosted label
/// whose line ends exactly on the strongest spot. [rects] are in this widget's own
/// coordinates.
class SpotOverlay extends StatefulWidget {
  const SpotOverlay({
    super.key,
    required this.rects,
    required this.label,
    required this.keyPrefix,
    this.onInfo,
  });

  final List<Rect> rects;
  final String label;
  final String keyPrefix;

  /// Tapping the label's (i) button.
  final VoidCallback? onInfo;

  static const labelStyle = TextStyle(
    color: Colors.white,
    fontSize: 15,
    fontWeight: FontWeight.w700,
  );

  @override
  State<SpotOverlay> createState() => _SpotOverlayState();
}

class _SpotOverlayState extends State<SpotOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final textScale = MediaQuery.textScalerOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        final size = Size(box.maxWidth, box.maxHeight);
        const margin = 8.0;
        final text = TextPainter(
          // Same style the label will inherit, so the measured width matches.
          text: TextSpan(
            text: widget.label,
            style: DefaultTextStyle.of(context).style
                .merge(SpotOverlay.labelStyle),
          ),
          textScaler: textScale,
          textDirection: TextDirection.ltr,
          maxLines: 1,
        )..layout();
        // Text, padding and the (i) button; never wider than the frame.
        final labelSize = Size(
          math.min(
            size.width - 2 * margin,
            text.width.ceilToDouble() + 14 + 8 + 34 + 6 + 4,
          ),
          math.max(44.0, text.height + 16),
        );
        final inner = Size(size.width - 2 * margin, size.height - 2 * margin);
        final placement = widget.rects.isEmpty
            ? null
            : _shift(
                placeLabel(
                  widget.rects.first.shift(const Offset(-margin, -margin)),
                  inner,
                  labelSize,
                ),
                margin,
              );
        return Stack(
          clipBehavior: Clip.hardEdge,
          children: [
            for (var j = 0; j < widget.rects.length; j++)
              Positioned.fromRect(
                key: Key('${widget.keyPrefix}-$j'),
                rect: widget.rects[j],
                child: const SizedBox.expand(),
              ),
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: _pulse,
                  builder: (context, _) => CustomPaint(
                    painter: _MarksPainter(
                      rects: widget.rects,
                      placement: placement,
                      scale: 1,
                      pulse: _pulse.value,
                    ),
                  ),
                ),
              ),
            ),
            if (placement != null)
              Positioned.fromRect(
                key: const Key('spot-label'),
                rect: placement.label,
                child: _GlassLabel(text: widget.label, onInfo: widget.onInfo),
              ),
          ],
        );
      },
    );
  }

  LabelPlacement _shift(LabelPlacement p, double by) => LabelPlacement(
    p.label.shift(Offset(by, by)),
    p.start + Offset(by, by),
    p.anchor + Offset(by, by),
  );
}

class _GlassLabel extends StatelessWidget {
  const _GlassLabel({required this.text, this.onInfo});
  final String text;
  final VoidCallback? onInfo;

  @override
  Widget build(BuildContext context) {
    // Sizes match the measurement in SpotOverlay: 14 left, 8 gap, 34 button, 6 right.
    // A see-through dark pill, not a blur: blur effects do not draw inside the photo
    // slider on some phones, which left the label invisible.
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.62),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.5),
          width: 1.2,
        ),
        boxShadow: const [
          BoxShadow(color: Colors.black26, blurRadius: 8, offset: Offset(0, 2)),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.only(left: 14, right: 6),
        child: Row(
          children: [
            Expanded(
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: SpotOverlay.labelStyle,
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: onInfo,
              child: Container(
                width: 34,
                height: 34,
                decoration: const BoxDecoration(
                  color: BrandColors.leaf,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.info_outline_rounded,
                  color: Colors.white,
                  size: 22,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MarksPainter extends CustomPainter {
  _MarksPainter({
    required this.rects,
    required this.placement,
    required this.scale,
    required this.pulse,
  });
  final List<Rect> rects;
  final LabelPlacement? placement;
  final double scale;
  final double pulse;

  @override
  void paint(Canvas canvas, Size size) {
    final k = scale;
    final line = Paint()
      ..color = Colors.white.withValues(alpha: 0.75)
      ..strokeWidth = 1.6 * k
      ..style = PaintingStyle.stroke;
    final glow = Paint()
      ..color = Colors.white.withValues(alpha: 0.35 + 0.25 * pulse)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 6 * k);
    final dot = Paint()..color = Colors.white;
    for (final rect in rects) {
      final dots = outlineDots(rect, 8);
      canvas.drawPath(Path()..addPolygon(dots, true), line);
      for (final d in dots) {
        canvas.drawCircle(d, (7 + 3 * pulse) * k, glow);
        canvas.drawCircle(d, 4.5 * k, dot);
      }
    }
    final p = placement;
    if (p != null) {
      canvas.drawLine(p.start, p.anchor, line..strokeWidth = 2.2 * k);
      canvas.drawCircle(p.anchor, (10 + 4 * pulse) * k, glow);
      canvas.drawCircle(p.anchor, 6.5 * k, dot);
      canvas.drawCircle(p.anchor, 3 * k, Paint()..color = BrandColors.leaf);
    }
  }

  @override
  bool shouldRepaint(_MarksPainter old) =>
      old.pulse != pulse || old.rects != rects || old.placement != placement;
}
