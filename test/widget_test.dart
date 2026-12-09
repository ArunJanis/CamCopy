import 'dart:async';

import 'package:camcopy/logic/app_controller.dart';
import 'package:camcopy/services/camera_service.dart';
import 'package:camcopy/services/permission_service.dart';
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
  Future<void> stop() async {
    _running = false;
  }

  @override
  Future<void> focusAt(Offset point) async {}

  @override
  Widget buildPreview() => const ColoredBox(color: Color(0xFF000000));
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

void main() {
  testWidgets('camera starts behind the logo, then shows after 1.5 s', (
    tester,
  ) async {
    final camera = FakeCamera();
    final controller = AppController(
      camera: camera,
      permissions: FakePermissions(allowed: true),
    );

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

    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets('moves on after 3 s if the logo never appears', (tester) async {
    final controller = AppController(
      camera: FakeCamera(),
      permissions: FakePermissions(allowed: true),
    );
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
    final controller = AppController(camera: camera, permissions: permissions);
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
    final controller = AppController(
      camera: FakeCamera(fails: true),
      permissions: FakePermissions(allowed: true),
    );
    await tester.pumpWidget(const SizedBox.shrink());
    unawaited(controller.start());
    controller.openingShown();

    await tester.pump(const Duration(milliseconds: 1600));
    expect(controller.stage, AppStage.error);

    controller.dispose();
  });
}
