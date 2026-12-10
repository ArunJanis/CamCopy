import '../services/text_reader_service.dart';

/// Works out which kind of writing is in front of the camera, so the user
/// never has to choose a language.
///
/// The text reader has to be told which kind of writing to read. Most
/// pictures are read with the current kind. When a read finds little of
/// that kind, another kind gets a try on the next picture, each in turn,
/// and the app switches to one that finds its own writing. Even when there
/// is plenty to read, another kind gets a try now and then, so a new page in
/// another language is noticed. The readers for Chinese, Hindi, Japanese
/// and Korean also read the Latin alphabet, so moving to one of them never
/// loses English words, and the app only moves back to the Latin reader when
/// the current one finds little of its own writing.
class ScriptFinder {
  /// Starts by reading [start], usually the writing of the phone's own
  /// language, and tries it first when looking for another kind.
  ScriptFinder({TextScript start = TextScript.latin})
    : _current = start,
      _order = {start, ..._usualOrder}.toList();

  /// Least amount of a kind of writing that counts as finding it.
  static int enough(TextScript script) => switch (script) {
    TextScript.latin || TextScript.devanagari => 4,
    TextScript.chinese || TextScript.japanese || TextScript.korean => 2,
  };

  // Reads with the current kind between tries of another kind.
  static const int _gapWhenPlenty = 4;
  static const int _gapWhenNothing = 2;
  static const int _gapWhenLittle = 1;

  /// The order other kinds get a try in, after the starting kind.
  /// Japanese comes before Chinese: the Chinese reader also reads the kanji
  /// in Japanese writing, but only the Japanese reader reads kana.
  static const List<TextScript> _usualOrder = [
    TextScript.devanagari,
    TextScript.japanese,
    TextScript.chinese,
    TextScript.korean,
    TextScript.latin,
  ];

  final List<TextScript> _order;
  TextScript _current;

  /// The kind of writing being read now.
  TextScript get current => _current;

  int _readsSinceTry = 0;
  int _gap = _gapWhenPlenty;
  int _nextInOrder = 0;

  /// How much of its own writing the latest read with [current] found.
  int _lastScore = 0;

  /// How many Latin letters the latest read with [current] found.
  int _lastLatin = 0;

  /// The kind of writing to read the next picture with: usually [current],
  /// sometimes another kind to try.
  TextScript nextScript() {
    if (_readsSinceTry < _gap) return _current;
    _readsSinceTry = 0;

    // English in front of a reader for another kind of writing: try the
    // Latin reader first.
    if (_current != TextScript.latin &&
        _lastScore < enough(_current) &&
        _lastLatin >= enough(TextScript.latin)) {
      return TextScript.latin;
    }
    for (var step = 0; step < _order.length; step++) {
      final index = (_nextInOrder + step) % _order.length;
      final script = _order[index];
      if (script == _current) continue;
      _nextInOrder = (index + 1) % _order.length;
      return script;
    }
    return _current;
  }

  /// Takes the text a read with [script] found. Returns true when the
  /// current kind of writing changed to [script].
  bool report(TextScript script, Iterable<String> found) {
    final text = found.join('\n');
    final own = score(script, text);

    if (script == _current) {
      _readsSinceTry++;
      _lastLatin = score(TextScript.latin, text);
      // Numbers read with the Latin reader count too: a phone number alone
      // is plenty to read.
      _lastScore = script == TextScript.latin ? own + _digits(text) : own;
      if (text.trim().isEmpty) {
        _gap = _gapWhenNothing;
      } else if (_lastScore < enough(script)) {
        _gap = _gapWhenLittle;
      } else {
        _gap = _gapWhenPlenty;
      }
      return false;
    }

    if (own < enough(script)) return false;
    final bool better;
    if (script == TextScript.latin) {
      better = _lastScore < enough(_current);
    } else if (_current == TextScript.latin) {
      // A few stray characters on an English page are not enough.
      better = own >= 10 || own * 3 >= score(TextScript.latin, text);
    } else {
      better = _lastScore < enough(_current) || own > _lastScore;
    }
    if (!better) return false;

    _current = script;
    _readsSinceTry = 0;
    _lastScore = own;
    _lastLatin = score(TextScript.latin, text);
    _gap = _gapWhenPlenty;
    return true;
  }

  /// The kind of writing [text] is mostly in.
  static TextScript mainScriptOf(String text) {
    var best = TextScript.latin;
    var bestScore = 0;
    for (final script in TextScript.values) {
      final found = score(script, text);
      if (found > bestScore) {
        best = script;
        bestScore = found;
      }
    }
    return best;
  }

  /// How much of the writing of kind [script] is in [text]: letters of that
  /// kind, not counting digits or marks. Japanese counts only when kana are
  /// there, since kanji alone could be Chinese.
  static int score(TextScript script, String text) {
    var latin = 0;
    var devanagari = 0;
    var han = 0;
    var kana = 0;
    var hangul = 0;
    for (final c in text.runes) {
      if (_isLatinLetter(c)) {
        latin++;
      } else if (c >= 0x0900 && c <= 0x097F) {
        devanagari++;
      } else if ((c >= 0x4E00 && c <= 0x9FFF) || (c >= 0x3400 && c <= 0x4DBF)) {
        han++;
      } else if (c >= 0x3040 && c <= 0x30FF) {
        kana++;
      } else if ((c >= 0xAC00 && c <= 0xD7AF) ||
          (c >= 0x1100 && c <= 0x11FF) ||
          (c >= 0x3130 && c <= 0x318F)) {
        hangul++;
      }
    }
    return switch (script) {
      TextScript.latin => latin,
      TextScript.devanagari => devanagari,
      TextScript.chinese => han,
      TextScript.japanese => kana >= 2 ? kana + han : 0,
      TextScript.korean => hangul,
    };
  }

  static bool _isLatinLetter(int c) =>
      (c >= 0x41 && c <= 0x5A) ||
      (c >= 0x61 && c <= 0x7A) ||
      (c >= 0xC0 && c <= 0x24F && c != 0xD7 && c != 0xF7) ||
      (c >= 0x1E00 && c <= 0x1EFF);

  static int _digits(String text) {
    var digits = 0;
    for (final c in text.codeUnits) {
      if (c >= 0x30 && c <= 0x39) digits++;
    }
    return digits;
  }
}
