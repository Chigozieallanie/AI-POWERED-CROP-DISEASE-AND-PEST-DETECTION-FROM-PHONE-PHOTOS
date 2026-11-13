import 'dart:io';

import 'package:flutter/material.dart';

import '../domain/spots.dart';
import 'brand.dart';

/// A leaf photo filling its box, with a marker on each spot.
/// Spots are photo fractions, so the photo's own size is needed to place them
/// correctly when it is cropped to fill the box.
class MarkedPhoto extends StatefulWidget {
  const MarkedPhoto({super.key, required this.path, required this.spots, this.label, this.keyPrefix = 'spot'});

  final String path;
  final List<Spot> spots;

  /// Text on the strongest spot, such as "Maize streak here". No markers when null.
  final String? label;
  final String keyPrefix;

  @override
  State<MarkedPhoto> createState() => _MarkedPhotoState();
}

class _MarkedPhotoState extends State<MarkedPhoto> {
  Size? _size;
  bool _failed = false;
  ImageStream? _stream;
  late final ImageStreamListener _listener = ImageStreamListener(
    (info, _) {
      if (mounted) setState(() => _size = Size(info.image.width.toDouble(), info.image.height.toDouble()));
    },
    onError: (_, _) {
      if (mounted) setState(() => _failed = true);
    },
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _stream?.removeListener(_listener);
    _stream = FileImage(File(widget.path)).resolve(createLocalImageConfiguration(context))..addListener(_listener);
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
        child: Stack(fit: StackFit.expand, children: [
          if (_failed)
            const ColoredBox(color: BrandColors.ink, child: Icon(Icons.eco_rounded, color: Colors.white38, size: 300))
          else
            Image.file(File(widget.path), fit: BoxFit.fill),
          if (widget.label != null)
            SpotOverlay(spots: widget.spots, label: widget.label!, keyPrefix: widget.keyPrefix, scale: size.shortestSide / 360),
        ]),
      ),
    );
  }
}

/// Rounded boxes on each spot, the strongest with a label and an arrow pointing at it.
class SpotOverlay extends StatefulWidget {
  const SpotOverlay({super.key, required this.spots, required this.label, required this.keyPrefix, this.scale = 1});

  final List<Spot> spots;
  final String label;
  final String keyPrefix;

  /// Grows the marks with the photo, since they are drawn at photo size.
  final double scale;

  @override
  State<SpotOverlay> createState() => _SpotOverlayState();
}

class _SpotOverlayState extends State<SpotOverlay> with SingleTickerProviderStateMixin {
  late final AnimationController _pulse =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))..repeat(reverse: true);

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final k = widget.scale;
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth, h = box.maxHeight;
      return Stack(clipBehavior: Clip.none, children: [
        for (var j = 0; j < widget.spots.length; j++)
          Positioned(
            key: Key('${widget.keyPrefix}-$j'),
            left: widget.spots[j].box.left * w,
            top: widget.spots[j].box.top * h,
            width: widget.spots[j].box.width * w,
            height: widget.spots[j].box.height * h,
            child: AnimatedBuilder(
              animation: _pulse,
              builder: (context, _) => DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18 * k),
                  border: Border.all(color: const Color(0xFFFFD54F), width: (3 + 2 * _pulse.value) * k),
                  color: const Color(0xFFFFD54F).withValues(alpha: 0.12 + 0.1 * _pulse.value),
                ),
              ),
            ),
          ),
        if (widget.spots.isNotEmpty) _label(widget.spots.first, w, h, k),
      ]);
    });
  }

  /// Label above the strongest spot (below it when there is no room above), with an arrow.
  Widget _label(Spot spot, double w, double h, double k) {
    final above = spot.box.top * h > 64 * k;
    final centreX = (spot.box.center.dx * w).clamp(90 * k, w - 90 * k);
    final chip = Container(
      padding: EdgeInsets.symmetric(horizontal: 12 * k, vertical: 7 * k),
      decoration: BoxDecoration(
        color: const Color(0xFFFFD54F),
        borderRadius: BorderRadius.circular(14 * k),
        boxShadow: [BoxShadow(color: Colors.black38, blurRadius: 6 * k)],
      ),
      child: Text(
        widget.label,
        style: TextStyle(color: BrandColors.ink, fontWeight: FontWeight.w800, fontSize: 15 * k),
      ),
    );
    final arrow = Icon(above ? Icons.arrow_drop_down_rounded : Icons.arrow_drop_up_rounded,
        color: const Color(0xFFFFD54F), size: 34 * k);
    return Positioned(
      left: centreX - 120 * k,
      width: 240 * k,
      top: above ? null : spot.box.bottom * h - 8 * k,
      bottom: above ? h - spot.box.top * h - 10 * k : null,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: above ? [chip, Transform.translate(offset: Offset(0, -12 * k), child: arrow)] : [arrow, chip],
      ),
    );
  }
}
