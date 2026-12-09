/// Decides whether two readings of the camera picture say the same thing.
///
/// Reads of the same writing differ a little from picture to picture: a
/// letter misread, a stray mark, a block found in one picture and not the
/// next. Two readings count as the same when most of their letter pairs
/// match and every digit matches, so a phone number or an amount is never
/// confirmed with a digit wrong.
abstract final class TextMatch {
  /// Score from 0 (nothing in common) to 1 (the same text), ignoring case
  /// and spacing. Counts the pairs of neighbouring letters both texts share.
  static double similarity(String a, String b) {
    final x = _normalise(a);
    final y = _normalise(b);
    if (x == y) return 1.0;
    if (x.length < 2 || y.length < 2) return 0.0;

    final pairs = <int, int>{};
    for (var i = 0; i < x.length - 1; i++) {
      final pair = _pair(x, i);
      pairs[pair] = (pairs[pair] ?? 0) + 1;
    }
    var shared = 0;
    for (var i = 0; i < y.length - 1; i++) {
      final pair = _pair(y, i);
      final left = pairs[pair] ?? 0;
      if (left > 0) {
        pairs[pair] = left - 1;
        shared++;
      }
    }
    return 2 * shared / ((x.length - 1) + (y.length - 1));
  }

  /// True when [a] and [b] have exactly the same digits and are at least
  /// [atLeast] similar.
  static bool sameReading(String a, String b, {required double atLeast}) {
    return _digits(a) == _digits(b) && similarity(a, b) >= atLeast;
  }

  static final RegExp _space = RegExp(r'\s+');
  static final RegExp _notDigit = RegExp(r'[^0-9]');

  static String _normalise(String text) =>
      text.toLowerCase().replaceAll(_space, ' ').trim();

  static String _digits(String text) => text.replaceAll(_notDigit, '');

  static int _pair(String text, int i) =>
      (text.codeUnitAt(i) << 16) | text.codeUnitAt(i + 1);
}
