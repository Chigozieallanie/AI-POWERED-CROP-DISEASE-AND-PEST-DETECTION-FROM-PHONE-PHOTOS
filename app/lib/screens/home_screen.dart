import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../app.dart';
import '../domain/models.dart';
import '../providers.dart';
import '../theme.dart';
import '../widgets/brand.dart';
import '../widgets/common.dart';

/// Home, laid out after farming and plant-care app designs on Pinterest
/// (AgriGrow, Plantify): greeting, one big scan card, your crops, recent checks, help.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final _scroll = ScrollController();
  bool _pinned = false;

  @override
  void initState() {
    super.initState();
    // Once the scan card has scrolled away, a scan button stays at the top (as in Plantix).
    _scroll.addListener(() {
      final pinned = _scroll.offset > 260;
      if (pinned != _pinned) setState(() => _pinned = pinned);
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scans = ref.watch(scansProvider);
    final text = Theme.of(context).textTheme;
    final hour = DateTime.now().hour;
    final greeting = hour < 12 ? 'Good morning' : (hour < 17 ? 'Good afternoon' : 'Good evening');

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const DemoBanner(),
            Expanded(
              child: Stack(
                children: [
                  ListView(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(greeting, style: text.titleMedium?.copyWith(color: text.bodySmall?.color)),
                                const BrandWordmark(fontSize: 28),
                              ],
                            ),
                          ),
                          Flexible(
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: BrandColors.leafLight.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.wifi_off_rounded, size: 16, color: accentText(Theme.of(context))),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      'Offline OK',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: text.labelMedium?.copyWith(fontWeight: FontWeight.w700),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      _ScanHero(onScan: () => startScan(context, ref)),
                      const SizedBox(height: 12),
                      const _ScanSteps(key: Key('scan-steps')),
                      const SizedBox(height: 24),
                      Text('Your crops', style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          for (final (crop, photo) in const [
                            (Crop.cassava, 'assets/tips/leaf.jpg'),
                            (Crop.maize, 'assets/tips/maize.jpg'),
                          ]) ...[
                            Expanded(
                              child: _CropCard(
                                key: Key('crop-${crop.label}'),
                                crop: crop,
                                photo: photo,
                                onTap: () => context.go('/library'),
                              ),
                            ),
                            if (crop == Crop.cassava) const SizedBox(width: 12),
                          ],
                        ],
                      ),
                      if (scans.isNotEmpty) ...[
                        const SizedBox(height: 24),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Recent checks',
                                style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                              ),
                            ),
                            TextButton(onPressed: () => context.go('/history'), child: const Text('See all')),
                          ],
                        ),
                        const SizedBox(height: 4),
                        SizedBox(
                          height: 176,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: scans.length.clamp(0, 6),
                            separatorBuilder: (_, _) => const SizedBox(width: 12),
                            itemBuilder: (_, i) => _RecentCard(scan: scans[i]),
                          ),
                        ),
                      ],
                      const SizedBox(height: 24),
                      _HelpCard(key: const Key('help-card'), onTap: () => context.push('/help')),
                    ],
                  ),
                  Positioned(
                    top: 8,
                    left: 0,
                    right: 0,
                    child: Center(
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 200),
                        transitionBuilder: (child, a) => FadeTransition(
                          opacity: a,
                          child: ScaleTransition(scale: Tween(begin: 0.9, end: 1.0).animate(a), child: child),
                        ),
                        child: _pinned
                            ? FilledButton.icon(
                                key: const Key('sticky-scan'),
                                style: FilledButton.styleFrom(
                                  backgroundColor: BrandColors.leaf,
                                  foregroundColor: BrandColors.ink,
                                  elevation: 6,
                                  shadowColor: Colors.black38,
                                ),
                                onPressed: () => startScan(context, ref),
                                icon: const Icon(Icons.document_scanner_rounded),
                                label: const Text('Scan now'),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ),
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

/// The main action: a real leaf photo with scan corners and one big button.
class _ScanHero extends StatelessWidget {
  const _ScanHero({required this.onScan});
  final VoidCallback onScan;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Material(
      key: const Key('scan-hero'),
      borderRadius: BorderRadius.circular(28),
      clipBehavior: Clip.antiAlias,
      color: BrandColors.ink,
      child: InkWell(
        onTap: onScan,
        // Grows with the text, so large system fonts never spill out of the card.
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 210),
          child: Stack(
            children: [
              Positioned.fill(child: Image.asset('assets/tips/leaf.jpg', fit: BoxFit.cover)),
              const Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [Color(0xEE00271D), Color(0x6600271D), Color(0x1100271D)],
                    ),
                  ),
                ),
              ),
              Positioned(
                right: 24,
                top: 28,
                bottom: 28,
                child: AspectRatio(aspectRatio: 1, child: CustomPaint(painter: _CornersPainter())),
              ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Is your crop sick?',
                      style: text.headlineSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 4),
                    Text('Photo a leaf. Get the answer.', style: text.bodyLarge?.copyWith(color: Colors.white70)),
                    const SizedBox(height: 40),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: BrandColors.leaf,
                        foregroundColor: BrandColors.ink,
                      ),
                      onPressed: onScan,
                      icon: const Icon(Icons.document_scanner_rounded),
                      label: const Text('Scan now'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// How it works, in three pictures: take a picture, see the problem, get medicine.
class _ScanSteps extends StatelessWidget {
  const _ScanSteps({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = accentText(Theme.of(context));
    Widget step(IconData icon, String words) => Expanded(
      child: Column(
        children: [
          CircleAvatar(
            radius: 28,
            backgroundColor: BrandColors.leafLight.withValues(alpha: 0.22),
            child: Icon(icon, color: accent, size: 30),
          ),
          const SizedBox(height: 6),
          Text(
            words,
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, height: 1.2),
          ),
        ],
      ),
    );
    final arrow = Padding(
      padding: const EdgeInsets.only(bottom: 26),
      child: Icon(Icons.chevron_right_rounded, color: scheme.outline),
    );
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          step(Icons.photo_camera_rounded, 'Take a picture'),
          arrow,
          step(Icons.troubleshoot_rounded, 'See the problem'),
          arrow,
          step(Icons.sanitizer_rounded, 'Get medicine'),
        ],
      ),
    );
  }
}

class _CornersPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = BrandColors.leafLight
      ..strokeWidth = 4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final a = size.width * 0.22, w = size.width, h = size.height;
    for (final (x, y, dx, dy) in [(0.0, 0.0, 1, 1), (w, 0.0, -1, 1), (0.0, h, 1, -1), (w, h, -1, -1)]) {
      canvas.drawLine(Offset(x, y), Offset(x + dx * a, y), p);
      canvas.drawLine(Offset(x, y), Offset(x, y + dy * a), p);
    }
  }

  @override
  bool shouldRepaint(_CornersPainter old) => false;
}

class _CropCard extends StatelessWidget {
  const _CropCard({super.key, required this.crop, required this.photo, required this.onTap});
  final Crop crop;
  final String photo;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 150,
          child: Stack(
            fit: StackFit.expand,
            children: [
              Image.asset(photo, fit: BoxFit.cover),
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.transparent, Color(0xCC000000)],
                    stops: [0.45, 1],
                  ),
                ),
              ),
              Positioned(
                left: 14,
                right: 14,
                bottom: 12,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        crop.label,
                        style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800),
                      ),
                    ),
                    const CircleAvatar(
                      radius: 15,
                      backgroundColor: Colors.white,
                      child: Icon(Icons.arrow_forward_rounded, size: 18, color: BrandColors.ink),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RecentCard extends StatelessWidget {
  const _RecentCard({required this.scan});
  final PlantResult scan;

  @override
  Widget build(BuildContext context) {
    final (label, colour, icon) = switch (scan.state) {
      VerdictState.healthy => ('Healthy', const Color(0xFF2E7D32), Icons.check_circle_rounded),
      VerdictState.notSure => ('Not sure', const Color(0xFF6D6D6D), Icons.help_rounded),
      _ => ('Problem', const Color(0xFFC62828), Icons.warning_rounded),
    };
    return SizedBox(
      width: 150,
      child: Material(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.push('/result/${scan.id}'),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 100,
                width: double.infinity,
                child: scan.imagePaths.isEmpty
                    ? const ColoredBox(
                        color: BrandColors.mint,
                        child: Icon(Icons.eco_rounded, color: BrandColors.leafDark),
                      )
                    : Image.file(
                        File(scan.imagePaths.first),
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const ColoredBox(color: BrandColors.mint),
                      ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
                child: Row(
                  children: [
                    Icon(icon, size: 16, color: colour),
                    const SizedBox(width: 4),
                    Text(
                      label,
                      style: TextStyle(color: colour, fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 2, 10, 0),
                child: Text(
                  '${scan.crop.label} · ${formatDate(scan.createdAt)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HelpCard extends StatelessWidget {
  const _HelpCard({super.key, required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFD6E8FF),
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              const CircleAvatar(
                radius: 26,
                backgroundColor: Colors.white,
                child: Icon(Icons.storefront_rounded, color: Color(0xFF0D47A1), size: 28),
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Find help near you',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Color(0xFF0B2545)),
                    ),
                    SizedBox(height: 2),
                    Text('Dealers, clean cuttings, extension offices', style: TextStyle(color: Color(0xFF0B2545))),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: Color(0xFF0B2545)),
            ],
          ),
        ),
      ),
    );
  }
}
