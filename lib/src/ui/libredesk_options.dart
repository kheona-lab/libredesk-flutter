import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import 'libredesk_strings.dart';
import 'libredesk_theme.dart';

/// Lets the customer pick a file, or returns null when they change their mind.
typedef LibredeskFilePicker =
    FutureOr<LibredeskFile?> Function(BuildContext context);

/// How the messenger comes up on a phone. A wide window (700 points and
/// more) always gets a panel in the middle.
enum LibredeskPresentation {
  /// A full-screen page.
  page,

  /// A sheet over the app, nearly the screen's height, inside its safe areas.
  sheet,
}

/// How the messenger looks and reaches the rest of the app.
class LibredeskOptions {
  /// Creates the options.
  const LibredeskOptions({
    this.theme = const LibredeskTheme.inbox(),
    this.strings,
    this.pickFile,
    this.onOpenUrl,
    this.presentation = LibredeskPresentation.page,
  });

  /// A page or a sheet, on a phone.
  final LibredeskPresentation presentation;

  /// The look: the inbox's, set in Libredesk ([LibredeskTheme.inbox], the
  /// default), or the app's own ([LibredeskTheme]).
  final LibredeskTheme theme;

  /// The texts for a language; [LibredeskStrings.forLocale] by default.
  final LibredeskStrings Function(Locale locale)? strings;

  /// Picks a file to send. Without it there is no attachment button: the SDK
  /// brings no file picker, so it adds no permission to your app.
  final LibredeskFilePicker? pickFile;

  /// Opens a link, a picture or a file. The browser by default.
  final ValueChanged<Uri>? onOpenUrl;
}
