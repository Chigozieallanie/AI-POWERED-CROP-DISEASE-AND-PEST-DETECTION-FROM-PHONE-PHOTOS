import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The live camera on the photo screen. Tests replace it with a fake.
abstract class LeafCamera {
  /// Opens the back camera. False when there is no camera or no permission.
  Future<bool> start();

  /// Live preview filling its box.
  Widget preview();

  /// Takes a photo and returns its file path, or null if it failed.
  Future<String?> takePicture();

  Future<void> setTorch(bool on);

  Future<void> dispose();
}

final leafCameraProvider = Provider.autoDispose<LeafCamera>((ref) {
  final camera = PluginLeafCamera();
  ref.onDispose(camera.dispose);
  return camera;
});

class PluginLeafCamera implements LeafCamera {
  CameraController? _controller;

  @override
  Future<bool> start() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) return false;
      final back = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final controller = CameraController(back, ResolutionPreset.high, enableAudio: false);
      await controller.initialize();
      await controller.setFlashMode(FlashMode.off);
      _controller = controller;
      return true;
    } catch (_) {
      // No permission, no camera, or (in tests) no plugin.
      return false;
    }
  }

  @override
  Widget preview() {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return const SizedBox.shrink();
    final size = controller.value.previewSize!;
    // previewSize is landscape; the phone is held upright.
    return FittedBox(
      fit: BoxFit.cover,
      child: SizedBox(width: size.height, height: size.width, child: CameraPreview(controller)),
    );
  }

  @override
  Future<String?> takePicture() async {
    final controller = _controller;
    if (controller == null || controller.value.isTakingPicture) return null;
    try {
      return (await controller.takePicture()).path;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> setTorch(bool on) async {
    try {
      await _controller?.setFlashMode(on ? FlashMode.torch : FlashMode.off);
    } catch (_) {}
  }

  @override
  Future<void> dispose() async {
    final controller = _controller;
    _controller = null;
    await controller?.dispose();
  }
}
