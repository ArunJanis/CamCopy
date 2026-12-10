/// One word of cleaned text.
class CleanWord {
  const CleanWord(this.text, {required this.from, required this.startsLine});

  final String text;

  /// Where the word came from: its position among all the words of the raw
  /// block, counted line by line, including lines that were dropped. Two
  /// positions for a word that was broken over two lines with a hyphen.
  final List<int> from;

  /// True for the first word of each line.
  final bool startsLine;

  CleanWord _inLine() => CleanWord(text, from: from, startsLine: false);
}

/// Turns raw recognised text into clean text that is ready to paste.
///
/// * Trims each line and squeezes runs of spaces into one.
/// * Drops lines with no letters or digits (stray marks such as | or •).
/// * Joins a word broken over two lines with a hyphen: "medi-" + "cine".
/// * Joins a sentence that wraps onto the next line, when that line starts
///   with a lower-case letter.
/// * Never joins a line that starts with a digit or a symbol, so phone
///   numbers and amounts stay exactly as printed.
/// * Keeps separate blocks of text on separate lines.
abstract final class TextCleaner {
  /// Cleans every block and puts each one on its own line, leaving out
  /// blocks with nothing readable in them.
  static String clean(Iterable<String> blocks) =>
      blocks.map(cleanBlock).where((block) => block.isNotEmpty).join('\n');

  /// Cleans one block of text. Empty when the block has nothing readable.
  static String cleanBlock(String block) {
    final text = StringBuffer();
    for (final (index, word) in cleanWords(block).words.indexed) {
      if (index > 0) text.write(word.startsLine ? '\n' : ' ');
      text.write(word.text);
    }
    return text.toString();
  }

  /// Cleans one block of text word by word, keeping track of where each
  /// word came from. [rawWords] is how many words the raw block had.
  static ({List<CleanWord> words, int rawWords}) cleanWords(String block) {
    final lines = <List<CleanWord>>[];
    var rawWords = 0;
    for (final line in block.split('\n')) {
      final tidy = _tidy(line);
      if (tidy.isEmpty) continue;
      final tokens = tidy.split(' ');
      final first = rawWords;
      rawWords += tokens.length;
      if (!_hasLetterOrDigit(tidy)) continue;
      lines.add([
        for (final (index, token) in tokens.indexed)
          CleanWord(token, from: [first + index], startsLine: index == 0),
      ]);
    }
    if (lines.isEmpty) return (words: const <CleanWord>[], rawWords: rawWords);

    final joined = <CleanWord>[];
    var current = lines.first;
    for (final next in lines.skip(1)) {
      final nextStartsLower = _startsLowerCase.hasMatch(next.first.text);
      final last = current.last;
      if (nextStartsLower && _endsBrokenWord.hasMatch(last.text)) {
        final whole = CleanWord(
          last.text.substring(0, last.text.length - 1) + next.first.text,
          from: [...last.from, ...next.first.from],
          startsLine: last.startsLine,
        );
        current = [
          ...current.take(current.length - 1),
          whole,
          ...next.skip(1),
        ];
      } else if (nextStartsLower && !_endsSentence.hasMatch(last.text)) {
        current = [...current, ...next.map((word) => word._inLine())];
      } else {
        joined.addAll(current);
        current = next;
      }
    }
    joined.addAll(current);
    return (words: joined, rawWords: rawWords);
  }

  static final RegExp _spaces = RegExp(r'[ \t ]+');
  static final RegExp _letterOrDigit = RegExp(r'[\p{L}\p{N}]', unicode: true);
  static final RegExp _startsLowerCase = RegExp(r'^\p{Ll}', unicode: true);
  static final RegExp _endsBrokenWord = RegExp(r'\p{L}-$', unicode: true);
  static final RegExp _endsSentence = RegExp(r'[.!?:;।]$');

  static String _tidy(String line) => line.replaceAll(_spaces, ' ').trim();

  static bool _hasLetterOrDigit(String line) => _letterOrDigit.hasMatch(line);
}
