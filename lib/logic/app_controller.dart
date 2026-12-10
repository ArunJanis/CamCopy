import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../services/camera_service.dart';
import '../services/clipboard_service.dart';
import '../services/permission_service.dart';
import '../services/settings_service.dart';
import '../services/speech_service.dart';
import '../services/text_reader_service.dart';
import '../services/vibration_service.dart';
import 'quick_picks.dart';
import 'reading_language.dart';
import 'script_finder.dart';
import 'text_part.dart';
import 'text_tracker.dart';

/// Every state the app can be in. The screens draw exactly one of these.
enum AppStage {
  /// Brand screen while the app warms up.
  opening,

  /// Camera screen shown, camera not ready yet.
  starting,

  /// Camera running, no readable text in view.
  live,

  /// Camera running, readable text shown in the panel.
  textFound,

  /// The user pressed CAPTURE: the camera picture is held still and nothing
  /// is copied yet. The user taps the writing they want on the picture.
  captured,

  /// Text was copied; the camera picture is held still and the copied text
  /// stays in the panel until the user scans again.
  frozen,

  /// Text has just been copied: as [frozen], with a big "Copied" message.
  copied,

  /// The picture is held still and the user is choosing which words of the
  /// copied text to copy instead.
  choosing,

  /// The user has not allowed camera access.
  permissionDenied,

  /// Something went wrong that the user needs to know about.
  error,
}

class AppController extends ChangeNotifier {
  AppController({
    CameraService? camera,
    PermissionService? permissions,
    TextReaderService? reader,
    ClipboardService? clipboard,
    SpeechService? speech,
    VibrationService? vibration,
    SettingsService? settings,
    Locale Function()? phoneLocale,
    this.findScripts = true,
    this.minOpeningTime = const Duration(milliseconds: 1500),
    this.maxOpeningTime = const Duration(seconds: 3),
    this.readInterval = const Duration(milliseconds: 500),
    this.copiedMessageTime = const Duration(milliseconds: 2500),
  }) : _camera = camera ?? CameraService(),
       _permissions = permissions ?? PermissionService(),
       _reader = reader ?? TextReaderService(),
       _clipboard = clipboard ?? ClipboardService(),
       _speech = speech ?? SpeechService(),
       _vibration = vibration ?? VibrationService(),
       _settings = settings ?? SettingsService(),
       _phoneLocale =
           phoneLocale ??
           (() => WidgetsBinding.instance.platformDispatcher.locale) {
    _lifecycle = AppLifecycleListener(onHide: _onHidden, onShow: _onShown);
  }

  final CameraService _camera;
  final PermissionService _permissions;
  final TextReaderService _reader;
  final ClipboardService _clipboard;
  final SpeechService _speech;
  final VibrationService _vibration;
  final SettingsService _settings;
  final Locale Function() _phoneLocale;
  late final AppLifecycleListener _lifecycle;

  // Where the user's choices are kept on the phone.
  static const String _slowKey = 'slowSpeech';
  static const String _sayCopiedKey = 'sayCopied';
  static const String _vibrateKey = 'vibrate';

  /// When true, the app works out by itself which kind of writing is in
  /// front of the camera. When false, it reads only the writing of the
  /// phone's own language.
  final bool findScripts;

  /// Once the logo is on screen, it stays at least this long.
  final Duration minOpeningTime;

  /// Once the logo is on screen, it stays at most this long, even if warm-up
  /// is slow. Also the longest the app waits for the logo to appear at all.
  final Duration maxOpeningTime;

  /// At most one camera picture is read in this time. Reading every picture
  /// would make cheap phones lag and heat up.
  final Duration readInterval;

  /// How long the big "Copied" message stays on screen.
  final Duration copiedMessageTime;

  /// Right after a copy, taps on the button are ignored for this long, so a
  /// shaky double tap does not hit SCAN AGAIN by accident.
  static const Duration _doubleTapGuard = Duration(milliseconds: 800);

  /// At most this many other pieces of writing are offered after a copy.
  static const int _mostOthers = 12;

  /// At most this many pieces of writing are offered on a captured picture.
  static const int _mostPieces = 30;

  /// Writing may poke out of the gold frame by this much, as a share of the
  /// picture, and still count as inside. Allows for the frame and the text
  /// boxes being a little off.
  static const double _frameAllowance = 0.02;

  AppStage _stage = AppStage.opening;
  AppStage get stage => _stage;

  /// The parts of text in the panel: one per block of writing, cleaned, in
  /// reading order, each with where it sits in the picture.
  List<TextPart> _parts = const [];

  /// While the picture is held: other writing in the picture that can be
  /// added to the copy, in reading order.
  List<TextPart> _others = const [];

  /// Every block found in the latest read, wherever it is in the picture.
  List<FoundText> _lastFound = const [];

  final Completer<void> _openingShown = Completer<void>();
  Future<void> _cameraQueue = Future<void>.value();
  bool _started = false;
  bool _hidden = false;
  bool _disposed = false;

  /// Goes up by one each time the app leaves the screen, so work that
  /// started before that can tell it is out of date.
  int _visit = 0;

  /// Part of the picture to read, from (0, 0) at the top left to (1, 1) at
  /// the bottom right. Set by the camera screen to the area inside the frame.
  Rect _readingArea = const Rect.fromLTRB(0, 0, 1, 1);

  /// True while the reader may take a new picture.
  bool _readyToRead = true;

  /// The latest camera picture, kept so CAPTURE can read exactly the
  /// picture it holds still.
  CameraFrame? _latestFrame;

  /// True while the captured picture is being read.
  bool _readingCapture = false;

  /// Follows each block of text from read to read, so the panel is steady.
  final TextTracker _tracker = TextTracker();

  /// The phone's own language, for saying "Copied".
  ReadingLanguage _phoneLanguage = ReadingLanguage.english;

  /// Works out which kind of writing is in front of the camera.
  ScriptFinder _scripts = ScriptFinder();

  /// Debug builds only: block count from the last read, to log changes.
  int _lastFoundCount = -1;

  /// True while a finger is on the text panel.
  bool _panelTouched = false;

  /// True while the panel asks the user to hold the phone further away.
  bool _writingCutOff = false;

  /// Reads in a row with writing cut off and nothing to show, up to 2.
  int _cutOffReads = 0;

  /// Reads in a row with nothing cut off, up to 2.
  int _clearReads = 0;

  /// Ends the big "Copied" message.
  Timer? _copiedTimer;

  /// True while the text is being put on the clipboard.
  bool _copying = false;

  /// True for a moment after a copy or a capture, while SCAN AGAIN ignores
  /// taps.
  bool _justPressed = false;
  Timer? _justPressedTimer;

  /// While choosing: every word of the copied text, in reading order.
  List<PartWord> _choice = const [];

  /// While choosing: for each word in [_choice], the part it belongs to.
  List<TextPart> _choiceParts = const [];

  /// While choosing: phone numbers, amounts and dates found in the words.
  List<QuickPick> _quickPicks = const [];

  /// While choosing: the first word tapped, and the last one, which is null
  /// while the app waits for it.
  int? _pickFrom;
  int? _pickTo;

  // The user's choices in Settings.
  bool _slowSpeech = false;
  bool _sayCopied = true;
  bool _vibrate = true;

  /// After READ ALOUD failed because the phone has no voice for the
  /// language of the copied text: that language's code, until the next
  /// copy or scan. Null otherwise.
  String? _noVoiceFor;

  /// True while the copied text is being read out loud.
  bool _readingAloud = false;

  /// Goes up by one each time reading out loud starts, so an earlier
  /// reading that ends late does not change the button back.
  int _readingRun = 0;

  /// True while the phone's light is on.
  bool _lightOn = false;

  // ---------------------------------------------------------------------------
  // What the screens read

  /// The parts of text shown in the panel, in reading order. Empty when
  /// nothing is readable. While the picture is held after a copy: only the
  /// parts that were copied.
  List<String> get parts => [for (final part in _parts) part.text];

  /// All the text shown in the panel, one part per line.
  String get text => parts.join('\n');

  /// Boxes to outline in gold on the held picture, from (0, 0) at the top
  /// left to (1, 1) at the bottom right: the copied text, or while choosing,
  /// the words chosen so far. Empty while the camera is live.
  List<Rect> get copiedBoxes => switch (_stage) {
    AppStage.copied || AppStage.frozen => [
      for (final part in _parts) ...part.outlineBoxes,
    ],
    AppStage.choosing => _pickedBoxes(),
    _ => const [],
  };

  /// After a copy: where each copied part sits in the picture, in the same
  /// order as [parts]. Empty at other times.
  List<Rect> get partBoxes =>
      _afterCopy ? [for (final part in _parts) part.box] : const [];

  /// After a copy: other writing in the picture that can be added to the
  /// copy. On a captured picture: all the writing that can be copied. In
  /// reading order. Empty at other times.
  List<String> get others => _afterCopy || _stage == AppStage.captured
      ? [for (final piece in _others) piece.text]
      : const [];

  /// Where each piece of [others] sits in the picture, in the same order.
  List<Rect> get otherBoxes => _afterCopy || _stage == AppStage.captured
      ? [for (final piece in _others) piece.box]
      : const [];

  /// True while CAPTURE can be pressed: while the camera is live.
  bool get canCapture => _isLive;

  /// True while a captured picture is being read.
  bool get readingPicture => _stage == AppStage.captured && _readingCapture;

  /// True when the copied text has more than one word, so the user can
  /// choose words from it.
  bool get canChooseWords =>
      (_stage == AppStage.copied || _stage == AppStage.frozen) &&
      _parts.fold(0, (count, part) => count + part.words.length) > 1;

  /// While choosing: every word of the copied text, in reading order.
  List<PartWord> get choiceWords => _choice;

  /// While choosing: phone numbers, amounts and dates ready to copy.
  List<QuickPick> get quickPicks => _quickPicks;

  /// While choosing: the positions in [choiceWords] of the first and last
  /// word chosen, or null when none is chosen yet.
  ({int first, int last})? get pickedRange {
    final from = _pickFrom;
    if (from == null) return null;
    final to = _pickTo ?? from;
    return (first: math.min(from, to), last: math.max(from, to));
  }

  /// While choosing: true after the first word is tapped, until the last.
  bool get waitingForLastWord => _pickFrom != null && _pickTo == null;

  /// True when writing is in view but cut off by the gold frame, and there
  /// is nothing else to show. The panel then asks the user to hold the phone
  /// a little further away.
  bool get writingCutOff => _writingCutOff;

  /// True when READ ALOUD speaks slowly, chosen in Settings.
  bool get slowSpeech => _slowSpeech;

  /// True when "Copied" is said out loud after a copy, chosen in Settings.
  bool get sayCopied => _sayCopied;

  /// True when the phone buzzes after a copy, chosen in Settings.
  bool get vibrate => _vibrate;

  /// True while the copied text is being read out loud.
  bool get readingAloud => _readingAloud;

  /// True when READ ALOUD could not start because the phone has no voice
  /// for the language of the copied text.
  bool get noVoice => _noVoiceFor != null;

  /// When [noVoice] is true: the English name of the language with no
  /// voice, such as "German". Null when the app does not know it by name.
  String? get noVoiceLanguage {
    final code = _noVoiceFor;
    return code == null ? null : ReadingLanguage.find(code)?.englishName;
  }

  /// True while the phone's light is on.
  bool get lightOn => _lightOn;

  /// True when the light can be switched: while the camera is live.
  bool get canUseLight => _isLive;

  /// Camera picture size in portrait, or null while the camera is not running.
  Size? get previewSize => _camera.previewSize;

  /// The live camera picture.
  Widget buildPreview() => _camera.buildPreview();

  // ---------------------------------------------------------------------------
  // What the screens report

  /// Runs once at launch. Warm-up starts straight away, behind the opening
  /// screen. The opening-screen clock only starts once the logo is actually
  /// drawn, so slow phones still show it for the full minimum time.
  Future<void> start() async {
    if (_started) return;
    _started = true;

    _phoneLanguage = ReadingLanguage.forLocale(_phoneLocale());
    _scripts = ScriptFinder(start: _phoneLanguage.script);
    final warmUp = _loadSettings().then((_) => _warmUpSafely());

    final shown = await _openingShown.future
        .then((_) => true)
        .timeout(maxOpeningTime, onTimeout: () => false);

    if (shown) {
      await Future.wait<void>([
        Future<void>.delayed(minOpeningTime),
        warmUp.timeout(maxOpeningTime, onTimeout: () {}),
      ]);
    }
    if (_disposed) return;

    if (_camera.isReady && !_hidden) {
      _goLive();
    } else {
      _setStage(AppStage.starting);
      await _openCamera();
    }
  }

  /// Reported by the opening screen once its logo has been drawn, or once it
  /// knows the logo cannot be loaded.
  void openingShown() {
    if (!_openingShown.isCompleted) _openingShown.complete();
  }

  /// Reported by the camera screen when the user taps the picture.
  /// [point] runs from (0, 0) at the top left to (1, 1) at the bottom right.
  void focusAt(Offset point) {
    if (!_isLive) return;
    unawaited(_camera.focusAt(point));
  }

  /// Reported by the camera screen: the part of the picture inside the frame.
  void setReadingArea(Rect area) {
    _readingArea = area;
  }

  /// Reported by the text panel when a finger goes onto it and when the last
  /// finger leaves it. While a finger is on the panel its parts stay exactly
  /// as they are, so the part under the finger cannot change or move away
  /// just as it is tapped.
  void touchingPanel(bool touching) {
    _panelTouched = touching;
  }

  /// Reported by the COPY ALL button. Copies every part in the panel.
  Future<void> copyAll() async {
    if (_stage != AppStage.textFound || _parts.isEmpty) return;
    await _copy(text: text, parts: _parts, others: _othersBesides(_parts));
  }

  /// Reported when the user taps one part in the panel. Copies only the part
  /// at [index] in [parts].
  Future<void> copyPart(int index) async {
    if (_stage != AppStage.textFound) return;
    if (index < 0 || index >= _parts.length) return;
    final part = _parts[index];
    await _copy(
      text: part.text,
      parts: [part],
      others: _othersBesides([part]),
    );
  }

  /// Reported by the CAPTURE button. Holds the picture still and reads it
  /// once more, so every piece of writing in it can be tapped. Nothing is
  /// copied until the user taps one.
  Future<void> capture() async {
    if (!_isLive) return;
    final frame = _latestFrame;
    final visit = _visit;
    _parts = const [];
    // Shown at once; replaced by a fresh read of the held picture, which
    // matches it exactly even if the phone moved since the last read.
    _others = frame == null ? _piecesIn(_lastFound) : const [];
    _readingCapture = frame != null;
    _stage = AppStage.captured;
    notifyListeners();
    _guardAgainstDoubleTap();
    unawaited(
      _runCamera(_camera.pause).catchError((Object error) {
        if (kDebugMode) debugPrint('CamCopy: could not hold the picture: $error');
      }),
    );
    if (frame == null) return;

    var found = _lastFound;
    try {
      found = await _reader.read(frame, _scripts.current);
    } catch (error) {
      if (kDebugMode) debugPrint('CamCopy: could not read the capture: $error');
    }
    if (visit != _visit || _disposed || _stage != AppStage.captured) return;
    _others = _piecesIn(found);
    _readingCapture = false;
    if (kDebugMode) {
      debugPrint('CamCopy: captured picture has ${_others.length} pieces');
    }
    notifyListeners();
  }

  /// Reported when the user taps other writing on the held picture, or in
  /// the list under the copied text. Adds piece [index] of [others] to the
  /// copy, in reading order. On a captured picture, copies just that piece.
  Future<void> addOther(int index) async {
    final canAdd = _canChangeCopy || _stage == AppStage.captured;
    if (!canAdd || index < 0 || index >= _others.length) return;
    final parts = _inReadingOrder([..._parts, _others[index]]);
    await _copy(
      text: _joinParts(parts),
      parts: parts,
      others: [..._others]..removeAt(index),
    );
  }

  /// Reported when the user taps copied writing on the held picture, or in
  /// the panel. Takes part [index] of [parts] out of the copy, unless it is
  /// the only part copied.
  Future<void> removePart(int index) async {
    if (!_canChangeCopy || _parts.length < 2) return;
    if (index < 0 || index >= _parts.length) return;
    final parts = [..._parts]..removeAt(index);
    await _copy(
      text: _joinParts(parts),
      parts: parts,
      others: _inReadingOrder([..._others, _parts[index]]),
    );
  }

  /// Reported by the CHOOSE WORDS button on the held picture. Lists every
  /// word of the copied text as a big button, with phone numbers, amounts
  /// and dates ready to copy on their own.
  void chooseWords() {
    if (!canChooseWords || _justPressed) return;
    _copiedTimer?.cancel();
    _copiedTimer = null;
    _stopReadingAloud();
    _choice = [
      for (final part in _parts)
        for (final (index, word) in part.words.indexed)
          index == 0 ? word.onNewLine() : word,
    ];
    _choiceParts = [
      for (final part in _parts)
        for (final _ in part.words) part,
    ];
    _quickPicks = QuickPicks.find(_choice);
    _pickFrom = null;
    _pickTo = null;
    _setStage(AppStage.choosing);
  }

  /// Reported when the user taps word [index] of [choiceWords]. The first
  /// tap chooses that word, the next tap chooses every word from the first
  /// one to this one, and the tap after that starts again.
  void tapWord(int index) {
    if (_stage != AppStage.choosing) return;
    if (index < 0 || index >= _choice.length) return;
    if (_pickFrom == null || _pickTo != null) {
      _pickFrom = index;
      _pickTo = null;
    } else {
      _pickTo = index;
    }
    notifyListeners();
  }

  /// Reported by the COPY button of the word picker. Copies the words chosen.
  Future<void> copyPickedWords() async {
    final range = pickedRange;
    if (_stage != AppStage.choosing || range == null) return;
    final words = _choice.sublist(range.first, range.last + 1);
    final boxes = _boxesOf(range.first, range.last);
    await _copy(
      text: TextPart.joinWords(words),
      parts: [
        TextPart.ofWords(
          words,
          _around(boxes),
          outline: boxes,
          language: _languageOfChoice(range.first, range.last),
        ),
      ],
      others: _others,
    );
  }

  /// Reported when the user taps quick pick [index] of [quickPicks].
  Future<void> copyQuickPick(int index) async {
    if (_stage != AppStage.choosing) return;
    if (index < 0 || index >= _quickPicks.length) return;
    final pick = _quickPicks[index];
    final words = _choice.sublist(pick.first, pick.last + 1);
    final boxes = _boxesOf(pick.first, pick.last);
    final box = _around(boxes);
    // A pick usually covers whole words, but can be part of one, such as
    // the number in "Ph:9876543210".
    final language = _languageOfChoice(pick.first, pick.last);
    final part = pick.text == TextPart.joinWords(words)
        ? TextPart.ofWords(words, box, outline: boxes, language: language)
        : TextPart(
            pick.text,
            box,
            [PartWord(pick.text, boxes: [for (final w in words) ...w.boxes])],
            outline: boxes,
            language: language,
          );
    await _copy(text: pick.text, parts: [part], others: _others);
  }

  /// Reported by the BACK button of the word picker. Goes back to the held
  /// picture, with the copy as it was.
  void stopChoosing() {
    if (_stage != AppStage.choosing) return;
    _clearChoice();
    _setStage(AppStage.frozen);
  }

  /// Reported by the READ ALOUD button after a copy. Reads the copied text
  /// out loud in its own language, or stops if it is already reading.
  Future<void> readAloud() async {
    if (_readingAloud) {
      _stopReadingAloud();
      notifyListeners();
      return;
    }
    if (!_afterCopy || _parts.isEmpty) return;

    final language = _spokenLanguageOf(_parts);
    final run = ++_readingRun;
    _readingAloud = true;
    _noVoiceFor = null;
    notifyListeners();
    var hasVoice = true;
    try {
      hasVoice = await _speech.say(text, language: _voiceOf(language));
    } catch (error) {
      if (kDebugMode) debugPrint('CamCopy: could not read aloud: $error');
    }
    if (run != _readingRun || !_readingAloud || _disposed) return;
    _readingAloud = false;
    if (!hasVoice) {
      _noVoiceFor = language;
      if (kDebugMode) debugPrint('CamCopy: no voice for "$language"');
    }
    notifyListeners();
  }

  /// Reported by the LIGHT button. Turns the phone's light on or off.
  Future<void> toggleLight() async {
    if (!_isLive) return;
    final on = !_lightOn;
    var switched = false;
    await _runCamera(() async {
      switched = await _camera.setTorch(on);
    }).catchError((Object _) {});
    if (switched && !_disposed) {
      _lightOn = on;
      notifyListeners();
    }
  }

  /// Reported by Settings: READ ALOUD speaks slowly when [slow] is true.
  Future<void> setSlowSpeech(bool slow) async {
    if (slow == _slowSpeech) return;
    _slowSpeech = slow;
    notifyListeners();
    unawaited(_save(() => _settings.writeBool(_slowKey, slow)));
    try {
      await _speech.setSlow(slow);
    } catch (error) {
      if (kDebugMode) debugPrint('CamCopy: could not set speed: $error');
    }
  }

  /// Reported by Settings: says "Copied" out loud after a copy when [on].
  void setSayCopied(bool on) {
    if (on == _sayCopied) return;
    _sayCopied = on;
    notifyListeners();
    unawaited(_save(() => _settings.writeBool(_sayCopiedKey, on)));
  }

  /// Reported by Settings: buzzes after a copy when [on].
  void setVibrate(bool on) {
    if (on == _vibrate) return;
    _vibrate = on;
    notifyListeners();
    unawaited(_save(() => _settings.writeBool(_vibrateKey, on)));
  }

  /// Reported by the SCAN AGAIN button. Goes back to the live camera.
  Future<void> scanAgain() async {
    if (!_isHeld) return;
    if (_justPressed) return;
    _endCopied();
    unawaited(_speech.stop().catchError((Object _) {}));

    try {
      await _runCamera(_camera.resume);
    } catch (error) {
      if (kDebugMode) debugPrint('CamCopy: could not resume the camera: $error');
      _setStage(AppStage.error);
      return;
    }
    if (!_disposed && !_hidden) _goLive();
  }

  // ---------------------------------------------------------------------------
  // Copying

  bool get _isLive => _stage == AppStage.live || _stage == AppStage.textFound;

  bool get _isHeld =>
      _stage == AppStage.captured ||
      _stage == AppStage.copied ||
      _stage == AppStage.frozen ||
      _stage == AppStage.choosing;

  /// True after a copy, while the held picture shows what was copied.
  bool get _afterCopy =>
      _stage == AppStage.copied || _stage == AppStage.frozen;

  /// True when the copy can be added to or taken from: after a copy, and
  /// not straight after the last change, so a shaky double tap does not undo
  /// it.
  bool get _canChangeCopy => _afterCopy && !_justPressed;

  /// Puts [text] on the clipboard, holds the picture still, and confirms
  /// with a message, a buzz and the spoken word "Copied". The panel then
  /// shows [parts], with [others] offered to add.
  Future<void> _copy({
    required String text,
    required List<TextPart> parts,
    required List<TextPart> others,
  }) async {
    if (_copying || text.isEmpty) return;
    final from = _modeOf(_stage);

    _copying = true;
    try {
      await _clipboard.copy(text);
    } catch (error) {
      if (kDebugMode) debugPrint('CamCopy: could not copy: $error');
      return;
    } finally {
      _copying = false;
    }
    if (_disposed || _hidden || _modeOf(_stage) != from) return;

    // The panel and the outline on the picture show exactly what went onto
    // the clipboard, even if a read finished while it was being copied.
    _stopReadingAloud();
    _noVoiceFor = null;
    _parts = parts;
    _others = others;
    _clearChoice();
    _stage = AppStage.copied;
    notifyListeners();
    if (from == _Mode.live) {
      unawaited(
        _runCamera(_camera.pause).catchError((Object error) {
          if (kDebugMode) {
            debugPrint('CamCopy: could not hold the picture: $error');
          }
        }),
      );
    }
    if (_vibrate) unawaited(_vibration.buzz());
    if (_sayCopied) unawaited(_sayCopiedWord());

    _guardAgainstDoubleTap();

    _copiedTimer?.cancel();
    _copiedTimer = Timer(copiedMessageTime, () {
      if (_stage == AppStage.copied) _setStage(AppStage.frozen);
    });
  }

  /// Makes SCAN AGAIN, and changes to the copy, ignore taps for a moment,
  /// so a shaky double tap does not undo what the first tap did.
  void _guardAgainstDoubleTap() {
    _justPressed = true;
    _justPressedTimer?.cancel();
    _justPressedTimer = Timer(_doubleTapGuard, () => _justPressed = false);
  }

  /// Says "Copied" in the phone's own language, or in English when the
  /// phone has no voice for its own language.
  Future<void> _sayCopiedWord() async {
    const english = ReadingLanguage.english;
    try {
      final language = _phoneLanguage;
      if (await _speech.say(language.copied, language: language.voice)) return;
      if (language == english) return;
      await _speech.say(english.copied, language: english.voice);
    } catch (error) {
      // No voice installed: the message and the buzz still confirm the copy.
      if (kDebugMode) debugPrint('CamCopy: could not speak: $error');
    }
  }

  /// The code of the language to read [parts] out loud in: the language the
  /// text reader recognised in most of their writing, or else the language
  /// their kind of writing suggests.
  String _spokenLanguageOf(List<TextPart> parts) {
    final letters = <String, int>{};
    for (final part in parts) {
      final language = part.language;
      if (language == null) continue;
      letters[language] = (letters[language] ?? 0) + part.text.length;
    }
    if (letters.isNotEmpty) {
      return letters.entries
          .reduce((most, next) => next.value > most.value ? next : most)
          .key;
    }
    return switch (ScriptFinder.mainScriptOf(_joinParts(parts))) {
      TextScript.devanagari => 'hi',
      TextScript.chinese => 'zh',
      TextScript.japanese => 'ja',
      TextScript.korean => 'ko',
      TextScript.latin =>
        _phoneLanguage.script == TextScript.latin ? _phoneLanguage.code : 'en',
    };
  }

  /// The phone voice to speak [language] with, such as "de-DE" for "de".
  static String _voiceOf(String language) =>
      ReadingLanguage.find(language)?.voice ?? language;

  /// The language of the chosen words from [first] to [last]: the one most
  /// of the parts they come from were recognised in.
  String? _languageOfChoice(int first, int last) {
    final count = <String, int>{};
    for (final part in _choiceParts.sublist(first, last + 1)) {
      final language = part.language;
      if (language != null) count[language] = (count[language] ?? 0) + 1;
    }
    if (count.isEmpty) return null;
    return count.entries
        .reduce((most, next) => next.value > most.value ? next : most)
        .key;
  }

  /// Boxes to outline the chosen words from [first] to [last]. When the place
  /// of a word is not known, the whole parts they belong to.
  List<Rect> _boxesOf(int first, int last) {
    final words = _choice.sublist(first, last + 1);
    return TextPart.outlineOf(words) ??
        {for (final part in _choiceParts.sublist(first, last + 1)) part.box}
            .toList();
  }

  List<Rect> _pickedBoxes() {
    final range = pickedRange;
    return range == null ? const [] : _boxesOf(range.first, range.last);
  }

  /// The smallest box around all of [boxes].
  static Rect _around(List<Rect> boxes) =>
      boxes.reduce((all, box) => all.expandToInclude(box));

  /// Everything readable in the picture apart from [copied]: the other
  /// parts in the panel, and any other writing the latest read found with
  /// its middle inside the frame, even if it is cut off or was read only
  /// once.
  List<TextPart> _othersBesides(List<TextPart> copied) {
    final others = [
      for (final part in _parts)
        if (!copied.contains(part)) part,
    ];
    for (final block in _lastFound) {
      if (!_readingArea.contains(block.box.center)) continue;
      if (_parts.any((part) => _samePlace(part.box, block.box))) continue;
      final piece = TextPart.fromBlock(block);
      if (piece != null) others.add(piece);
    }
    return _inReadingOrder(others).take(_mostOthers).toList();
  }

  /// The writing in [found] with its middle inside the frame, even if it is
  /// cut off, cleaned and in reading order.
  List<TextPart> _piecesIn(List<FoundText> found) {
    final pieces = <TextPart>[];
    for (final block in found) {
      if (!_readingArea.contains(block.box.center)) continue;
      final piece = TextPart.fromBlock(block);
      if (piece != null) pieces.add(piece);
    }
    return _inReadingOrder(pieces).take(_mostPieces).toList();
  }

  /// True when two boxes are most likely the same writing.
  static bool _samePlace(Rect a, Rect b) =>
      a.contains(b.center) || b.contains(a.center);

  /// [parts] top to bottom, then left to right.
  static List<TextPart> _inReadingOrder(Iterable<TextPart> parts) {
    int row(TextPart part) => (part.box.top / 0.03).floor();
    return parts.toList()..sort((a, b) {
      final byRow = row(a).compareTo(row(b));
      return byRow != 0 ? byRow : a.box.left.compareTo(b.box.left);
    });
  }

  static String _joinParts(List<TextPart> parts) =>
      [for (final part in parts) part.text].join('\n');

  static _Mode _modeOf(AppStage stage) => switch (stage) {
    AppStage.live || AppStage.textFound => _Mode.live,
    AppStage.captured => _Mode.captured,
    AppStage.copied || AppStage.frozen => _Mode.afterCopy,
    AppStage.choosing => _Mode.choosing,
    _ => _Mode.other,
  };

  void _clearChoice() {
    _choice = const [];
    _choiceParts = const [];
    _quickPicks = const [];
    _pickFrom = null;
    _pickTo = null;
  }

  void _endCopied() {
    _copiedTimer?.cancel();
    _copiedTimer = null;
    _justPressedTimer?.cancel();
    _justPressedTimer = null;
    _justPressed = false;
  }

  // ---------------------------------------------------------------------------
  // Warm-up and camera

  /// While the opening screen shows: load the text reader, and if the user
  /// allowed the camera on an earlier launch, start it too. The permission
  /// prompt waits until after the opening screen.
  Future<void> _warmUp() async {
    await Future.wait<void>([_warmUpReader(), _warmUpCamera(), _warmUpSpeech()]);
  }

  Future<void> _warmUpSpeech() async {
    try {
      await _speech.warmUp();
      await _speech.setSlow(_slowSpeech);
    } catch (error) {
      // The voice is prepared on first use instead.
      if (kDebugMode) debugPrint('CamCopy: voice warm-up failed: $error');
    }
  }

  /// Loads the user's choices.
  Future<void> _loadSettings() async {
    try {
      _slowSpeech = await _settings.readBool(_slowKey) ?? false;
      _sayCopied = await _settings.readBool(_sayCopiedKey) ?? true;
      _vibrate = await _settings.readBool(_vibrateKey) ?? true;
    } catch (error) {
      // Start with the standard choices; they are saved again when changed.
      if (kDebugMode) debugPrint('CamCopy: could not load settings: $error');
    }
  }

  /// Saves one choice, quietly: if saving fails, the choice still holds
  /// until the app closes.
  Future<void> _save(Future<void> Function() write) async {
    try {
      await write();
    } catch (error) {
      if (kDebugMode) debugPrint('CamCopy: could not save a setting: $error');
    }
  }

  /// Stops reading the copied text out loud.
  void _stopReadingAloud() {
    if (!_readingAloud) return;
    _readingAloud = false;
    _readingRun++;
    unawaited(_speech.stop().catchError((Object _) {}));
  }

  Future<void> _warmUpReader() async {
    try {
      await _reader.warmUp(_scripts.current);
    } catch (error) {
      // The first real read loads the reader instead, a little slower.
      if (kDebugMode) debugPrint('CamCopy: text reader warm-up failed: $error');
    }
  }

  Future<void> _warmUpCamera() async {
    if (await _permissions.cameraAllowed()) {
      await _startCamera();
    }
  }

  Future<void> _warmUpSafely() async {
    try {
      await _warmUp();
    } catch (_) {
      // Tried again, with errors shown, once the opening screen is gone.
    }
  }

  /// Asks for the camera if needed, then starts it.
  Future<void> _openCamera() async {
    if (_hidden || _disposed) return;
    final visit = _visit;

    final bool allowed;
    try {
      allowed = await _permissions.requestCamera();
    } catch (_) {
      _setStage(AppStage.error);
      return;
    }
    if (visit != _visit || _disposed) return;
    if (!allowed) {
      _setStage(AppStage.permissionDenied);
      return;
    }

    try {
      await _startCamera();
    } catch (_) {
      if (visit == _visit) _setStage(AppStage.error);
      return;
    }
    if (visit == _visit && _camera.isReady) _goLive();
  }

  /// Shows the live picture and starts reading text from it.
  void _goLive() {
    if (_disposed) return;
    _clearReading();
    _readyToRead = true;
    _stage = AppStage.live;
    notifyListeners();
    unawaited(
      _runCamera(() async {
        if (_hidden || _disposed) return;
        await _camera.startFrames(_onFrame);
      }).catchError((Object error) {
        if (kDebugMode) debugPrint('CamCopy: could not start reading: $error');
      }),
    );
  }

  Future<void> _startCamera() => _runCamera(() async {
    if (_hidden || _disposed) return;
    await _camera.start();
  });

  Future<void> _stopCamera() => _runCamera(() async {
    try {
      await _camera.stop();
    } catch (_) {
      // Closing can only fail if the camera is already gone.
    }
  });

  /// Runs camera work one job at a time, so opening and closing never overlap.
  Future<void> _runCamera(Future<void> Function() job) {
    final next = _cameraQueue.then((_) => job());
    _cameraQueue = next.catchError((Object _) {});
    return next.whenComplete(() {
      if (!_disposed) notifyListeners();
    });
  }

  // ---------------------------------------------------------------------------
  // Reading text

  /// Called for every camera picture. Takes at most one picture per
  /// [readInterval], and none while the previous one is still being read.
  void _onFrame(CameraFrame frame) {
    if (!_isLive || _hidden || _disposed) return;
    _latestFrame = frame;
    if (!_readyToRead) return;
    _readyToRead = false;
    unawaited(_read(frame, _visit));
  }

  Future<void> _read(CameraFrame frame, int visit) async {
    final earliestNext = Future<void>.delayed(readInterval);
    try {
      final script = findScripts ? _scripts.nextScript() : _scripts.current;
      final found = await _reader.read(frame, script);
      if (visit == _visit && !_disposed) _take(script, found);
    } catch (error) {
      // A picture that cannot be read is skipped; the next one comes soon.
      if (kDebugMode) debugPrint('CamCopy: could not read a picture: $error');
    } finally {
      await earliestNext;
      _readyToRead = true;
    }
  }

  /// Takes the blocks the reader for [script] found in one picture. Blocks
  /// read with the current kind of writing go to the panel. A read with
  /// another kind is a try: when it finds its own writing, the app reads
  /// that kind from now on.
  void _take(TextScript script, List<FoundText> found) {
    final wasCurrent = script == _scripts.current;
    final switched = _scripts.report(script, [
      for (final block in found) block.text,
    ]);
    if (switched) {
      if (kDebugMode) debugPrint('CamCopy: now reading ${script.name} writing');
      // Blocks read with the old reader would not match the new ones.
      _tracker.clear();
      _offer(found);
    } else if (wasCurrent) {
      _offer(found);
    } else if (kDebugMode) {
      debugPrint(
        'CamCopy: tried ${script.name} writing, '
        'found ${found.length} blocks, staying with '
        '${_scripts.current.name}',
      );
    }
  }

  /// Takes the blocks found in one picture, keeps those that sit fully
  /// inside the frame, and updates the panel when its parts have changed.
  /// Blocks cut off by the frame are left out: they are usually broken
  /// words from the edge of the page, such as "rma" or "Vol-".
  void _offer(List<FoundText> found) {
    if (!_isLive) return;

    _lastFound = found;
    final inside = <FoundText>[];
    var cutOff = false;
    for (final block in found) {
      if (_fitsInFrame(block.box)) {
        inside.add(block);
      } else if (_readingArea.contains(block.box.center)) {
        cutOff = true;
      }
    }
    _logBlocks(found.length, inside.length);

    final parts = <TextPart>[];
    for (final block in _tracker.update(inside)) {
      final part = TextPart.fromBlock(block);
      if (part != null) parts.add(part);
    }

    // While a finger is on the panel, its parts stay exactly as they are.
    var changed = false;
    if (!_panelTouched || _parts.isEmpty) {
      changed = !listEquals(_textsOf(parts), _textsOf(_parts));
      _parts = parts;
      if (changed) {
        _stage = parts.isEmpty ? AppStage.live : AppStage.textFound;
      }
    }

    final wasCutOff = _writingCutOff;
    _noteCutOff(cutOff: cutOff, nothingShown: _parts.isEmpty);
    if (changed || _writingCutOff != wasCutOff) notifyListeners();
  }

  /// True when [box] sits inside the frame, give or take [_frameAllowance].
  bool _fitsInFrame(Rect box) {
    final allowed = _readingArea.inflate(_frameAllowance);
    return box.left >= allowed.left &&
        box.top >= allowed.top &&
        box.right <= allowed.right &&
        box.bottom <= allowed.bottom;
  }

  /// Turns the "further away" hint on after two reads in a row with writing
  /// cut off and nothing to show, and off as soon as there is text to show
  /// or after two reads in a row with nothing cut off. Waiting for two reads
  /// keeps the hint from flickering.
  void _noteCutOff({required bool cutOff, required bool nothingShown}) {
    if (!nothingShown) {
      _cutOffReads = 0;
      _clearReads = 0;
      _writingCutOff = false;
    } else if (cutOff) {
      _clearReads = 0;
      if (_cutOffReads < 2) _cutOffReads++;
      if (_cutOffReads == 2) _writingCutOff = true;
    } else {
      _cutOffReads = 0;
      if (_clearReads < 2) _clearReads++;
      if (_clearReads == 2) _writingCutOff = false;
    }
  }

  /// Forgets everything read and copied so far, for a fresh scan.
  void _clearReading() {
    _stopReadingAloud();
    _noVoiceFor = null;
    _latestFrame = null;
    _readingCapture = false;
    _parts = const [];
    _others = const [];
    _lastFound = const [];
    _clearChoice();
    _tracker.clear();
    _panelTouched = false;
    _writingCutOff = false;
    _cutOffReads = 0;
    _clearReads = 0;
  }

  static List<String> _textsOf(List<TextPart> parts) => [
    for (final part in parts) part.text,
  ];

  void _logBlocks(int found, int inside) {
    if (!kDebugMode || found == _lastFoundCount) return;
    _lastFoundCount = found;
    debugPrint(
      'CamCopy: $found text blocks found (${_scripts.current.name}), '
      '$inside fully inside the frame '
      '(frame ${_readingArea.left.toStringAsFixed(2)}, '
      '${_readingArea.top.toStringAsFixed(2)} to '
      '${_readingArea.right.toStringAsFixed(2)}, '
      '${_readingArea.bottom.toStringAsFixed(2)})',
    );
  }

  // ---------------------------------------------------------------------------
  // App going to the background and coming back

  void _onHidden() {
    _hidden = true;
    _visit++;
    // Closing the camera turns the light off.
    _lightOn = false;
    _clearReading();
    _endCopied();
    unawaited(_speech.stop().catchError((Object _) {}));
    // A held picture cannot survive the camera closing, so coming back
    // always starts a fresh scan. The copied text is safe on the clipboard.
    if (_isLive || _isHeld || _stage == AppStage.error) {
      _setStage(AppStage.starting);
    }
    unawaited(_stopCamera());
  }

  void _onShown() {
    _hidden = false;
    switch (_stage) {
      case AppStage.opening:
        // start() is still running and opens the camera when it is done.
        break;
      case AppStage.starting:
      case AppStage.permissionDenied:
      case AppStage.error:
        // permissionDenied: the user may have allowed the camera in Settings.
        _setStage(AppStage.starting);
        unawaited(_openCamera());
      case AppStage.live:
      case AppStage.textFound:
      case AppStage.captured:
      case AppStage.frozen:
      case AppStage.copied:
      case AppStage.choosing:
        unawaited(_openCamera());
    }
  }

  // ---------------------------------------------------------------------------

  void _setStage(AppStage next) {
    if (_disposed || _stage == next) return;
    _stage = next;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _endCopied();
    _lifecycle.dispose();
    unawaited(_camera.stop());
    unawaited(_reader.close());
    unawaited(_speech.stop().catchError((Object _) {}));
    super.dispose();
  }
}

/// What the user is doing, as far as copying is concerned.
enum _Mode { live, captured, afterCopy, choosing, other }
