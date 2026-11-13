import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../data/leaf_camera.dart';
import '../providers.dart';
import '../widgets/brand.dart';
import '../widgets/photo_tips_sheet.dart';

const maxLeaves = 6;

class CaptureSession {
  CaptureSession(this.paths);
  final List<String> paths;
}

/// Full-screen live camera: green scan frame, gallery on the left, a big shutter in
/// the middle and Done on the right. Leaves taken so far sit in a strip above.
class CaptureScreen extends ConsumerStatefulWidget {
  const CaptureScreen({super.key, this.initialPaths = const []});
  final List<String> initialPaths;

  static const shutterKey = Key('capture-shutter');
  static const doneKey = Key('capture-done');
  static const frameKey = Key('capture-frame');

  @override
  ConsumerState<CaptureScreen> createState() => _CaptureScreenState();
}

class _CaptureScreenState extends ConsumerState<CaptureScreen> with SingleTickerProviderStateMixin {
  final _picker = ImagePicker();
  late final List<String> _paths = [...widget.initialPaths];
  late final LeafCamera _camera = ref.read(leafCameraProvider);
  late final AnimationController _scan =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..repeat(reverse: true);
  bool? _cameraReady;
  bool _torch = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _camera.start().then((ready) {
      if (mounted) setState(() => _cameraReady = ready);
    });
    final settings = ref.read(settingsProvider.notifier);
    if (settings.tipsShown < tipsAutoShows) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        settings.countTipsShown();
        showPhotoTips(context, onStart: () {});
      });
    }
  }

  @override
  void dispose() {
    _scan.dispose();
    super.dispose();
  }

  bool get _full => _paths.length >= maxLeaves;

  Future<void> _shoot() async {
    if (_full || _busy || _cameraReady != true) return;
    setState(() => _busy = true);
    final path = await _camera.takePicture();
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (path != null && !_full) _paths.add(path);
    });
  }

  Future<void> _gallery() async {
    try {
      final files = await _picker.pickMultiImage(limit: maxLeaves - _paths.length, imageQuality: 90);
      if (!mounted) return;
      setState(() => _paths.addAll(files.take(maxLeaves - _paths.length).map((f) => f.path)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('The gallery could not open.')));
    }
  }

  Future<void> _done() async {
    if (_paths.length < 3) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Fewer than 3 leaves'),
          content: const Text('The answer will be weaker. Add more leaves from the same plant for a better answer.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Add more')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Check anyway')),
          ],
        ),
      );
      if (proceed != true) return;
    }
    await _camera.setTorch(false);
    if (mounted) context.push('/check', extra: CaptureSession(List.of(_paths)));
  }

  @override
  Widget build(BuildContext context) {
    final title = _full ? 'All $maxLeaves leaves taken' : 'Leaf ${_paths.length + 1} of $maxLeaves';
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(children: [
        Positioned.fill(
          child: switch (_cameraReady) {
            true => _camera.preview(),
            false => const _NoCamera(),
            null => const SizedBox.shrink(),
          },
        ),
        // Darken the edges so the frame and controls stand out.
        const Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x99000000), Colors.transparent, Colors.transparent, Color(0xCC000000)],
                  stops: [0, 0.18, 0.62, 1],
                ),
              ),
            ),
          ),
        ),
        if (_cameraReady == true)
          Center(
            child: FractionallySizedBox(
              key: CaptureScreen.frameKey,
              widthFactor: 0.78,
              child: AspectRatio(
                aspectRatio: 0.8,
                child: AnimatedBuilder(
                  animation: _scan,
                  builder: (context, _) => CustomPaint(painter: _FramePainter(progress: _scan.value)),
                ),
              ),
            ),
          ),
        SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
              child: Row(children: [
                _RoundButton(icon: Icons.arrow_back_rounded, tooltip: 'Back', onTap: () => context.pop()),
                Expanded(
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(color: Colors.black45, borderRadius: BorderRadius.circular(20)),
                      child: Text(title,
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16)),
                    ),
                  ),
                ),
                _RoundButton(
                  icon: Icons.lightbulb_outline_rounded,
                  tooltip: 'Photo tips',
                  onTap: () => showPhotoTips(context, onStart: () {}, startLabel: 'Got it'),
                ),
                const SizedBox(width: 6),
                _RoundButton(
                  icon: _torch ? Icons.flash_on_rounded : Icons.flash_off_rounded,
                  tooltip: 'Light',
                  onTap: () async {
                    setState(() => _torch = !_torch);
                    await _camera.setTorch(_torch);
                  },
                ),
              ]),
            ),
            const Spacer(),
            if (_paths.isNotEmpty)
              SizedBox(
                height: 76,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: _paths.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (_, i) => _Thumb(
                    key: Key('thumb-$i'),
                    path: _paths[i],
                    removeKey: Key('remove-$i'),
                    onRemove: () => setState(() => _paths.removeAt(i)),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
              child: Row(children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: _GalleryButton(onTap: _full ? null : _gallery),
                  ),
                ),
                _Shutter(onTap: (_full || _cameraReady != true) ? null : _shoot, busy: _busy),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton(
                      key: CaptureScreen.doneKey,
                      style: FilledButton.styleFrom(
                        backgroundColor: BrandColors.leaf,
                        foregroundColor: BrandColors.ink,
                        disabledBackgroundColor: Colors.white24,
                        disabledForegroundColor: Colors.white54,
                        minimumSize: const Size(96, 48),
                      ),
                      onPressed: _paths.isEmpty ? null : _done,
                      child: Text(_paths.isEmpty ? 'Done' : 'Done (${_paths.length})'),
                    ),
                  ),
                ),
              ]),
            ),
          ]),
        ),
      ]),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.icon, required this.tooltip, required this.onTap});
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: tooltip,
        onPressed: onTap,
        style: IconButton.styleFrom(backgroundColor: Colors.black45, foregroundColor: Colors.white),
        icon: Icon(icon),
      );
}

class _Shutter extends StatelessWidget {
  const _Shutter({required this.onTap, required this.busy});
  final VoidCallback? onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Semantics(
      button: true,
      label: 'Take photo',
      child: GestureDetector(
        key: CaptureScreen.shutterKey,
        onTap: onTap,
        child: Container(
          width: 82,
          height: 82,
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: enabled ? Colors.white : Colors.white38, width: 4),
          ),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            margin: EdgeInsets.all(busy ? 6 : 0),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: enabled ? BrandColors.leaf : Colors.white24,
            ),
            child: Icon(Icons.eco_rounded, color: enabled ? BrandColors.ink : Colors.white38, size: 30),
          ),
        ),
      ),
    );
  }
}

class _GalleryButton extends StatelessWidget {
  const _GalleryButton({required this.onTap});
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => InkResponse(
        onTap: onTap,
        radius: 36,
        child: Opacity(
          opacity: onTap == null ? 0.4 : 1,
          child: const Column(mainAxisSize: MainAxisSize.min, children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: Colors.white24,
              child: Icon(Icons.photo_library_rounded, color: Colors.white),
            ),
            SizedBox(height: 4),
            Text('Gallery', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
          ]),
        ),
      );
}

class _Thumb extends StatelessWidget {
  const _Thumb({super.key, required this.path, required this.removeKey, required this.onRemove});
  final String path;
  final Key removeKey;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => Stack(clipBehavior: Clip.none, children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(border: Border.all(color: Colors.white, width: 2), borderRadius: BorderRadius.circular(14)),
            child: Image.file(
              File(path),
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => const ColoredBox(color: Colors.white24, child: Icon(Icons.eco, color: Colors.white)),
            ),
          ),
        ),
        Positioned(
          right: -8,
          top: -8,
          child: GestureDetector(
            key: removeKey,
            onTap: onRemove,
            child: const CircleAvatar(
              radius: 12,
              backgroundColor: Colors.white,
              child: Icon(Icons.close_rounded, size: 16, color: Colors.black87),
            ),
          ),
        ),
      ]);
}

class _NoCamera extends StatelessWidget {
  const _NoCamera();

  @override
  Widget build(BuildContext context) => const ColoredBox(
        color: Color(0xFF10201A),
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(32),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.no_photography_rounded, color: Colors.white70, size: 56),
              SizedBox(height: 12),
              Text('Camera not available',
                  style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w700)),
              SizedBox(height: 6),
              Text(
                'Allow the camera in phone settings, or pick photos from the gallery.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white70),
              ),
            ]),
          ),
        ),
      );
}

/// Four rounded green corners and a scan line sweeping between them.
class _FramePainter extends CustomPainter {
  _FramePainter({required this.progress});
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    const arm = 42.0, radius = 18.0;
    final paint = Paint()
      ..color = BrandColors.leaf
      ..strokeWidth = 6
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final w = size.width, h = size.height;
    Path corner(Offset a, Offset c, Offset b) => Path()
      ..moveTo(a.dx, a.dy)
      ..lineTo(c.dx + (a.dx - c.dx).sign * radius, c.dy + (a.dy - c.dy).sign * radius)
      ..quadraticBezierTo(c.dx, c.dy, c.dx + (b.dx - c.dx).sign * radius, c.dy + (b.dy - c.dy).sign * radius)
      ..lineTo(b.dx, b.dy);
    for (final path in [
      corner(const Offset(0, arm), Offset.zero, const Offset(arm, 0)),
      corner(Offset(w - arm, 0), Offset(w, 0), Offset(w, arm)),
      corner(Offset(w, h - arm), Offset(w, h), Offset(w - arm, h)),
      corner(Offset(arm, h), Offset(0, h), Offset(0, h - arm)),
    ]) {
      canvas.drawPath(path, paint);
    }
    final y = h * (0.08 + 0.84 * progress);
    final glow = Rect.fromLTWH(16, y - 28, w - 32, 28);
    canvas.drawRect(
      glow,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [BrandColors.leafLight.withValues(alpha: 0), BrandColors.leafLight.withValues(alpha: 0.35)],
        ).createShader(glow),
    );
    canvas.drawLine(Offset(16, y), Offset(w - 16, y), Paint()
      ..color = BrandColors.leafLight
      ..strokeWidth = 3);
  }

  @override
  bool shouldRepaint(_FramePainter old) => old.progress != progress;
}
