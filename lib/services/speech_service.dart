import 'dart:async';

import 'package:flutter_tts/flutter_tts.dart';

/// Thin wrapper around the phone's own text-to-speech voice. Uses the voices
/// already installed on the phone, so it works offline.
class SpeechService {
  /// Speaking speeds: a little slower than the phone's normal, easier to
  /// follow, and slower still.
  static const double normalRate = 0.45;
  static const double slowRate = 0.32;

  Future<FlutterTts>? _starting;

  /// Completes when the words being said now are finished or stopped.
  Completer<void>? _speaking;

  /// Goes up by one each time something new is said or speaking stops, so
  /// words that were still waiting for their voice are dropped.
  int _turn = 0;

  /// The language code the voice is switched to.
  String? _voiceLanguage;

  /// Prepares the voice so the first words come out without a delay.
  Future<void> warmUp() async {
    await _voice();
  }

  /// Speaks slowly or at the normal speed.
  Future<void> setSlow(bool slow) async {
    final voice = await _voice();
    await voice.setSpeechRate(slow ? slowRate : normalRate);
  }

  /// Says [text] out loud with the phone's voice for [language], such as
  /// "de-DE" or "de", cutting off anything still being said. When there is
  /// no voice for that exact code, uses another voice for the same language.
  /// Returns false, without saying anything, when the phone has no voice for
  /// the language. Otherwise completes once the voice has finished or was
  /// stopped.
  Future<bool> say(String text, {required String language}) async {
    final turn = ++_turn;
    final voice = await _voice();
    await voice.stop();
    _finished();
    if (turn != _turn) return true;

    final chosen = await _voiceFor(voice, language);
    if (turn != _turn) return true;
    if (chosen == null) return false;
    if (chosen != _voiceLanguage) {
      await voice.setLanguage(chosen);
      _voiceLanguage = chosen;
    }
    if (turn != _turn) return true;

    final speaking = Completer<void>();
    _speaking = speaking;
    final started = await voice.speak(text);
    if (started != 1) _finished();
    await speaking.future;
    return true;
  }

  /// Stops speaking.
  Future<void> stop() async {
    _turn++;
    final starting = _starting;
    if (starting != null) await (await starting).stop();
    _finished();
  }

  /// The code of the phone's voice for [language]: [language] itself when
  /// there is a voice for it, or else another code for the same language.
  /// Null when the phone has no voice for the language.
  Future<String?> _voiceFor(FlutterTts voice, String language) async {
    if (await voice.isLanguageAvailable(language) == true) return language;
    final wanted = _languageOf(language);
    final installed = await voice.getLanguages;
    if (installed is! List) return null;
    for (final code in installed.whereType<String>()) {
      if (_languageOf(code) != wanted) continue;
      if (await voice.isLanguageAvailable(code) == true) return code;
    }
    return null;
  }

  void _finished() {
    final speaking = _speaking;
    _speaking = null;
    if (speaking != null && !speaking.isCompleted) speaking.complete();
  }

  static String _languageOf(String code) =>
      code.split(RegExp('[-_]')).first.toLowerCase();

  Future<FlutterTts> _voice() {
    return _starting ??= _start().catchError((Object error) {
      _starting = null;
      throw error;
    });
  }

  Future<FlutterTts> _start() async {
    final voice = FlutterTts();
    await voice.setSpeechRate(normalRate);
    await voice.setVolume(1.0);
    voice
      ..setCompletionHandler(_finished)
      ..setCancelHandler(_finished)
      ..setErrorHandler((_) => _finished());
    return voice;
  }
}
