import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../services/camera_service.dart';
import '../services/permission_service.dart';
import '../services/text_reader_service.dart';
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

  /// Camera image held still.
  frozen,

  /// Text has just been copied.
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
    this.minOpeningTime = const Duration(milliseconds: 1500),
    this.maxOpeningTime = const Duration(seconds: 3),
    this.readInterval = const Duration(milliseconds: 500),
  }) : _camera = camera ?? CameraService(),
       _permissions = permissions ?? PermissionService(),
       _reader = reader ?? TextReaderService() {
    _lifecycle = AppLifecycleListener(onHide: _onHidden, onShow: _onShown);
  }

  final CameraService _camera;
  final PermissionService _permissions;
  final TextReaderService _reader;
  late final AppLifecycleListener _lifecycle;

  /// Once the logo is on screen, it stays at least this long.
  final Duration minOpeningTime;

  /// Once the logo is on screen, it stays at most this long, even if warm-up
  /// is slow. Also the longest the app waits for the logo to appear at all.
  final Duration maxOpeningTime;

  /// At most one camera picture is read in this time. Reading every picture
  /// would make cheap phones lag and heat up.
  final Duration readInterval;

  AppStage _stage = AppStage.opening;
  AppStage get stage => _stage;

  String _text = '';

  /// The cleaned text shown in the panel. Empty when nothing is readable.
  String get text => _text;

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

  // ---------------------------------------------------------------------------
  // What the screens read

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

  // ---------------------------------------------------------------------------
  // Warm-up and camera

  bool get _isLive => _stage == AppStage.live || _stage == AppStage.textFound;

  /// While the opening screen shows: load the text reader, and if the user
  /// allowed the camera on an earlier launch, start it too. The permission
  /// prompt waits until after the opening screen.
  Future<void> _warmUp() async {
    await Future.wait<void>([_warmUpReader(), _warmUpCamera()]);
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
    _text = '';
    _tracker.clear();
    _readyToRead = true;
    _setStage(AppStage.live);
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
      if (visit == _visit && !_disposed) _offer(_insideFrame(found));
    } catch (error) {
      // A picture that cannot be read is skipped; the next one comes soon.
      if (kDebugMode) debugPrint('CamCopy: could not read a picture: $error');
    } finally {
      await earliestNext;
      _readyToRead = true;
    }
  }

  /// The blocks whose centre is inside the reading area.
  List<FoundText> _insideFrame(List<FoundText> found) {
    final inside = found
        .where((block) => _readingArea.contains(block.box.center))
        .toList();
    if (kDebugMode && found.length != _lastFoundCount) {
      _lastFoundCount = found.length;
      debugPrint(
        'CamCopy: ${found.length} text blocks found, ${inside.length} inside '
        'the frame (frame ${_readingArea.left.toStringAsFixed(2)}, '
        '${_readingArea.top.toStringAsFixed(2)} to '
        '${_readingArea.right.toStringAsFixed(2)}, '
        '${_readingArea.bottom.toStringAsFixed(2)})',
      );
    }
    return inside;
  }

  /// Updates the panel with the blocks the tracker has confirmed.
  void _offer(List<FoundText> inside) {
    if (!_isLive) return;
    final text = TextCleaner.clean(_tracker.update(inside));
    if (text == _text) return;
    _text = text;
    _stage = text.isEmpty ? AppStage.live : AppStage.textFound;
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // App going to the background and coming back

  void _onHidden() {
    _hidden = true;
    _visit++;
    _text = '';
    _tracker.clear();
    if (_isLive || _stage == AppStage.error) {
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
    _lifecycle.dispose();
    unawaited(_camera.stop());
    unawaited(_reader.close());
    super.dispose();
  }
}
