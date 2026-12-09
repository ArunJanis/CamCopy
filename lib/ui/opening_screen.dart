import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../logic/app_controller.dart';
import 'brand.dart';

/// Brand screen shown at every launch. No buttons, nothing to tap.
class OpeningScreen extends StatelessWidget {
  const OpeningScreen({super.key});

  static const String logoAsset = 'assets/branding/marco_sofbox_dex_logo.png';

  /// Share of the screen width the logo takes up.
  static const double logoWidthFactor = 0.85;

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final pixelRatio = MediaQuery.devicePixelRatioOf(context);
    final logoWidth = screenWidth * logoWidthFactor;

    // Decode the logo at the exact number of physical pixels it fills:
    // pin-sharp on high-resolution screens, light on memory on cheap phones.
    final decodeWidth = (logoWidth * pixelRatio).round();

    return ColoredBox(
      color: Brand.navy,
      child: Center(
        child: Semantics(
          image: true,
          label: 'Marco SofBox Dex',
          child: decodeWidth <= 0
              ? const SizedBox.shrink()
              : Image.asset(
                  logoAsset,
                  width: logoWidth,
                  fit: BoxFit.contain,
                  cacheWidth: decodeWidth,
                  filterQuality: FilterQuality.medium,
                  excludeFromSemantics: true,
                  frameBuilder: _logoFrame,
                  errorBuilder: _logoMissing,
                ),
        ),
      ),
    );
  }

  /// Fades the logo in once it has loaded, and reports that it is on screen.
  static Widget _logoFrame(
    BuildContext context,
    Widget child,
    int? frame,
    bool wasSynchronouslyLoaded,
  ) {
    final drawn = wasSynchronouslyLoaded || frame != null;
    if (drawn) _reportShown(context);
    if (wasSynchronouslyLoaded) return child;
    return AnimatedOpacity(
      opacity: drawn ? 1 : 0,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
      child: child,
    );
  }

  /// If the logo cannot load, show plain navy and let the app move on.
  static Widget _logoMissing(
    BuildContext context,
    Object error,
    StackTrace? stackTrace,
  ) {
    _reportShown(context);
    return const SizedBox.shrink();
  }

  /// Tells the controller after the frame with the logo has been painted.
  static void _reportShown(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (context.mounted) context.read<AppController>().openingShown();
    });
  }
}
