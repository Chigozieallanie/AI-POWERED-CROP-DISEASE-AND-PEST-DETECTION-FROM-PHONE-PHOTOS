import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/voice.dart';
import '../theme.dart';

/// "Listen" pill that reads [text] aloud; tapping again stops it.
class ListenButton extends ConsumerStatefulWidget {
  const ListenButton({super.key, required this.text});
  final String Function() text;

  @override
  ConsumerState<ListenButton> createState() => _ListenButtonState();
}

class _ListenButtonState extends ConsumerState<ListenButton> {
  late final Voice _voice = ref.read(voiceProvider);
  bool _playing = false;

  Future<void> _toggle() async {
    if (_playing) {
      setState(() => _playing = false);
      await _voice.stop();
      return;
    }
    setState(() => _playing = true);
    try {
      await _voice.speak(widget.text());
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('This phone has no reading voice. Install one in the phone settings.')),
        );
      }
    }
    if (mounted) setState(() => _playing = false);
  }

  @override
  void dispose() {
    if (_playing) _voice.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = accentText(Theme.of(context));
    return FilledButton.tonalIcon(
      onPressed: _toggle,
      style: FilledButton.styleFrom(
        foregroundColor: accent,
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 18),
      ),
      icon: Icon(_playing ? Icons.stop_circle_rounded : Icons.volume_up_rounded, size: 24),
      label: Text(_playing ? 'Stop' : 'Listen', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
    );
  }
}
