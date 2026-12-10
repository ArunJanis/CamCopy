import 'dart:ui' show Rect;

import 'package:camcopy/logic/text_part.dart';
import 'package:camcopy/services/text_reader_service.dart';
import 'package:flutter_test/flutter_test.dart';

const box = Rect.fromLTRB(0.1, 0.2, 0.9, 0.3);

/// A word-sized box with its top left corner at [left], [top].
Rect at(double left, double top) => Rect.fromLTWH(left, top, 0.1, 0.04);

void main() {
  test('gives each word the place where it was read', () {
    final block = FoundText(
      'Keep this medi-\ncine away',
      box,
      words: [
        FoundWord('Keep', at(0.1, 0.2)),
        FoundWord('this', at(0.2, 0.2)),
        FoundWord('medi-', at(0.3, 0.2)),
        FoundWord('cine', at(0.1, 0.25)),
        FoundWord('away', at(0.2, 0.25)),
      ],
    );

    final part = TextPart.fromBlock(block)!;
    expect(part.text, 'Keep this medicine away');
    expect(part.box, box);
    expect(
      [for (final word in part.words) word.text],
      ['Keep', 'this', 'medicine', 'away'],
    );
    expect(part.words[2].boxes, [at(0.3, 0.2), at(0.1, 0.25)]);
    expect(part.words[3].boxes, [at(0.2, 0.25)]);
  });

  test('leaves places out when the words read do not match the text', () {
    final block = FoundText(
      'Call 98765 43210',
      box,
      words: [FoundWord('Call', at(0.1, 0.2))],
    );

    final part = TextPart.fromBlock(block)!;
    expect(part.text, 'Call 98765 43210');
    expect(part.words.every((word) => word.boxes.isEmpty), isTrue);
  });

  test('gives nothing for a block with nothing readable', () {
    expect(TextPart.fromBlock(const FoundText(' | ', box)), isNull);
  });

  test('keeps line breaks when joining words', () {
    final part = TextPart.fromBlock(
      const FoundText('Call us on\n+91 98765 43210', box),
    )!;
    expect(part.text, 'Call us on\n+91 98765 43210');
    expect(TextPart.joinWords(part.words.sublist(1, 5)), 'us on\n+91 98765');
  });

  test('outlines words side by side with one box', () {
    final words = [
      PartWord('98765', boxes: [at(0.3, 0.2)]),
      PartWord('43210', boxes: [at(0.4, 0.2)]),
    ];
    expect(TextPart.outlineOf(words), [
      at(0.3, 0.2).expandToInclude(at(0.4, 0.2)),
    ]);
  });

  test('outlines each line of words with its own box', () {
    final words = [
      PartWord('on', boxes: [at(0.5, 0.2)]),
      PartWord('+91', boxes: [at(0.1, 0.25)], startsLine: true),
      PartWord('98765', boxes: [at(0.2, 0.25)]),
    ];
    expect(TextPart.outlineOf(words), [
      at(0.5, 0.2),
      at(0.1, 0.25).expandToInclude(at(0.2, 0.25)),
    ]);
  });

  test('cannot outline a word whose place is not known', () {
    expect(TextPart.outlineOf(const [PartWord('Call')]), isNull);
  });

  test('keeps the language the reader recognised in the block', () {
    final german = FoundText('Zweimal täglich', box, languages: ['de']);
    expect(TextPart.fromBlock(german)!.language, 'de');

    final unknown = FoundText('Zweimal täglich', box);
    expect(TextPart.fromBlock(unknown)!.language, isNull);
  });
}
