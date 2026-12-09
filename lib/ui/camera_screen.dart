import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../logic/app_controller.dart';
import 'brand.dart';

/// Main screen: the live camera picture, or a plain message when the camera
/// cannot be shown.
class CameraScreen extends StatelessWidget {
  const CameraScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AppController>();
    final stage = controller.stage;
    final previewSize = controller.previewSize;

    final Widget body;
    if (stage == AppStage.permissionDenied) {
      body = const _Message(
        'CamCopy needs the camera to read writing for you.\n\n'
        'To allow it, open your phone’s Settings, then Apps, '
        'then CamCopy, then Permissions.',
      );
    } else if (stage == AppStage.error) {
      body = const _Message(
        'The camera could not start.\n\nClose CamCopy and open it again.',
      );
    } else if (previewSize != null) {
      body = _LivePicture(
        previewSize: previewSize,
        preview: controller.buildPreview(),
        onTapAt: controller.focusAt,
      );
    } else {
      body = const _GettingReady();
    }

    return Scaffold(backgroundColor: Brand.navy, body: body);
  }
}

/// Full-screen camera picture. Tapping it focuses on that spot and shows a
/// gold ring there so the user sees the tap worked.
class _LivePicture extends StatefulWidget {
  const _LivePicture({
    required this.previewSize,
    required this.preview,
    required this.onTapAt,
  });

  final Size previewSize;
  final Widget preview;
  final ValueChanged<Offset> onTapAt;

  @override
  State<_LivePicture> createState() => _LivePictureState();
}

class _LivePictureState extends State<_LivePicture> {
  Offset? _ringAt;
  int _taps = 0;

  /// Turns a tap on the screen into a point on the camera picture, allowing
  /// for the edges of the picture that are cropped to fill the screen.
  void _onTapUp(TapUpDetails details, Size screen) {
    final picture = widget.previewSize;
    final scale = math.max(
      screen.width / picture.width,
      screen.height / picture.height,
    );
    final shownWidth = picture.width * scale;
    final shownHeight = picture.height * scale;
    final left = (screen.width - shownWidth) / 2;
    final top = (screen.height - shownHeight) / 2;
    final tap = details.localPosition;

    widget.onTapAt(
      Offset(
        _unit((tap.dx - left) / shownWidth),
        _unit((tap.dy - top) / shownHeight),
      ),
    );
    setState(() {
      _ringAt = tap;
      _taps++;
    });
  }

  static double _unit(double value) =>
      value < 0.0 ? 0.0 : (value > 1.0 ? 1.0 : value);

  @override
  Widget build(BuildContext context) {
    final picture = widget.previewSize;
    final ring = _ringAt;

    return LayoutBuilder(
      builder: (context, constraints) {
        final screen = constraints.biggest;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (details) => _onTapUp(details, screen),
          child: Stack(
            fit: StackFit.expand,
            children: [
              ClipRect(
                child: FittedBox(
                  fit: BoxFit.cover,
                  child: SizedBox(
                    width: picture.width,
                    height: picture.height,
                    child: widget.preview,
                  ),
                ),
              ),
              if (ring != null)
                Positioned(
                  left: ring.dx - _FocusRing.size / 2,
                  top: ring.dy - _FocusRing.size / 2,
                  child: IgnorePointer(child: _FocusRing(key: ValueKey(_taps))),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Gold ring that pops in where the user tapped, then fades away.
class _FocusRing extends StatelessWidget {
  const _FocusRing({super.key});

  static const double size = 88;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: const Duration(milliseconds: 1200),
      builder: (context, t, _) {
        final grow = Curves.easeOut.transform(t < 0.3 ? t / 0.3 : 1.0);
        final fade = t < 0.7 ? 1.0 : 1 - (t - 0.7) / 0.3;
        return Opacity(
          opacity: fade,
          child: Transform.scale(
            scale: 1.3 - 0.3 * grow,
            child: Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: Brand.gold, width: 5),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Shown while the camera is opening.
class _GettingReady extends StatelessWidget {
  const _GettingReady();

  @override
  Widget build(BuildContext context) {
    return const SafeArea(
      child: Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 56,
                height: 56,
                child: CircularProgressIndicator(
                  color: Brand.gold,
                  strokeWidth: 6,
                ),
              ),
              SizedBox(height: 32),
              Text(
                'Getting the camera ready…',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Brand.white,
                  fontSize: 26,
                  fontWeight: FontWeight.w600,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A plain-words message on navy, for when the camera cannot be shown.
class _Message extends StatelessWidget {
  const _Message(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Brand.white,
              fontSize: 24,
              fontWeight: FontWeight.w600,
              height: 1.35,
            ),
          ),
        ),
      ),
    );
  }
}
