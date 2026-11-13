import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../domain/models.dart';
import '../providers.dart';
import '../theme.dart';
import '../widgets/brand.dart';
import '../widgets/common.dart';
import '../widgets/spot_overlay.dart';
import '../widgets/step_icons.dart';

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

    // One main action and one secondary, fixed at the bottom so they are always in reach.
    final (primary, secondary) = switch (scan.state) {
      VerdictState.problemFound || VerdictState.weakEvidence => (
          (Icons.place_rounded, referral.action, () => context.push('/nearby/${referral.code}')),
          top == null
              ? null
              : (Icons.menu_book_rounded, 'Full advice', () => context.push('/advice/${top.classId}')),
        ),
      VerdictState.healthy => (
          (Icons.document_scanner_rounded, 'Check another plant', () => context.push('/capture')),
          (Icons.home_rounded, 'Home', () => context.go('/home')),
        ),
      VerdictState.notSure => (
          (Icons.add_a_photo_rounded, 'Retake photos', () => context.push('/capture')),
          (
            Icons.place_rounded,
            'Find help',
            () => context.push('/nearby/${PlaceType.extensionOffice.code}'),
          ),
        ),
    };

    return Scaffold(
      appBar: AppBar(title: Text('${scan.crop.label} result')),
      bottomNavigationBar: _ActionBar(key: const Key('result-actions'), primary: primary, secondary: secondary),
      body: Column(children: [
        const DemoBanner(),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
            children: [
              if (scan.groupId != null) ...[
                _CropSwitch(key: const Key('crop-switch'), current: scan, results: ref.read(scansProvider.notifier).group(scan.groupId!)),
                const SizedBox(height: 12),
              ],
              _MarkedPhotos(scan: scan, nameOf: nameOf),
              const SizedBox(height: 12),
              if (scan.groupId == null) _CropNote(scan: scan),
              const SizedBox(height: 8),
              ...switch (scan.state) {
                VerdictState.problemFound || VerdictState.weakEvidence => [
                    if (top != null)
                      _DiagnosisCard(
                        key: const Key('diagnosis-card'),
                        finding: top,
                        scan: scan,
                        problem: topProblem,
                        name: nameOf(top.classId),
                      ),
                    if (scan.findings.length > 1) ...[
                      const SizedBox(height: 12),
                      Text('Also found', style: text.labelLarge),
                      const SizedBox(height: 6),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        for (final other in scan.findings.skip(1))
                          ActionChip(
                            avatar: const Icon(Icons.add_circle_outline_rounded, size: 18),
                            label: Text('${nameOf(other.classId)} · ${other.leafCount} '
                                '${other.leafCount == 1 ? 'leaf' : 'leaves'}'),
                            onPressed: () => context.push('/advice/${other.classId}'),
                          ),
                      ]),
                    ],
                    if (scan.state == VerdictState.weakEvidence) ...[
                      const SizedBox(height: 12),
                      const _Note(
                        icon: Icons.info_outline_rounded,
                        text: 'Based on few leaves. Add more leaves from the same plant for a stronger answer.',
                      ),
                    ],
                    const SizedBox(height: 20),
                    if (advice == null)
                      const _Note(
                        icon: Icons.support_agent_rounded,
                        text: 'Advice for this problem is not available. Ask your nearest extension office.',
                      )
                    else
                      _AdviceTabs(advice: advice),
                    const SizedBox(height: 16),
                    const _MedicineCard(key: Key('medicine-card')),
                    if (scan.state == VerdictState.weakEvidence) ...[
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: () => context.push('/capture'),
                        icon: const Icon(Icons.add_a_photo_outlined),
                        label: const Text('Add more leaves'),
                      ),
                    ],
                  ],
                VerdictState.healthy => [
                    Card(
                      child: ListTile(
                        leading: Icon(Icons.check_circle_rounded, color: accentText(Theme.of(context)), size: 40),
                        title: Text('Looks healthy', style: text.titleLarge),
                        subtitle: Text('Based on ${scan.acceptedLeaves} leaves. Keep checking your plants regularly.'),
                      ),
                    ),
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
                    const SupportCallButton(),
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

/// The main answer: name, how sure (as a ring), and how many leaves showed it.
class _DiagnosisCard extends StatelessWidget {
  const _DiagnosisCard({super.key, required this.finding, required this.scan, required this.problem, required this.name});
  final Finding finding;
  final PlantResult scan;
  final ProblemClass? problem;
  final String name;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final pest = problem?.kind == ClassKind.pest;
    final scores = [for (final l in scan.leaves) if (l.label == finding.classId) l.score];
    final sure = scores.isEmpty ? null : scores.reduce((a, b) => a + b) / scores.length;
    final certainty = switch (finding.certainty) {
      Certainty.weak => 'Possible',
      Certainty.likely => 'Likely',
      Certainty.veryLikely => 'Very likely',
    };
    final accent = accentText(Theme.of(context));
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: pest ? const Color(0xFFFFE0B2) : const Color(0xFFFFCDD2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(pest ? Icons.pest_control_rounded : Icons.coronavirus_outlined, size: 16, color: BrandColors.ink),
                    const SizedBox(width: 4),
                    Text(pest ? 'Pest' : 'Disease',
                        style: const TextStyle(color: BrandColors.ink, fontWeight: FontWeight.w700)),
                  ]),
                ),
                const SizedBox(height: 8),
                Text(name, style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
                if (problem?.technicalName != null)
                  Text(problem!.technicalName!, style: text.bodySmall?.copyWith(fontStyle: FontStyle.italic)),
              ]),
            ),
            if (sure != null)
              SizedBox(
                width: 84,
                height: 84,
                child: Stack(alignment: Alignment.center, children: [
                  SizedBox.expand(
                    child: CircularProgressIndicator(
                      value: sure,
                      strokeWidth: 8,
                      strokeCap: StrokeCap.round,
                      color: accent,
                      backgroundColor: accent.withValues(alpha: 0.15),
                    ),
                  ),
                  Column(mainAxisSize: MainAxisSize.min, children: [
                    Text('${(sure * 100).round()}%', style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                    Text('sure', style: text.labelSmall),
                  ]),
                ]),
              ),
          ]),
          const SizedBox(height: 14),
          Row(children: [
            Text(certainty, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: accent)),
            const Spacer(),
            for (var i = 0; i < scan.acceptedLeaves; i++)
              Padding(
                padding: const EdgeInsets.only(left: 3),
                child: Icon(
                  Icons.eco_rounded,
                  key: Key(i < finding.leafCount ? 'leaf-dot-on' : 'leaf-dot-off'),
                  size: 20,
                  color: i < finding.leafCount ? accent : Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
          ]),
          Text('Seen on ${finding.leafCount} of ${scan.acceptedLeaves} leaves', style: text.bodySmall),
          if (finding.experimental)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('This check is still being tested.',
                  style: text.bodySmall?.copyWith(fontStyle: FontStyle.italic)),
            ),
        ]),
      ),
    );
  }
}

/// Treatment, prevention and safety as tabs of numbered step cards.
class _AdviceTabs extends StatefulWidget {
  const _AdviceTabs({required this.advice});
  final Advice advice;

  @override
  State<_AdviceTabs> createState() => _AdviceTabsState();
}

class _AdviceTabsState extends State<_AdviceTabs> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final advice = widget.advice;
    final tabs = [
      ('Treatment', Icons.healing_rounded, advice.stepsNow),
      ('Prevention', Icons.shield_outlined, advice.prevention),
      ('Safety', Icons.health_and_safety_outlined, [...advice.safety, ...advice.doNot]),
    ].where((t) => t.$3.isNotEmpty).toList();
    if (tabs.isEmpty) return const SizedBox.shrink();
    final current = tabs[_tab.clamp(0, tabs.length - 1)];
    final accent = accentText(Theme.of(context));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SegmentedButton<int>(
        showSelectedIcon: false,
        segments: [for (var i = 0; i < tabs.length; i++) ButtonSegment(value: i, label: Text(tabs[i].$1))],
        selected: {_tab.clamp(0, tabs.length - 1)},
        onSelectionChanged: (v) => setState(() => _tab = v.first),
      ),
      const SizedBox(height: 12),
      for (var i = 0; i < current.$3.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Stack(clipBehavior: Clip.none, children: [
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: accent.withValues(alpha: 0.14),
                    child: Icon(stepIcon(current.$3[i]), color: accent, size: 26),
                  ),
                  Positioned(
                    left: -4,
                    top: -4,
                    child: CircleAvatar(
                      key: Key('step-${i + 1}'),
                      radius: 11,
                      backgroundColor: accent,
                      child: Text('${i + 1}',
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.onPrimary,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          )),
                    ),
                  ),
                ]),
                const SizedBox(width: 14),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(current.$3[i], style: const TextStyle(fontSize: 16, height: 1.4)),
                  ),
                ),
              ]),
            ),
          ),
        ),
      if (!advice.reviewed)
        Text('Not yet checked by an agronomist',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(fontStyle: FontStyle.italic)),
    ]);
  }
}

/// Medicine as three symbols with two words each, instead of a sentence.
class _MedicineCard extends StatelessWidget {
  const _MedicineCard({super.key});

  @override
  Widget build(BuildContext context) {
    final accent = accentText(Theme.of(context));
    Widget tile(IconData icon, String words) => Expanded(
          child: Column(children: [
            CircleAvatar(
              radius: 26,
              backgroundColor: Theme.of(context).colorScheme.surface,
              child: Icon(icon, color: accent, size: 28),
            ),
            const SizedBox(height: 6),
            Text(words, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700)),
          ]),
        );
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
      decoration: BoxDecoration(
        color: BrandColors.leafLight.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 12),
          child: Text('Medicine', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
        ),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          tile(Icons.medication_rounded, 'Approved medicine'),
          tile(Icons.storefront_rounded, 'From a dealer'),
          tile(Icons.menu_book_rounded, 'Read the label'),
        ]),
      ]),
    );
  }
}

/// Main and secondary actions side by side, fixed above the system bar.
class _ActionBar extends StatelessWidget {
  const _ActionBar({super.key, required this.primary, this.secondary});
  final (IconData, String, VoidCallback) primary;
  final (IconData, String, VoidCallback)? secondary;

  @override
  Widget build(BuildContext context) {
    final second = secondary;
    return Material(
      color: Theme.of(context).colorScheme.surface,
      elevation: 8,
      shadowColor: Colors.black26,
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        child: Row(children: [
          Expanded(
            flex: 3,
            child: FilledButton.icon(
              onPressed: primary.$3,
              icon: Icon(primary.$1),
              label: Text(primary.$2, maxLines: 2, textAlign: TextAlign.center),
            ),
          ),
          if (second != null) ...[
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: OutlinedButton.icon(
                onPressed: second.$3,
                icon: Icon(second.$1),
                label: Text(second.$2, maxLines: 2, textAlign: TextAlign.center),
              ),
            ),
          ],
        ]),
      ),
    );
  }
}

/// One chip per crop when a check had leaves of more than one crop.
class _CropSwitch extends StatelessWidget {
  const _CropSwitch({super.key, required this.current, required this.results});
  final PlantResult current;
  final List<PlantResult> results;

  @override
  Widget build(BuildContext context) {
    final accent = accentText(Theme.of(context));
    return Wrap(spacing: 8, runSpacing: 8, children: [
      for (final r in results)
        ChoiceChip(
          selected: r.id == current.id,
          showCheckmark: false,
          avatar: Icon(r.crop == Crop.cassava ? Icons.grass_rounded : Icons.agriculture_rounded,
              color: r.id == current.id ? accent : null),
          label: Text('${r.crop.label} · ${r.imagePaths.length} ${r.imagePaths.length == 1 ? 'photo' : 'photos'}'),
          onSelected: (_) {
            if (r.id != current.id) context.pushReplacement('/result/${r.id}');
          },
        ),
    ]);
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
