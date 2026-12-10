import 'dart:ui' show Locale;

import 'package:camcopy/logic/reading_language.dart';
import 'package:camcopy/services/text_reader_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('matches the phone’s language', () {
    expect(ReadingLanguage.forLocale(const Locale('de', 'AT')).code, 'de');
    expect(
      ReadingLanguage.forLocale(const Locale('hi', 'IN')).script,
      TextScript.devanagari,
    );
  });

  test('takes the old code for Filipino', () {
    expect(ReadingLanguage.forLocale(const Locale('tl')).code, 'fil');
  });

  test('falls back to English for a language it does not know', () {
    expect(ReadingLanguage.forLocale(const Locale('ta', 'IN')).code, 'en');
  });

  test('finds a language by the codes the text reader gives', () {
    expect(ReadingLanguage.find('de')?.englishName, 'German');
    expect(ReadingLanguage.find('pt-BR')?.code, 'pt');
    expect(ReadingLanguage.find('zh-Hant')?.code, 'zh');
    expect(ReadingLanguage.find('ZH_hans')?.code, 'zh');
    expect(ReadingLanguage.find('xx'), isNull);
  });

  test('every language is listed once, with a voice and a word for Copied',
      () {
    final codes = {for (final language in ReadingLanguage.all) language.code};
    expect(codes, hasLength(ReadingLanguage.all.length));
    for (final language in ReadingLanguage.all) {
      expect(language.voice, startsWith(language.code));
      expect(language.copied, isNotEmpty);
      expect(language.name, isNotEmpty);
    }
  });
}
