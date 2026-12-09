import 'package:vibration/vibration.dart';

/// Thin wrapper around the phone's vibration motor.
class VibrationService {
  /// One short buzz the hand can feel.
  Future<void> buzz() async {
    try {
      await Vibration.vibrate(duration: 150);
    } catch (_) {
      // No vibration motor, or vibration switched off: nothing to do.
    }
  }
}
