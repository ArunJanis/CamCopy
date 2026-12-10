import 'dart:math' as math;
import 'dart:ui' show Rect;

import '../services/text_reader_service.dart';
import 'text_cleaner.dart';

/// One word of a part of text, as shown in the word picker.
class PartWord {
  const PartWord(this.text, {this.boxes = const [], this.startsLine = false});

  final String text;

  /// Where the word sits in the picture, from (0, 0) at the top left to
  /// (1, 1) at the bottom right. Usually one box; two for a word that was
  /// broken over two lines. Empty when not known.
  final List<Rect> boxes;

  /// True when the word starts a new line.
  final bool startsLine;

  /// This word, starting a new line.
  PartWord onNewLine() =>
      startsLine ? this : PartWord(text, boxes: boxes, startsLine: true);
}

/// One part of the text in the panel: a cleaned block of writing, where it
/// sits in the picture, and its words.
class TextPart {
  const TextPart(
    this.text,
    this.box,
    this.words, {
    this.outline,
    this.language,
  });

  /// A part made of [words], with lines broken where the words say.
  TextPart.ofWords(
    List<PartWord> words,
    Rect box, {
    List<Rect>? outline,
    String? language,
  }) : this(
         joinWords(words),
         box,
         words,
         outline: outline,
         language: language,
       );

  /// Cleans one block found in the picture. Null when nothing readable is
  /// left. Each word gets its place in the picture when the reader's words
  /// line up with the block's text.
  static TextPart? fromBlock(FoundText block) {
    final cleaned = TextCleaner.cleanWords(block.text);
    if (cleaned.words.isEmpty) return null;
    final placed = cleaned.rawWords == block.words.length;
    return TextPart.ofWords([
      for (final word in cleaned.words)
        PartWord(
          word.text,
          boxes: placed
              ? [for (final raw in word.from) block.words[raw].box]
              : const [],
          startsLine: word.startsLine,
        ),
    ], block.box, language: block.languages.firstOrNull);
  }

  final String text;

  /// Where the whole part sits in the picture.
  final Rect box;

  final List<PartWord> words;

  /// Boxes that outline just this text on the picture, when it is only some
  /// of the words of a block. Null when [box] outlines it.
  final List<Rect>? outline;

  /// Code of the language the text reader recognised in this writing, such
  /// as "de". Null when it recognised none.
  final String? language;

  /// The boxes to outline this part with on the picture.
  List<Rect> get outlineBoxes => outline ?? [box];

  /// [words] as text: a new line before each word that starts one, and a
  /// space before every other word.
  static String joinWords(Iterable<PartWord> words) {
    final text = StringBuffer();
    var first = true;
    for (final word in words) {
      if (!first) text.write(word.startsLine ? '\n' : ' ');
      text.write(word.text);
      first = false;
    }
    return text.toString();
  }

  /// Boxes to outline [words] on the picture: one box for each run of
  /// words on the same line. Null when the place of any word is not known.
  static List<Rect>? outlineOf(Iterable<PartWord> words) {
    final boxes = <Rect>[];
    for (final word in words) {
      if (word.boxes.isEmpty) return null;
      for (final box in word.boxes) {
        if (boxes.isNotEmpty && _sameLine(boxes.last, box)) {
          boxes[boxes.length - 1] = boxes.last.expandToInclude(box);
        } else {
          boxes.add(box);
        }
      }
    }
    return boxes;
  }

  /// True when [a] and [b] share at least half the height of the shorter.
  static bool _sameLine(Rect a, Rect b) {
    final shared = math.min(a.bottom, b.bottom) - math.max(a.top, b.top);
    return shared >= 0.5 * math.min(a.height, b.height);
  }
}
