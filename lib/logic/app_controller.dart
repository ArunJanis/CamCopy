import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../services/camera_service.dart';
import '../services/permission_service.dart';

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
    this.minOpeningTime = const Duration(milliseconds: 1500),
    this.maxOpeningTime = const Duration(seconds: 3),
  }) : _camera = camera ?? CameraService(),
       _permissions = permissions ?? PermissionService() {
    _lifecycle = AppLifecycleListener(onHide: _onHidden, onShow: _onShown);
  }

  final CameraService _camera;
  final PermissionService _permissions;
  late final AppLifecycleListener _lifecycle;

  /// Once the logo is on screen, it stays at least this long.
  final Duration minOpeningTime;

  /// Once the logo is on screen, it stays at most this long, even if warm-up
  /// is slow. Also the longest the app waits for the logo to appear at all.
  final Duration maxOpeningTime;

  AppStage _stage = AppStage.opening;
  AppStage get stage => _stage;

  final Completer<void> _openingShown = Completer<void>();
  Future<void> _cameraQueue = Future<void>.value();
  bool _started = false;
  bool _hidden = false;
  bool _disposed = false;

  /// Goes up by one each time the app leaves the screen, so camera work that
  /// started before that can tell it is out of date.
  int _visit = 0;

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
      _setStage(AppStage.live);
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
    if (_stage != AppStage.live) return;
    unawaited(_camera.focusAt(point));
  }

  // ---------------------------------------------------------------------------
  // Camera

  /// While the opening screen shows: if the user allowed the camera on an
  /// earlier launch, start it now. The permission prompt waits until after.
  Future<void> _warmUp() async {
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
    if (visit == _visit && _camera.isReady) _setStage(AppStage.live);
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
  // App going to the background and coming back

  void _onHidden() {
    _hidden = true;
    _visit++;
    if (_stage == AppStage.live || _stage == AppStage.error) {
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
    super.dispose();
  }
}
