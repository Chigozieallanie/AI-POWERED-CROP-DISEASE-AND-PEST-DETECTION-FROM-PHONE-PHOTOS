import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../domain/models.dart';
import '../theme.dart';
import 'brand.dart';

/// What to spray, shown with symbols: a clear "no spray cures this" for viruses,
/// natural options, the ingredients to ask the dealer for, and the sources.
class MedicineCard extends StatelessWidget {
  const MedicineCard({super.key, required this.medicine});
  final Medicine? medicine;

  @override
  Widget build(BuildContext context) {
    final m = medicine;
    final text = Theme.of(context).textTheme;
    final accent = accentText(Theme.of(context));
    // A Material surface, so the sources list's tap ripples show on the tinted card.
    return Material(
      color: BrandColors.leafLight.withValues(alpha: 0.16),
      borderRadius: BorderRadius.circular(24),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.medication_rounded, color: accent),
                const SizedBox(width: 8),
                Text(
                  'Medicine',
                  style: text.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (m != null && m.noCure)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFEBEE),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.block_rounded,
                      color: Color(0xFFC62828),
                      size: 30,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'No spray cures this',
                            style: TextStyle(
                              color: Color(0xFFB71C1C),
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          if (m.note != null)
                            Text(
                              m.note!,
                              style: const TextStyle(color: Color(0xFF5D1010)),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            if (m != null && m.natural.isNotEmpty) ...[
              const SizedBox(height: 12),
              _Heading(icon: Icons.eco_rounded, text: 'Natural · try first'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final n in m.natural)
                    Chip(
                      avatar: const Icon(Icons.spa_rounded, size: 18),
                      label: Text(n),
                    ),
                ],
              ),
            ],
            if (m != null && m.chemical.isNotEmpty) ...[
              const SizedBox(height: 12),
              _Heading(
                icon: Icons.storefront_rounded,
                text: 'Ask the dealer for',
              ),
              for (final c in m.chemical)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.water_drop_rounded, size: 20, color: accent),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              c.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 16,
                              ),
                            ),
                            if (c.note.isNotEmpty)
                              Text(c.note, style: text.bodySmall),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
            if (m != null && !m.noCure && m.note != null) ...[
              const SizedBox(height: 6),
              Text(m.note!, style: text.bodyMedium),
            ],
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Symbol(
                  icon: Icons.verified_rounded,
                  words: 'Approved medicine',
                ),
                _Symbol(icon: Icons.menu_book_rounded, words: 'Read the label'),
                _Symbol(icon: Icons.masks_rounded, words: 'Wear protection'),
              ],
            ),
            if (m != null && m.sources.isNotEmpty)
              Theme(
                data: Theme.of(context)
                    .copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: Text(
                    'Sources (${m.sources.length})',
                    style: text.labelLarge,
                  ),
                  children: [
                    for (final s in m.sources)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        leading: const Icon(Icons.link_rounded),
                        title: Text(s.title),
                        onTap: () => launchUrl(
                          Uri.parse(s.url),
                          mode: LaunchMode.externalApplication,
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

class _Heading extends StatelessWidget {
  const _Heading({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      children: [
        Icon(icon, size: 18, color: accentText(Theme.of(context))),
        const SizedBox(width: 6),
        Text(text, style: const TextStyle(fontWeight: FontWeight.w800)),
      ],
    ),
  );
}

class _Symbol extends StatelessWidget {
  const _Symbol({required this.icon, required this.words});
  final IconData icon;
  final String words;

  @override
  Widget build(BuildContext context) => Expanded(
    child: Column(
      children: [
        CircleAvatar(
          radius: 24,
          backgroundColor: Theme.of(context).colorScheme.surface,
          child: Icon(icon, color: accentText(Theme.of(context)), size: 26),
        ),
        const SizedBox(height: 6),
        Text(
          words,
          textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
        ),
      ],
    ),
  );
}
