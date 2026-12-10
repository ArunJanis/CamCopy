import 'dart:ui' show Locale;

import '../services/text_reader_service.dart' show TextScript;

/// A language the app knows by name: how to speak it, the kind of writing
/// it is written in, and how to say "Copied" in it.
class ReadingLanguage {
  const ReadingLanguage({
    required this.code,
    required this.name,
    required this.englishName,
    required this.voice,
    required this.script,
    required this.copied,
  });

  /// Short language code, such as "de".
  final String code;

  /// The language's name in its own writing, such as "Deutsch".
  final String name;

  /// The language's name in English, such as "German".
  final String englishName;

  /// The phone voice to speak it with, such as "de-DE".
  final String voice;

  /// The kind of writing it is written in.
  final TextScript script;

  /// "Copied" in this language, said out loud after a copy.
  final String copied;

  static const english = ReadingLanguage(
    code: 'en',
    name: 'English',
    englishName: 'English',
    voice: 'en-IN',
    script: TextScript.latin,
    copied: 'Copied',
  );

  /// Every language the app knows by name, most widely used first.
  static const List<ReadingLanguage> all = [
    english,
    ReadingLanguage(
      code: 'hi',
      name: 'हिन्दी',
      englishName: 'Hindi',
      voice: 'hi-IN',
      script: TextScript.devanagari,
      copied: 'कॉपी हो गया',
    ),
    ReadingLanguage(
      code: 'mr',
      name: 'मराठी',
      englishName: 'Marathi',
      voice: 'mr-IN',
      script: TextScript.devanagari,
      copied: 'कॉपी झाले',
    ),
    ReadingLanguage(
      code: 'ne',
      name: 'नेपाली',
      englishName: 'Nepali',
      voice: 'ne-NP',
      script: TextScript.devanagari,
      copied: 'कपी भयो',
    ),
    ReadingLanguage(
      code: 'zh',
      name: '中文',
      englishName: 'Chinese',
      voice: 'zh-CN',
      script: TextScript.chinese,
      copied: '已复制',
    ),
    ReadingLanguage(
      code: 'ja',
      name: '日本語',
      englishName: 'Japanese',
      voice: 'ja-JP',
      script: TextScript.japanese,
      copied: 'コピーしました',
    ),
    ReadingLanguage(
      code: 'ko',
      name: '한국어',
      englishName: 'Korean',
      voice: 'ko-KR',
      script: TextScript.korean,
      copied: '복사했습니다',
    ),
    ReadingLanguage(
      code: 'id',
      name: 'Bahasa Indonesia',
      englishName: 'Indonesian',
      voice: 'id-ID',
      script: TextScript.latin,
      copied: 'Disalin',
    ),
    ReadingLanguage(
      code: 'ms',
      name: 'Bahasa Melayu',
      englishName: 'Malay',
      voice: 'ms-MY',
      script: TextScript.latin,
      copied: 'Disalin',
    ),
    ReadingLanguage(
      code: 'fil',
      name: 'Filipino',
      englishName: 'Filipino',
      voice: 'fil-PH',
      script: TextScript.latin,
      copied: 'Nakopya na',
    ),
    ReadingLanguage(
      code: 'vi',
      name: 'Tiếng Việt',
      englishName: 'Vietnamese',
      voice: 'vi-VN',
      script: TextScript.latin,
      copied: 'Đã sao chép',
    ),
    ReadingLanguage(
      code: 'de',
      name: 'Deutsch',
      englishName: 'German',
      voice: 'de-DE',
      script: TextScript.latin,
      copied: 'Kopiert',
    ),
    ReadingLanguage(
      code: 'es',
      name: 'Español',
      englishName: 'Spanish',
      voice: 'es-ES',
      script: TextScript.latin,
      copied: 'Copiado',
    ),
    ReadingLanguage(
      code: 'fr',
      name: 'Français',
      englishName: 'French',
      voice: 'fr-FR',
      script: TextScript.latin,
      copied: 'Copié',
    ),
    ReadingLanguage(
      code: 'it',
      name: 'Italiano',
      englishName: 'Italian',
      voice: 'it-IT',
      script: TextScript.latin,
      copied: 'Copiato',
    ),
    ReadingLanguage(
      code: 'nl',
      name: 'Nederlands',
      englishName: 'Dutch',
      voice: 'nl-NL',
      script: TextScript.latin,
      copied: 'Gekopieerd',
    ),
    ReadingLanguage(
      code: 'pl',
      name: 'Polski',
      englishName: 'Polish',
      voice: 'pl-PL',
      script: TextScript.latin,
      copied: 'Skopiowano',
    ),
    ReadingLanguage(
      code: 'pt',
      name: 'Português',
      englishName: 'Portuguese',
      voice: 'pt-BR',
      script: TextScript.latin,
      copied: 'Copiado',
    ),
    ReadingLanguage(
      code: 'ro',
      name: 'Română',
      englishName: 'Romanian',
      voice: 'ro-RO',
      script: TextScript.latin,
      copied: 'Copiat',
    ),
    ReadingLanguage(
      code: 'sv',
      name: 'Svenska',
      englishName: 'Swedish',
      voice: 'sv-SE',
      script: TextScript.latin,
      copied: 'Kopierat',
    ),
    ReadingLanguage(
      code: 'tr',
      name: 'Türkçe',
      englishName: 'Turkish',
      voice: 'tr-TR',
      script: TextScript.latin,
      copied: 'Kopyalandı',
    ),
  ];

  /// The language with [code], such as "de", "de-AT" or "zh-Hant". Null
  /// when the app does not know it by name.
  static ReadingLanguage? find(String code) {
    var language = code.split(RegExp('[-_]')).first.toLowerCase();
    // Older phones report Filipino as "tl".
    if (language == 'tl') language = 'fil';
    for (final known in all) {
      if (known.code == language) return known;
    }
    return null;
  }

  /// The language that matches the phone's language, or English when the
  /// app does not know the phone's language by name.
  static ReadingLanguage forLocale(Locale locale) =>
      find(locale.languageCode) ?? english;
}
