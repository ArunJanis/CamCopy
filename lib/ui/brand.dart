import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Marco SofBox Dex brand colours and the app theme.
abstract final class Brand {
  static const Color navy = Color(0xFF02142C);
  static const Color gold = Color(0xFFF1B529);
  static const Color white = Color(0xFFFFFFFF);

  /// Near-black used for text on light panels.
  static const Color ink = Color(0xFF101418);

  /// Warm near-white for the text panel, easy on the eyes in sunlight.
  static const Color paper = Color(0xFFFBF9F4);

  /// Slightly lighter navy for a button that cannot be pressed yet.
  static const Color navyRaised = Color(0xFF1E3150);

  /// Light blue-grey text for a button that cannot be pressed yet. Still
  /// easy to read on [navyRaised].
  static const Color softOnNavy = Color(0xFFC9D2E0);

  /// Light red that stays readable on navy.
  static const Color alert = Color(0xFFFFB4AB);

  /// Warm grey edge around each part of the text panel. Dark enough to see
  /// clearly against [paper] and [white] (about 4 to 1).
  static const Color edge = Color(0xFF847B6B);

  /// Light gold wash over the copied text on the held picture.
  static const Color goldWash = Color(0x40F1B529);

  /// Light status bar and navigation bar icons over navy.
  static const SystemUiOverlayStyle systemBars = SystemUiOverlayStyle(
    statusBarColor: Color(0x00000000),
    statusBarIconBrightness: Brightness.light,
    statusBarBrightness: Brightness.dark,
    systemNavigationBarColor: navy,
    systemNavigationBarDividerColor: navy,
    systemNavigationBarIconBrightness: Brightness.light,
    systemNavigationBarContrastEnforced: false,
  );

  static ThemeData theme() {
    const scheme = ColorScheme(
      brightness: Brightness.dark,
      primary: gold,
      onPrimary: navy,
      secondary: gold,
      onSecondary: navy,
      error: alert,
      onError: navy,
      surface: navy,
      onSurface: white,
    );

    return ThemeData(
      colorScheme: scheme,
      scaffoldBackgroundColor: navy,
      canvasColor: navy,
    );
  }
}
