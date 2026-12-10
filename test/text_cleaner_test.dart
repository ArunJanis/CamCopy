import 'package:camcopy/logic/text_cleaner.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('TextCleaner', () {
    test('returns empty text when nothing was found', () {
      expect(TextCleaner.clean([]), '');
      expect(TextCleaner.clean(['   ', '\n\n']), '');
    });

    test('trims lines and squeezes runs of spaces', () {
      expect(TextCleaner.clean(['   Pay   at   the\tcounter  ']), 'Pay at the counter');
    });

    test('drops lines with no letters or digits', () {
      expect(TextCleaner.clean(['Total\n|\n•\n---\nRs 450']), 'Total\nRs 450');
    });

    test('joins a word broken over two lines with a hyphen', () {
      expect(
        TextCleaner.clean(['Keep this medi-\ncine away from children.']),
        'Keep this medicine away from children.',
      );
    });

    test('joins a sentence that wraps onto the next line', () {
      expect(
        TextCleaner.clean(['Take one tablet\ntwice a day after food.']),
        'Take one tablet twice a day after food.',
      );
    });

    test('keeps a line break after the end of a sentence', () {
      expect(
        TextCleaner.clean(['Shake well.\nstore in a cool place']),
        'Shake well.\nstore in a cool place',
      );
    });

    test('keeps separate lines when the next one starts with a capital', () {
      expect(TextCleaner.clean(['Name: Ramesh\nAge: 64']), 'Name: Ramesh\nAge: 64');
    });

    test('keeps a hyphen when the next line starts with a capital', () {
      expect(TextCleaner.clean(['Open Mon-\nFri']), 'Open Mon-\nFri');
    });

    test('keeps phone numbers exactly as printed', () {
      expect(
        TextCleaner.clean(['Call us on\n+91 98765 43210']),
        'Call us on\n+91 98765 43210',
      );
    });

    test('keeps amounts exactly as printed', () {
      expect(
        TextCleaner.clean(['Amount due\n₹1,250.00']),
        'Amount due\n₹1,250.00',
      );
    });

    test('never joins numbers that sit on separate lines', () {
      expect(TextCleaner.clean(['98765\n43210']), '98765\n43210');
      expect(TextCleaner.clean(['2024-\n25']), '2024-\n25');
    });

    test('puts separate blocks on separate lines', () {
      expect(
        TextCleaner.clean(['City Hospital', 'Phone 044 2222 3333']),
        'City Hospital\nPhone 044 2222 3333',
      );
    });

    test('cleans one block on its own', () {
      expect(
        TextCleaner.cleanBlock('  Take one tablet \ntwice a day after food. '),
        'Take one tablet twice a day after food.',
      );
      expect(
        TextCleaner.cleanBlock('Call us on\n+91 98765 43210'),
        'Call us on\n+91 98765 43210',
      );
    });

    test('keeps track of where each word came from', () {
      final cleaned = TextCleaner.cleanWords(
        'Keep this medi-\ncine away\n|\nRs 450',
      );
      expect(cleaned.rawWords, 8);
      expect(
        [for (final word in cleaned.words) word.text],
        ['Keep', 'this', 'medicine', 'away', 'Rs', '450'],
      );
      expect(
        [for (final word in cleaned.words) word.from],
        [
          [0],
          [1],
          [2, 3],
          [4],
          [6],
          [7],
        ],
      );
      expect(
        [for (final word in cleaned.words) word.startsLine],
        [true, false, false, false, true, false],
      );
    });

    test('gives empty text for a block with nothing readable', () {
      expect(TextCleaner.cleanBlock(' | \n • \n'), '');
    });

    test('leaves out blocks with nothing readable', () {
      expect(
        TextCleaner.clean(['City Hospital', ' | ', 'Ward 4']),
        'City Hospital\nWard 4',
      );
    });

    test('keeps Hindi lines as they are', () {
      expect(
        TextCleaner.clean(['भोजन के बाद\nदिन में दो बार']),
        'भोजन के बाद\nदिन में दो बार',
      );
    });
  });
}
