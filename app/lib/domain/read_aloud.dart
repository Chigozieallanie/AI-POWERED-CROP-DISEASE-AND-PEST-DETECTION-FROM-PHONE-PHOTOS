import 'models.dart';

/// The result as short sentences, in the order a farmer needs them: what it is,
/// how sure, what to do now, natural options first, then what to ask the dealer for.
/// Read aloud by the Listen button and sent by Share.
List<String> resultSummary(
  PlantResult scan, {
  required String? name,
  required Advice? advice,
  required Medicine? medicine,
}) {
  final crop = scan.crop.label;
  switch (scan.state) {
    case VerdictState.healthy:
      return ['$crop: looks healthy. Based on ${scan.acceptedLeaves} leaves.'];
    case VerdictState.notSure:
      return ['$crop: we are not sure. Retake clear photos in daylight, or ask your extension officer.'];
    case VerdictState.problemFound || VerdictState.weakEvidence:
      final top = scan.findings.isEmpty ? null : scan.findings.first;
      final certainty = switch (top?.certainty) {
        Certainty.weak || null => 'Possible',
        Certainty.likely => 'Likely',
        Certainty.veryLikely => 'Very likely',
      };
      return [
        '$crop: ${name ?? 'a problem'}. $certainty. '
            'Seen on ${top?.leafCount ?? 0} of ${scan.acceptedLeaves} leaves.',
        if (advice != null && advice.stepsNow.isNotEmpty) ...[
          'What to do now:',
          for (var i = 0; i < advice.stepsNow.length; i++) '${i + 1}. ${advice.stepsNow[i]}',
        ],
        if (medicine != null && medicine.noCure) 'No spray cures this.',
        if (medicine != null && medicine.natural.isNotEmpty) 'Try first: ${medicine.natural.join(', ')}.',
        if (medicine != null && medicine.chemical.isNotEmpty)
          'Ask the dealer for: ${medicine.chemical.map((c) => c.name).join(', ')}.',
      ];
  }
}

/// The text sent to another farmer, for example on WhatsApp.
String shareText(List<String> lines) => '${lines.join('\n')}\n\nChecked with PlatCare';
