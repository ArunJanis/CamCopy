import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../logic/app_controller.dart';
import 'brand.dart';
import 'camera_screen.dart';
import 'opening_screen.dart';

class AppView extends StatelessWidget {
  const AppView({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'CamCopy',
      debugShowCheckedModeBanner: false,
      theme: Brand.theme(),
      home: const AnnotatedRegion<SystemUiOverlayStyle>(
        value: Brand.systemBars,
        child: _StageView(),
      ),
    );
  }
}

/// Picks the screen for the current stage and fades between screens.
class _StageView extends StatelessWidget {
  const _StageView();

  static const Duration fadeTime = Duration(milliseconds: 500);

  @override
  Widget build(BuildContext context) {
    final stage = context.select<AppController, AppStage>((c) => c.stage);

    final Widget screen = switch (stage) {
      AppStage.opening => const OpeningScreen(key: ValueKey('opening')),
      _ => const CameraScreen(key: ValueKey('camera')),
    };

    return ColoredBox(
      color: Brand.navy,
      child: AnimatedSwitcher(
        duration: fadeTime,
        switchInCurve: Curves.easeOut,
        switchOutCurve: Curves.easeIn,
        child: screen,
      ),
    );
  }
}
