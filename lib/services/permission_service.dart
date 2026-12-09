import 'package:permission_handler/permission_handler.dart';

/// Thin wrapper around Android's camera permission.
class PermissionService {
  /// Whether the user has already allowed the camera. Never shows a prompt.
  Future<bool> cameraAllowed() async {
    final status = await Permission.camera.status;
    return status.isGranted;
  }

  /// Shows Android's permission prompt when needed and returns the answer.
  /// Returns straight away, with no prompt, if the answer is already known.
  Future<bool> requestCamera() async {
    final status = await Permission.camera.request();
    return status.isGranted;
  }
}
