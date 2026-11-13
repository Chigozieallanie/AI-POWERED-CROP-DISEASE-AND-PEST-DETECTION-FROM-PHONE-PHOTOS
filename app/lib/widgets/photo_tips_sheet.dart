import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../theme.dart';
import 'brand.dart';

const _leaf = 'assets/tips/leaf.jpg';

/// Shows the photo tips as a bottom sheet. [onStart] runs after the last tip.
Future<void> showPhotoTips(
  BuildContext context, {
  required VoidCallback onStart,
  String startLabel = 'Start',
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
    ),
    builder: (sheet) => PhotoTipsSheet(
      startLabel: startLabel,
      onStart: () {
        Navigator.of(sheet).pop();
        onStart();
      },
    ),
  );
}

class _Tip {
  const _Tip(this.caption, this.bad, this.good);
  final String caption;
  final Widget Function(Animation<double>) bad;
  final Widget Function(Animation<double>) good;
}

/// Four picture tips: a wrong photo (✗) beside a right one (✓), each gently animated,
/// with a caption of a few words. Swipe or tap Next.
class PhotoTipsSheet extends StatefulWidget {
  const PhotoTipsSheet({
    super.key,
    required this.onStart,
    this.startLabel = 'Start',
  });

  final VoidCallback onStart;
  final String startLabel;

  static const nextKey = Key('tips-next');

  @override
  State<PhotoTipsSheet> createState() => _PhotoTipsSheetState();
}

class _PhotoTipsSheetState extends State<PhotoTipsSheet>
    with SingleTickerProviderStateMixin {
  late final AnimationController _loop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  )..repeat();
  final _pages = PageController();
  int _page = 0;

  static final _tips = [
    _Tip(
      'Get close',
      (a) => _Photo(scale: 0.42),
      (a) => _Photo(scale: 1.0 + 0.06 * _wave(a)),
    ),
    _Tip(
      'Use daylight',
      (a) => const _Photo(dark: true),
      (a) => _Photo(overlay: _Sun(turn: a)),
    ),
    _Tip(
      'Hold still',
      (a) => _Photo(blur: 6, shake: a),
      (a) => _Photo(
        blur: 6 * (1 - Curves.easeOut.transform(math.min(1, a.value * 2))),
        overlay: const _FocusRing(),
      ),
    ),
    _Tip(
      'Up to 6 leaves',
      (a) => const SizedBox.shrink(),
      (a) => _SixLeaves(progress: a),
    ),
  ];

  static double _wave(Animation<double> a) =>
      (math.sin(a.value * 2 * math.pi) + 1) / 2;

  @override
  void dispose() {
    _loop.dispose();
    _pages.dispose();
    super.dispose();
  }

  void _next() {
    if (_page == _tips.length - 1) {
      widget.onStart();
    } else {
      _pages.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final last = _page == _tips.length - 1;
    final text = Theme.of(context).textTheme;
    // Shorter pictures on small or sideways screens, so Next always stays on screen.
    final pictureHeight = (MediaQuery.sizeOf(context).height * 0.36).clamp(
      150.0,
      260.0,
    );
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: pictureHeight + 50,
              child: PageView.builder(
                controller: _pages,
                itemCount: _tips.length,
                onPageChanged: (page) => setState(() => _page = page),
                itemBuilder: (context, i) {
                  final tip = _tips[i];
                  return Column(
                    children: [
                      Expanded(
                        child: i == _tips.length - 1
                            ? tip.good(_loop)
                            : Row(
                                // Stretch so both pictures fill the height; a Stack sized only by its badge collapses.
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Expanded(
                                    child: _Panel(
                                      good: false,
                                      child: tip.bad(_loop),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: _Panel(
                                      good: true,
                                      child: tip.good(_loop),
                                    ),
                                  ),
                                ],
                              ),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        tip.caption,
                        style: text.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < _tips.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == _page ? 22 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: i == _page
                          ? accentText(Theme.of(context))
                          : Theme.of(context).colorScheme.outlineVariant,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: PhotoTipsSheet.nextKey,
                onPressed: _next,
                child: Text(last ? widget.startLabel : 'Next'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Rounded picture with a ✗ (red) or ✓ (green) badge at the bottom.
class _Panel extends StatelessWidget {
  const _Panel({required this.good, required this.child});
  final bool good;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colour = good ? BrandColors.leaf : const Color(0xFFD32F2F);
    return Stack(
      clipBehavior: Clip.none,
      alignment: Alignment.bottomCenter,
      children: [
        Positioned.fill(
          bottom: 14,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: colour.withValues(alpha: 0.45),
                width: 4,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: child,
            ),
          ),
        ),
        CircleAvatar(
          radius: 18,
          backgroundColor: Colors.white,
          child: CircleAvatar(
            radius: 15,
            backgroundColor: colour,
            child: Icon(
              good ? Icons.check_rounded : Icons.close_rounded,
              color: Colors.white,
              size: 20,
            ),
          ),
        ),
      ],
    );
  }
}

/// The tip leaf photo, optionally far away, dark, blurred or shaking.
class _Photo extends StatelessWidget {
  const _Photo({
    this.scale = 1.0,
    this.dark = false,
    this.blur = 0,
    this.shake,
    this.overlay,
  });

  final double scale;
  final bool dark;
  final double blur;
  final Animation<double>? shake;
  final Widget? overlay;

  @override
  Widget build(BuildContext context) {
    Widget photo = Transform.scale(
      scale: scale,
      child: Image.asset(
        _leaf,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
      ),
    );
    if (dark) {
      photo = ColorFiltered(
        colorFilter: const ColorFilter.mode(
          Color(0xCC000000),
          BlendMode.darken,
        ),
        child: photo,
      );
    }
    if (blur > 0.05) {
      photo = ImageFiltered(
        imageFilter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: photo,
      );
    }
    if (shake != null) {
      photo = AnimatedBuilder(
        animation: shake!,
        builder: (_, child) => Transform.translate(
          offset: Offset(4 * math.sin(shake!.value * 24 * math.pi), 0),
          child: child,
        ),
        child: photo,
      );
    }
    return Container(
      color: const Color(
        0xFF8D6E4F,
      ), // Soil, seen around the leaf when it is far away.
      child: Stack(fit: StackFit.expand, children: [photo, ?overlay]),
    );
  }
}

class _Sun extends StatelessWidget {
  const _Sun({required this.turn});
  final Animation<double> turn;

  @override
  Widget build(BuildContext context) => Align(
    alignment: const Alignment(0.75, -0.75),
    child: RotationTransition(
      turns: turn,
      child: const Icon(
        Icons.wb_sunny_rounded,
        color: Color(0xFFFFD54F),
        size: 40,
      ),
    ),
  );
}

class _FocusRing extends StatelessWidget {
  const _FocusRing();

  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      width: 64,
      height: 64,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 3),
      ),
    ),
  );
}

/// Six leaf photos popping in one after another, then a "6".
class _SixLeaves extends StatelessWidget {
  const _SixLeaves({required this.progress});
  final Animation<double> progress;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: progress,
      builder: (context, _) {
        final shown = (progress.value * 8).floor().clamp(0, 6);
        return Center(
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.center,
            children: [
              for (var i = 0; i < 6; i++)
                AnimatedScale(
                  scale: i < shown ? 1 : 0.2,
                  duration: const Duration(milliseconds: 250),
                  curve: Curves.easeOutBack,
                  child: AnimatedOpacity(
                    opacity: i < shown ? 1 : 0.15,
                    duration: const Duration(milliseconds: 250),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Stack(
                        children: [
                          Image.asset(
                            _leaf,
                            width: 84,
                            height: 84,
                            fit: BoxFit.cover,
                          ),
                          Positioned(
                            right: 6,
                            bottom: 6,
                            child: CircleAvatar(
                              radius: 11,
                              backgroundColor: BrandColors.leaf,
                              child: Text(
                                '${i + 1}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
