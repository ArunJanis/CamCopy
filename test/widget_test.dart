import 'dart:async';
import 'dart:typed_data';

import 'package:camcopy/logic/app_controller.dart';
import 'package:camcopy/services/camera_service.dart';
import 'package:camcopy/services/permission_service.dart';
import 'package:camcopy/services/text_reader_service.dart';
import 'package:camcopy/ui/app_view.dart';
import 'package:camcopy/ui/camera_screen.dart';
import 'package:camcopy/ui/opening_screen.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

/// Stands in for the real camera so tests run without a phone.
class FakeCamera implements CameraService {
  FakeCamera({this.fails = false});

  final bool fails;
  bool _running = false;
  int starts = 0;
  void Function(CameraFrame frame)? _onFrame;

  @override
  bool get isReady => _running;

  @override
  Size? get previewSize => _running ? const Size(720, 1280) : null;

  @override
  Future<void> start() async {
    starts++;
    if (fails) throw StateError('camera failed');
    _running = true;
  }

  @override
  Future<void> startFrames(void Function(CameraFrame frame) onFrame) async {
    _onFrame = onFrame;
  }

  @override
  Future<void> stopFrames() async {
    _onFrame = null;
  }

  @override
  Future<void> stop() async {
    _onFrame = null;
    _running = false;
  }

  @override
  Future<void> focusAt(Offset point) async {}

  @override
  Widget buildPreview() => const ColoredBox(color: Color(0xFF000000));

  /// Hands one camera picture to the app, as the real camera does 30 times
  /// a second.
  void sendFrame() {
    _onFrame?.call(
      CameraFrame(width: 4, height: 4, rotation: 90, toNv21: () => Uint8List(24)),
    );
  }
}

/// Stands in for Android's permission prompt.
class FakePermissions implements PermissionService {
  FakePermissions({required this.allowed});

  final bool allowed;
  int requests = 0;

  @override
  Future<bool> cameraAllowed() async => allowed;

  @override
  Future<bool> requestCamera() async {
    requests++;
    return allowed;
  }
}

/// Stands in for the text reader. Returns whatever [next] holds.
class FakeReader implements TextReaderService {
  List<FoundText> next = const [];
  int reads = 0;

  @override
  Future<void> warmUp() async {}

  @override
  Future<List<FoundText>> read(CameraFrame frame) async {
    reads++;
    return next;
  }

  @override
  Future<void> close() async {}
}

/// A block of text in the middle of the picture.
FoundText found(String text) =>
    FoundText(text, const Rect.fromLTRB(0.2, 0.40, 0.8, 0.46));

final phoneNumber = found('Call 98765 43210');

AppController makeController({
  FakeCamera? camera,
  bool allowed = true,
  FakePermissions? permissions,
  FakeReader? reader,
}) {
  return AppController(
    camera: camera ?? FakeCamera(),
    permissions: permissions ?? FakePermissions(allowed: allowed),
    reader: reader ?? FakeReader(),
  );
}

void main() {
  testWidgets('camera starts behind the logo, then shows after 1.5 s', (
    tester,
  ) async {
    final camera = FakeCamera();
    final controller = makeController(camera: camera);

    await tester.pumpWidget(
      ChangeNotifierProvider<AppController>.value(
        value: controller,
        child: const AppView(),
      ),
    );
    unawaited(controller.start());
    controller.openingShown();
    await tester.pump();

    // The camera is already running while the logo is still showing.
    expect(camera.isReady, isTrue);
    expect(find.byType(OpeningScreen), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 1400));
    expect(find.byType(OpeningScreen), findsOneWidget);
    expect(find.byType(CameraScreen), findsNothing);

    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect(find.byType(OpeningScreen), findsNothing);
    expect(find.byType(CameraScreen), findsOneWidget);
    expect(controller.stage, AppStage.live);
    expect(find.text('Point the camera at some writing'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets('moves on after 3 s if the logo never appears', (tester) async {
    final controller = makeController();
    await tester.pumpWidget(const SizedBox.shrink());
    unawaited(controller.start());

    await tester.pump(const Duration(milliseconds: 2900));
    expect(controller.stage, AppStage.opening);

    await tester.pump(const Duration(milliseconds: 200));
    expect(controller.stage, AppStage.live);

    controller.dispose();
  });

  testWidgets('asks for the camera only after the logo', (tester) async {
    final camera = FakeCamera();
    final permissions = FakePermissions(allowed: false);
    final controller = makeController(camera: camera, permissions: permissions);
    await tester.pumpWidget(const SizedBox.shrink());
    unawaited(controller.start());
    controller.openingShown();

    await tester.pump(const Duration(milliseconds: 1400));
    expect(permissions.requests, 0);

    await tester.pump(const Duration(milliseconds: 200));
    expect(permissions.requests, 1);
    expect(controller.stage, AppStage.permissionDenied);
    expect(camera.starts, 0);

    controller.dispose();
  });

  testWidgets('shows the error state if the camera cannot start', (
    tester,
  ) async {
    final controller = makeController(camera: FakeCamera(fails: true));
    await tester.pumpWidget(const SizedBox.shrink());
    unawaited(controller.start());
    controller.openingShown();

    await tester.pump(const Duration(milliseconds: 1600));
    expect(controller.stage, AppStage.error);

    controller.dispose();
  });

  group('reading text', () {
    late FakeCamera camera;
    late FakeReader reader;
    late AppController controller;

    Future<void> goLive(WidgetTester tester) async {
      camera = FakeCamera();
      reader = FakeReader();
      controller = makeController(camera: camera, reader: reader);
      await tester.pumpWidget(const SizedBox.shrink());
      unawaited(controller.start());
      controller.openingShown();
      await tester.pump(const Duration(milliseconds: 1600));
      expect(controller.stage, AppStage.live);
    }

    testWidgets('shows text only after two matching reads', (tester) async {
      await goLive(tester);
      reader.next = [phoneNumber];

      camera.sendFrame();
      await tester.pump();
      expect(controller.text, isEmpty);

      await tester.pump(const Duration(milliseconds: 500));
      camera.sendFrame();
      await tester.pump();
      expect(controller.text, 'Call 98765 43210');
      expect(controller.stage, AppStage.textFound);

      await tester.pump(const Duration(milliseconds: 500));
      controller.dispose();
    });

    testWidgets('the panel on screen shows the text that was read', (
      tester,
    ) async {
      camera = FakeCamera();
      reader = FakeReader();
      controller = makeController(camera: camera, reader: reader);
      await tester.pumpWidget(
        ChangeNotifierProvider<AppController>.value(
          value: controller,
          child: const AppView(),
        ),
      );
      unawaited(controller.start());
      controller.openingShown();
      await tester.pump(const Duration(milliseconds: 1600));
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text('Point the camera at some writing'), findsOneWidget);

      reader.next = [phoneNumber];
      camera.sendFrame();
      await tester.pump(const Duration(milliseconds: 500));
      camera.sendFrame();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Call 98765 43210'), findsOneWidget);
      expect(find.text('Point the camera at some writing'), findsNothing);

      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    });

    testWidgets('reads at most one picture every half second', (tester) async {
      await goLive(tester);

      camera.sendFrame();
      camera.sendFrame();
      camera.sendFrame();
      await tester.pump(const Duration(milliseconds: 400));
      camera.sendFrame();
      await tester.pump();
      expect(reader.reads, 1);

      await tester.pump(const Duration(milliseconds: 100));
      camera.sendFrame();
      await tester.pump();
      expect(reader.reads, 2);

      await tester.pump(const Duration(milliseconds: 500));
      controller.dispose();
    });

    testWidgets('ignores text outside the gold frame', (tester) async {
      await goLive(tester);
      controller.setReadingArea(const Rect.fromLTRB(0, 0, 1, 0.3));
      reader.next = [phoneNumber];

      camera.sendFrame();
      await tester.pump(const Duration(milliseconds: 500));
      camera.sendFrame();
      await tester.pump();
      expect(controller.text, isEmpty);
      expect(controller.stage, AppStage.live);

      await tester.pump(const Duration(milliseconds: 500));
      controller.dispose();
    });

    testWidgets('accepts two reads that differ by one misread letter', (
      tester,
    ) async {
      await goLive(tester);
      reader.next = [found('Call 98765 43210')];
      camera.sendFrame();
      await tester.pump(const Duration(milliseconds: 500));
      reader.next = [found('Cali 98765 43210')];
      camera.sendFrame();
      await tester.pump(const Duration(milliseconds: 500));

      expect(controller.text, 'Cali 98765 43210');
      expect(controller.stage, AppStage.textFound);

      controller.dispose();
    });

    testWidgets('never shows a number until two reads agree on every digit', (
      tester,
    ) async {
      await goLive(tester);
      reader.next = [found('Call 98765 43210')];
      camera.sendFrame();
      await tester.pump(const Duration(milliseconds: 500));
      reader.next = [found('Call 98766 43210')];
      camera.sendFrame();
      await tester.pump(const Duration(milliseconds: 500));
      expect(controller.text, isEmpty);

      camera.sendFrame();
      await tester.pump(const Duration(milliseconds: 500));
      expect(controller.text, 'Call 98766 43210');

      controller.dispose();
    });

    testWidgets('does not twitch over one letter in a long text', (
      tester,
    ) async {
      const text =
          'Take one tablet twice a day after food. Keep away from children.';
      await goLive(tester);
      reader.next = [found(text)];
      camera.sendFrame();
      await tester.pump(const Duration(milliseconds: 500));
      camera.sendFrame();
      await tester.pump(const Duration(milliseconds: 500));
      expect(controller.text, text);

      reader.next = [found(text.replaceFirst('tablet', 'tabiet'))];
      camera.sendFrame();
      await tester.pump(const Duration(milliseconds: 500));
      camera.sendFrame();
      await tester.pump(const Duration(milliseconds: 500));
      expect(controller.text, text);

      controller.dispose();
    });

    testWidgets('clears the panel once the text is gone for two reads', (
      tester,
    ) async {
      await goLive(tester);
      reader.next = [phoneNumber];
      camera.sendFrame();
      await tester.pump(const Duration(milliseconds: 500));
      camera.sendFrame();
      await tester.pump(const Duration(milliseconds: 500));
      expect(controller.stage, AppStage.textFound);

      reader.next = const [];
      camera.sendFrame();
      await tester.pump(const Duration(milliseconds: 500));
      expect(controller.stage, AppStage.textFound);
      camera.sendFrame();
      await tester.pump(const Duration(milliseconds: 500));
      expect(controller.text, isEmpty);
      expect(controller.stage, AppStage.live);

      controller.dispose();
    });
  });
}
