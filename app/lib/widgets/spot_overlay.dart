import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../domain/spots.dart';
import 'brand.dart';

/// A leaf photo filling its box, with a marker on each spot.
/// Spots are photo fractions, so the photo's own size is needed to place them
/// correctly when it is cropped to fill the box.
class MarkedPhoto extends StatefulWidget {
  const MarkedPhoto({
    super.key,
    required this.path,
    required this.spots,
    this.label,
    this.keyPrefix = 'spot',
    this.onInfo,
  });

  final String path;
  final List<Spot> spots;

  /// Text on the strongest spot, such as "Maize streak here". No markers when null.
  final String? label;
  final String keyPrefix;

  /// Tapping the label's (i) button.
  final VoidCallback? onInfo;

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
        setState(() => _size = Size(info.image.width.toDouble(), info.image.height.toDouble()));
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
    // Unreadable photo: a plain square stands in, so the marks still show where they were.
    final size = _size ?? (_failed ? const Size(1000, 1000) : null);
    if (size == null) return const ColoredBox(color: BrandColors.ink);
    return FittedBox(
      fit: BoxFit.cover,
      clipBehavior: Clip.hardEdge,
      child: SizedBox(
        width: size.width,
        height: size.height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (_failed)
              const ColoredBox(
                color: BrandColors.ink,
                child: Icon(
                  Icons.eco_rounded,
                  color: Colors.white38,
                  size: 300,
                ),
              )
            else
              Image.file(File(widget.path), fit: BoxFit.fill),
            if (widget.label != null)
              SpotOverlay(
                spots: widget.spots,
                label: widget.label!,
                keyPrefix: widget.keyPrefix,
                scale: size.shortestSide / 360,
                onInfo: widget.onInfo,
              ),
          ],
        ),
      ),
    );
  }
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
  final area = Offset.zero & canvas;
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
  for (final c in candidates) {
    final placed = clampIn(c);
    if (placed == c && area.contains(c.topLeft) && !placed.overlaps(spot)) {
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
/// whose line ends exactly on the strongest spot.
class SpotOverlay extends StatefulWidget {
  const SpotOverlay({
    super.key,
    required this.spots,
    required this.label,
    required this.keyPrefix,
    this.scale = 1,
    this.onInfo,
  });

  final List<Spot> spots;
  final String label;
  final String keyPrefix;

  /// Grows the marks with the photo, since they are drawn at photo size.
  final double scale;

  /// Tapping the label's (i) button.
  final VoidCallback? onInfo;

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
    final k = widget.scale;
    return LayoutBuilder(
      builder: (context, box) {
        final size = Size(box.maxWidth, box.maxHeight);
        final rects = [
          for (final s in widget.spots)
            Rect.fromLTWH(
              s.box.left * size.width,
              s.box.top * size.height,
              s.box.width * size.width,
              s.box.height * size.height,
            ),
        ];
        final labelSize = Size(
          math.min(size.width * 0.8, (widget.label.length * 10.5 + 70) * k),
          52 * k,
        );
        final placement = rects.isEmpty
            ? null
            : placeLabel(rects.first, size, labelSize);
        return Stack(
          clipBehavior: Clip.none,
          children: [
            for (var j = 0; j < rects.length; j++)
              Positioned.fromRect(
                key: Key('${widget.keyPrefix}-$j'),
                rect: rects[j],
                child: const SizedBox.expand(),
              ),
            Positioned.fill(
              child: IgnorePointer(
                child: AnimatedBuilder(
                  animation: _pulse,
                  builder: (context, _) => CustomPaint(
                    painter: _MarksPainter(
                      rects: rects,
                      placement: placement,
                      scale: k,
                      pulse: _pulse.value,
                    ),
                  ),
                ),
              ),
            ),
            if (placement != null)
              Positioned.fromRect(
                rect: placement.label,
                child: _GlassLabel(
                  text: widget.label,
                  scale: k,
                  onInfo: widget.onInfo,
                ),
              ),
          ],
        );
      },
    );
  }
}

class _GlassLabel extends StatelessWidget {
  const _GlassLabel({required this.text, required this.scale, this.onInfo});
  final String text;
  final double scale;
  final VoidCallback? onInfo;

  @override
  Widget build(BuildContext context) {
    final k = scale;
    return ClipRRect(
      borderRadius: BorderRadius.circular(18 * k),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          padding: EdgeInsets.only(left: 16 * k, right: 6 * k),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.38),
            borderRadius: BorderRadius.circular(18 * k),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.35),
              width: 1.2 * k,
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 17 * k,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              GestureDetector(
                onTap: onInfo,
                child: Container(
                  width: 38 * k,
                  height: 38 * k,
                  decoration: const BoxDecoration(
                    color: BrandColors.leaf,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.info_outline_rounded,
                    color: Colors.white,
                    size: 24 * k,
                  ),
                ),
              ),
            ],
          ),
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
