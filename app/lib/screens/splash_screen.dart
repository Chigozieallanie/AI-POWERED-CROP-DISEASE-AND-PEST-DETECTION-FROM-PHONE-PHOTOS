import 'dart:async';

import 'package:flutter/material.dart';

import '../widgets/brand.dart';

/// First screen after the native splash: the PlatCare mark with a scan line
/// sweeping over the leaves, like the "identifying" screens farmers know from
/// other plant apps. Hands over to the app once [duration] has passed.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key, required this.onDone});

  final VoidCallback onDone;

  static const duration = Duration(milliseconds: 2200);
  static const logoKey = Key('splash-logo');

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _scan = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat(reverse: true);
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(SplashScreen.duration, widget.onDone);
  }

  @override
  void dispose() {
    _timer.cancel();
    _scan.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: SizedBox(
          width: double.infinity,
          child: Column(
            children: [
              const Spacer(flex: 3),
              SizedBox(
                key: SplashScreen.logoKey,
                width: 220,
                height: 220,
                child: Stack(
                  children: [
                    Image.asset(BrandAssets.mark, width: 220, height: 220),
                    AnimatedBuilder(
                      animation: _scan,
                      builder: (context, _) => _ScanLine(
                        progress: Curves.easeInOut.transform(_scan.value),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 28),
              const BrandWordmark(fontSize: 40),
              const SizedBox(height: 10),
              Text(
                'Check cassava and maize leaves',
                textAlign: TextAlign.center,
                style: text.titleMedium?.copyWith(
                  color: BrandColors.ink.withValues(alpha: 0.7),
                ),
              ),
              const Spacer(flex: 4),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.wifi_off_rounded,
                    size: 18,
                    color: BrandColors.leafDark,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Works without internet',
                    style: text.bodyMedium?.copyWith(
                      color: BrandColors.leafDark,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 28),
            ],
          ),
        ),
      ),
    );
  }
}

/// A soft green band with a bright edge, moving between the scan corners.
class _ScanLine extends StatelessWidget {
  const _ScanLine({required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    // The corners sit at about 18% to 82% of the mark's height.
    const top = 0.20, bottom = 0.78, size = 220.0;
    final y = (top + (bottom - top) * progress) * size;
    return Positioned(
      left: size * 0.2,
      right: size * 0.2,
      top: y - 34,
      child: IgnorePointer(
        child: Column(
          children: [
            Container(
              height: 32,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    BrandColors.leafLight.withValues(alpha: 0),
                    BrandColors.leafLight.withValues(alpha: 0.35),
                  ],
                ),
              ),
            ),
            Container(
              height: 3,
              decoration: BoxDecoration(
                color: BrandColors.leaf,
                borderRadius: BorderRadius.circular(2),
                boxShadow: [
                  BoxShadow(
                    color: BrandColors.leaf.withValues(alpha: 0.6),
                    blurRadius: 8,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
