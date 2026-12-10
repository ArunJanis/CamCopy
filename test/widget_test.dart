import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:camcopy/logic/app_controller.dart';
import 'package:camcopy/services/camera_service.dart';
import 'package:camcopy/services/clipboard_service.dart';
import 'package:camcopy/services/permission_service.dart';
import 'package:camcopy/services/settings_service.dart';
import 'package:camcopy/services/speech_service.dart';
import 'package:camcopy/services/text_reader_service.dart';
import 'package:camcopy/services/vibration_service.dart';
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
  bool paused = false;
  bool torch = false;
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
  Future<void> pause() async {
    _onFrame = null;
    paused = true;
  }

  @override
  Future<void> resume() async {
    paused = false;
  }

  @override
  Future<void> stop() async {
    _onFrame = null;
    _running = false;
    paused = false;
  }

  @override
  Future<void> focusAt(Offset point) async {}

  @override
  Future<bool> setTorch(bool on) async {
    torch = on;
    return true;
  }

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

/// Stands in for the text reader. Returns whatever [next] holds, unless
/// [byScript] says what the reader for that kind of writing finds.
class FakeReader implements TextReaderService {
  List<FoundText> next = const [];

  /// What each kind of reader finds, when it differs from [next].
  final Map<TextScript, List<FoundText>> byScript = {};

  /// The kind of writing each read was made with, in order.
  final List<TextScript> scriptsRead = [];

  /// The kinds of writing loaded before the first read.
  final List<TextScript> warmedUp = [];

  int get reads => scriptsRead.length;

  @override
  Future<void> warmUp(TextScript script) async {
    warmedUp.add(script);
  }

  @override
  Future<List<FoundText>> read(CameraFrame frame, TextScript script) async {
    scriptsRead.add(script);
    return byScript[script] ?? next;
  }

  @override
  Future<void> close() async {}
}

/// Stands in for the clipboard and remembers what was copied.
class FakeClipboard implements ClipboardService {
  final List<String> copied = [];

  @override
  Future<void> copy(String text) async => copied.add(text);
}

/// Stands in for the phone's voice and remembers what was said.
class FakeSpeech implements SpeechService {
  FakeSpeech({this.missing = const {}});

  /// Languages this phone has no voice for, such as "de".
  final Set<String> missing;

  final List<String> said = [];

  /// The voice each thing in [said] was said with, such as "de-DE".
  final List<String> voices = [];
  bool slow = false;
  int stops = 0;

  /// When true, each thing said lasts until it is stopped or cut off, like
  /// a long text being read.
  bool holdSpeech = false;
  Completer<void>? _speaking;

  @override
  Future<void> warmUp() async {}

  @override
  Future<void> setSlow(bool slow) async {
    this.slow = slow;
  }

  @override
  Future<bool> say(String text, {required String language}) async {
    _end();
    if (missing.contains(language.split('-').first)) return false;
    said.add(text);
    voices.add(language);
    if (!holdSpeech) return true;
    final speaking = Completer<void>();
    _speaking = speaking;
    await speaking.future;
    return true;
  }

  @override
  Future<void> stop() async {
    stops++;
    _end();
  }

  void _end() {
    final speaking = _speaking;
    _speaking = null;
    if (speaking != null && !speaking.isCompleted) speaking.complete();
  }
}

/// Keeps settings in memory instead of on the phone.
class FakeSettings implements SettingsService {
  final Map<String, Object> values = {};

  @override
  Future<String?> readString(String key) async => values[key] as String?;

  @override
  Future<bool?> readBool(String key) async => values[key] as bool?;

  @override
  Future<void> writeString(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> writeBool(String key, bool value) async {
    values[key] = value;
  }
}

/// Stands in for the vibration motor and counts the buzzes.
class FakeVibration implements VibrationService {
  int buzzes = 0;

  @override
  Future<void> buzz() async {
    buzzes++;
  }
}

/// A block of text in the middle of the picture, well inside the frame,
/// with the words of each line side by side across the block.
FoundText found(
  String text, {
  Rect box = const Rect.fromLTRB(0.2, 0.44, 0.8, 0.48),
  List<String> languages = const [],
}) {
  final lines = text.split('\n');
  final lineHeight = box.height / lines.length;
  final words = <FoundWord>[];
  for (final (row, line) in lines.indexed) {
    final lineWords = line.split(' ');
    final wordWidth = box.width / lineWords.length;
    for (final (column, word) in lineWords.indexed) {
      words.add(
        FoundWord(
          word,
          Rect.fromLTWH(
            box.left + column * wordWidth,
            box.top + row * lineHeight,
            wordWidth,
            lineHeight,
          ),
        ),
      );
    }
  }
  return FoundText(text, box, words: words, languages: languages);
}

final phoneNumber = found('Call 98765 43210');

/// Where [point] on the camera picture, from (0, 0) to (1, 1), shows on
/// screen.
Offset onPicture(WidgetTester tester, Offset point) {
  final area = tester.getRect(find.byKey(const Key('picture')));
  const picture = Size(720, 1280);
  final scale = math.max(
    area.width / picture.width,
    area.height / picture.height,
  );
  final shown = picture * scale;
  final left = area.left + (area.width - shown.width) / 2;
  final top = area.top + (area.height - shown.height) / 2;
  return Offset(left + point.dx * shown.width, top + point.dy * shown.height);
}

AppController makeController({
  FakeCamera? camera,
  bool allowed = true,
  FakePermissions? permissions,
  FakeReader? reader,
  FakeClipboard? clipboard,
  FakeSpeech? speech,
  FakeVibration? vibration,
  FakeSettings? settings,
  Locale phoneLocale = const Locale('en', 'IN'),
  bool findScripts = false,
}) {
  return AppController(
    camera: camera ?? FakeCamera(),
    permissions: permissions ?? FakePermissions(allowed: allowed),
    reader: reader ?? FakeReader(),
    clipboard: clipboard ?? FakeClipboard(),
    speech: speech ?? FakeSpeech(),
    vibration: vibration ?? FakeVibration(),
    settings: settings ?? FakeSettings(),
    phoneLocale: () => phoneLocale,
    findScripts: findScripts,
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

  testWidgets('starts reading the writing of the phone’s own language', (
    tester,
  ) async {
    final camera = FakeCamera();
    final reader = FakeReader();
    final controller = makeController(
      camera: camera,
      reader: reader,
      phoneLocale: const Locale('hi', 'IN'),
    );
    await tester.pumpWidget(const SizedBox.shrink());
    unawaited(controller.start());
    controller.openingShown();
    await tester.pump(const Duration(milliseconds: 1600));
    expect(reader.warmedUp, [TextScript.devanagari]);

    camera.sendFrame();
    await tester.pump(const Duration(milliseconds: 500));
    expect(reader.scriptsRead, [TextScript.devanagari]);
    controller.dispose();
  });

  testWidgets('a saved reading speed is used from the start', (tester) async {
    final speech = FakeSpeech();
    final settings = FakeSettings()..values['slowSpeech'] = true;
    final controller = makeController(speech: speech, settings: settings);
    unawaited(controller.start());
    controller.openingShown();
    await tester.pump(const Duration(milliseconds: 1600));

    expect(controller.slowSpeech, isTrue);
    expect(speech.slow, isTrue);
    controller.dispose();
  });

  testWidgets('finds Hindi writing by itself and shows it', (tester) async {
    const hindi = 'दिन में दो बार एक गोली';
    final camera = FakeCamera();
    final reader = FakeReader()
      ..byScript[TextScript.latin] = const []
      ..byScript[TextScript.devanagari] = [found(hindi)];
    final controller = makeController(
      camera: camera,
      reader: reader,
      findScripts: true,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    unawaited(controller.start());
    controller.openingShown();
    await tester.pump(const Duration(milliseconds: 1600));

    for (var read = 0; read < 4; read++) {
      camera.sendFrame();
      await tester.pump(const Duration(milliseconds: 500));
    }

    // Two reads find nothing, so the Hindi reader gets a try, finds its
    // writing, and reads from then on.
    expect(reader.scriptsRead, [
      TextScript.latin,
      TextScript.latin,
      TextScript.devanagari,
      TextScript.devanagari,
    ]);
    expect(controller.text, hindi);
    expect(controller.stage, AppStage.textFound);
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

    testWidgets('ignores writing cut off by the edge of the frame', (
      tester,
    ) async {
      await goLive(tester);
      controller.setReadingArea(const Rect.fromLTRB(0.1, 0.1, 0.9, 0.9));
      reader.next = [
        phoneNumber,
        const FoundText('rma', Rect.fromLTRB(0.0, 0.6, 0.15, 0.65)),
        const FoundText('MATHEMAT', Rect.fromLTRB(0.3, 0.85, 0.95, 0.92)),
      ];

      camera.sendFrame();
      await tester.pump(const Duration(milliseconds: 500));
      camera.sendFrame();
      await tester.pump(const Duration(milliseconds: 500));
      expect(controller.parts, ['Call 98765 43210']);
      expect(controller.writingCutOff, isFalse);

      controller.dispose();
    });

    testWidgets('asks to move back when the writing is cut off', (
      tester,
    ) async {
      await goLive(tester);
      controller.setReadingArea(const Rect.fromLTRB(0.1, 0.1, 0.9, 0.9));
      const words = 'Take one tablet twice a day';
      reader.next = [
        const FoundText(words, Rect.fromLTRB(0.05, 0.5, 0.7, 0.55)),
      ];

      camera.sendFrame();
      await tester.pump(const Duration(milliseconds: 500));
      expect(controller.writingCutOff, isFalse);
      camera.sendFrame();
      await tester.pump(const Duration(milliseconds: 500));
      expect(controller.writingCutOff, isTrue);
      expect(controller.text, isEmpty);

      // The phone moves back and the writing now fits inside the frame.
      reader.next = [
        const FoundText(words, Rect.fromLTRB(0.15, 0.5, 0.8, 0.55)),
      ];
      camera.sendFrame();
      await tester.pump(const Duration(milliseconds: 500));
      expect(controller.writingCutOff, isTrue);
      camera.sendFrame();
      await tester.pump(const Duration(milliseconds: 500));
      expect(controller.text, words);
      expect(controller.writingCutOff, isFalse);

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

  group('camera screen', () {
    late FakeCamera camera;
    late FakeReader reader;
    late FakeClipboard clipboard;
    late FakeSpeech speech;
    late FakeVibration vibration;
    late FakeSettings settings;
    late AppController controller;

    /// Opens the app on the camera screen and shows [blocks] in the panel.
    Future<void> openWithText(
      WidgetTester tester, {
      List<FoundText>? blocks,
      bool showText = true,
      Map<String, Object> saved = const {},
      Set<String> missingVoices = const {},
      Locale phoneLocale = const Locale('en', 'IN'),
    }) async {
      camera = FakeCamera();
      reader = FakeReader();
      clipboard = FakeClipboard();
      speech = FakeSpeech(missing: missingVoices);
      vibration = FakeVibration();
      settings = FakeSettings()..values.addAll(saved);
      controller = makeController(
        camera: camera,
        reader: reader,
        clipboard: clipboard,
        speech: speech,
        vibration: vibration,
        settings: settings,
        phoneLocale: phoneLocale,
      );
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
      if (!showText) return;
      reader.next = blocks ?? [phoneNumber];
      camera.sendFrame();
      await tester.pump(const Duration(milliseconds: 500));
      camera.sendFrame();
      await tester.pump(const Duration(milliseconds: 500));
      expect(controller.stage, AppStage.textFound);
    }

    Future<void> close(WidgetTester tester) async {
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    }

    /// Copies everything in the panel, then opens the word picker.
    Future<void> openPicker(WidgetTester tester) async {
      await tester.tap(find.text('COPY ALL'));
      // Wait out the guard against a shaky double tap.
      await tester.pump(const Duration(milliseconds: 900));
      await tester.ensureVisible(find.text('CHOOSE WORDS'));
      await tester.pump();
      await tester.tap(find.text('CHOOSE WORDS'));
      await tester.pump();
      expect(controller.stage, AppStage.choosing);
    }

    testWidgets('COPY ALL cannot be pressed while no text is found', (
      tester,
    ) async {
      await openWithText(tester, showText: false);

      await tester.tap(find.text('COPY ALL'));
      await tester.pump();

      expect(clipboard.copied, isEmpty);
      expect(controller.stage, AppStage.live);
      await close(tester);
    });

    testWidgets('COPY ALL copies, holds the picture and confirms three ways', (
      tester,
    ) async {
      await openWithText(tester);

      await tester.tap(find.text('COPY ALL'));
      await tester.pump();

      expect(clipboard.copied, ['Call 98765 43210']);
      expect(controller.stage, AppStage.copied);
      expect(controller.copiedBoxes, [phoneNumber.box]);
      expect(camera.paused, isTrue);
      expect(vibration.buzzes, 1);
      expect(speech.said, ['Copied']);
      expect(find.text('Copied'), findsOneWidget);
      expect(find.text('SCAN AGAIN'), findsOneWidget);
      expect(find.text('Call 98765 43210'), findsOneWidget);

      // The message goes after a moment; the held picture and text stay.
      await tester.pump(const Duration(milliseconds: 2600));
      expect(controller.stage, AppStage.frozen);
      expect(find.text('Copied'), findsNothing);
      expect(find.text('Call 98765 43210'), findsOneWidget);

      // Nothing is read while the picture is held.
      final readsBefore = reader.reads;
      camera.sendFrame();
      await tester.pump(const Duration(milliseconds: 600));
      expect(reader.reads, readsBefore);

      await close(tester);
    });

    testWidgets('SCAN AGAIN goes back to the live camera', (tester) async {
      await openWithText(tester);
      await tester.tap(find.text('COPY ALL'));
      await tester.pump(const Duration(milliseconds: 900));

      await tester.tap(find.text('SCAN AGAIN'));
      await tester.pump();

      expect(controller.stage, AppStage.live);
      expect(camera.paused, isFalse);
      expect(controller.text, isEmpty);
      expect(controller.copiedBoxes, isEmpty);
      expect(find.text('COPY ALL'), findsOneWidget);
      expect(find.text('Point the camera at some writing'), findsOneWidget);

      // Reading starts again.
      final readsBefore = reader.reads;
      camera.sendFrame();
      await tester.pump(const Duration(milliseconds: 500));
      expect(reader.reads, readsBefore + 1);

      await close(tester);
    });

    testWidgets('a shaky double tap on COPY ALL does not undo the copy', (
      tester,
    ) async {
      await openWithText(tester);

      await tester.tap(find.text('COPY ALL'));
      await tester.pump(const Duration(milliseconds: 150));
      await tester.tap(find.text('SCAN AGAIN'));
      await tester.pump();

      expect(controller.stage, AppStage.copied);
      expect(clipboard.copied, hasLength(1));
      await close(tester);
    });

    testWidgets('tapping one part copies just that part', (tester) async {
      const hospital = FoundText(
        'City Hospital',
        Rect.fromLTRB(0.2, 0.50, 0.8, 0.54),
      );
      await openWithText(tester, blocks: [phoneNumber, hospital]);
      expect(controller.parts, ['Call 98765 43210', 'City Hospital']);
      expect(find.text('To copy just one part, tap it.'), findsOneWidget);

      await tester.ensureVisible(find.text('City Hospital'));
      await tester.pump();
      await tester.tap(find.text('City Hospital'));
      await tester.pump();

      expect(clipboard.copied, ['City Hospital']);
      expect(controller.stage, AppStage.copied);
      expect(controller.parts, ['City Hospital']);
      expect(controller.copiedBoxes, [hospital.box]);
      expect(find.text('City Hospital'), findsOneWidget);
      expect(find.text('To copy just one part, tap it.'), findsNothing);
      // The other part is still offered, to add if wanted.
      expect(controller.others, ['Call 98765 43210']);
      expect(vibration.buzzes, 1);
      expect(speech.said, ['Copied']);
      await close(tester);
    });

    testWidgets('the parts hold still while a finger is on the panel', (
      tester,
    ) async {
      await openWithText(tester);
      final finger = await tester.startGesture(
        tester.getCenter(find.text('Call 98765 43210')),
      );

      // The writing leaves the frame while the finger is down.
      reader.next = const [];
      camera.sendFrame();
      await tester.pump(const Duration(milliseconds: 500));
      camera.sendFrame();
      await tester.pump(const Duration(milliseconds: 500));
      expect(controller.parts, ['Call 98765 43210']);
      expect(controller.stage, AppStage.textFound);

      // Once the finger slides off without a tap, the panel catches up.
      await finger.cancel();
      camera.sendFrame();
      await tester.pump(const Duration(milliseconds: 500));
      expect(controller.parts, isEmpty);
      expect(controller.stage, AppStage.live);
      expect(clipboard.copied, isEmpty);
      await close(tester);
    });

    testWidgets('the panel asks to hold the phone further away', (
      tester,
    ) async {
      await openWithText(tester, showText: false);
      reader.next = [
        const FoundText(
          'Take one tablet twice a day',
          Rect.fromLTRB(0.0, 0.45, 0.6, 0.5),
        ),
      ];
      camera.sendFrame();
      await tester.pump(const Duration(milliseconds: 500));
      camera.sendFrame();
      await tester.pump(const Duration(milliseconds: 500));

      expect(
        find.text(
          'Hold the phone a little further away so all the writing '
          'fits inside the gold corners',
        ),
        findsOneWidget,
      );
      expect(find.text('Point the camera at some writing'), findsNothing);
      await close(tester);
    });

    testWidgets('CHOOSE WORDS copies from the first word tapped to the last', (
      tester,
    ) async {
      await openWithText(tester);
      await openPicker(tester);
      expect(find.text('Tap the first word you want'), findsOneWidget);
      expect(find.text('SCAN AGAIN'), findsNothing);

      await tester.tap(find.text('98765'));
      await tester.pump();
      expect(find.text('Now tap the last word, or press COPY'), findsOneWidget);
      await tester.tap(find.text('43210'));
      await tester.pump();
      expect(
        find.text('Press COPY, or tap a word to start again'),
        findsOneWidget,
      );
      final words = phoneNumber.words;
      final chosen = words[1].box.expandToInclude(words[2].box);
      expect(controller.copiedBoxes, [chosen]);

      await tester.tap(find.text('COPY'));
      await tester.pump();
      expect(clipboard.copied, ['Call 98765 43210', '98765 43210']);
      expect(controller.stage, AppStage.copied);
      expect(controller.parts, ['98765 43210']);
      expect(controller.copiedBoxes, [chosen]);
      expect(vibration.buzzes, 2);
      expect(speech.said, ['Copied', 'Copied']);
      expect(find.text('SCAN AGAIN'), findsOneWidget);
      await close(tester);
    });

    testWidgets('a third tap starts a new choice', (tester) async {
      await openWithText(tester);
      await openPicker(tester);

      await tester.tap(find.text('Call'));
      await tester.pump();
      await tester.tap(find.text('43210'));
      await tester.pump();
      expect(controller.pickedRange, (first: 0, last: 2));
      await tester.tap(find.text('98765'));
      await tester.pump();
      expect(controller.pickedRange, (first: 1, last: 1));

      await tester.tap(find.text('COPY'));
      await tester.pump();
      expect(clipboard.copied.last, '98765');
      await close(tester);
    });

    testWidgets('a phone number is ready to copy on its own', (tester) async {
      await openWithText(tester);
      await openPicker(tester);
      expect(find.text('Phone number'), findsOneWidget);

      await tester.tap(find.text('98765 43210'));
      await tester.pump();
      expect(clipboard.copied.last, '98765 43210');
      expect(controller.stage, AppStage.copied);
      expect(controller.parts, ['98765 43210']);
      await close(tester);
    });

    testWidgets('BACK leaves the copy as it was', (tester) async {
      await openWithText(tester);
      await openPicker(tester);
      await tester.tap(find.text('Call'));
      await tester.pump();

      await tester.tap(find.text('BACK'));
      await tester.pump();
      expect(controller.stage, AppStage.frozen);
      expect(controller.parts, ['Call 98765 43210']);
      expect(controller.copiedBoxes, [phoneNumber.box]);
      expect(clipboard.copied, ['Call 98765 43210']);
      expect(find.text('SCAN AGAIN'), findsOneWidget);
      await close(tester);
    });

    testWidgets('outlines the whole part when word places are not known', (
      tester,
    ) async {
      const hospital = FoundText(
        'City Hospital',
        Rect.fromLTRB(0.2, 0.50, 0.8, 0.54),
      );
      await openWithText(tester, blocks: [hospital]);
      await openPicker(tester);

      await tester.tap(find.text('City'));
      await tester.pump();
      expect(controller.copiedBoxes, [hospital.box]);
      await close(tester);
    });

    testWidgets('CHOOSE WORDS is not offered for a single word', (
      tester,
    ) async {
      await openWithText(tester, blocks: [found('Hello')]);
      await tester.tap(find.text('COPY ALL'));
      await tester.pump(const Duration(milliseconds: 900));

      expect(controller.stage, AppStage.copied);
      expect(find.text('CHOOSE WORDS'), findsNothing);
      await close(tester);
    });

    testWidgets('other writing in the panel can be added after a copy', (
      tester,
    ) async {
      const hospital = FoundText(
        'City Hospital',
        Rect.fromLTRB(0.2, 0.50, 0.8, 0.54),
      );
      await openWithText(tester, blocks: [phoneNumber, hospital]);
      await tester.ensureVisible(find.text('City Hospital'));
      await tester.pump();
      await tester.tap(find.text('City Hospital'));
      await tester.pump(const Duration(milliseconds: 900));
      expect(
        find.text('More in the picture. Tap one to add it.'),
        findsOneWidget,
      );

      await tester.ensureVisible(find.text('Call 98765 43210'));
      await tester.pump();
      await tester.tap(find.text('Call 98765 43210'));
      await tester.pump();
      expect(clipboard.copied.last, 'Call 98765 43210\nCity Hospital');
      expect(controller.parts, ['Call 98765 43210', 'City Hospital']);
      expect(controller.others, isEmpty);
      expect(controller.stage, AppStage.copied);
      await close(tester);
    });

    testWidgets('writing tapped on the held picture is added or taken out', (
      tester,
    ) async {
      await openWithText(tester);
      // Read once only, so never shown in the panel while scanning.
      const chip = FoundText('i7', Rect.fromLTRB(0.6, 0.52, 0.7, 0.56));
      // Mostly outside the frame, so never offered.
      const edge = FoundText('rma', Rect.fromLTRB(0.0, 0.45, 0.02, 0.47));
      reader.next = [phoneNumber, chip, edge];
      camera.sendFrame();
      await tester.pump(const Duration(milliseconds: 500));
      expect(controller.parts, ['Call 98765 43210']);

      await tester.tap(find.text('COPY ALL'));
      await tester.pump(const Duration(milliseconds: 900));
      expect(controller.others, ['i7']);

      await tester.tapAt(onPicture(tester, chip.box.center));
      await tester.pump(const Duration(milliseconds: 900));
      expect(clipboard.copied.last, 'Call 98765 43210\ni7');
      expect(controller.parts, ['Call 98765 43210', 'i7']);

      // Tapping copied writing takes it out again.
      await tester.tapAt(onPicture(tester, phoneNumber.box.center));
      await tester.pump(const Duration(milliseconds: 900));
      expect(clipboard.copied.last, 'i7');
      expect(controller.parts, ['i7']);
      expect(controller.others, ['Call 98765 43210']);

      // The last copied piece always stays.
      await tester.tapAt(onPicture(tester, chip.box.center));
      await tester.pump();
      expect(clipboard.copied.last, 'i7');
      expect(controller.parts, ['i7']);
      await close(tester);
    });

    testWidgets('CAPTURE holds the picture, and writing tapped on it is '
        'copied', (tester) async {
      await openWithText(tester);
      const chip = FoundText('i7', Rect.fromLTRB(0.6, 0.52, 0.7, 0.56));
      reader.next = [phoneNumber, chip];
      final readsBefore = reader.reads;

      await tester.tap(find.text('CAPTURE'));
      await tester.pump();
      expect(controller.stage, AppStage.captured);
      expect(camera.paused, isTrue);
      // The held picture is read once more, so the outlines match it.
      expect(reader.reads, readsBefore + 1);
      expect(controller.others, ['Call 98765 43210', 'i7']);
      expect(clipboard.copied, isEmpty);
      expect(
        find.text('Tap the writing you want on the picture, or here.'),
        findsOneWidget,
      );

      await tester.tapAt(onPicture(tester, chip.box.center));
      await tester.pump(const Duration(milliseconds: 900));
      expect(clipboard.copied, ['i7']);
      expect(controller.stage, AppStage.copied);
      expect(controller.parts, ['i7']);
      expect(controller.others, ['Call 98765 43210']);
      await close(tester);
    });

    testWidgets('a shaky double tap on CAPTURE does not undo it', (
      tester,
    ) async {
      await openWithText(tester);

      await tester.tap(find.text('CAPTURE'));
      await tester.pump(const Duration(milliseconds: 150));
      await tester.tap(find.text('SCAN AGAIN'));
      await tester.pump();

      expect(controller.stage, AppStage.captured);
      await close(tester);
    });

    testWidgets('CAPTURE says so when the picture has no writing', (
      tester,
    ) async {
      await openWithText(tester, showText: false);
      camera.sendFrame();
      await tester.pump(const Duration(milliseconds: 500));

      await tester.tap(find.text('CAPTURE'));
      await tester.pump();
      expect(controller.stage, AppStage.captured);
      expect(find.textContaining('No writing found'), findsOneWidget);

      // Wait out the guard against a shaky double tap.
      await tester.pump(const Duration(milliseconds: 900));
      await tester.tap(find.text('SCAN AGAIN'));
      await tester.pump();
      expect(controller.stage, AppStage.live);
      expect(camera.paused, isFalse);
      await close(tester);
    });

    testWidgets('lots of writing in view points to CAPTURE', (tester) async {
      await openWithText(
        tester,
        blocks: [
          found('Hindi', box: const Rect.fromLTRB(0.2, 0.30, 0.5, 0.34)),
          found('Kannada', box: const Rect.fromLTRB(0.2, 0.38, 0.5, 0.42)),
          found('Tamil', box: const Rect.fromLTRB(0.2, 0.46, 0.5, 0.50)),
          found('Telugu', box: const Rect.fromLTRB(0.2, 0.54, 0.5, 0.58)),
        ],
      );
      expect(controller.parts, hasLength(4));
      expect(find.textContaining('Press CAPTURE'), findsOneWidget);
      await close(tester);
    });

    testWidgets('says “Copied” in the phone’s language', (tester) async {
      await openWithText(tester, phoneLocale: const Locale('hi', 'IN'));
      await tester.tap(find.text('COPY ALL'));
      await tester.pump();

      expect(speech.said, ['कॉपी हो गया']);
      expect(speech.voices, ['hi-IN']);
      await close(tester);
    });

    testWidgets('says “Copied” in English when the phone has no voice for '
        'its own language', (tester) async {
      await openWithText(
        tester,
        phoneLocale: const Locale('hi', 'IN'),
        missingVoices: {'hi'},
      );
      await tester.tap(find.text('COPY ALL'));
      await tester.pump();

      expect(speech.said, ['Copied']);
      await close(tester);
    });

    testWidgets('stays quiet and still when Settings say so', (tester) async {
      await openWithText(tester, saved: {'sayCopied': false, 'vibrate': false});
      await tester.tap(find.text('COPY ALL'));
      await tester.pump();

      expect(clipboard.copied, ['Call 98765 43210']);
      expect(speech.said, isEmpty);
      expect(vibration.buzzes, 0);
      await close(tester);
    });

    testWidgets('READ ALOUD reads the copied text and can be stopped', (
      tester,
    ) async {
      await openWithText(tester);
      await tester.tap(find.text('COPY ALL'));
      await tester.pump(const Duration(milliseconds: 900));
      speech.holdSpeech = true;

      await tester.ensureVisible(find.text('READ ALOUD'));
      await tester.pump();
      await tester.tap(find.text('READ ALOUD'));
      await tester.pump();
      expect(speech.said.last, 'Call 98765 43210');
      expect(speech.voices.last, 'en-IN');
      expect(controller.readingAloud, isTrue);

      await tester.tap(find.text('STOP READING'));
      await tester.pump();
      expect(controller.readingAloud, isFalse);
      expect(find.text('READ ALOUD'), findsOneWidget);
      expect(speech.stops, greaterThan(0));
      await close(tester);
    });

    testWidgets('READ ALOUD speaks in the language of the copied text', (
      tester,
    ) async {
      await openWithText(
        tester,
        blocks: [
          found('Zweimal täglich eine Tablette', languages: ['de']),
        ],
      );
      await tester.tap(find.text('COPY ALL'));
      await tester.pump(const Duration(milliseconds: 900));

      await tester.ensureVisible(find.text('READ ALOUD'));
      await tester.pump();
      await tester.tap(find.text('READ ALOUD'));
      await tester.pump();
      expect(speech.said.last, 'Zweimal täglich eine Tablette');
      expect(speech.voices.last, 'de-DE');
      await close(tester);
    });

    testWidgets('READ ALOUD explains how to add a missing voice', (
      tester,
    ) async {
      await openWithText(
        tester,
        blocks: [
          found('Zweimal täglich eine Tablette', languages: ['de']),
        ],
        missingVoices: {'de'},
      );
      await tester.tap(find.text('COPY ALL'));
      await tester.pump(const Duration(milliseconds: 900));
      // "Copied" is still said, in the phone's own language.
      expect(speech.said, ['Copied']);

      await tester.ensureVisible(find.text('READ ALOUD'));
      await tester.pump();
      await tester.tap(find.text('READ ALOUD'));
      await tester.pump();
      expect(find.textContaining('no German voice'), findsOneWidget);
      expect(controller.readingAloud, isFalse);
      expect(speech.said, ['Copied']);
      await close(tester);
    });

    testWidgets('LIGHT turns the phone’s light on and off', (tester) async {
      await openWithText(tester);

      await tester.tap(find.text('LIGHT'));
      await tester.pump();
      expect(camera.torch, isTrue);
      expect(controller.lightOn, isTrue);

      await tester.tap(find.text('LIGHT'));
      await tester.pump();
      expect(camera.torch, isFalse);

      // Not offered while the picture is held.
      await tester.tap(find.text('COPY ALL'));
      await tester.pump();
      expect(find.text('LIGHT'), findsNothing);
      await close(tester);
    });

    testWidgets('choices in Settings take effect at once and are kept', (
      tester,
    ) async {
      await openWithText(tester);
      await tester.tap(find.text('SETTINGS'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Reading speed'), findsOneWidget);
      // The language is found by itself, so there is none to choose.
      expect(find.text('Reading language'), findsNothing);

      await tester.ensureVisible(find.text('Slow'));
      await tester.pump();
      await tester.tap(find.text('Slow'));
      await tester.pump();
      expect(speech.slow, isTrue);
      expect(settings.values['slowSpeech'], isTrue);

      await tester.ensureVisible(find.text('Vibrate'));
      await tester.pump();
      await tester.tap(find.text('Vibrate'));
      await tester.pump();
      expect(controller.vibrate, isFalse);
      expect(settings.values['vibrate'], isFalse);

      await tester.tap(find.text('DONE'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Reading speed'), findsNothing);
      expect(find.text('COPY ALL'), findsOneWidget);
      await close(tester);
    });
  });
}
