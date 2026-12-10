import 'dart:ui' show Rect;

import 'package:camcopy/logic/text_tracker.dart';
import 'package:camcopy/services/text_reader_service.dart';
import 'package:flutter_test/flutter_test.dart';

const top = Rect.fromLTRB(0.1, 0.20, 0.5, 0.25);
const bottom = Rect.fromLTRB(0.1, 0.50, 0.6, 0.55);
const topRight = Rect.fromLTRB(0.6, 0.20, 0.9, 0.25);

FoundText at(Rect box, String text) => FoundText(text, box);

void main() {
  late TextTracker tracker;

  setUp(() => tracker = TextTracker());

  /// Passes one read to the tracker and returns the text of the blocks shown.
  List<String> read(List<FoundText> found) => [
    for (final block in tracker.update(found)) block.text,
  ];

  test('shows a block once it has been read twice in a row', () {
    expect(read([at(top, 'Hello')]), isEmpty);
    expect(read([at(top, 'Hello')]), ['Hello']);
  });

  test('keeps a block missed once, removes it when missed twice', () {
    read([at(top, 'Hello')]);
    read([at(top, 'Hello')]);
    expect(read([]), ['Hello']);
    expect(read([]), isEmpty);
  });

  test('drops a new block that is missed before it is shown', () {
    read([at(top, 'Hello')]);
    read([]);
    expect(read([at(top, 'Hello')]), isEmpty);
  });

  test('an unsettled block never holds back the others', () {
    read([at(top, 'Hello'), at(bottom, '1 2 3')]);
    expect(read([at(top, 'Hello'), at(bottom, '1 3 4')]), ['Hello']);
    expect(read([at(top, 'Hello'), at(bottom, '2 3 4')]), ['Hello']);
  });

  test('a block found only now and then does not flicker', () {
    read([at(top, 'Hello'), at(bottom, 'World')]);
    expect(read([at(top, 'Hello'), at(bottom, 'World')]), ['Hello', 'World']);
    expect(read([at(top, 'Hello')]), ['Hello', 'World']);
    expect(read([at(top, 'Hello'), at(bottom, 'World')]), ['Hello', 'World']);
  });

  test('lists blocks top to bottom, then left to right', () {
    final found = [
      at(bottom, 'Second'),
      at(topRight, 'Right'),
      at(top, 'Left'),
    ];
    read(found);
    expect(read(found), ['Left', 'Right', 'Second']);
  });

  test('follows a block that moved a little, and gives where it is now', () {
    const moved = Rect.fromLTRB(0.13, 0.22, 0.53, 0.27);
    tracker.update([at(top, 'Hello')]);
    final shown = tracker.update([at(moved, 'Hello')]);
    expect(shown, hasLength(1));
    expect(shown.single.text, 'Hello');
    expect(shown.single.box, moved);
  });

  test('gives the words from the latest read', () {
    const word = FoundWord('Hello', top);
    tracker.update([at(top, 'Hello')]);
    final shown = tracker.update([
      const FoundText('Hello', top, words: [word]),
    ]);
    expect(shown.single.words, [word]);
  });

  test('shows a block when two reads differ by one misread letter', () {
    read([at(top, 'Call 98765 43210')]);
    expect(read([at(top, 'Cali 98765 43210')]), ['Cali 98765 43210']);
  });

  test('waits for two reads to agree on every digit', () {
    read([at(top, 'Call 98765 43210')]);
    expect(read([at(top, 'Call 98766 43210')]), isEmpty);
    expect(read([at(top, 'Call 98766 43210')]), ['Call 98766 43210']);
  });

  test('changes a shown number only after reading it twice', () {
    read([at(top, 'Total Rs 450')]);
    read([at(top, 'Total Rs 450')]);
    expect(read([at(top, 'Total Rs 460')]), ['Total Rs 450']);
    expect(read([at(top, 'Total Rs 460')]), ['Total Rs 460']);
  });

  test('ignores one changed letter in a long text', () {
    const text =
        'Take one tablet twice a day after food. Keep away from children.';
    final misread = text.replaceFirst('tablet', 'tabiet');
    read([at(top, text)]);
    read([at(top, text)]);
    expect(read([at(top, misread)]), [text]);
    expect(read([at(top, misread)]), [text]);
  });
}
