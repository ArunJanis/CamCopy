import 'dart:async';

import 'package:flutter/foundation.dart';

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
    this.minOpeningTime = const Duration(milliseconds: 1500),
    this.maxOpeningTime = const Duration(seconds: 3),
  });

  /// Once the logo is on screen, it stays at least this long.
  final Duration minOpeningTime;

  /// Once the logo is on screen, it stays at most this long, even if warm-up
  /// is slow. Also the longest the app waits for the logo to appear at all.
  final Duration maxOpeningTime;

  AppStage _stage = AppStage.opening;
  AppStage get stage => _stage;

  final Completer<void> _openingShown = Completer<void>();
  bool _started = false;
  bool _disposed = false;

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

    _setStage(AppStage.starting);
  }

  /// Reported by the opening screen once its logo has been drawn, or once it
  /// knows the logo cannot be loaded.
  void openingShown() {
    if (!_openingShown.isCompleted) _openingShown.complete();
  }

  Future<void> _warmUpSafely() async {
    try {
      await _warmUp();
    } catch (_) {
      // Failures are reported once the camera screen is showing.
    }
  }

  /// Background work done during the opening screen.
  Future<void> _warmUp() async {}

  void _setStage(AppStage next) {
    if (_disposed || _stage == next) return;
    _stage = next;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
