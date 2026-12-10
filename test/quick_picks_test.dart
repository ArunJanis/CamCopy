import 'package:camcopy/logic/quick_picks.dart';
import 'package:camcopy/logic/text_part.dart';
import 'package:flutter_test/flutter_test.dart';

/// The words of [text], starting a new line at each line break.
List<PartWord> wordsOf(String text) => [
  for (final line in text.split('\n'))
    for (final (index, word) in line.split(' ').indexed)
      PartWord(word, startsLine: index == 0),
];

/// What is found in [text], as (label, text, first word, last word).
List<(String, String, int, int)> picksIn(String text) => [
  for (final pick in QuickPicks.find(wordsOf(text)))
    (pick.label, pick.text, pick.first, pick.last),
];

void main() {
  group('phone numbers', () {
    test('finds a mobile number with +91', () {
      expect(picksIn('Call us on\n+91 98765 43210'), [
        ('Phone number', '+91 98765 43210', 3, 5),
      ]);
    });

    test('finds a mobile number written as one word', () {
      expect(picksIn('Mobile 9876543210'), [
        ('Phone number', '9876543210', 1, 1),
      ]);
    });

    test('finds a landline number with its STD code', () {
      expect(picksIn('Phone 044 2222 3333'), [
        ('Phone number', '044 2222 3333', 1, 3),
      ]);
    });

    test('finds a toll-free number', () {
      expect(picksIn('Toll free 1800 123 4567'), [
        ('Phone number', '1800 123 4567', 2, 4),
      ]);
    });

    test('ignores short numbers', () {
      expect(picksIn('Order 12345 shipped'), isEmpty);
    });

    test('never joins a number broken over two lines', () {
      expect(picksIn('Call 98765\n43210'), isEmpty);
    });
  });

  group('amounts', () {
    test('finds an amount in rupees', () {
      expect(picksIn('MRP ₹1,250.00 incl. of all taxes'), [
        ('Amount', '₹1,250.00', 1, 1),
      ]);
    });

    test('finds an amount written with Rs', () {
      expect(picksIn('Fee Rs. 450/- only'), [('Amount', 'Rs. 450/-', 1, 2)]);
    });
  });

  group('dates', () {
    test('finds dates written with numbers', () {
      expect(picksIn('MFG 12/05/2026 EXP 05/2027'), [
        ('Date', '12/05/2026', 1, 1),
        ('Date', '05/2027', 3, 3),
      ]);
    });

    test('finds dates written with the month name', () {
      expect(picksIn('Valid till 12 Jan 2026'), [
        ('Date', '12 Jan 2026', 2, 4),
      ]);
      expect(picksIn('EXP JAN.2027'), [('Date', 'JAN.2027', 1, 1)]);
    });

    test('does not take a name for a month', () {
      expect(picksIn('Mayank 2020'), isEmpty);
    });
  });

  test('finds an email address', () {
    expect(picksIn('Write to help@cityhospital.in'), [
      ('Email', 'help@cityhospital.in', 2, 2),
    ]);
  });

  test('finds nothing in plain words', () {
    expect(picksIn('Take one tablet twice a day'), isEmpty);
  });

  test('lists what it finds in reading order', () {
    expect(picksIn('Paid ₹450 on 12/05/2026, call 9876543210'), [
      ('Amount', '₹450', 1, 1),
      ('Date', '12/05/2026', 3, 3),
      ('Phone number', '9876543210', 5, 5),
    ]);
  });

  test('leaves out a pick that is the whole text', () {
    expect(picksIn('+91 98765 43210'), isEmpty);
  });

  test('lists the same number only once', () {
    expect(picksIn('Call 98765 43210\nor 98765 43210'), [
      ('Phone number', '98765 43210', 1, 2),
    ]);
  });
}
