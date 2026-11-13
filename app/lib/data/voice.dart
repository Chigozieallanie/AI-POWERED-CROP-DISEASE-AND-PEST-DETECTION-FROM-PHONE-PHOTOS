import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:share_plus/share_plus.dart';

/// Reads text aloud, for farmers who find reading hard.
abstract class Voice {
  /// Completes when the text has been read, or reading was stopped.
  Future<void> speak(String text);
  Future<void> stop();
}

/// The phone's own text-to-speech voice. Works offline once the phone has a voice installed.
class TtsVoice implements Voice {
  final _tts = FlutterTts();
  bool _ready = false;

  @override
  Future<void> speak(String text) async {
    if (!_ready) {
      await _tts.awaitSpeakCompletion(true);
      await _tts.setSpeechRate(0.45); // Slower than default, easier to follow.
      _ready = true;
    }
    await _tts.stop();
    await _tts.speak(text);
  }

  @override
  Future<void> stop() => _tts.stop();
}

/// Sends text and photos to another app, such as WhatsApp.
abstract class Sharer {
  Future<void> share(String text, {List<String> files = const []});
}

class PluginSharer implements Sharer {
  @override
  Future<void> share(String text, {List<String> files = const []}) => SharePlus.instance.share(
        ShareParams(text: text, files: [for (final f in files) XFile(f)]),
      );
}

final voiceProvider = Provider<Voice>((ref) => TtsVoice());
final sharerProvider = Provider<Sharer>((ref) => PluginSharer());
