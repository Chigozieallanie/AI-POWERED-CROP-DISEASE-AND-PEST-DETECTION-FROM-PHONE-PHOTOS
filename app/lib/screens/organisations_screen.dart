import 'package:flutter/material.dart';

import '../theme.dart';
import '../widgets/brand.dart';

/// Explains the worker tools. Replaced by sign-in and plans in the paid-tier plan.
class OrganisationsScreen extends StatelessWidget {
  const OrganisationsScreen({super.key});

  static const _features = [
    (Icons.people_alt_rounded, 'Farmer records', 'Keep each farmer and their crop checks in one place.'),
    (Icons.sync_rounded, 'Scan sync', 'Checks made offline are saved to your organisation when online.'),
    (Icons.bar_chart_rounded, 'Reports', 'See which problems are spreading, by village, and export to a spreadsheet.'),
  ];

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final accent = accentText(Theme.of(context));
    return Scaffold(
      appBar: AppBar(title: const Text('For organisations')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          Text(
            'For NGOs, co-operatives and agro-dealers whose field workers support farmers. '
            'Farmers always use PlatCare for free.',
            style: text.bodyLarge,
          ),
          const SizedBox(height: 20),
          Card(
            child: Column(children: [
              for (final (icon, title, body) in _features)
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  leading: CircleAvatar(
                    backgroundColor: BrandColors.leafLight.withValues(alpha: 0.3),
                    child: Icon(icon, color: accent),
                  ),
                  title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(body),
                ),
            ]),
          ),
          const SizedBox(height: 20),
          Text('Plans are paid monthly in UGX by mobile money.', style: text.bodyMedium),
          const SizedBox(height: 8),
          Text(
            'Sign-in for organisation workers is coming soon.',
            style: text.titleMedium?.copyWith(color: accent, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}
