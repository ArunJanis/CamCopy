import 'dart:ui' show Rect;

import '../services/text_reader_service.dart';
import 'text_match.dart';

/// Keeps the text panel steady while the phone moves.
///
/// Each read of the camera picture finds blocks of text, and the same block
/// comes back slightly different each time, or is missed now and then. The
/// tracker follows every block from read to read by where it is and what it
/// says, so one unsteady block never holds back the others:
///
/// * a block is shown once it has been read twice in a row;
/// * it is removed once it has been missed twice in a row;
/// * new words for a block that is already shown are taken only once they
///   have been read twice, so a misread letter or digit never flashes up.
class TextTracker {
  final List<_Block> _blocks = [];

  /// Takes the blocks found in the latest read and returns the blocks to
  /// show, in reading order: top to bottom, then left to right. Each one has
  /// its settled text, and where it and its words were last seen.
  List<FoundText> update(List<FoundText> found) {
    final kept = <_Block>[];
    final unmatched = List<_Block>.of(_blocks);

    for (final reading in found) {
      final block = _takeBestMatch(reading, unmatched);
      if (block == null) {
        kept.add(_Block(reading));
      } else {
        block.see(reading);
        kept.add(block);
      }
    }

    for (final block in unmatched) {
      if (block.confirmed && ++block.missed < 2) kept.add(block);
    }

    _blocks
      ..clear()
      ..addAll(kept);

    final shown = _blocks.where((block) => block.confirmed).toList()
      ..sort(_readingOrder);
    return [
      for (final block in shown)
        FoundText(
          block.text,
          block.box,
          words: block.words,
          languages: block.languages,
        ),
    ];
  }

  /// Forgets every block, for example when the camera stops.
  void clear() => _blocks.clear();

  /// The tracked block that [reading] most likely is, removed from
  /// [candidates], or null if it is a new block.
  static _Block? _takeBestMatch(FoundText reading, List<_Block> candidates) {
    _Block? best;
    var bestScore = 0.0;
    for (final block in candidates) {
      final overlap = _overlap(reading.box, block.box);
      final distance = (reading.box.center - block.box.center).distance;
      if (overlap < 0.2 && distance > 0.1) continue;
      final likeness = TextMatch.similarity(reading.text, block.text);
      if (likeness < 0.5) continue;
      final score = likeness + overlap;
      if (score > bestScore) {
        best = block;
        bestScore = score;
      }
    }
    if (best != null) candidates.remove(best);
    return best;
  }

  /// How much two boxes cover each other, from 0 (not at all) to 1 (fully).
  static double _overlap(Rect a, Rect b) {
    final shared = a.intersect(b);
    if (shared.width <= 0 || shared.height <= 0) return 0.0;
    final sharedArea = shared.width * shared.height;
    final totalArea = a.width * a.height + b.width * b.height - sharedArea;
    return totalArea <= 0 ? 0.0 : sharedArea / totalArea;
  }

  static int _row(_Block block) => (block.box.top / 0.03).floor();

  static int _readingOrder(_Block a, _Block b) {
    final byRow = _row(a).compareTo(_row(b));
    return byRow != 0 ? byRow : a.box.left.compareTo(b.box.left);
  }
}

class _Block {
  _Block(FoundText reading)
    : text = reading.text,
      box = reading.box,
      words = reading.words,
      languages = reading.languages;

  String text;
  Rect box;

  /// The words from the latest read, with where each one was seen.
  List<FoundWord> words;

  /// The languages recognised in the latest read.
  List<String> languages;
  bool confirmed = false;
  int missed = 0;

  /// New words for a shown block, waiting to be read a second time.
  String? _pending;

  void see(FoundText reading) {
    box = reading.box;
    words = reading.words;
    if (reading.languages.isNotEmpty) languages = reading.languages;
    missed = 0;
    final latest = reading.text;

    if (!confirmed) {
      // Shown once two reads in a row agree, every digit included.
      if (TextMatch.sameReading(latest, text, atLeast: 0.6)) confirmed = true;
      text = latest;
      return;
    }

    // Already shown: ignore tiny differences, and take real changes only
    // once they have been read twice.
    if (TextMatch.sameReading(latest, text, atLeast: 0.95)) {
      _pending = null;
      return;
    }
    final pending = _pending;
    if (pending != null &&
        TextMatch.sameReading(latest, pending, atLeast: 0.8)) {
      text = latest;
      _pending = null;
    } else {
      _pending = latest;
    }
  }
}
