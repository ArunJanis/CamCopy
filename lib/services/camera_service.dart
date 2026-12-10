import 'dart:math' as math;
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// One camera picture, handed to the text reader.
class CameraFrame {
  CameraFrame({
    required this.width,
    required this.height,
    required this.rotation,
    required Uint8List Function() toNv21,
  }) : _toNv21 = toNv21;

  /// Size of the picture as the camera sensor sees it (landscape).
  final int width;
  final int height;

  /// Degrees the picture must turn clockwise to stand upright.
  final int rotation;

  final Uint8List Function() _toNv21;

  /// The picture bytes in NV21 layout. Worked out only when first asked for,
  /// so frames that are skipped cost nothing.
  late final Uint8List nv21 = _toNv21();
}

/// Thin wrapper around the phone's back camera.
/// Nothing outside this file talks to the camera package directly.
class CameraService {
  CameraController? _controller;
  CameraDescription? _camera;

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
    _camera = camera;
  }

  /// Starts handing every camera picture to [onFrame].
  Future<void> startFrames(void Function(CameraFrame frame) onFrame) async {
    final controller = _controller;
    final camera = _camera;
    if (controller == null || camera == null) return;
    if (!controller.value.isInitialized || controller.value.isStreamingImages) {
      return;
    }
    // The app is portrait only, so the turn needed is the sensor's own angle.
    final rotation = camera.sensorOrientation;
    var described = false;
    await controller.startImageStream((image) {
      if (kDebugMode && !described) {
        described = true;
        _describe(image, rotation);
      }
      onFrame(
        CameraFrame(
          width: image.width,
          height: image.height,
          rotation: rotation,
          toNv21: () => _toNv21(image),
        ),
      );
    });
  }

  /// Stops handing pictures over. The live picture keeps running.
  Future<void> stopFrames() async {
    final controller = _controller;
    if (controller == null || !controller.value.isStreamingImages) return;
    try {
      await controller.stopImageStream();
    } catch (_) {
      // Already stopped.
    }
  }

  /// Holds the picture still on the screen and stops handing pictures over.
  Future<void> pause() async {
    await stopFrames();
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    if (controller.value.isPreviewPaused) return;
    await controller.pausePreview();
  }

  /// Lets the picture move again after [pause].
  Future<void> resume() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    if (!controller.value.isPreviewPaused) return;
    await controller.resumePreview();
  }

  /// Closes the camera and frees it for other apps.
  Future<void> stop() async {
    await stopFrames();
    final controller = _controller;
    _controller = null;
    _camera = null;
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

  /// Turns the phone's light on or off. Returns false when the phone has no
  /// light or refuses.
  Future<bool> setTorch(bool on) async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return false;
    try {
      await controller.setFlashMode(on ? FlashMode.torch : FlashMode.off);
      return true;
    } catch (_) {
      return false;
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

  /// Packs a camera picture into one NV21 buffer: all brightness bytes first,
  /// then the colour bytes as V, U pairs. Phones hand pictures over either
  /// already packed (one plane) or as three planes, often with padding at the
  /// end of each row; all of these come out the same.
  static Uint8List _toNv21(CameraImage image) {
    final width = image.width;
    final height = image.height;
    final halfWidth = width ~/ 2;
    final halfHeight = height ~/ 2;
    final out = Uint8List(width * height + 2 * halfWidth * halfHeight);

    if (image.planes.length == 1) {
      // Already NV21; drop any padding at the end of each row.
      final plane = image.planes.first;
      if (plane.bytesPerRow == width && plane.bytes.length >= out.length) {
        return plane.bytes.length == out.length
            ? plane.bytes
            : Uint8List.sublistView(plane.bytes, 0, out.length);
      }
      _copyRows(plane.bytes, plane.bytesPerRow, width, height + halfHeight, out, 0);
      return out;
    }

    final y = image.planes[0];
    final u = image.planes[1];
    final v = image.planes[2];
    var o = _copyRows(y.bytes, y.bytesPerRow, width, height, out, 0);

    final uBytes = u.bytes;
    final vBytes = v.bytes;
    final uStep = u.bytesPerPixel ?? 1;
    final vStep = v.bytesPerPixel ?? 1;
    for (var row = 0; row < halfHeight; row++) {
      final uStart = row * u.bytesPerRow;
      final vStart = row * v.bytesPerRow;
      for (var col = 0; col < halfWidth; col++) {
        final vi = vStart + col * vStep;
        final ui = uStart + col * uStep;
        out[o++] = vi < vBytes.length ? vBytes[vi] : 128;
        out[o++] = ui < uBytes.length ? uBytes[ui] : 128;
      }
    }
    return out;
  }

  /// Copies [rows] rows of [width] bytes from a padded buffer into [out],
  /// starting at [offset]. Returns the offset after the last byte written.
  static int _copyRows(
    Uint8List source,
    int stride,
    int width,
    int rows,
    Uint8List out,
    int offset,
  ) {
    var o = offset;
    for (var row = 0; row < rows; row++) {
      final start = row * stride;
      final end = math.min(start + width, source.length);
      if (end > start) out.setRange(o, o + (end - start), source, start);
      o += width;
    }
    return o;
  }

  /// Debug builds only: prints how this phone lays out camera pictures.
  static void _describe(CameraImage image, int rotation) {
    final planes = [
      for (final p in image.planes)
        '${p.bytes.length} bytes, row ${p.bytesPerRow}, step ${p.bytesPerPixel}',
    ];
    debugPrint(
      'CamCopy: frame ${image.width}x${image.height}, '
      'format ${image.format.raw}, turn $rotation, '
      '${image.planes.length} planes [${planes.join(' | ')}]',
    );
  }
}
