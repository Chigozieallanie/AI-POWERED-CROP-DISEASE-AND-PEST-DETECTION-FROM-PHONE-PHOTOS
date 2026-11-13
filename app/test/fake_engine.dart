import 'dart:async';

import 'package:crop_check/data/services.dart';
import 'package:crop_check/domain/models.dart';
import 'package:crop_check/domain/spots.dart';
import 'package:flutter/painting.dart';

/// Engine for screen tests: each path maps to a check result.
class FakeEngine implements DiagnosisService {
  FakeEngine(this.checks, {this.crop = Crop.maize});

  final Map<String, PhotoCheck> checks;
  final Crop crop;

  /// Every leaf the fake scores gets this problem.
  final String problem = 'maize_streak_virus';
  final List<(List<String>, Crop?)> diagnoseCalls = [];

  /// When set, diagnose waits for it, so tests can look at the check screen.
  Completer<void>? hold;

  @override
  bool get isDemo => false;

  @override
  Future<PhotoCheck> checkPhoto(String imagePath) async => checks[imagePath]!;

  final List<String> located = [];

  @override
  Future<List<Spot>> locate(String imagePath, Crop crop, String label) async {
    located.add(imagePath);
    return const [Spot(Rect.fromLTWH(0.2, 0.2, 0.3, 0.3), 1)];
  }

  @override
  Future<PlantResult> diagnose(List<String> imagePaths, {Crop? crop}) async {
    diagnoseCalls.add((imagePaths, crop));
    await hold?.future;
    final leaves = crop == null
        ? imagePaths.where((p) => checks[p]?.status == PhotoStatus.accepted).length
        : imagePaths.where((p) => checks[p]?.crop != null).length;
    return PlantResult(
      id: 'r${diagnoseCalls.length}',
      crop: crop ?? this.crop,
      state: leaves == 0 ? VerdictState.notSure : VerdictState.problemFound,
      findings: leaves == 0
          ? const []
          : [Finding(classId: problem, certainty: Certainty.likely, leafCount: leaves, experimental: false)],
      acceptedLeaves: leaves,
      imagePaths: imagePaths,
      modelVersion: 'fake',
      createdAt: DateTime(2026, 12, 1),
      cropDetected: crop == null,
      leaves: [
        for (final p in imagePaths)
          if (checks[p]?.crop != null) LeafReport(path: p, label: problem, score: 0.9),
      ],
    );
  }
}
