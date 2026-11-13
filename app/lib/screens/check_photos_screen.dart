import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../data/services.dart';
import '../domain/models.dart';
import '../providers.dart';
import '../theme.dart';
import '../widgets/brand.dart';
import 'capture_screen.dart';

enum _Step {
  checking('Checking photos'),
  crop('Finding the crop'),
  problems('Looking for problems'),
  spots('Marking the spots');

  const _Step(this.label);
  final String label;
}

/// Shows each photo being scanned while the phone checks it, finds the crop,
/// looks for problems and marks where they are. Then opens the result.
class CheckPhotosScreen extends ConsumerStatefulWidget {
  const CheckPhotosScreen({super.key, required this.session});
  final CaptureSession session;

  @override
  ConsumerState<CheckPhotosScreen> createState() => _CheckPhotosScreenState();
}

class _CheckPhotosScreenState extends ConsumerState<CheckPhotosScreen> with SingleTickerProviderStateMixin {
  final Map<String, PhotoCheck> _checks = {};
  late final AnimationController _scan =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat(reverse: true);
  _Step _step = _Step.checking;
  String? _current;
  String? _error;

  @override
  void initState() {
    super.initState();
    _run();
  }

  @override
  void dispose() {
    _scan.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    final service = ref.read(diagnosisProvider);
    final scans = ref.read(scansProvider.notifier);
    final router = GoRouter.of(context);
    try {
      for (final path in widget.session.paths) {
        if (!mounted) return;
        setState(() => _current = path);
        final check = await service.checkPhoto(path);
        if (!mounted) return;
        setState(() => _checks[path] = check);
      }
      final accepted = [for (final p in widget.session.paths) if (_checks[p]?.status == PhotoStatus.accepted) p];
      if (accepted.isEmpty) {
        _scan.stop();
        setState(() => _current = null);
        return;
      }
      setState(() => _step = _Step.crop);
      await Future<void>.delayed(const Duration(milliseconds: 250));
      if (!mounted) return;
      setState(() => _step = _Step.problems);
      // Leaves of each crop are checked with that crop's model, so a mixed set of
      // photos gives one result per crop instead of ignoring the smaller group.
      final groups = <Crop, List<String>>{};
      for (final p in accepted) {
        groups.putIfAbsent(_checks[p]!.crop!, () => []).add(p);
      }
      final crops = groups.keys.toList()..sort((a, b) => groups[b]!.length.compareTo(groups[a]!.length));
      final groupId = crops.length > 1 ? DateTime.now().microsecondsSinceEpoch.toString() : null;
      final results = <PlantResult>[];
      for (final crop in crops) {
        var r = groupId == null
            ? await service.diagnose(groups[crop]!)
            : (await service.diagnose(groups[crop]!, crop: crop))
                .copy(id: '$groupId-${crop.name}', cropDetected: true, setAside: 0, groupId: groupId);
        if (!mounted) return;
        setState(() => _step = _Step.spots);
        r = await _markSpots(service, r);
        results.add(r);
      }
      for (final r in results.reversed) {
        scans.add(r);
      }
      final content = ref.read(contentProvider);
      // Not awaited: the permission question must not hold up the result.
      ref.read(remindersOnProvider.notifier).afterCheck(
            results,
            (id) => content.problemClass(id)?.name ?? id.replaceAll('_', ' '),
          );
      final result = results.first;
      router.pushReplacement('/result/${result.id}');
    } catch (error) {
      _scan.stop();
      if (mounted) setState(() => _error = 'The photos could not be checked. Try again.');
    }
  }

  /// Locates the problem on each leaf that shows one.
  Future<PlantResult> _markSpots(DiagnosisService service, PlantResult result) async {
    final problems = {for (final f in result.findings) f.classId};
    final leaves = <LeafReport>[];
    for (final leaf in result.leaves) {
      if (!problems.contains(leaf.label)) {
        leaves.add(leaf);
        continue;
      }
      if (mounted) setState(() => _current = leaf.path);
      leaves.add(leaf.withSpots(await service.locate(leaf.path, result.crop, leaf.label)));
    }
    return result.withLeaves(leaves);
  }

  @override
  Widget build(BuildContext context) {
    final paths = widget.session.paths;
    final done = _checks.length == paths.length;
    final allRejected = done && !_checks.values.any((c) => c.status == PhotoStatus.accepted);
    final text = Theme.of(context).textTheme;
    final shown = _current ?? (paths.isEmpty ? null : paths.first);
    return Scaffold(
      appBar: AppBar(title: Text(allRejected ? 'Photos not usable' : 'Analysing')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          if (shown != null)
            SizedBox(
              // Big, but leaving room below for the steps.
              height: (MediaQuery.sizeOf(context).height * 0.4).clamp(160.0, 420.0),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(28),
                child: Stack(fit: StackFit.expand, children: [
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    child: _Photo(key: ValueKey(shown), path: shown),
                  ),
                  if (!allRejected && _error == null)
                    AnimatedBuilder(
                      animation: _scan,
                      builder: (context, _) => CustomPaint(painter: _ScanPainter(_scan.value)),
                    ),
                ]),
              ),
            ),
          const SizedBox(height: 14),
          SizedBox(
            height: 64,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: paths.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (_, i) => _Thumb(path: paths[i], check: _checks[paths[i]], active: paths[i] == _current),
            ),
          ),
          const SizedBox(height: 8),
          for (final path in paths)
            if (_checks[path] case final check?)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(children: [
                  Icon(
                    check.status == PhotoStatus.accepted ? Icons.check_circle_rounded : Icons.error_rounded,
                    size: 18,
                    color: check.status == PhotoStatus.accepted ? accentText(Theme.of(context)) : Colors.orange,
                  ),
                  const SizedBox(width: 6),
                  Text('Photo ${paths.indexOf(path) + 1}: ', style: text.bodyMedium),
                  Expanded(child: Text(_label(check), style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600))),
                ]),
              ),
          const SizedBox(height: 18),
          if (!allRejected)
            Card(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Column(children: [for (final step in _Step.values) _StepRow(step: step, current: _step)]),
              ),
            ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ],
          if (allRejected) ...[
            const SizedBox(height: 12),
            const Text('None of the photos could be used. Please retake them.'),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () => context.pushReplacement('/capture'),
              child: const Text('Retake photos'),
            ),
          ],
        ],
      ),
    );
  }
}

/// "Maize leaf" for accepted photos, otherwise the reason it was not used.
String _label(PhotoCheck? check) {
  if (check == null) return 'Checking...';
  if (check.status == PhotoStatus.accepted && check.crop != null) return '${check.crop!.label} leaf';
  return check.status.message;
}

class _StepRow extends StatelessWidget {
  const _StepRow({required this.step, required this.current});
  final _Step step;
  final _Step current;

  @override
  Widget build(BuildContext context) {
    final done = step.index < current.index;
    final active = step == current;
    final accent = accentText(Theme.of(context));
    return ListTile(
      dense: true,
      leading: SizedBox(
        width: 28,
        height: 28,
        child: done
            ? Icon(Icons.check_circle_rounded, color: accent)
            : active
                ? Padding(
                    padding: const EdgeInsets.all(4),
                    child: CircularProgressIndicator(strokeWidth: 3, color: accent),
                  )
                : Icon(Icons.radio_button_unchecked_rounded, color: Theme.of(context).colorScheme.outlineVariant),
      ),
      title: Text(
        step.label,
        style: TextStyle(
          fontSize: 16,
          fontWeight: active ? FontWeight.w800 : FontWeight.w500,
          color: done || active ? null : Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _Photo extends StatelessWidget {
  const _Photo({super.key, required this.path});
  final String path;

  @override
  Widget build(BuildContext context) => Image.file(
        File(path),
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => const ColoredBox(
          color: BrandColors.ink,
          child: Center(child: Icon(Icons.eco_rounded, color: Colors.white54, size: 64)),
        ),
      );
}

class _Thumb extends StatelessWidget {
  const _Thumb({required this.path, required this.check, required this.active});
  final String path;
  final PhotoCheck? check;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final ok = check?.status == PhotoStatus.accepted;
    return Stack(clipBehavior: Clip.none, children: [
      AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: 64,
        height: 64,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: active ? BrandColors.leaf : Colors.transparent, width: 3),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(13),
          child: Opacity(opacity: check == null || ok ? 1 : 0.45, child: _Photo(path: path)),
        ),
      ),
      if (check != null)
        Positioned(
          right: -4,
          bottom: -4,
          child: CircleAvatar(
            radius: 11,
            backgroundColor: ok ? BrandColors.leaf : Colors.orange,
            child: Icon(ok ? Icons.check_rounded : Icons.close_rounded, size: 14, color: Colors.white),
          ),
        ),
    ]);
  }
}

/// A green band sweeping over the photo being checked.
class _ScanPainter extends CustomPainter {
  _ScanPainter(this.progress);
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height * progress;
    final glow = Rect.fromLTWH(0, y - 60, size.width, 60);
    canvas.drawRect(
      glow,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [BrandColors.leafLight.withValues(alpha: 0), BrandColors.leafLight.withValues(alpha: 0.45)],
        ).createShader(glow),
    );
    canvas.drawLine(Offset(0, y), Offset(size.width, y), Paint()
      ..color = BrandColors.leafLight
      ..strokeWidth = 3);
  }

  @override
  bool shouldRepaint(_ScanPainter old) => old.progress != progress;
}
