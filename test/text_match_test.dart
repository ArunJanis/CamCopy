import 'package:camcopy/logic/text_match.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('TextMatch.similarity', () {
    test('is 1 for the same text', () {
      expect(TextMatch.similarity('Call 98765 43210', 'Call 98765 43210'), 1);
      expect(TextMatch.similarity('', ''), 1);
    });

    test('ignores case and spacing', () {
      expect(
        TextMatch.similarity('CALL  98765\n43210', 'call 98765 43210'),
        1,
      );
    });

    test('is 0 when one text is empty', () {
      expect(TextMatch.similarity('', 'Call'), 0);
    });

    test('stays high when one letter is misread', () {
      expect(
        TextMatch.similarity('Call 98765 43210', 'Cali 98765 43210'),
        greaterThan(0.8),
      );
    });

    test('is very high for one letter in a long text', () {
      const text =
          'Take one tablet twice a day after food. Keep away from children.';
      expect(
        TextMatch.similarity(text, text.replaceFirst('tablet', 'tabiet')),
        greaterThan(0.95),
      );
    });

    test('is low for different text', () {
      expect(
        TextMatch.similarity('Call 98765 43210', 'Amount due Rs 450'),
        lessThan(0.3),
      );
    });
  });

  group('TextMatch.sameReading', () {
    test('accepts a misread letter', () {
      expect(
        TextMatch.sameReading(
          'Call 98765 43210',
          'Cali 98765 43210',
          atLeast: 0.8,
        ),
        isTrue,
      );
    });

    test('treats a letter misread as a digit as a different reading', () {
      expect(
        TextMatch.sameReading(
          'Call 98765 43210',
          'Cal1 98765 43210',
          atLeast: 0.8,
        ),
        isFalse,
      );
    });

    test('rejects a changed digit, however similar the rest', () {
      expect(
        TextMatch.sameReading(
          'Call 98765 43210',
          'Call 98766 43210',
          atLeast: 0.8,
        ),
        isFalse,
      );
    });

    test('rejects different text', () {
      expect(
        TextMatch.sameReading('City Hospital', 'Bus Stand', atLeast: 0.8),
        isFalse,
      );
    });
  });
}
