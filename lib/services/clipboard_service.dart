import 'package:flutter/services.dart';

/// Thin wrapper around the phone's clipboard.
class ClipboardService {
  /// Puts [text] on the clipboard, ready to paste in any app.
  Future<void> copy(String text) => Clipboard.setData(ClipboardData(text: text));
}
