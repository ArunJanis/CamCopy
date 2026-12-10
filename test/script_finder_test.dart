import 'package:camcopy/logic/script_finder.dart';
import 'package:camcopy/services/text_reader_service.dart';
import 'package:flutter_test/flutter_test.dart';

const english = 'Take one tablet twice a day after food. Call 98765 43210';
const hindi = 'दिन में दो बार खाना खाने के बाद एक गोली लें';
const japanese = 'お薬は食後に一日二回飲んでください';
const chinese = '每日两次饭后服用一片';
const korean = '하루 두 번 식후에 한 알 복용하세요';

const latin = TextScript.latin;
const devanagari = TextScript.devanagari;
const kana = TextScript.japanese;
const han = TextScript.chinese;
const hangul = TextScript.korean;

/// A page every reader reads as [text].
Map<TextScript, String> same(String text) => {
  for (final script in TextScript.values) script: text,
};

/// Reads a pretend page [reads] times and returns the kind of writing each
/// read was made with. [page] says what the reader for each kind finds on
/// it; a reader left out finds nothing.
List<TextScript> readPage(
  ScriptFinder finder,
  Map<TextScript, String> page,
  int reads,
) {
  final read = <TextScript>[];
  for (var i = 0; i < reads; i++) {
    final script = finder.nextScript();
    read.add(script);
    final text = page[script] ?? '';
    finder.report(script, [if (text.isNotEmpty) text]);
  }
  return read;
}

void main() {
  test('stays with English on an English page', () {
    final finder = ScriptFinder();
    readPage(finder, same(english), 20);
    expect(finder.current, latin);
  });

  test('finds Hindi when the English reader finds nothing', () {
    final finder = ScriptFinder();
    final read = readPage(finder, {devanagari: '$hindi Call 98765'}, 6);
    expect(read, [latin, latin, devanagari, devanagari, devanagari, devanagari]);
  });

  test('finds Hindi when the English reader reads it as nonsense', () {
    final finder = ScriptFinder();
    final read = readPage(finder, {
      latin: 'fae lnr',
      devanagari: hindi,
    }, 9);
    expect(read.take(5), [latin, latin, latin, latin, devanagari]);
    expect(finder.current, devanagari);
  });

  test('finds Japanese, even though the Chinese reader reads its kanji', () {
    final finder = ScriptFinder();
    final read = readPage(finder, {kana: japanese, han: '薬食後一日二回'}, 10);
    expect(read.sublist(0, 6), [latin, latin, devanagari, latin, latin, kana]);
    expect(finder.current, kana);
  });

  test('finds Chinese', () {
    final finder = ScriptFinder();
    readPage(finder, {kana: chinese, han: chinese}, 10);
    expect(finder.current, han);
  });

  test('finds Korean', () {
    final finder = ScriptFinder();
    readPage(finder, {hangul: korean}, 12);
    expect(finder.current, hangul);
  });

  test('a Korean phone starts with Korean and keeps it', () {
    final finder = ScriptFinder(start: hangul);
    expect(finder.nextScript(), hangul);
    readPage(finder, {hangul: korean}, 20);
    expect(finder.current, hangul);
  });

  test('a Korean phone moves to English on an English page', () {
    final finder = ScriptFinder(start: hangul);
    final read = readPage(finder, {hangul: english, latin: english}, 4);
    expect(read, [hangul, latin, latin, latin]);
  });

  test('a page in Hindi and English moves to Hindi and stays there', () {
    final finder = ScriptFinder();
    readPage(finder, {latin: english, devanagari: '$english $hindi'}, 10);
    expect(finder.current, devanagari);

    readPage(finder, {
      latin: '$english $english',
      devanagari: '$english $hindi',
    }, 30);
    expect(finder.current, devanagari);
  });

  test('goes back to English when the Hindi reader finds only English', () {
    final finder = ScriptFinder(start: devanagari);
    final read = readPage(finder, {devanagari: english, latin: english}, 3);
    expect(read, [devanagari, latin, latin]);
  });

  test('moves from Chinese to Japanese on a Japanese page', () {
    final finder = ScriptFinder(start: han);
    readPage(finder, {han: '薬食後一日二回飲', kana: japanese}, 20);
    expect(finder.current, kana);
  });

  test('moves from Japanese to Chinese on a Chinese page', () {
    final finder = ScriptFinder(start: kana);
    readPage(finder, {kana: chinese, han: chinese}, 6);
    expect(finder.current, han);
  });

  test('never switches while nothing is in view', () {
    final finder = ScriptFinder();
    readPage(finder, const {}, 40);
    expect(finder.current, latin);
  });

  test('a few stray characters do not move it off English', () {
    final finder = ScriptFinder();
    readPage(finder, {latin: english, han: '$english 口口'}, 40);
    expect(finder.current, latin);
  });

  test('report says when the kind of writing changed', () {
    final finder = ScriptFinder();
    expect(finder.report(devanagari, [hindi]), isTrue);
    expect(finder.current, devanagari);
    expect(finder.report(devanagari, [hindi]), isFalse);
  });

  test('tells which kind of writing a text is mostly in', () {
    expect(ScriptFinder.mainScriptOf(english), latin);
    expect(ScriptFinder.mainScriptOf('Hello नमस्ते दुनिया'), devanagari);
    expect(ScriptFinder.mainScriptOf(japanese), kana);
    expect(ScriptFinder.mainScriptOf('一日二回'), han);
    expect(ScriptFinder.mainScriptOf(korean), hangul);
    expect(ScriptFinder.mainScriptOf('98765'), latin);
  });

  test('counts kanji as Japanese only when kana are there too', () {
    expect(ScriptFinder.score(kana, '一日二回'), 0);
    expect(ScriptFinder.score(kana, japanese), greaterThan(0));
  });
}
