import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../logic/app_controller.dart';
import '../logic/quick_picks.dart';
import '../logic/text_part.dart';
import 'brand.dart';
import 'settings_screen.dart';
import 'widgets/big_button.dart';

/// Main screen: a navy bar with LIGHT and SETTINGS, the camera picture with
/// a gold frame, a light panel listing
/// the parts of text found inside the frame, and one big button under it:
/// COPY ALL while scanning, SCAN AGAIN once text has been copied. Tapping
/// one part in the panel copies just that part. Once text is copied, other
/// writing in the picture can be tapped to add it, and CHOOSE WORDS opens a
/// word picker with BACK and COPY buttons.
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
      final choosing = stage == AppStage.choosing;
      final captured = stage == AppStage.captured;
      final held =
          captured ||
          stage == AppStage.copied ||
          stage == AppStage.frozen ||
          choosing;
      final canCopy = stage == AppStage.textFound;
      final afterCopy = stage == AppStage.copied || stage == AppStage.frozen;
      final picked = controller.pickedRange;
      final canRemove = afterCopy && controller.parts.length > 1;
      final choices = <_Choice>[
        for (final (index, box) in controller.partBoxes.indexed)
          (box: box, copied: true, onTap: () => controller.removePart(index)),
        for (final (index, box) in controller.otherBoxes.indexed)
          (box: box, copied: false, onTap: () => controller.addOther(index)),
      ];
      body = Column(
        children: [
          _TopBar(
            lightOn: controller.lightOn,
            onLight: controller.canUseLight ? controller.toggleLight : null,
            onSettings: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
            ),
          ),
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                _CameraArea(
                  key: const Key('picture'),
                  previewSize: previewSize,
                  preview: controller.buildPreview(),
                  showFrame: !held,
                  highlights: controller.copiedBoxes,
                  choices: choices,
                  onTapAt: held ? null : controller.focusAt,
                  onReadingArea: controller.setReadingArea,
                ),
                if (stage == AppStage.copied) const _CopiedMessage(),
              ],
            ),
          ),
          _BottomArea(
            panel: captured
                ? _CapturedPanel(
                    pieces: controller.others,
                    reading: controller.readingPicture,
                    onTapPiece: controller.addOther,
                  )
                : choosing
                ? _WordPicker(
                    words: controller.choiceWords,
                    picked: picked,
                    waitingForLastWord: controller.waitingForLastWord,
                    quickPicks: controller.quickPicks,
                    onTapWord: controller.tapWord,
                    onQuickPick: controller.copyQuickPick,
                  )
                : _TextPanel(
                    parts: controller.parts,
                    copied: held,
                    writingCutOff: controller.writingCutOff,
                    onTapPart: canCopy
                        ? controller.copyPart
                        : canRemove
                        ? controller.removePart
                        : null,
                    onChooseWords: controller.canChooseWords
                        ? controller.chooseWords
                        : null,
                    others: controller.others,
                    onTapOther: afterCopy ? controller.addOther : null,
                    readingAloud: controller.readingAloud,
                    onReadAloud: afterCopy ? controller.readAloud : null,
                    noVoiceMessage: controller.noVoice
                        ? _noVoiceMessage(controller.noVoiceLanguage)
                        : null,
                    onTouch: controller.touchingPanel,
                  ),
            button: choosing
                ? Row(
                    children: [
                      Expanded(
                        child: BigButton(
                          label: 'BACK',
                          kind: BigButtonKind.plain,
                          onPressed: controller.stopChoosing,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: BigButton(
                          label: 'COPY',
                          onPressed: picked == null
                              ? null
                              : controller.copyPickedWords,
                        ),
                      ),
                    ],
                  )
                : held
                ? BigButton(
                    label: 'SCAN AGAIN',
                    icon: Icons.photo_camera_rounded,
                    kind: BigButtonKind.plain,
                    onPressed: controller.scanAgain,
                  )
                : Row(
                    children: [
                      Expanded(
                        child: BigButton(
                          label: 'CAPTURE',
                          kind: BigButtonKind.plain,
                          onPressed: controller.canCapture
                              ? controller.capture
                              : null,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: BigButton(
                          label: 'COPY ALL',
                          onPressed: canCopy ? controller.copyAll : null,
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      );
    } else {
      body = const _GettingReady();
    }

    return Scaffold(backgroundColor: Brand.navy, body: body);
  }

  /// Tells the user the phone has no voice for [language], such as
  /// "German", and how to add one.
  static String _noVoiceMessage(String? language) {
    final missing = language == null
        ? 'This phone has no voice for this language yet.'
        : 'This phone has no $language voice yet.';
    return '$missing To add one, open the phone’s Settings and search for '
        '“Text-to-speech”.';
  }
}

/// Navy bar above the camera picture: the LIGHT button on the left while
/// scanning, and the SETTINGS button on the right.
class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.lightOn,
    required this.onLight,
    required this.onSettings,
  });

  final bool lightOn;

  /// Turns the light on or off, or null when the light is not offered.
  final VoidCallback? onLight;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    final onLight = this.onLight;
    return ColoredBox(
      color: Brand.navy,
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: Row(
            children: [
              if (onLight != null)
                _BarButton(
                  icon: lightOn
                      ? Icons.flashlight_on_rounded
                      : Icons.flashlight_off_rounded,
                  label: 'LIGHT',
                  spoken: lightOn ? 'Light, on' : 'Light, off',
                  active: lightOn,
                  onPressed: onLight,
                ),
              const Spacer(),
              _BarButton(
                icon: Icons.settings_rounded,
                label: 'SETTINGS',
                spoken: 'Settings',
                active: false,
                onPressed: onSettings,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A button in the top bar, with an icon and a word. Gold while [active].
class _BarButton extends StatelessWidget {
  const _BarButton({
    required this.icon,
    required this.label,
    required this.spoken,
    required this.active,
    required this.onPressed,
  });

  final IconData icon;
  final String label;

  /// What a screen reader says for it.
  final String spoken;
  final bool active;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final foreground = active ? Brand.navy : Brand.white;
    return Semantics(
      button: true,
      label: spoken,
      excludeSemantics: true,
      child: Material(
        color: active ? Brand.gold : Brand.navyRaised,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 64, minWidth: 64),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 28, color: foreground),
                  const SizedBox(width: 8),
                  Text(
                    label,
                    style: TextStyle(
                      color: foreground,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Fits the camera picture so it fills an area, cropping the edges that do
/// not fit, and converts between positions on screen and on the picture.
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

  /// A point on the picture, from (0, 0) to (1, 1), as a point on screen.
  Offset toScreen(Offset point) => Offset(
    _left + point.dx * _shown.width,
    _top + point.dy * _shown.height,
  );

  Rect rectToScreen(Rect rect) =>
      Rect.fromPoints(toScreen(rect.topLeft), toScreen(rect.bottomRight));

  static double _unit(double value) =>
      value < 0.0 ? 0.0 : (value > 1.0 ? 1.0 : value);
}

/// A piece of writing on the held picture that can be tapped: [box] runs
/// from (0, 0) to (1, 1) on the picture, and [copied] is true when it is
/// part of the copy.
typedef _Choice = ({Rect box, bool copied, VoidCallback onTap});

/// The camera picture with the gold reading frame. Tapping focuses on that
/// spot and shows a gold ring there so the user sees the tap worked. While
/// the picture is held still, the frame is hidden and the copied text is
/// outlined in gold. After a copy, other writing is outlined in white, and
/// tapping a piece of writing adds it to the copy or takes it out.
class _CameraArea extends StatefulWidget {
  const _CameraArea({
    super.key,
    required this.previewSize,
    required this.preview,
    required this.showFrame,
    required this.highlights,
    required this.choices,
    required this.onTapAt,
    required this.onReadingArea,
  });

  final Size previewSize;
  final Widget preview;
  final bool showFrame;

  /// Boxes to outline in gold, on the picture from (0, 0) to (1, 1).
  final List<Rect> highlights;

  /// Writing that can be tapped on the held picture. Empty while scanning.
  final List<_Choice> choices;

  final ValueChanged<Offset>? onTapAt;
  final ValueChanged<Rect> onReadingArea;

  @override
  State<_CameraArea> createState() => _CameraAreaState();
}

class _CameraAreaState extends State<_CameraArea> {
  /// Gap between the edge of the camera area and the gold frame.
  static const double _frameGap = 20;

  /// A tap counts for a piece of writing anywhere in a box at least this
  /// big around it, so short words are easy to hit.
  static const double _fingertip = 64;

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

  /// The piece of writing the user most likely meant to tap at [position]:
  /// of those whose box, grown to at least a fingertip, holds the tap, the
  /// one whose middle is nearest.
  static _Choice? _choiceAt(
    Offset position,
    List<_Choice> choices,
    _CoverFit fit,
  ) {
    _Choice? best;
    var bestDistance = double.infinity;
    for (final choice in choices) {
      final box = fit.rectToScreen(choice.box);
      final target = Rect.fromCenter(
        center: box.center,
        width: math.max(box.width + 16, _fingertip),
        height: math.max(box.height + 16, _fingertip),
      );
      if (!target.contains(position)) continue;
      final distance = (box.center - position).distance;
      if (distance < bestDistance) {
        best = choice;
        bestDistance = distance;
      }
    }
    return best;
  }

  @override
  Widget build(BuildContext context) {
    final picture = widget.previewSize;
    final onTapAt = widget.onTapAt;
    final choices = widget.choices;
    final ring = onTapAt == null ? null : _ringAt;

    return LayoutBuilder(
      builder: (context, constraints) {
        final area = constraints.biggest;
        final fit = _CoverFit(picture, area);
        final frame = Rect.fromLTRB(
          _frameGap,
          _frameGap,
          area.width - _frameGap,
          area.height - _frameGap,
        );
        _reportReadingArea(fit.rectToPicture(frame));

        final GestureTapUpCallback? onTapUp;
        if (choices.isNotEmpty) {
          onTapUp = (details) =>
              _choiceAt(details.localPosition, choices, fit)?.onTap();
        } else if (onTapAt != null) {
          onTapUp = (details) {
            onTapAt(fit.toPicture(details.localPosition));
            setState(() {
              _ringAt = details.localPosition;
              _taps++;
            });
          };
        } else {
          onTapUp = null;
        }
        final others = [
          for (final choice in choices)
            if (!choice.copied) fit.rectToScreen(choice.box),
        ];

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: onTapUp,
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
              if (widget.showFrame)
                IgnorePointer(
                  child: CustomPaint(painter: _FramePainter(frame)),
                ),
              if (widget.highlights.isNotEmpty || others.isNotEmpty)
                IgnorePointer(
                  child: CustomPaint(
                    painter: _HighlightPainter(
                      copied: [
                        for (final box in widget.highlights)
                          fit.rectToScreen(box),
                      ],
                      others: others,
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

/// Outlines on the held picture: gold around the copied text, and thin
/// white around other writing that can be added. Both have a dark edge so
/// they stay visible on white paper.
class _HighlightPainter extends CustomPainter {
  _HighlightPainter({required this.copied, required this.others});

  /// Boxes on screen.
  final List<Rect> copied;
  final List<Rect> others;

  @override
  void paint(Canvas canvas, Size size) {
    final thinEdge = Paint()
      ..color = const Color(0x99000000)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7;
    final white = Paint()
      ..color = Brand.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3;
    for (final box in others) {
      final outline = _outline(box);
      canvas
        ..drawRRect(outline, thinEdge)
        ..drawRRect(outline, white);
    }

    final wash = Paint()..color = Brand.goldWash;
    final edge = Paint()
      ..color = const Color(0x99000000)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9;
    final gold = Paint()
      ..color = Brand.gold
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5;
    for (final box in copied) {
      final outline = _outline(box);
      canvas
        ..drawRRect(outline, wash)
        ..drawRRect(outline, edge)
        ..drawRRect(outline, gold);
    }
  }

  static RRect _outline(Rect box) =>
      RRect.fromRectAndRadius(box.inflate(8), const Radius.circular(10));

  @override
  bool shouldRepaint(_HighlightPainter oldDelegate) =>
      !_same(oldDelegate.copied, copied) || !_same(oldDelegate.others, others);

  static bool _same(List<Rect> a, List<Rect> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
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

/// Navy strip under the camera with the text panel and the main button.
class _BottomArea extends StatelessWidget {
  const _BottomArea({required this.panel, required this.button});

  final Widget panel;
  final Widget button;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Brand.navy,
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [panel, const SizedBox(height: 14), button],
        ),
      ),
    );
  }
}

/// Light panel listing the parts of text found, or a hint when there are
/// none. Each part can be tapped to copy just that part. After a copy it
/// lists what was copied, then other writing in the picture that can be
/// tapped to add it. It keeps the same height whatever it shows, so the
/// camera picture above it never jumps.
class _TextPanel extends StatelessWidget {
  const _TextPanel({
    required this.parts,
    required this.copied,
    required this.writingCutOff,
    required this.onTapPart,
    required this.onChooseWords,
    required this.others,
    required this.onTapOther,
    required this.readingAloud,
    required this.onReadAloud,
    required this.noVoiceMessage,
    required this.onTouch,
  });

  final List<String> parts;

  /// True while the picture is held after a copy.
  final bool copied;

  /// True when writing is in view but does not fit inside the frame.
  final bool writingCutOff;

  /// Called with the position of the part tapped: to copy it while
  /// scanning, or to take it out of the copy afterwards. Null while tapping
  /// a part does nothing.
  final ValueChanged<int>? onTapPart;

  /// Opens the word picker, or null when it is not offered.
  final VoidCallback? onChooseWords;

  /// After a copy: other writing in the picture that can be added.
  final List<String> others;

  /// Called with the position in [others] of the writing tapped.
  final ValueChanged<int>? onTapOther;

  /// True while the copied text is being read out loud.
  final bool readingAloud;

  /// Starts or stops reading out loud, or null when it is not offered.
  final VoidCallback? onReadAloud;

  /// Explains how to add a voice, when the phone has none for the language
  /// of the copied text. Null otherwise.
  final String? noVoiceMessage;

  /// Called when a finger goes onto the list and when the last one leaves.
  final ValueChanged<bool> onTouch;

  /// With more parts than this while scanning, the panel suggests CAPTURE.
  static const int _manyParts = 3;

  /// The panel's height on a screen [screenHeight] tall. The same whatever
  /// it shows, so the camera picture above it never jumps.
  static double heightFor(double screenHeight) =>
      math.min(math.max(screenHeight * 0.26, 150.0), 320.0);

  @override
  Widget build(BuildContext context) {
    final height = heightFor(MediaQuery.sizeOf(context).height);
    final onTapPart = this.onTapPart;
    final onChooseWords = this.onChooseWords;
    final onTapOther = this.onTapOther;
    final onReadAloud = this.onReadAloud;
    final noVoiceMessage = this.noVoiceMessage;

    final Widget content;
    if (parts.isEmpty) {
      content = _PanelHint(
        writingCutOff
            ? 'Hold the phone a little further away so all the writing '
                  'fits inside the gold corners'
            : 'Point the camera at some writing',
      );
    } else {
      content = _TouchWatcher(
        onTouch: onTouch,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!copied && parts.length > _manyParts)
                const _PanelHeading(
                  'Lots of writing here. Press CAPTURE, then tap the part '
                  'you want on the picture.',
                )
              else if (!copied && parts.length > 1)
                const _PanelHeading('To copy just one part, tap it.'),
              if (noVoiceMessage != null) _PanelHeading(noVoiceMessage),
              if (onReadAloud != null) ...[
                _PanelButton(
                  icon: readingAloud
                      ? Icons.stop_circle_rounded
                      : Icons.volume_up_rounded,
                  label: readingAloud ? 'STOP READING' : 'READ ALOUD',
                  onPressed: onReadAloud,
                ),
                const SizedBox(height: 12),
              ],
              for (final (index, part) in parts.indexed) ...[
                if (index > 0) const SizedBox(height: 10),
                _PartRow(
                  text: part,
                  kind: copied ? _RowKind.copied : _RowKind.copy,
                  onTap: onTapPart == null ? null : () => onTapPart(index),
                ),
              ],
              if (onChooseWords != null) ...[
                const SizedBox(height: 12),
                _PanelButton(
                  icon: Icons.touch_app_rounded,
                  label: 'CHOOSE WORDS',
                  onPressed: onChooseWords,
                ),
              ],
              if (others.isNotEmpty) ...[
                const SizedBox(height: 18),
                const _PanelHeading('More in the picture. Tap one to add it.'),
                for (final (index, other) in others.indexed) ...[
                  if (index > 0) const SizedBox(height: 10),
                  _PartRow(
                    text: other,
                    kind: _RowKind.add,
                    onTap: onTapOther == null ? null : () => onTapOther(index),
                  ),
                ],
              ],
            ],
          ),
        ),
      );
    }

    return _PanelBox(height: height, child: content);
  }
}

/// The panel while a captured picture is held: every piece of writing in
/// it, ready to copy with one tap, here or on the picture.
class _CapturedPanel extends StatelessWidget {
  const _CapturedPanel({
    required this.pieces,
    required this.reading,
    required this.onTapPiece,
  });

  final List<String> pieces;

  /// True while the picture is still being read.
  final bool reading;

  /// Called with the position in [pieces] of the piece tapped.
  final ValueChanged<int> onTapPiece;

  @override
  Widget build(BuildContext context) {
    final height = _TextPanel.heightFor(MediaQuery.sizeOf(context).height);

    final Widget content;
    if (reading) {
      content = const _PanelHint('Reading the picture…');
    } else if (pieces.isEmpty) {
      content = const _PanelHint(
        'No writing found in this picture. Press SCAN AGAIN to try again.',
      );
    } else {
      content = SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _PanelHeading(
              'Tap the writing you want on the picture, or here.',
            ),
            for (final (index, piece) in pieces.indexed) ...[
              if (index > 0) const SizedBox(height: 10),
              _PartRow(
                text: piece,
                kind: _RowKind.copy,
                onTap: () => onTapPiece(index),
              ),
            ],
          ],
        ),
      );
    }

    return _PanelBox(
      height: height,
      child: Semantics(liveRegion: true, child: content),
    );
  }
}

/// The light, rounded box that holds the text panel and the word picker.
class _PanelBox extends StatelessWidget {
  const _PanelBox({required this.height, required this.child});

  final double height;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Brand.paper,
          borderRadius: BorderRadius.circular(20),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: child,
        ),
      ),
    );
  }
}

/// A short line in navy telling the user what they can do in the panel.
class _PanelHeading extends StatelessWidget {
  const _PanelHeading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 2, 6, 12),
      child: Text(
        text,
        style: const TextStyle(
          color: Brand.navy,
          fontSize: 22,
          fontWeight: FontWeight.w700,
          height: 1.25,
        ),
      ),
    );
  }
}

/// Navy button inside the text panel, such as READ ALOUD.
class _PanelButton extends StatelessWidget {
  const _PanelButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: Brand.navy,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onPressed,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: _PartRow.minHeight),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 30, color: Brand.gold),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Brand.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The word picker: things ready to copy, such as phone numbers, then every
/// word of the copied text as a big button, line by line. The user taps the
/// first word they want and then the last; the words in between turn gold.
/// Taller than the text panel, so the words have room.
class _WordPicker extends StatelessWidget {
  const _WordPicker({
    required this.words,
    required this.picked,
    required this.waitingForLastWord,
    required this.quickPicks,
    required this.onTapWord,
    required this.onQuickPick,
  });

  final List<PartWord> words;
  final ({int first, int last})? picked;
  final bool waitingForLastWord;
  final List<QuickPick> quickPicks;
  final ValueChanged<int> onTapWord;
  final ValueChanged<int> onQuickPick;

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.sizeOf(context).height;
    final height = math.min(math.max(screenHeight * 0.45, 260.0), 520.0);
    final picked = this.picked;

    final String instruction;
    if (picked == null) {
      instruction = 'Tap the first word you want';
    } else if (waitingForLastWord) {
      instruction = 'Now tap the last word, or press COPY';
    } else {
      instruction = 'Press COPY, or tap a word to start again';
    }

    // The words, line by line, as positions in [words].
    final lines = <List<int>>[];
    for (var index = 0; index < words.length; index++) {
      if (index == 0 || words[index].startsLine) lines.add([]);
      lines.last.add(index);
    }

    return _PanelBox(
      height: height,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (quickPicks.isNotEmpty) ...[
              const _PanelHeading('Ready to copy'),
              for (final (index, pick) in quickPicks.indexed) ...[
                _QuickPickRow(
                  label: pick.label,
                  text: pick.text,
                  onTap: () => onQuickPick(index),
                ),
                const SizedBox(height: 10),
              ],
              const SizedBox(height: 8),
            ],
            Semantics(liveRegion: true, child: _PanelHeading(instruction)),
            for (final line in lines)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final index in line)
                      _WordButton(
                        text: words[index].text,
                        picked:
                            picked != null &&
                            index >= picked.first &&
                            index <= picked.last,
                        onTap: () => onTapWord(index),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Something found in the text that can be copied on its own, such as a
/// phone number: what it is, in navy, above the text itself.
class _QuickPickRow extends StatelessWidget {
  const _QuickPickRow({
    required this.label,
    required this.text,
    required this.onTap,
  });

  final String label;
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Brand.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Brand.edge, width: 2),
      ),
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: _PartRow.minHeight),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: const TextStyle(
                          color: Brand.navy,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          height: 1.25,
                        ),
                      ),
                      Text(
                        text,
                        style: const TextStyle(
                          color: Brand.ink,
                          fontSize: 24,
                          fontWeight: FontWeight.w500,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                const ExcludeSemantics(
                  child: Icon(
                    Icons.content_copy_rounded,
                    size: 30,
                    color: Brand.navy,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One word in the word picker. Gold once chosen.
class _WordButton extends StatelessWidget {
  const _WordButton({
    required this.text,
    required this.picked,
    required this.onTap,
  });

  final String text;
  final bool picked;
  final VoidCallback onTap;

  /// As tall and at least as wide as any other button in the app's panel.
  static const double minSize = 64;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: picked,
      child: Material(
        color: picked ? Brand.gold : Brand.white,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: picked ? Brand.navy : Brand.edge,
            width: 2,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: minSize,
              minWidth: minSize,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: Text(
                  text,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: picked ? Brand.navy : Brand.ink,
                    fontSize: 24,
                    fontWeight: picked ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A short message in the middle of the empty text panel.
class _PanelHint extends StatelessWidget {
  const _PanelHint(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Brand.ink,
            fontSize: 24,
            fontWeight: FontWeight.w600,
            height: 1.3,
          ),
        ),
      ),
    );
  }
}

/// What a row of the text panel stands for.
enum _RowKind {
  /// While scanning, or on a captured picture: tapping copies just this
  /// part.
  copy,

  /// After a copy: this part is copied. Gold edge and a tick.
  copied,

  /// After a copy: other writing in the picture. Tapping adds it.
  add,
}

/// One part of the text in the panel: a white card with a sign at the end
/// that shows what tapping it does.
class _PartRow extends StatelessWidget {
  const _PartRow({required this.text, required this.kind, required this.onTap});

  final String text;
  final _RowKind kind;
  final VoidCallback? onTap;

  /// Never shorter than this, so it is easy to hit.
  static const double minHeight = 64;

  @override
  Widget build(BuildContext context) {
    final copied = kind == _RowKind.copied;
    return Material(
      color: Brand.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: copied
            ? const BorderSide(color: Brand.gold, width: 4)
            : const BorderSide(color: Brand.edge, width: 2),
      ),
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: minHeight),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
            child: Row(
              children: [
                Expanded(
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
                const SizedBox(width: 12),
                ExcludeSemantics(
                  child: Icon(
                    switch (kind) {
                      _RowKind.copy => Icons.content_copy_rounded,
                      _RowKind.copied => Icons.check_circle_rounded,
                      _RowKind.add => Icons.add_circle_outline_rounded,
                    },
                    size: 30,
                    color: Brand.navy,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Reports when a finger goes onto [child] and when the last finger leaves
/// it, including when the finger is lifted to finish a tap.
class _TouchWatcher extends StatefulWidget {
  const _TouchWatcher({required this.onTouch, required this.child});

  final ValueChanged<bool> onTouch;
  final Widget child;

  @override
  State<_TouchWatcher> createState() => _TouchWatcherState();
}

class _TouchWatcherState extends State<_TouchWatcher> {
  final Set<int> _fingers = {};

  void _down(PointerDownEvent event) {
    if (_fingers.isEmpty) widget.onTouch(true);
    _fingers.add(event.pointer);
  }

  void _up(PointerEvent event) {
    if (_fingers.remove(event.pointer) && _fingers.isEmpty) {
      widget.onTouch(false);
    }
  }

  @override
  void dispose() {
    if (_fingers.isNotEmpty) {
      _fingers.clear();
      widget.onTouch(false);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: _down,
      onPointerUp: _up,
      onPointerCancel: _up,
      child: widget.child,
    );
  }
}

/// Big "Copied" message shown over the held picture for a moment after a
/// copy.
class _CopiedMessage extends StatelessWidget {
  const _CopiedMessage();

  @override
  Widget build(BuildContext context) {
    // Taps go through to the writing on the picture underneath.
    return IgnorePointer(
      child: Center(
        child: Semantics(
          liveRegion: true,
          label: 'Copied',
          excludeSemantics: true,
          child: Container(
            margin: const EdgeInsets.all(24),
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 22),
            decoration: BoxDecoration(
              color: const Color(0xEB02142C),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: Brand.gold, width: 4),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.check_circle_rounded, color: Brand.gold, size: 56),
                SizedBox(width: 16),
                Flexible(
                  child: Text(
                    'Copied',
                    style: TextStyle(
                      color: Brand.white,
                      fontSize: 42,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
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
