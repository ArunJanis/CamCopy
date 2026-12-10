import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../services/camera_service.dart';
import '../services/clipboard_service.dart';
import '../services/permission_service.dart';
import '../services/speech_service.dart';
import '../services/text_reader_service.dart';
import '../services/vibration_service.dart';
import 'text_cleaner.dart';
import 'text_tracker.dart';

/// Every state the app can be in. The screens draw exactly one of these.
enum AppStage {
  /// Brand screen while the app warms up.
  opening,

  /// Camera screen shown, camera not ready yet.
  starting,

  /// Camera running, no readable text in view.
  live,

  /// Camera running, readable text shown in the panel.
  textFound,

  /// Text was copied; the camera picture is held still and the copied text
  /// stays in the panel until the user scans again.
  frozen,

  /// Text has just been copied: as [frozen], with a big "Copied" message.
  copied,

  /// The user has not allowed camera access.
  permissionDenied,

  /// Something went wrong that the user needs to know about.
  error,
}

class AppController extends ChangeNotifier {
  AppController({
    CameraService? camera,
    PermissionService? permissions,
    TextReaderService? reader,
    ClipboardService? clipboard,
    SpeechService? speech,
    VibrationService? vibration,
    this.minOpeningTime = const Duration(milliseconds: 1500),
    this.maxOpeningTime = const Duration(seconds: 3),
    this.readInterval = const Duration(milliseconds: 500),
    this.copiedMessageTime = const Duration(milliseconds: 2500),
  }) : _camera = camera ?? CameraService(),
       _permissions = permissions ?? PermissionService(),
       _reader = reader ?? TextReaderService(),
       _clipboard = clipboard ?? ClipboardService(),
       _speech = speech ?? SpeechService(),
       _vibration = vibration ?? VibrationService() {
    _lifecycle = AppLifecycleListener(onHide: _onHidden, onShow: _onShown);
  }

  final CameraService _camera;
  final PermissionService _permissions;
  final TextReaderService _reader;
  final ClipboardService _clipboard;
  final SpeechService _speech;
  final VibrationService _vibration;
  late final AppLifecycleListener _lifecycle;

  /// Once the logo is on screen, it stays at least this long.
  final Duration minOpeningTime;

  /// Once the logo is on screen, it stays at most this long, even if warm-up
  /// is slow. Also the longest the app waits for the logo to appear at all.
  final Duration maxOpeningTime;

  /// At most one camera picture is read in this time. Reading every picture
  /// would make cheap phones lag and heat up.
  final Duration readInterval;

  /// How long the big "Copied" message stays on screen.
  final Duration copiedMessageTime;

  /// Right after a copy, taps on the button are ignored for this long, so a
  /// shaky double tap does not hit SCAN AGAIN by accident.
  static const Duration _doubleTapGuard = Duration(milliseconds: 800);

  /// Writing may poke out of the gold frame by this much, as a share of the
  /// picture, and still count as inside. Allows for the frame and the text
  /// boxes being a little off.
  static const double _frameAllowance = 0.02;

  AppStage _stage = AppStage.opening;
  AppStage get stage => _stage;

  /// The parts of text in the panel: one per block of writing, cleaned, in
  /// reading order, each with where it sits in the picture.
  List<FoundText> _parts = const [];

  final Completer<void> _openingShown = Completer<void>();
  Future<void> _cameraQueue = Future<void>.value();
  bool _started = false;
  bool _hidden = false;
  bool _disposed = false;

  /// Goes up by one each time the app leaves the screen, so work that
  /// started before that can tell it is out of date.
  int _visit = 0;

  /// Part of the picture to read, from (0, 0) at the top left to (1, 1) at
  /// the bottom right. Set by the camera screen to the area inside the frame.
  Rect _readingArea = const Rect.fromLTRB(0, 0, 1, 1);

  /// True while the reader may take a new picture.
  bool _readyToRead = true;

  /// Follows each block of text from read to read, so the panel is steady.
  final TextTracker _tracker = TextTracker();

  /// Debug builds only: block count from the last read, to log changes.
  int _lastFoundCount = -1;

  /// True while a finger is on the text panel.
  bool _panelTouched = false;

  /// True while the panel asks the user to hold the phone further away.
  bool _writingCutOff = false;

  /// Reads in a row with writing cut off and nothing to show, up to 2.
  int _cutOffReads = 0;

  /// Reads in a row with nothing cut off, up to 2.
  int _clearReads = 0;

  /// Ends the big "Copied" message.
  Timer? _copiedTimer;

  /// True while the text is being put on the clipboard.
  bool _copying = false;

  /// True for a moment after a copy, while SCAN AGAIN ignores taps.
  bool _justCopied = false;
  Timer? _justCopiedTimer;

  // ---------------------------------------------------------------------------
  // What the screens read

  /// The parts of text shown in the panel, in reading order. Empty when
  /// nothing is readable. While the picture is held after a copy: only the
  /// parts that were copied.
  List<String> get parts => [for (final part in _parts) part.text];

  /// All the text shown in the panel, one part per line.
  String get text => parts.join('\n');

  /// While the picture is held after a copy: where the copied parts sit in
  /// the picture, from (0, 0) at the top left to (1, 1) at the bottom right.
  /// Empty at all other times.
  List<Rect> get copiedBoxes =>
      _isHeld ? [for (final part in _parts) part.box] : const [];

  /// True when writing is in view but cut off by the gold frame, and there
  /// is nothing else to show. The panel then asks the user to hold the phone
  /// a little further away.
  bool get writingCutOff => _writingCutOff;

  /// Camera picture size in portrait, or null while the camera is not running.
  Size? get previewSize => _camera.previewSize;

  /// The live camera picture.
  Widget buildPreview() => _camera.buildPreview();

  // ---------------------------------------------------------------------------
  // What the screens report

  /// Runs once at launch. Warm-up starts straight away, behind the opening
  /// screen. The opening-screen clock only starts once the logo is actually
  /// drawn, so slow phones still show it for the full minimum time.
  Future<void> start() async {
    if (_started) return;
    _started = true;

    final warmUp = _warmUpSafely();

    final shown = await _openingShown.future
        .then((_) => true)
        .timeout(maxOpeningTime, onTimeout: () => false);

    if (shown) {
      await Future.wait<void>([
        Future<void>.delayed(minOpeningTime),
        warmUp.timeout(maxOpeningTime, onTimeout: () {}),
      ]);
    }
    if (_disposed) return;

    if (_camera.isReady && !_hidden) {
      _goLive();
    } else {
      _setStage(AppStage.starting);
      await _openCamera();
    }
  }

  /// Reported by the opening screen once its logo has been drawn, or once it
  /// knows the logo cannot be loaded.
  void openingShown() {
    if (!_openingShown.isCompleted) _openingShown.complete();
  }

  /// Reported by the camera screen when the user taps the picture.
  /// [point] runs from (0, 0) at the top left to (1, 1) at the bottom right.
  void focusAt(Offset point) {
    if (!_isLive) return;
    unawaited(_camera.focusAt(point));
  }

  /// Reported by the camera screen: the part of the picture inside the frame.
  void setReadingArea(Rect area) {
    _readingArea = area;
  }

  /// Reported by the text panel when a finger goes onto it and when the last
  /// finger leaves it. While a finger is on the panel its parts stay exactly
  /// as they are, so the part under the finger cannot change or move away
  /// just as it is tapped.
  void touchingPanel(bool touching) {
    _panelTouched = touching;
  }

  /// Reported by the COPY ALL button. Copies every part in the panel.
  Future<void> copyAll() => _copyParts(_parts);

  /// Reported when the user taps one part in the panel. Copies only the part
  /// at [index] in [parts].
  Future<void> copyPart(int index) async {
    if (index < 0 || index >= _parts.length) return;
    await _copyParts([_parts[index]]);
  }

  /// Reported by the SCAN AGAIN button. Goes back to the live camera.
  Future<void> scanAgain() async {
    if (!_isHeld) return;
    if (_justCopied) return;
    _endCopied();
    unawaited(_speech.stop().catchError((Object _) {}));

    try {
      await _runCamera(_camera.resume);
    } catch (error) {
      if (kDebugMode) debugPrint('CamCopy: could not resume the camera: $error');
      _setStage(AppStage.error);
      return;
    }
    if (!_disposed && !_hidden) _goLive();
  }

  // ---------------------------------------------------------------------------
  // Copying

  bool get _isLive => _stage == AppStage.live || _stage == AppStage.textFound;

  bool get _isHeld => _stage == AppStage.copied || _stage == AppStage.frozen;

  /// Puts [parts] on the clipboard, one per line, holds the picture still,
  /// and confirms with a message, a buzz and the spoken word "Copied".
  Future<void> _copyParts(List<FoundText> parts) async {
    if (_copying || _stage != AppStage.textFound || parts.isEmpty) return;

    _copying = true;
    try {
      await _clipboard.copy([for (final part in parts) part.text].join('\n'));
    } catch (error) {
      if (kDebugMode) debugPrint('CamCopy: could not copy: $error');
      return;
    } finally {
      _copying = false;
    }
    if (_disposed || _hidden || !_isLive) return;

    // The panel and the outline on the picture show exactly what went onto
    // the clipboard, even if a read finished while it was being copied.
    _parts = parts;
    _setStage(AppStage.copied);
    unawaited(
      _runCamera(_camera.pause).catchError((Object error) {
        if (kDebugMode) debugPrint('CamCopy: could not hold the picture: $error');
      }),
    );
    unawaited(_vibration.buzz());
    unawaited(_sayQuietly('Copied'));

    _justCopied = true;
    _justCopiedTimer?.cancel();
    _justCopiedTimer = Timer(_doubleTapGuard, () => _justCopied = false);

    _copiedTimer?.cancel();
    _copiedTimer = Timer(copiedMessageTime, () {
      if (_stage == AppStage.copied) _setStage(AppStage.frozen);
    });
  }

  Future<void> _sayQuietly(String words) async {
    try {
      await _speech.say(words);
    } catch (error) {
      // No voice installed: the message and the buzz still confirm the copy.
      if (kDebugMode) debugPrint('CamCopy: could not speak: $error');
    }
  }

  void _endCopied() {
    _copiedTimer?.cancel();
    _copiedTimer = null;
    _justCopiedTimer?.cancel();
    _justCopiedTimer = null;
    _justCopied = false;
  }

  // ---------------------------------------------------------------------------
  // Warm-up and camera

  /// While the opening screen shows: load the text reader, and if the user
  /// allowed the camera on an earlier launch, start it too. The permission
  /// prompt waits until after the opening screen.
  Future<void> _warmUp() async {
    await Future.wait<void>([_warmUpReader(), _warmUpCamera(), _warmUpSpeech()]);
  }

  Future<void> _warmUpSpeech() async {
    try {
      await _speech.warmUp();
    } catch (error) {
      // The voice is prepared on first use instead.
      if (kDebugMode) debugPrint('CamCopy: voice warm-up failed: $error');
    }
  }

  Future<void> _warmUpReader() async {
    try {
      await _reader.warmUp();
    } catch (error) {
      // The first real read loads the reader instead, a little slower.
      if (kDebugMode) debugPrint('CamCopy: text reader warm-up failed: $error');
    }
  }

  Future<void> _warmUpCamera() async {
    if (await _permissions.cameraAllowed()) {
      await _startCamera();
    }
  }

  Future<void> _warmUpSafely() async {
    try {
      await _warmUp();
    } catch (_) {
      // Tried again, with errors shown, once the opening screen is gone.
    }
  }

  /// Asks for the camera if needed, then starts it.
  Future<void> _openCamera() async {
    if (_hidden || _disposed) return;
    final visit = _visit;

    final bool allowed;
    try {
      allowed = await _permissions.requestCamera();
    } catch (_) {
      _setStage(AppStage.error);
      return;
    }
    if (visit != _visit || _disposed) return;
    if (!allowed) {
      _setStage(AppStage.permissionDenied);
      return;
    }

    try {
      await _startCamera();
    } catch (_) {
      if (visit == _visit) _setStage(AppStage.error);
      return;
    }
    if (visit == _visit && _camera.isReady) _goLive();
  }

  /// Shows the live picture and starts reading text from it.
  void _goLive() {
    if (_disposed) return;
    _clearReading();
    _readyToRead = true;
    _stage = AppStage.live;
    notifyListeners();
    unawaited(
      _runCamera(() async {
        if (_hidden || _disposed) return;
        await _camera.startFrames(_onFrame);
      }).catchError((Object error) {
        if (kDebugMode) debugPrint('CamCopy: could not start reading: $error');
      }),
    );
  }

  Future<void> _startCamera() => _runCamera(() async {
    if (_hidden || _disposed) return;
    await _camera.start();
  });

  Future<void> _stopCamera() => _runCamera(() async {
    try {
      await _camera.stop();
    } catch (_) {
      // Closing can only fail if the camera is already gone.
    }
  });

  /// Runs camera work one job at a time, so opening and closing never overlap.
  Future<void> _runCamera(Future<void> Function() job) {
    final next = _cameraQueue.then((_) => job());
    _cameraQueue = next.catchError((Object _) {});
    return next.whenComplete(() {
      if (!_disposed) notifyListeners();
    });
  }

  // ---------------------------------------------------------------------------
  // Reading text

  /// Called for every camera picture. Takes at most one picture per
  /// [readInterval], and none while the previous one is still being read.
  void _onFrame(CameraFrame frame) {
    if (!_readyToRead || !_isLive || _hidden || _disposed) return;
    _readyToRead = false;
    unawaited(_read(frame, _visit));
  }

  Future<void> _read(CameraFrame frame, int visit) async {
    final earliestNext = Future<void>.delayed(readInterval);
    try {
      final found = await _reader.read(frame);
      if (visit == _visit && !_disposed) _offer(found);
    } catch (error) {
      // A picture that cannot be read is skipped; the next one comes soon.
      if (kDebugMode) debugPrint('CamCopy: could not read a picture: $error');
    } finally {
      await earliestNext;
      _readyToRead = true;
    }
  }

  /// Takes the blocks found in one picture, keeps those that sit fully
  /// inside the frame, and updates the panel when its parts have changed.
  /// Blocks cut off by the frame are left out: they are usually broken
  /// words from the edge of the page, such as "rma" or "Vol-".
  void _offer(List<FoundText> found) {
    if (!_isLive) return;

    final inside = <FoundText>[];
    var cutOff = false;
    for (final block in found) {
      if (_fitsInFrame(block.box)) {
        inside.add(block);
      } else if (_readingArea.contains(block.box.center)) {
        cutOff = true;
      }
    }
    _logBlocks(found.length, inside.length);

    final parts = <FoundText>[];
    for (final block in _tracker.update(inside)) {
      final text = TextCleaner.cleanBlock(block.text);
      if (text.isNotEmpty) parts.add(FoundText(text, block.box));
    }

    // While a finger is on the panel, its parts stay exactly as they are.
    var changed = false;
    if (!_panelTouched || _parts.isEmpty) {
      changed = !listEquals(_textsOf(parts), _textsOf(_parts));
      _parts = parts;
      if (changed) {
        _stage = parts.isEmpty ? AppStage.live : AppStage.textFound;
      }
    }

    final wasCutOff = _writingCutOff;
    _noteCutOff(cutOff: cutOff, nothingShown: _parts.isEmpty);
    if (changed || _writingCutOff != wasCutOff) notifyListeners();
  }

  /// True when [box] sits inside the frame, give or take [_frameAllowance].
  bool _fitsInFrame(Rect box) {
    final allowed = _readingArea.inflate(_frameAllowance);
    return box.left >= allowed.left &&
        box.top >= allowed.top &&
        box.right <= allowed.right &&
        box.bottom <= allowed.bottom;
  }

  /// Turns the "further away" hint on after two reads in a row with writing
  /// cut off and nothing to show, and off as soon as there is text to show
  /// or after two reads in a row with nothing cut off. Waiting for two reads
  /// keeps the hint from flickering.
  void _noteCutOff({required bool cutOff, required bool nothingShown}) {
    if (!nothingShown) {
      _cutOffReads = 0;
      _clearReads = 0;
      _writingCutOff = false;
    } else if (cutOff) {
      _clearReads = 0;
      if (_cutOffReads < 2) _cutOffReads++;
      if (_cutOffReads == 2) _writingCutOff = true;
    } else {
      _cutOffReads = 0;
      if (_clearReads < 2) _clearReads++;
      if (_clearReads == 2) _writingCutOff = false;
    }
  }

  /// Forgets everything read so far, for a fresh scan.
  void _clearReading() {
    _parts = const [];
    _tracker.clear();
    _panelTouched = false;
    _writingCutOff = false;
    _cutOffReads = 0;
    _clearReads = 0;
  }

  static List<String> _textsOf(List<FoundText> parts) => [
    for (final part in parts) part.text,
  ];

  void _logBlocks(int found, int inside) {
    if (!kDebugMode || found == _lastFoundCount) return;
    _lastFoundCount = found;
    debugPrint(
      'CamCopy: $found text blocks found, $inside fully inside the frame '
      '(frame ${_readingArea.left.toStringAsFixed(2)}, '
      '${_readingArea.top.toStringAsFixed(2)} to '
      '${_readingArea.right.toStringAsFixed(2)}, '
      '${_readingArea.bottom.toStringAsFixed(2)})',
    );
  }

  // ---------------------------------------------------------------------------
  // App going to the background and coming back

  void _onHidden() {
    _hidden = true;
    _visit++;
    _clearReading();
    _endCopied();
    unawaited(_speech.stop().catchError((Object _) {}));
    // A held picture cannot survive the camera closing, so coming back
    // always starts a fresh scan. The copied text is safe on the clipboard.
    if (_isLive || _isHeld || _stage == AppStage.error) {
      _setStage(AppStage.starting);
    }
    unawaited(_stopCamera());
  }

  void _onShown() {
    _hidden = false;
    switch (_stage) {
      case AppStage.opening:
        // start() is still running and opens the camera when it is done.
        break;
      case AppStage.starting:
      case AppStage.permissionDenied:
      case AppStage.error:
        // permissionDenied: the user may have allowed the camera in Settings.
        _setStage(AppStage.starting);
        unawaited(_openCamera());
      case AppStage.live:
      case AppStage.textFound:
      case AppStage.frozen:
      case AppStage.copied:
        unawaited(_openCamera());
    }
  }

  // ---------------------------------------------------------------------------

  void _setStage(AppStage next) {
    if (_disposed || _stage == next) return;
    _stage = next;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _endCopied();
    _lifecycle.dispose();
    unawaited(_camera.stop());
    unawaited(_reader.close());
    unawaited(_speech.stop().catchError((Object _) {}));
    super.dispose();
  }
}
