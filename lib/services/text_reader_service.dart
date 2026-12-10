import 'dart:typed_data';
import 'dart:ui' show Rect, Size;

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import 'camera_service.dart';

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
  const FoundText(this.text, this.box, {this.words = const []});

  final String text;

  /// Where the block sits in the upright picture, from (0, 0) at the top left
  /// to (1, 1) at the bottom right.
  final Rect box;

  /// The words of the block, line by line, in reading order. Empty when not
  /// known.
  final List<FoundWord> words;
}

/// Thin wrapper around Google ML Kit's on-device text recognition.
/// Works fully offline: the recognition model ships inside the app.
/// Nothing outside this file talks to ML Kit directly.
class TextReaderService {
  TextRecognizer? _recognizer;

  TextRecognizer get _reader =>
      _recognizer ??= TextRecognizer(script: TextRecognitionScript.latin);

  /// Loads the recognition model so the first real read is quick.
  Future<void> warmUp() async {
    const side = 96;
    final blank = Uint8List(side * side * 3 ~/ 2);
    await _reader.processImage(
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

  /// Reads all text blocks in [frame].
  Future<List<FoundText>> read(CameraFrame frame) async {
    final rotation =
        InputImageRotationValue.fromRawValue(frame.rotation) ??
        InputImageRotation.rotation0deg;

    final result = await _reader.processImage(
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
        ),
    ];
  }

  /// Frees the recognition model.
  Future<void> close() async {
    final recognizer = _recognizer;
    _recognizer = null;
    await recognizer?.close();
  }
}
