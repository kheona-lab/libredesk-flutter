import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import 'libredesk_strings.dart';
import 'libredesk_theme.dart';

/// Lets the customer pick a file, or returns null when they change their mind.
typedef LibredeskFilePicker =
    FutureOr<LibredeskFile?> Function(BuildContext context);

/// How the messenger looks and reaches the rest of the app.
class LibredeskOptions {
  /// Creates the options.
  const LibredeskOptions({
    this.theme = const LibredeskTheme(),
    this.strings,
    this.pickFile,
    this.onOpenUrl,
  });

  /// The look.
  final LibredeskTheme theme;

  /// The texts for a language; [LibredeskStrings.forLocale] by default.
  final LibredeskStrings Function(Locale locale)? strings;

  /// Picks a file to send. Without it there is no attachment button: the SDK
  /// brings no file picker, so it adds no permission to your app.
  final LibredeskFilePicker? pickFile;

  /// Opens a link, a picture or a file. The browser by default.
  final ValueChanged<Uri>? onOpenUrl;
}
