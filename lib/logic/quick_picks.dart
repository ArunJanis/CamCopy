import 'text_part.dart';

/// Something useful found inside the text, ready to copy on its own, such
/// as a phone number.
class QuickPick {
  const QuickPick(
    this.label,
    this.text, {
    required this.first,
    required this.last,
  });

  /// What it is, in plain words, such as "Phone number".
  final String label;

  /// Exactly as printed.
  final String text;

  /// The first and last word it touches, as positions in the words searched.
  final int first;
  final int last;
}

/// Finds phone numbers, amounts, dates and email addresses in the words of
/// the text, so they can be copied with one tap.
///
/// Uses fixed patterns for the way these are printed in India, so it works
/// without internet. A pick never runs across two lines.
abstract final class QuickPicks {
  /// At most this many picks are offered, so the list stays short.
  static const int most = 6;

  static List<QuickPick> find(List<PartWord> words) {
    final picks = <QuickPick>[];
    var lineStart = 0;
    for (var index = 1; index <= words.length; index++) {
      if (index == words.length || words[index].startsLine) {
        picks.addAll(_findInLine(words, lineStart, index));
        lineStart = index;
      }
    }

    final seen = <String>{};
    return [
      for (final pick in picks)
        if (seen.add(pick.text)) pick,
    ].take(most).toList();
  }

  /// Picks in the words from [start] up to [end], in the order they appear.
  static List<QuickPick> _findInLine(List<PartWord> words, int start, int end) {
    // The line as text, and where each word starts in it.
    final starts = <int>[];
    final line = StringBuffer();
    for (var index = start; index < end; index++) {
      if (index > start) line.write(' ');
      starts.add(line.length);
      line.write(words[index].text);
    }
    final text = line.toString();

    int wordAt(int offset) {
      var word = 0;
      while (word + 1 < starts.length && starts[word + 1] <= offset) {
        word++;
      }
      return start + word;
    }

    final taken = <(int, int)>[];
    final found = <(int, QuickPick)>[];
    for (final kind in _kinds) {
      for (final match in kind.pattern.allMatches(text)) {
        final value = match[0]!;
        if (!kind.accepts(value)) continue;
        if (taken.any((t) => match.start < t.$2 && t.$1 < match.end)) continue;
        taken.add((match.start, match.end));
        found.add((
          match.start,
          QuickPick(
            kind.label,
            value,
            first: wordAt(match.start),
            last: wordAt(match.end - 1),
          ),
        ));
      }
    }

    // A pick that is the whole text adds nothing to what is shown.
    if (start == 0 && end == words.length) {
      found.removeWhere((pick) => pick.$2.text == text);
    }
    found.sort((a, b) => a.$1.compareTo(b.$1));
    return [for (final pick in found) pick.$2];
  }

  /// Kinds of pick, most specific first: a part of the text taken by one
  /// kind is not looked at again by the kinds after it.
  static final List<_Kind> _kinds = [
    _Kind(
      'Email',
      RegExp(r'[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+'),
    ),
    // Mobile: 10 digits starting 6 to 9, with or without +91 or 0 in front.
    _Kind(
      'Phone number',
      RegExp(r'(?<![\d+])(?:(?:\+91|91)[ -]?|0)?[6-9]\d{4}[ -]?\d{5}(?!\d)'),
    ),
    // Landline with its STD code, or a 1800 toll-free number: 11 digits.
    _Kind(
      'Phone number',
      RegExp(
        r'(?<![\d+])(?:0\d{2,4}[ -]?\d{3,4}[ -]?\d{4}|1800[ -]?\d{3}[ -]?\d{4})(?!\d)',
      ),
      accepts: (value) => value.replaceAll(RegExp(r'\D'), '').length == 11,
    ),
    // 12/05/2026, 12-05-26, 12.05.2026
    _Kind(
      'Date',
      RegExp(r'(?<!\d)\d{1,2}[/.-]\d{1,2}[/.-](?:\d{4}|\d{2})(?!\d)'),
    ),
    // 12 Jan 2026, 5-March-27
    _Kind(
      'Date',
      RegExp(
        r'(?<!\d)\d{1,2}[ -]?(?:' + _months + r')(?![a-z])\.?,?[ -]?\d{2,4}(?!\d)',
        caseSensitive: false,
      ),
    ),
    // JAN 2027, Jan.2027
    _Kind(
      'Date',
      RegExp(
        r'\b(?:' + _months + r')(?![a-z])\.?,?[ -]?\d{4}(?!\d)',
        caseSensitive: false,
      ),
    ),
    // 05/2027, as printed for expiry dates
    _Kind('Date', RegExp(r'(?<![\d/.-])(?:0?[1-9]|1[0-2])[/.-]\d{4}(?!\d)')),
    // ₹1,250.00, Rs. 450/-, INR 99
    _Kind(
      'Amount',
      RegExp(
        r'(?:₹|\bRs\.?|\bINR)[ ]?\d+(?:,\d+)*(?:\.\d{1,2})?(?:/-)?',
        caseSensitive: false,
      ),
    ),
  ];

  static const String _months =
      'jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|june?|july?|'
      'aug(?:ust)?|sep(?:t(?:ember)?)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?';
}

class _Kind {
  _Kind(this.label, this.pattern, {bool Function(String value)? accepts})
    : accepts = accepts ?? _always;

  final String label;
  final RegExp pattern;
  final bool Function(String value) accepts;

  static bool _always(String value) => true;
}
