import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../domain/models.dart';
import '../providers.dart';
import '../theme.dart';
import '../widgets/brand.dart';
import '../widgets/common.dart';
import '../widgets/spot_overlay.dart';

/// Result of one plant check, top to bottom: the photos with the problem marked,
/// which crop was found, what was found, what to do now and where to get help.
class ResultScreen extends ConsumerWidget {
  const ResultScreen({super.key, required this.scanId});
  final String scanId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(scansProvider);
    final scan = ref.read(scansProvider.notifier).byId(scanId);
    if (scan == null) {
      return Scaffold(appBar: AppBar(), body: const Center(child: Text('This check no longer exists.')));
    }
    final content = ref.watch(contentProvider);
    final text = Theme.of(context).textTheme;
    String nameOf(String classId) => content.problemClass(classId)?.name ?? classId.replaceAll('_', ' ');

    final top = scan.findings.isEmpty ? null : scan.findings.first;
    final topProblem = top == null ? null : content.problemClass(top.classId);
    final advice = top == null ? null : content.advice(top.classId);
    final referral = topProblem?.referralType ?? PlaceType.extensionOffice;

    return Scaffold(
      appBar: AppBar(title: Text('${scan.crop.label} result')),
      body: Column(children: [
        const DemoBanner(),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
            children: [
              _MarkedPhotos(scan: scan, nameOf: nameOf),
              const SizedBox(height: 12),
              _CropNote(scan: scan),
              const SizedBox(height: 8),
              ...switch (scan.state) {
                VerdictState.problemFound || VerdictState.weakEvidence => [
                    const SectionTitle('What we found'),
                    if (scan.state == VerdictState.weakEvidence)
                      const _Note(
                        icon: Icons.info_outline_rounded,
                        text: 'Based on few leaves. Add more leaves from the same plant for a stronger answer.',
                      ),
                    for (final finding in scan.findings)
                      _FindingCard(finding: finding, scan: scan, problem: content.problemClass(finding.classId), name: nameOf(finding.classId)),
                    const SectionTitle('What to do now'),
                    if (advice == null)
                      const Text('Advice for this problem is not available. Ask your nearest extension office.')
                    else ...[
                      BulletList(advice.stepsNow, numbered: true),
                      if (!advice.reviewed)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text('Not yet checked by an agronomist',
                              style: text.bodySmall?.copyWith(fontStyle: FontStyle.italic)),
                        ),
                    ],
                    const SizedBox(height: 12),
                    const _Note(
                      icon: Icons.medication_outlined,
                      text: 'Medicine: Ask a certified dealer for an approved product for this problem, '
                          'and follow the label exactly.',
                    ),
                    const SectionTitle('Get help'),
                    Wrap(spacing: 10, runSpacing: 10, children: [
                      FilledButton.icon(
                        onPressed: () => context.push('/nearby/${referral.code}'),
                        icon: const Icon(Icons.place_rounded),
                        label: Text(referral.action),
                      ),
                      if (top != null)
                        OutlinedButton(
                          onPressed: () => context.push('/advice/${top.classId}'),
                          child: const Text('Full advice'),
                        ),
                      if (scan.state == VerdictState.weakEvidence)
                        OutlinedButton(onPressed: () => context.push('/capture'), child: const Text('Add more leaves')),
                    ]),
                  ],
                VerdictState.healthy => [
                    Card(
                      child: ListTile(
                        leading: Icon(Icons.check_circle_rounded, color: accentText(Theme.of(context)), size: 40),
                        title: Text('Looks healthy', style: text.titleLarge),
                        subtitle: Text('Based on ${scan.acceptedLeaves} leaves. Keep checking your plants regularly.'),
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton(onPressed: () => context.go('/home'), child: const Text('Check another plant')),
                  ],
                VerdictState.notSure => [
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('We are not sure', style: text.titleLarge),
                          const SizedBox(height: 8),
                          const BulletList([
                            'The problem may be one this app does not know yet.',
                            'The photos may be unclear.',
                            'Try again with clear photos of 6 leaves in daylight.',
                          ]),
                        ]),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      FilledButton(onPressed: () => context.push('/capture'), child: const Text('Retake photos')),
                      OutlinedButton(
                        onPressed: () => context.push('/nearby/${PlaceType.extensionOffice.code}'),
                        child: const Text('Find help'),
                      ),
                      const SupportCallButton(),
                    ]),
                  ],
              },
              const SizedBox(height: 20),
              Text('Checked ${formatDate(scan.createdAt)} · model ${scan.modelVersion}', style: text.bodySmall),
            ],
          ),
        ),
      ]),
    );
  }
}

/// Swipeable photos. Leaves with a problem show a marker on each spot the model used.
class _MarkedPhotos extends StatefulWidget {
  const _MarkedPhotos({required this.scan, required this.nameOf});
  final PlantResult scan;
  final String Function(String) nameOf;

  @override
  State<_MarkedPhotos> createState() => _MarkedPhotosState();
}

class _MarkedPhotosState extends State<_MarkedPhotos> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final scan = widget.scan;
    final leaves = scan.leaves.isNotEmpty
        ? scan.leaves
        : [for (final p in scan.imagePaths) LeafReport(path: p, label: '', score: 0)];
    if (leaves.isEmpty) return const SizedBox.shrink();
    final problems = {for (final f in scan.findings) f.classId};
    final height = (MediaQuery.sizeOf(context).height * 0.42).clamp(200.0, 460.0);
    final leaf = leaves[_page.clamp(0, leaves.length - 1)];
    final text = Theme.of(context).textTheme;
    final caption = leaf.label.isEmpty
        ? null
        : problems.contains(leaf.label)
            ? '${widget.nameOf(leaf.label)} · ${(leaf.score * 100).round()}% sure'
            : 'No problem found on this leaf';
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SizedBox(
        height: height,
        child: PageView.builder(
          itemCount: leaves.length,
          onPageChanged: (page) => setState(() => _page = page),
          itemBuilder: (context, i) {
            final l = leaves[i];
            final marked = problems.contains(l.label);
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(28),
                child: MarkedPhoto(
                  path: l.path,
                  spots: l.spots,
                  label: marked ? widget.nameOf(l.label) : null,
                  keyPrefix: 'spot-$i',
                  onInfo: () => context.push('/advice/${l.label}'),
                ),
              ),
            );
          },
        ),
      ),
      const SizedBox(height: 10),
      Row(children: [
        Text('Photo ${_page + 1} of ${leaves.length}', style: text.labelLarge),
        const Spacer(),
        for (var i = 0; i < leaves.length; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            margin: const EdgeInsets.only(left: 4),
            width: i == _page ? 18 : 7,
            height: 7,
            decoration: BoxDecoration(
              color: i == _page ? accentText(Theme.of(context)) : Theme.of(context).colorScheme.outlineVariant,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
      ]),
      if (caption != null) ...[
        const SizedBox(height: 4),
        Text(caption, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
      ],
    ]);
  }
}

class _FindingCard extends StatelessWidget {
  const _FindingCard({required this.finding, required this.scan, required this.problem, required this.name});
  final Finding finding;
  final PlantResult scan;
  final ProblemClass? problem;
  final String name;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              CircleAvatar(
                backgroundColor: problem?.kind == ClassKind.pest ? const Color(0xFFFFE0B2) : const Color(0xFFFFCDD2),
                child: Icon(
                  problem?.kind == ClassKind.pest ? Icons.pest_control_rounded : Icons.coronavirus_outlined,
                  color: BrandColors.ink,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(name, style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800))),
            ]),
            if (problem?.technicalName != null)
              Padding(padding: const EdgeInsets.only(top: 4), child: Text(problem!.technicalName!, style: text.bodySmall)),
            const SizedBox(height: 8),
            Text(finding.certainty.label, style: text.titleMedium),
            Text('Seen on ${finding.leafCount} of ${scan.acceptedLeaves} leaves'),
            if (finding.experimental)
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text('This check is still being tested.', style: TextStyle(fontStyle: FontStyle.italic)),
              ),
          ]),
        ),
      ),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: BrandColors.leafLight.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: accentText(Theme.of(context))),
          const SizedBox(width: 10),
          Expanded(child: Text(text)),
        ]),
      );
}

class _CropNote extends ConsumerStatefulWidget {
  const _CropNote({required this.scan});
  final PlantResult scan;

  @override
  ConsumerState<_CropNote> createState() => _CropNoteState();
}

class _CropNoteState extends ConsumerState<_CropNote> {
  bool _busy = false;

  /// Re-runs with [crop], or detects the crop again when [crop] is null.
  Future<void> _recheck(Crop? crop) async {
    // Read before awaiting, so the result is saved even if the farmer leaves this screen.
    final engine = ref.read(diagnosisProvider);
    final scans = ref.read(scansProvider.notifier);
    setState(() => _busy = true);
    try {
      final result = await engine.diagnose(widget.scan.imagePaths, crop: crop);
      scans.replace(widget.scan.id, result);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('The check could not be redone.')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scan = widget.scan;
    final other = Crop.values.firstWhere((c) => c != scan.crop);
    final text = Theme.of(context).textTheme;
    final hadLeaves = scan.acceptedLeaves + scan.setAside > 0;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (scan.cropDetected) Text('Crop found automatically', style: text.bodyMedium),
      if (scan.setAside > 0)
        Text(
          '${scan.setAside} ${scan.setAside == 1 ? 'photo' : 'photos'} looked like '
          '${other.label.toLowerCase()} and ${scan.setAside == 1 ? 'was' : 'were'} not used.',
          style: text.bodyMedium,
        ),
      if (hadLeaves)
        TextButton.icon(
          // After a correction, the way back is the automatic answer, not a second correction.
          onPressed: _busy ? null : () => _recheck(scan.cropDetected ? other : null),
          icon: _busy
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.swap_horiz_rounded),
          label: Text(scan.cropDetected
              ? 'Not ${scan.crop.label.toLowerCase()}? Check as ${other.label.toLowerCase()}'
              : 'Find the crop automatically'),
        ),
    ]);
  }
}
