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
    final lines = block
        .split('\n')
        .map(_tidy)
        .where(_hasLetterOrDigit)
        .toList();
    return lines.isEmpty ? '' : _joinBrokenLines(lines);
  }

  static final RegExp _spaces = RegExp(r'[ \t ]+');
  static final RegExp _letterOrDigit = RegExp(r'[\p{L}\p{N}]', unicode: true);
  static final RegExp _startsLowerCase = RegExp(r'^\p{Ll}', unicode: true);
  static final RegExp _endsBrokenWord = RegExp(r'\p{L}-$', unicode: true);
  static final RegExp _endsSentence = RegExp(r'[.!?:;।]$');

  static String _tidy(String line) => line.replaceAll(_spaces, ' ').trim();

  static bool _hasLetterOrDigit(String line) => _letterOrDigit.hasMatch(line);

  static String _joinBrokenLines(List<String> lines) {
    final joined = <String>[];
    var current = lines.first;
    for (final next in lines.skip(1)) {
      final nextStartsLower = _startsLowerCase.hasMatch(next);
      if (nextStartsLower && _endsBrokenWord.hasMatch(current)) {
        current = current.substring(0, current.length - 1) + next;
      } else if (nextStartsLower && !_endsSentence.hasMatch(current)) {
        current = '$current $next';
      } else {
        joined.add(current);
        current = next;
      }
    }
    joined.add(current);
    return joined.join('\n');
  }
}
