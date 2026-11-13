import 'package:flutter/material.dart';

import '../theme.dart';
import 'brand.dart';

class _Tab {
  const _Tab(this.icon, this.label);
  final IconData icon;
  final String label;
}

const _tabs = [
  _Tab(Icons.home_rounded, 'Home'),
  _Tab(Icons.history_rounded, 'History'),
  _Tab(Icons.menu_book_rounded, 'Library'),
  _Tab(Icons.settings_rounded, 'Settings'),
];

/// Floating pill bar with a raised round scan button in the middle.
class PlatNavBar extends StatelessWidget {
  const PlatNavBar({super.key, required this.currentIndex, required this.onSelect, required this.onScan});

  final int currentIndex;
  final ValueChanged<int> onSelect;
  final VoidCallback onScan;

  /// Space pages leave free at the bottom so content is not hidden by the bar.
  static const double height = 96;
  static const scanKey = Key('nav-scan');

  @override
  Widget build(BuildContext context) {
    Widget tab(int index) => Expanded(
          child: _TabButton(tab: _tabs[index], selected: index == currentIndex, onTap: () => onSelect(index)),
        );
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Material(
        color: Theme.of(context).colorScheme.surface,
        elevation: 10,
        shadowColor: Colors.black38,
        shape: const StadiumBorder(),
        child: SizedBox(
          height: 72,
          child: Row(children: [
            const SizedBox(width: 6),
            tab(0),
            tab(1),
            SizedBox(
              width: 76,
              child: Transform.translate(
                offset: const Offset(0, -14),
                child: Center(child: _ScanButton(onTap: onScan)),
              ),
            ),
            tab(2),
            tab(3),
            const SizedBox(width: 6),
          ]),
        ),
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({required this.tab, required this.selected, required this.onTap});

  final _Tab tab;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    final accent = accentText(Theme.of(context));
    return Semantics(
      button: true,
      selected: selected,
      label: tab.label,
      child: InkResponse(
        onTap: onTap,
        radius: 32,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            height: 52,
            decoration: BoxDecoration(
              color: selected ? BrandColors.leafLight.withValues(alpha: 0.28) : Colors.transparent,
              borderRadius: BorderRadius.circular(18),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(tab.icon, color: selected ? accent : muted),
                  Text(
                    tab.label,
                    style: TextStyle(
                      color: selected ? accent : muted,
                      fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                      fontSize: 12,
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ScanButton extends StatelessWidget {
  const _ScanButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Check a plant',
      child: GestureDetector(
        key: PlatNavBar.scanKey,
        onTap: onTap,
        child: Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [BrandColors.leafLight, BrandColors.leafDark],
            ),
            border: Border.all(color: Colors.white, width: 4),
            boxShadow: [BoxShadow(color: BrandColors.leafDark.withValues(alpha: 0.4), blurRadius: 12, offset: const Offset(0, 4))],
          ),
          child: const Icon(Icons.document_scanner_rounded, color: Colors.white, size: 28),
        ),
      ),
    );
  }
}
