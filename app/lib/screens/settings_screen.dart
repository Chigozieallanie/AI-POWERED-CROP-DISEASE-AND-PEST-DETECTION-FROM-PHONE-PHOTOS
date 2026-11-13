import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../providers.dart';
import '../theme.dart';
import '../widgets/brand.dart';
import 'history_screen.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sharing = ref.watch(settingsProvider);
    final engine = ref.watch(diagnosisProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          const _OrganisationsCard(),
          const SizedBox(height: 20),
          Card(
            child: Column(children: [
              const _Row(icon: Icons.translate_rounded, title: 'Language', value: 'English'),
              const _Divider(),
              _Row(
                icon: Icons.photo_library_rounded,
                title: 'Share photos to improve the app',
                subtitle: 'Location is removed before any photo is sent.',
                trailing: Switch(
                  key: const Key('sharing-switch'),
                  value: sharing,
                  onChanged: (value) => ref.read(settingsProvider.notifier).setSharing(value),
                ),
              ),
              const _Divider(),
              _Row(
                icon: Icons.notifications_active_rounded,
                title: 'Reminders',
                subtitle: 'Check again after a problem, and every 2 weeks.',
                trailing: Switch(
                  key: const Key('reminders-switch'),
                  value: ref.watch(remindersOnProvider),
                  onChanged: (value) => ref.read(remindersOnProvider.notifier).set(value),
                ),
              ),
              const _Divider(),
              _Row(
                icon: Icons.system_update_rounded,
                title: 'Check for updates',
                subtitle: engine.isDemo ? 'Models: demo' : 'Models installed',
                onTap: () => ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Updates will be available when the server is online.')),
                ),
              ),
              const _Divider(),
              _Row(
                icon: Icons.delete_outline_rounded,
                title: 'Delete all my data',
                onTap: () async {
                  if (await confirmDelete(context, 'Delete all your checks and photos?')) {
                    ref.read(scansProvider.notifier).deleteAll();
                  }
                },
              ),
              const _Divider(),
              _Row(
                icon: Icons.info_outline_rounded,
                title: 'About PlatCare',
                onTap: () => showAboutDialog(
                  context: context,
                  applicationName: 'PlatCare',
                  applicationVersion: '0.1.0',
                  applicationIcon: Image.asset(BrandAssets.mark, width: 48, height: 48),
                  children: const [
                    Text('This app can be wrong. It does not replace an extension officer. '
                        'Photos and location stay on your phone unless you choose to share photos.'),
                  ],
                ),
              ),
            ]),
          ),
        ],
      ),
    );
  }
}

/// The only place the paid tier appears. Farmers never see upgrade prompts.
class _OrganisationsCard extends StatelessWidget {
  const _OrganisationsCard();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: BrandColors.leafLight.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(28),
      ),
      child: Row(children: [
        Image.asset(BrandAssets.mark, width: 84, height: 84),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('For organisations',
                style: text.titleLarge?.copyWith(color: accentText(Theme.of(context)), fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text('Farmer records, scan sync and reports for your team', style: text.bodyMedium),
            const SizedBox(height: 10),
            FilledButton(onPressed: () => context.push('/organisations'), child: const Text('Learn more')),
          ]),
        ),
      ]),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.title, this.subtitle, this.value, this.trailing, this.onTap});

  final IconData icon;
  final String title;
  final String? subtitle;
  final String? value;
  final Widget? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      leading: CircleAvatar(
        radius: 22,
        backgroundColor: BrandColors.mint,
        child: Icon(icon, color: BrandColors.ink),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing: trailing ??
          Row(mainAxisSize: MainAxisSize.min, children: [
            if (value != null) Text(value!),
            const Icon(Icons.chevron_right_rounded),
          ]),
      onTap: onTap,
    );
  }
}

class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) => const Divider(height: 1, indent: 76, endIndent: 16);
}
