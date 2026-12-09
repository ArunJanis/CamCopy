import 'package:flutter_tts/flutter_tts.dart';

/// Thin wrapper around the phone's own text-to-speech voice. Uses the voice
/// already installed on the phone, so it works offline.
class SpeechService {
  Future<FlutterTts>? _starting;

  /// Prepares the voice so the first words come out without a delay.
  Future<void> warmUp() async {
    await _voice();
  }

  /// Says [text] out loud, cutting off anything still being said.
  Future<void> say(String text) async {
    final voice = await _voice();
    await voice.stop();
    await voice.speak(text);
  }

  /// Stops speaking.
  Future<void> stop() async {
    final starting = _starting;
    if (starting == null) return;
    await (await starting).stop();
  }

  Future<FlutterTts> _voice() {
    return _starting ??= _start().catchError((Object error) {
      _starting = null;
      throw error;
    });
  }

  Future<FlutterTts> _start() async {
    final voice = FlutterTts();
    // A little slower than normal, easier to follow.
    await voice.setSpeechRate(0.45);
    await voice.setVolume(1.0);
    final indianEnglish = await voice.isLanguageAvailable('en-IN') == true;
    await voice.setLanguage(indianEnglish ? 'en-IN' : 'en-US');
    return voice;
  }
}
