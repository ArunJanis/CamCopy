import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../logic/app_controller.dart';
import 'brand.dart';

/// Main screen: the live camera picture with a gold frame, and below it a
/// light panel showing the text found inside the frame.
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
      body = Column(
        children: [
          Expanded(
            child: _CameraArea(
              previewSize: previewSize,
              preview: controller.buildPreview(),
              onTapAt: controller.focusAt,
              onReadingArea: controller.setReadingArea,
            ),
          ),
          _TextPanel(text: controller.text),
        ],
      );
    } else {
      body = const _GettingReady();
    }

    return Scaffold(backgroundColor: Brand.navy, body: body);
  }
}

/// Fits the camera picture so it fills an area, cropping the edges that do
/// not fit, and converts positions on screen to positions on the picture.
class _CoverFit {
  _CoverFit(Size picture, Size area) {
    final scale = math.max(
      area.width / picture.width,
      area.height / picture.height,
    );
    _shown = Size(picture.width * scale, picture.height * scale);
    _left = (area.width - _shown.width) / 2;
    _top = (area.height - _shown.height) / 2;
  }

  late final Size _shown;
  late final double _left;
  late final double _top;

  /// A point on screen as a point on the picture, from (0, 0) to (1, 1).
  Offset toPicture(Offset point) => Offset(
    _unit((point.dx - _left) / _shown.width),
    _unit((point.dy - _top) / _shown.height),
  );

  Rect rectToPicture(Rect rect) =>
      Rect.fromPoints(toPicture(rect.topLeft), toPicture(rect.bottomRight));

  static double _unit(double value) =>
      value < 0.0 ? 0.0 : (value > 1.0 ? 1.0 : value);
}

/// The live camera picture with the gold reading frame. Tapping focuses on
/// that spot and shows a gold ring there so the user sees the tap worked.
class _CameraArea extends StatefulWidget {
  const _CameraArea({
    required this.previewSize,
    required this.preview,
    required this.onTapAt,
    required this.onReadingArea,
  });

  final Size previewSize;
  final Widget preview;
  final ValueChanged<Offset> onTapAt;
  final ValueChanged<Rect> onReadingArea;

  @override
  State<_CameraArea> createState() => _CameraAreaState();
}

class _CameraAreaState extends State<_CameraArea> {
  /// Gap between the edge of the camera area and the gold frame.
  static const double _frameGap = 20;

  Offset? _ringAt;
  int _taps = 0;
  Rect? _reportedArea;

  /// Tells the controller which part of the picture is inside the frame,
  /// after this frame is drawn and only when it has changed.
  void _reportReadingArea(Rect area) {
    if (area == _reportedArea) return;
    _reportedArea = area;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onReadingArea(area);
    });
  }

  @override
  Widget build(BuildContext context) {
    final picture = widget.previewSize;
    final topInset = MediaQuery.paddingOf(context).top;
    final ring = _ringAt;

    return LayoutBuilder(
      builder: (context, constraints) {
        final area = constraints.biggest;
        final fit = _CoverFit(picture, area);
        final frame = Rect.fromLTRB(
          _frameGap,
          topInset + _frameGap,
          area.width - _frameGap,
          area.height - _frameGap,
        );
        _reportReadingArea(fit.rectToPicture(frame));

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (details) {
            widget.onTapAt(fit.toPicture(details.localPosition));
            setState(() {
              _ringAt = details.localPosition;
              _taps++;
            });
          },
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
              IgnorePointer(child: CustomPaint(painter: _FramePainter(frame))),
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

/// Gold corner brackets marking the area that is read, with a dark edge so
/// they stay visible on white paper.
class _FramePainter extends CustomPainter {
  _FramePainter(this.frame);

  final Rect frame;

  static const double _arm = 44;

  @override
  void paint(Canvas canvas, Size size) {
    final r = frame;
    final path = Path()
      ..moveTo(r.left, r.top + _arm)
      ..lineTo(r.left, r.top)
      ..lineTo(r.left + _arm, r.top)
      ..moveTo(r.right - _arm, r.top)
      ..lineTo(r.right, r.top)
      ..lineTo(r.right, r.top + _arm)
      ..moveTo(r.right, r.bottom - _arm)
      ..lineTo(r.right, r.bottom)
      ..lineTo(r.right - _arm, r.bottom)
      ..moveTo(r.left + _arm, r.bottom)
      ..lineTo(r.left, r.bottom)
      ..lineTo(r.left, r.bottom - _arm);

    final edge = Paint()
      ..color = const Color(0x99000000)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 11
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final gold = Paint()
      ..color = Brand.gold
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas
      ..drawPath(path, edge)
      ..drawPath(path, gold);
  }

  @override
  bool shouldRepaint(_FramePainter oldDelegate) => oldDelegate.frame != frame;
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
        final fade = t < 0.7 ? 1.0 : math.max(0.0, 1 - (t - 0.7) / 0.3);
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

/// Light panel under the camera showing the text found, or a hint.
/// It keeps the same height whether or not text is found, so the camera
/// picture above it never jumps.
class _TextPanel extends StatelessWidget {
  const _TextPanel({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.sizeOf(context).height;
    final height = math.min(math.max(screenHeight * 0.3, 170.0), 360.0);

    final Widget content = text.isEmpty
        ? const Center(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Text(
                'Point the camera at some writing',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Brand.ink,
                  fontSize: 24,
                  fontWeight: FontWeight.w600,
                  height: 1.3,
                ),
              ),
            ),
          )
        : SingleChildScrollView(
            key: ValueKey(text),
            padding: const EdgeInsets.all(20),
            child: SizedBox(
              width: double.infinity,
              child: Text(
                text,
                style: const TextStyle(
                  color: Brand.ink,
                  fontSize: 24,
                  fontWeight: FontWeight.w500,
                  height: 1.35,
                ),
              ),
            ),
          );

    return ColoredBox(
      color: Brand.navy,
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(16, 16, 16, 16),
        child: SizedBox(
          height: height,
          width: double.infinity,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Brand.paper,
              borderRadius: BorderRadius.circular(20),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: content,
            ),
          ),
        ),
      ),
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
