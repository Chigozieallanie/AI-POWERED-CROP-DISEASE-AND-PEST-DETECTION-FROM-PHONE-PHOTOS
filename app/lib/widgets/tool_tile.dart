import 'package:flutter/material.dart';

import 'brand.dart';

/// White rounded card with an icon in a coloured circle and a label underneath.
class ToolTile extends StatelessWidget {
  const ToolTile({super.key, required this.icon, required this.label, required this.circleColor, required this.onTap});

  final IconData icon;
  final String label;
  final Color circleColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 8),
          child: Column(children: [
            CircleAvatar(radius: 30, backgroundColor: circleColor, child: Icon(icon, size: 30, color: BrandColors.ink)),
            const SizedBox(height: 10),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
          ]),
        ),
      ),
    );
  }
}
