import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../domain/models.dart';
import '../providers.dart';
import '../theme.dart';
import '../widgets/brand.dart';
import '../widgets/common.dart';
import '../widgets/crop_chooser.dart';
import '../widgets/tool_tile.dart';
import 'history_screen.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scans = ref.watch(scansProvider);
    final settings = ref.read(settingsProvider.notifier);
    final text = Theme.of(context).textTheme;

    void startScan(Crop crop) => context.push(settings.guideDone ? '/capture/${crop.name}' : '/guide/${crop.name}');

    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          const DemoBanner(),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              children: [
                Row(children: [
                  const Expanded(child: BrandWordmark(fontSize: 30)),
                  IconButton.filledTonal(
                    tooltip: 'Settings',
                    onPressed: () => context.push('/settings'),
                    icon: const Icon(Icons.settings_rounded),
                  ),
                ]),
                const SizedBox(height: 4),
                Row(children: [
                  Icon(Icons.wifi_off_rounded, size: 16, color: accentText(Theme.of(context))),
                  const SizedBox(width: 6),
                  Flexible(child: Text('Works without internet', style: text.bodyMedium)),
                ]),
                const SectionTitle('Tools'),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: ToolTile(
                      icon: Icons.grass_rounded,
                      label: 'Check cassava',
                      circleColor: BrandColors.leafLight.withValues(alpha: 0.35),
                      onTap: () => startScan(Crop.cassava),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ToolTile(
                      icon: Icons.agriculture_rounded,
                      label: 'Check maize',
                      circleColor: const Color(0xFFFFE07A),
                      onTap: () => startScan(Crop.maize),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ToolTile(
                      icon: Icons.place_rounded,
                      label: 'Nearby help',
                      circleColor: const Color(0xFFD6E8FF),
                      onTap: () => context.go('/help'),
                    ),
                  ),
                ]),
                const SizedBox(height: 16),
                _HeroCard(onStart: () => showCropChooser(context, guideDone: settings.guideDone)),
                if (scans.isNotEmpty) ...[
                  const SectionTitle('Recent checks'),
                  for (final scan in scans.take(3))
                    Padding(padding: const EdgeInsets.only(bottom: 8), child: ScanTile(scan: scan)),
                ],
                const SizedBox(height: 16),
                const SupportCallButton(),
              ],
            ),
          ),
        ]),
      ),
    );
  }
}

/// Large green card inviting a check, like the reference apps' feature banner.
class _HeroCard extends StatelessWidget {
  const _HeroCard({required this.onStart});

  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1E7A3C), BrandColors.ink],
        ),
      ),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              'Is your crop sick?',
              style: text.titleLarge?.copyWith(color: Colors.white, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              'Take a clear photo of a sick leaf. Get an answer and what to do.',
              style: text.bodyMedium?.copyWith(color: Colors.white70),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: BrandColors.ink),
              onPressed: onStart,
              icon: const Icon(Icons.document_scanner_rounded),
              label: const Text('Start'),
            ),
          ]),
        ),
        const SizedBox(width: 12),
        Image.asset(BrandAssets.mark, width: 96, height: 96, color: Colors.white, colorBlendMode: BlendMode.srcIn),
      ]),
    );
  }
}
