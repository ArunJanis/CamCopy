import 'package:camera/camera.dart';
import 'package:flutter/widgets.dart';

/// Thin wrapper around the phone's back camera.
/// Nothing outside this file talks to the camera package directly.
class CameraService {
  CameraController? _controller;

  /// True once the camera is running and producing a picture.
  bool get isReady => _controller?.value.isInitialized ?? false;

  /// Size of the camera picture in portrait orientation, or null when the
  /// camera is not running.
  Size? get previewSize {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return null;
    final size = controller.value.previewSize;
    if (size == null) return null;
    // The camera reports its size in landscape; the app is portrait only.
    return Size(size.shortestSide, size.longestSide);
  }

  /// Opens the back camera. Does nothing if it is already open.
  Future<void> start() async {
    if (_controller != null) return;

    final cameras = await availableCameras();
    if (cameras.isEmpty) {
      throw CameraException('noCamera', 'No camera found on this phone.');
    }
    final camera = cameras.firstWhere(
      (c) => c.lensDirection == CameraLensDirection.back,
      orElse: () => cameras.first,
    );

    final controller = CameraController(
      camera,
      // 720p: sharp enough for printed text, light enough for cheap phones.
      ResolutionPreset.high,
      enableAudio: false,
      // The format the on-device text reader expects on Android.
      imageFormatGroup: ImageFormatGroup.nv21,
    );

    try {
      await controller.initialize();
    } catch (_) {
      await controller.dispose();
      rethrow;
    }
    _controller = controller;
  }

  /// Closes the camera and frees it for other apps.
  Future<void> stop() async {
    final controller = _controller;
    _controller = null;
    await controller?.dispose();
  }

  /// Focuses and sets brightness on a point of the picture.
  /// [point] runs from (0, 0) at the top left to (1, 1) at the bottom right.
  Future<void> focusAt(Offset point) async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    try {
      if (controller.value.focusPointSupported) {
        await controller.setFocusPoint(point);
      }
      if (controller.value.exposurePointSupported) {
        await controller.setExposurePoint(point);
      }
    } catch (_) {
      // Some phones refuse a focus point. The camera keeps auto-focusing.
    }
  }

  /// The live camera picture, or an empty box when the camera is not running.
  Widget buildPreview() {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      return const SizedBox.shrink();
    }
    return CameraPreview(controller);
  }
}
