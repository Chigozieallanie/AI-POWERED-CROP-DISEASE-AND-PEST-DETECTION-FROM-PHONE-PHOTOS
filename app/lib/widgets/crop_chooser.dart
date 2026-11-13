import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../domain/models.dart';
import 'brand.dart';

/// Bottom sheet asking which crop to check, then opening the guide or the camera.
Future<void> showCropChooser(BuildContext context, {required bool guideDone}) {
  final router = GoRouter.of(context);
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Which crop?', style: Theme.of(sheet).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 16),
          Row(children: [
            for (final crop in Crop.values) ...[
              Expanded(
                child: _CropCard(
                  crop: crop,
                  onTap: () {
                    Navigator.of(sheet).pop();
                    router.push(guideDone ? '/capture/${crop.name}' : '/guide/${crop.name}');
                  },
                ),
              ),
              if (crop != Crop.values.last) const SizedBox(width: 12),
            ],
          ]),
        ]),
      ),
    ),
  );
}

class _CropCard extends StatelessWidget {
  const _CropCard({required this.crop, required this.onTap});

  final Crop crop;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cassava = crop == Crop.cassava;
    return Material(
      color: BrandColors.mint,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 22),
          child: Column(children: [
            CircleAvatar(
              radius: 32,
              backgroundColor: cassava ? BrandColors.leafLight.withValues(alpha: 0.35) : const Color(0xFFFFE07A),
              child: Icon(cassava ? Icons.grass_rounded : Icons.agriculture_rounded, size: 34, color: BrandColors.ink),
            ),
            const SizedBox(height: 10),
            Text(crop.label, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: BrandColors.ink)),
          ]),
        ),
      ),
    );
  }
}
