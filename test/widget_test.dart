import 'dart:async';

import 'package:camcopy/logic/app_controller.dart';
import 'package:camcopy/ui/app_view.dart';
import 'package:camcopy/ui/camera_screen.dart';
import 'package:camcopy/ui/opening_screen.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('logo stays 1.5 s once it is on screen, then fades out', (
    tester,
  ) async {
    final controller = AppController();

    await tester.pumpWidget(
      ChangeNotifierProvider<AppController>.value(
        value: controller,
        child: const AppView(),
      ),
    );
    unawaited(controller.start());
    controller.openingShown();

    expect(find.byType(OpeningScreen), findsOneWidget);
    expect(find.byType(CameraScreen), findsNothing);

    // Warm-up finishes at once, but the logo holds for 1.5 s.
    await tester.pump(const Duration(milliseconds: 1400));
    expect(find.byType(OpeningScreen), findsOneWidget);
    expect(find.byType(CameraScreen), findsNothing);

    // After 1.5 s the camera screen fades in.
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump();
    expect(find.byType(OpeningScreen), findsNothing);
    expect(find.byType(CameraScreen), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    controller.dispose();
  });

  testWidgets('moves on after 3 s if the logo never appears', (tester) async {
    final controller = AppController();
    await tester.pumpWidget(const SizedBox.shrink());
    unawaited(controller.start());

    await tester.pump(const Duration(milliseconds: 2900));
    expect(controller.stage, AppStage.opening);

    await tester.pump(const Duration(milliseconds: 200));
    expect(controller.stage, AppStage.starting);

    controller.dispose();
  });
}
