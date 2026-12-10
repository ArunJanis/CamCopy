import 'dart:typed_data';
import 'dart:ui' show Rect, Size;

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import 'camera_service.dart';

/// The kinds of writing the text reader knows.
enum TextScript {
  /// English, German, French, Spanish, Indonesian, Vietnamese and other
  /// languages written with the Latin alphabet.
  latin,

  /// Chinese.
  chinese,

  /// Hindi, Marathi and Nepali.
  devanagari,

  /// Japanese.
  japanese,

  /// Korean.
  korean,
}

/// One word found in a picture.
class FoundWord {
  const FoundWord(this.text, this.box);

  final String text;

  /// Where the word sits in the upright picture, from (0, 0) at the top left
  /// to (1, 1) at the bottom right.
  final Rect box;
}

/// One block of text found in a picture.
class FoundText {
  const FoundText(
    this.text,
    this.box, {
    this.words = const [],
    this.languages = const [],
  });

  final String text;

  /// Where the block sits in the upright picture, from (0, 0) at the top left
  /// to (1, 1) at the bottom right.
  final Rect box;

  /// The words of the block, line by line, in reading order. Empty when not
  /// known.
  final List<FoundWord> words;

  /// Codes of the languages the reader recognised in the block, such as
  /// "de". Empty when it recognised none.
  final List<String> languages;
}

/// Thin wrapper around Google ML Kit's on-device text recognition.
/// Works fully offline: the recognition models ship inside the app.
/// Nothing outside this file talks to ML Kit directly.
class TextReaderService {
  /// One reader for each kind of writing, loaded the first time it is
  /// needed and then kept: loading one takes longer than a read, and the app
  /// keeps trying the other kinds of writing now and then.
  final Map<TextScript, TextRecognizer> _loaded = {};

  TextRecognizer _readerFor(TextScript script) =>
      _loaded.putIfAbsent(script, () => _create(script));

  static TextRecognizer _create(TextScript script) => TextRecognizer(
    script: switch (script) {
      TextScript.latin => TextRecognitionScript.latin,
      TextScript.chinese => TextRecognitionScript.chinese,
      TextScript.devanagari => TextRecognitionScript.devanagiri,
      TextScript.japanese => TextRecognitionScript.japanese,
      TextScript.korean => TextRecognitionScript.korean,
    },
  );

  /// Loads the model for [script] so the first real read is quick.
  Future<void> warmUp(TextScript script) async {
    const side = 96;
    final blank = Uint8List(side * side * 3 ~/ 2);
    await _readerFor(script).processImage(
      InputImage.fromBytes(
        bytes: blank,
        metadata: InputImageMetadata(
          size: Size(side.toDouble(), side.toDouble()),
          rotation: InputImageRotation.rotation0deg,
          format: InputImageFormat.nv21,
          bytesPerRow: side,
        ),
      ),
    );
  }

  /// Reads all text blocks in [frame], as writing of the kind [script].
  Future<List<FoundText>> read(CameraFrame frame, TextScript script) async {
    final rotation =
        InputImageRotationValue.fromRawValue(frame.rotation) ??
        InputImageRotation.rotation0deg;

    final result = await _readerFor(script).processImage(
      InputImage.fromBytes(
        bytes: frame.nv21,
        metadata: InputImageMetadata(
          size: Size(frame.width.toDouble(), frame.height.toDouble()),
          rotation: rotation,
          format: InputImageFormat.nv21,
          bytesPerRow: frame.width,
        ),
      ),
    );

    // Boxes come back in the upright picture, which swaps width and height
    // when the picture was turned a quarter.
    final turned = frame.rotation == 90 || frame.rotation == 270;
    final width = (turned ? frame.height : frame.width).toDouble();
    final height = (turned ? frame.width : frame.height).toDouble();
    Rect inPicture(Rect box) => Rect.fromLTRB(
      box.left / width,
      box.top / height,
      box.right / width,
      box.bottom / height,
    );

    return [
      for (final block in result.blocks)
        FoundText(
          block.text,
          inPicture(block.boundingBox),
          words: [
            for (final line in block.lines)
              for (final word in line.elements)
                FoundWord(word.text, inPicture(word.boundingBox)),
          ],
          languages: [
            for (final language in block.recognizedLanguages)
              if (language.isNotEmpty && language != 'und') language,
          ],
        ),
    ];
  }

  /// Frees every loaded model.
  Future<void> close() async {
    final readers = _loaded.values.toList();
    _loaded.clear();
    for (final reader in readers) {
      await reader.close();
    }
  }
}
