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

  test('shows a block once it has been read twice in a row', () {
    expect(tracker.update([at(top, 'Hello')]), isEmpty);
    expect(tracker.update([at(top, 'Hello')]), ['Hello']);
  });

  test('keeps a block missed once, removes it when missed twice', () {
    tracker.update([at(top, 'Hello')]);
    tracker.update([at(top, 'Hello')]);
    expect(tracker.update([]), ['Hello']);
    expect(tracker.update([]), isEmpty);
  });

  test('drops a new block that is missed before it is shown', () {
    tracker.update([at(top, 'Hello')]);
    tracker.update([]);
    expect(tracker.update([at(top, 'Hello')]), isEmpty);
  });

  test('an unsettled block never holds back the others', () {
    tracker.update([at(top, 'Hello'), at(bottom, '1 2 3')]);
    expect(tracker.update([at(top, 'Hello'), at(bottom, '1 3 4')]), [
      'Hello',
    ]);
    expect(tracker.update([at(top, 'Hello'), at(bottom, '2 3 4')]), [
      'Hello',
    ]);
  });

  test('a block found only now and then does not flicker', () {
    tracker.update([at(top, 'Hello'), at(bottom, 'World')]);
    expect(tracker.update([at(top, 'Hello'), at(bottom, 'World')]), [
      'Hello',
      'World',
    ]);
    expect(tracker.update([at(top, 'Hello')]), ['Hello', 'World']);
    expect(tracker.update([at(top, 'Hello'), at(bottom, 'World')]), [
      'Hello',
      'World',
    ]);
  });

  test('lists blocks top to bottom, then left to right', () {
    final read = [
      at(bottom, 'Second'),
      at(topRight, 'Right'),
      at(top, 'Left'),
    ];
    tracker.update(read);
    expect(tracker.update(read), ['Left', 'Right', 'Second']);
  });

  test('follows a block that moved a little', () {
    tracker.update([at(top, 'Hello')]);
    expect(
      tracker.update([at(const Rect.fromLTRB(0.13, 0.22, 0.53, 0.27), 'Hello')]),
      ['Hello'],
    );
  });

  test('shows a block when two reads differ by one misread letter', () {
    tracker.update([at(top, 'Call 98765 43210')]);
    expect(tracker.update([at(top, 'Cali 98765 43210')]), [
      'Cali 98765 43210',
    ]);
  });

  test('waits for two reads to agree on every digit', () {
    tracker.update([at(top, 'Call 98765 43210')]);
    expect(tracker.update([at(top, 'Call 98766 43210')]), isEmpty);
    expect(tracker.update([at(top, 'Call 98766 43210')]), [
      'Call 98766 43210',
    ]);
  });

  test('changes a shown number only after reading it twice', () {
    tracker.update([at(top, 'Total Rs 450')]);
    tracker.update([at(top, 'Total Rs 450')]);
    expect(tracker.update([at(top, 'Total Rs 460')]), ['Total Rs 450']);
    expect(tracker.update([at(top, 'Total Rs 460')]), ['Total Rs 460']);
  });

  test('ignores one changed letter in a long text', () {
    const text =
        'Take one tablet twice a day after food. Keep away from children.';
    final misread = text.replaceFirst('tablet', 'tabiet');
    tracker.update([at(top, text)]);
    tracker.update([at(top, text)]);
    expect(tracker.update([at(top, misread)]), [text]);
    expect(tracker.update([at(top, misread)]), [text]);
  });
}
