import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api/help_models.dart';
import '../api/models.dart';
import 'libredesk_strings.dart';
import 'libredesk_theme.dart';

/// Lets the customer pick a file, or returns null when they change their mind.
typedef LibredeskFilePicker =
    FutureOr<LibredeskFile?> Function(BuildContext context);

/// Takes a conversation's transcript: to save, share or print it.
typedef LibredeskTranscriptHandler =
    FutureOr<void> Function(
      BuildContext context,
      LibredeskTranscript transcript,
    );

/// How the messenger comes up on a phone. A wide window (700 points and
/// more) always gets a panel in the middle.
enum LibredeskPresentation {
  /// A full-screen page.
  page,

  /// A sheet over the app, nearly the screen's height, inside its safe areas.
  sheet,
}

/// Where a proactive message shows (Live chat → Proactive messages).
enum LibredeskCampaignDisplay {
  /// A pop-up over the app, the moment it applies, as on a website.
  popup,

  /// Inside the messenger only: it waits there, and the app shows that one
  /// is waiting with [Libredesk.hasWaitingCampaign] (a dot on its support
  /// button). Opening the messenger opens it.
  inMessenger,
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
    this.onTranscript,
    this.campaignBaseUrl,
    this.sheetHeight = 0.85,
    this.campaignDisplay = LibredeskCampaignDisplay.popup,
  }) : assert(sheetHeight > 0 && sheetHeight <= 1);

  /// A page or a sheet, on a phone.
  final LibredeskPresentation presentation;

  /// Where a proactive message shows: over the app, or only inside the
  /// messenger.
  final LibredeskCampaignDisplay campaignDisplay;

  /// With [LibredeskPresentation.sheet], the share of the screen the sheet
  /// covers, below the status bar: the app stays in sight above it.
  final double sheetHeight;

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

  /// Takes a conversation's transcript, when the inbox offers transcripts.
  /// Without it the transcript is copied to the clipboard: the SDK brings no
  /// file or share plugin.
  final LibredeskTranscriptHandler? onTranscript;

  /// The address your screens are given for proactive messages, such as
  /// `https://app.example.com`: `trackScreen('cards')` reports
  /// `https://app.example.com/cards`, which the campaigns' address rules
  /// match. Without it, the inbox's website address, else the Libredesk
  /// server's.
  final Uri? campaignBaseUrl;
}
