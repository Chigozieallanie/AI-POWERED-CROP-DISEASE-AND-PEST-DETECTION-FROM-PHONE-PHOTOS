import 'models.dart';

/// Lowest leaf-check score that counts as a leaf. Same as the backend's gate_min_score.
const gateMinScore = 0.6;

class LeafDecision {
  const LeafDecision(this.status, [this.crop]);
  final PhotoStatus status;
  final Crop? crop;
}

/// What the leaf-check model's answer means for one photo.
LeafDecision decideLeaf(String gateLabel, double gateScore, {double minScore = gateMinScore}) {
  if (gateScore < minScore) return const LeafDecision(PhotoStatus.notLeaf);
  for (final crop in Crop.values) {
    if (gateLabel == '${crop.name}_leaf') return LeafDecision(PhotoStatus.accepted, crop);
  }
  return const LeafDecision(PhotoStatus.notLeaf);
}

/// The crop with the most leaves. On a tie, the crop of the first leaf wins.
Crop? pickCrop(List<Crop> leafCrops) {
  if (leafCrops.isEmpty) return null;
  final counts = <Crop, int>{};
  for (final crop in leafCrops) {
    counts[crop] = (counts[crop] ?? 0) + 1;
  }
  var best = leafCrops.first;
  for (final crop in counts.keys) {
    if (counts[crop]! > counts[best]!) best = crop;
  }
  return best;
}
