import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api/libredesk_exception.dart';
import '../api/models.dart';
import '../core/libredesk_controller.dart';
import 'conversation_page.dart';
import 'help_page.dart';
import 'home_page.dart';
import 'libredesk_options.dart';
import 'libredesk_strings.dart';
import 'libredesk_theme.dart';

/// Where the messenger is.
@immutable
sealed class LibredeskDestination {
  const LibredeskDestination();
}

/// The list of conversations.
class LibredeskHome extends LibredeskDestination {
  /// Creates the destination.
  const LibredeskHome();
}

/// One conversation.
class LibredeskOpenConversation extends LibredeskDestination {
  /// Creates the destination.
  const LibredeskOpenConversation(this.uuid);

  /// Its id.
  final String uuid;
}

/// A new conversation, with a message ready to send.
class LibredeskComposer extends LibredeskDestination {
  /// Creates the destination.
  const LibredeskComposer([this.message = '']);

  /// The message to start from.
  final String message;
}

/// What the pages need from the messenger around them.
class MessengerScope {
  /// Creates the scope.
  const MessengerScope({
    required this.controller,
    required this.options,
    required this.theme,
    required this.strings,
    required this.go,
    required this.openUrl,
    this.openHelp = _nowhere,
    this.takeDirect = _never,
    this.locale = const Locale('en'),
  });

  static void _nowhere({String? article}) {}
  static bool _never() => false;

  /// The state.
  final LibredeskController controller;

  /// The app's options.
  final LibredeskOptions options;

  /// The look.
  final ResolvedLibredeskTheme theme;

  /// The texts.
  final LibredeskStrings strings;

  /// Changes page.
  final ValueChanged<LibredeskDestination> go;

  /// Opens a link.
  final ValueChanged<Uri> openUrl;

  /// Opens the help center, on an [article] (its slug) if given.
  final void Function({String? article}) openHelp;

  /// True the first time the home page asks, when the messenger opened on
  /// it: the inbox may want the conversation instead.
  final bool Function() takeDirect;

  /// The device's language.
  final Locale locale;

  /// The help center's language: the inbox's, or the device's on `auto`.
  String get helpLocale {
    final language = controller.settings?.language ?? '';
    return language.isEmpty || language == 'auto'
        ? locale.toLanguageTag()
        : language;
  }

  /// [text] with `{{ .FirstName }}`-style fields filled for the customer.
  String personal(String text) => LibredeskSettings.renderGreeting(
    text,
    firstName: controller.user?.firstName ?? '',
    lastName: controller.user?.lastName ?? '',
  );
}

/// The messenger: the customer's conversations and everything in them.
///
/// `Libredesk.instance.displayMessenger()` opens it over the app. Put it in a
/// page of your own to embed it instead.
class LibredeskMessenger extends StatefulWidget {
  /// Creates the messenger.
  const LibredeskMessenger({
    super.key,
    required this.controller,
    this.options = const LibredeskOptions(),
    this.destination,
    this.onClose,
  });

  /// The state.
  final LibredeskController controller;

  /// Look, texts and file picker.
  final LibredeskOptions options;

  /// Where to go, followed while the messenger is open. The list by default.
  final ValueListenable<LibredeskDestination>? destination;

  /// Closes it; null when there is nothing to close.
  final VoidCallback? onClose;

  @override
  State<LibredeskMessenger> createState() => _LibredeskMessengerState();
}

class _LibredeskMessengerState extends State<LibredeskMessenger> {
  late LibredeskDestination _destination =
      widget.destination?.value ?? const LibredeskHome();
  // A new conversation page for each visit, kept while it stays on screen.
  int _visit = 0;
  // The help center, over the destination; the slug of an open article.
  ({String? article})? _help;
  // Opened on the home page: the inbox may send the customer straight on.
  late bool _direct = _destination is LibredeskHome;
  String? _notice;
  Timer? _noticeTimer;
  bool _fetchingTranscript = false;

  @override
  void initState() {
    super.initState();
    widget.destination?.addListener(_follow);
    widget.controller.setMessengerOpen(true);
  }

  @override
  void didUpdateWidget(LibredeskMessenger old) {
    super.didUpdateWidget(old);
    if (old.destination != widget.destination) {
      old.destination?.removeListener(_follow);
      widget.destination?.addListener(_follow);
    }
    if (old.controller != widget.controller) {
      old.controller.setMessengerOpen(false);
      widget.controller.setMessengerOpen(true);
    }
  }

  @override
  void dispose() {
    _noticeTimer?.cancel();
    widget.destination?.removeListener(_follow);
    widget.controller.setMessengerOpen(false);
    super.dispose();
  }

  void _follow() => _go(widget.destination!.value);

  void _go(LibredeskDestination destination) {
    // A push about the conversation on screen must not restart the page, nor
    // lose what is being typed.
    if ((_destination, destination)
        case (
          LibredeskOpenConversation(uuid: final current),
          LibredeskOpenConversation(uuid: final next),
        )
        when current == next) {
      return;
    }
    setState(() {
      _visit++;
      _direct = false;
      _help = null;
      _destination = destination;
    });
  }

  void _openHelp({String? article}) => setState(() {
    _direct = false;
    _help = (article: article);
  });

  bool _takeDirect() {
    final direct = _direct;
    _direct = false;
    return direct;
  }

  void _back() {
    if (_help case (article: final String _)) {
      return setState(() => _help = (article: null));
    }
    if (_help != null) return setState(() => _help = null);
    _go(const LibredeskHome());
  }

  /// A short line over the page, gone after a few seconds.
  void _flash(String text) {
    _noticeTimer?.cancel();
    setState(() => _notice = text);
    _noticeTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _notice = null);
    });
  }

  Future<void> _transcript(String uuid, LibredeskStrings strings) async {
    if (_fetchingTranscript) return;
    setState(() => _fetchingTranscript = true);
    try {
      final transcript = await widget.controller.transcript(uuid);
      if (!mounted) return;
      final handler = widget.options.onTranscript;
      if (handler != null) {
        await handler(context, transcript);
      } else {
        await Clipboard.setData(ClipboardData(text: transcript.text));
        if (mounted) _flash(strings.transcriptCopied);
      }
    } on LibredeskException catch (error) {
      if (mounted) _flash(strings.error(error));
    } finally {
      if (mounted) setState(() => _fetchingTranscript = false);
    }
  }

  void _openUrl(Uri uri) {
    final open = widget.options.onOpenUrl;
    if (open != null) return open(uri);
    unawaited(
      launchUrl(uri, mode: LaunchMode.externalApplication).then(
        (_) {},
        // No app for it: nothing to show the customer.
        onError: (Object _) {},
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.options.theme.followsInbox) return _page(context);
    // The inbox's look, read again with the settings at each visit.
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) => Theme(
        data: inboxThemeData(
          widget.controller.settings?.branding ?? const LibredeskBranding(),
          Theme.of(context),
        ),
        child: Builder(builder: _page),
      ),
    );
  }

  Widget _page(BuildContext context) {
    final locale = Localizations.maybeLocaleOf(context) ?? const Locale('en');
    final settings = widget.controller.settings;
    // The app's own words win; the built-in ones follow the inbox's language.
    final strings =
        widget.options.strings?.call(locale) ??
        LibredeskStrings.forInbox(
          locale,
          language: settings?.language ?? '',
          fallbackLanguage: settings?.fallbackLanguage ?? '',
        );
    final theme = ResolvedLibredeskTheme(context, widget.options.theme);
    final scope = MessengerScope(
      controller: widget.controller,
      options: widget.options,
      theme: theme,
      strings: strings,
      go: _go,
      openUrl: _openUrl,
      openHelp: _openHelp,
      takeDirect: _takeDirect,
      locale: locale,
    );
    final destination = _destination;
    final help = _help;
    final atHome = destination is LibredeskHome && help == null;
    return PopScope(
      canPop: atHome,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) {
          final icons = theme.theme.icons;
          final controller = widget.controller;
          final page = LibredeskPageSpec(
            title: help != null
                ? strings.help
                : switch (destination) {
                    LibredeskHome() => strings.title,
                    LibredeskComposer() => strings.newMessage,
                    LibredeskOpenConversation(:final uuid) => _title(
                      uuid,
                      strings,
                    ),
                  },
            subtitle: switch (destination) {
              LibredeskOpenConversation(:final uuid) when help == null =>
                officeStatus(context, controller, uuid, strings),
              _ => '',
            },
            actions: [
              if (help == null &&
                  destination is LibredeskHome &&
                  (controller.settings?.helpTab(
                        visitor: controller.isVisitor,
                      ) ??
                      false) &&
                  (controller.helpCenter?.hasArticles ?? false))
                LibredeskPageAction(
                  label: strings.help,
                  icon: icons.help,
                  onPressed: _openHelp,
                ),
              if (help == null &&
                  destination is LibredeskOpenConversation &&
                  (controller.settings?.transcript ?? false))
                LibredeskPageAction(
                  label: strings.transcript,
                  icon: icons.transcript,
                  onPressed: _fetchingTranscript
                      ? null
                      : () => unawaited(_transcript(destination.uuid, strings)),
                ),
            ],
            onBack: atHome ? null : _back,
            onClose: widget.onClose,
            child: _withNotice(
              scope,
              KeyedSubtree(
                key: ValueKey((_visit, help)),
                child: help != null
                    ? HelpPage(scope: scope, article: help.article)
                    : switch (destination) {
                        LibredeskHome() => HomePage(scope: scope),
                        LibredeskComposer(:final message) => ConversationPage(
                          scope: scope,
                          uuid: null,
                          draft: message,
                        ),
                        LibredeskOpenConversation(:final uuid) =>
                          ConversationPage(scope: scope, uuid: uuid),
                      },
              ),
            ),
          );
          final scaffold = widget.options.theme.scaffold;
          return scaffold != null
              ? scaffold(context, page)
              : _DefaultScaffold(scope: scope, page: page);
        },
      ),
    );
  }

  Widget _withNotice(MessengerScope scope, Widget child) {
    final notice = _notice;
    if (notice == null) return child;
    return Stack(
      children: [
        child,
        Positioned(
          left: 16,
          right: 16,
          bottom: 16,
          child: Semantics(
            liveRegion: true,
            child: Material(
              color: scope.theme.onAgentBubble,
              borderRadius: BorderRadius.circular(10),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                child: Text(
                  notice,
                  textAlign: TextAlign.center,
                  style: scope.theme.body.copyWith(
                    color: scope.theme.agentBubble,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  String _title(String uuid, LibredeskStrings strings) {
    final conversation = widget.controller.conversation(uuid);
    final assignee = conversation?.assignee?.name ?? '';
    if (assignee.isNotEmpty) return assignee;
    final subject = conversation?.subject ?? '';
    return subject.isNotEmpty ? subject : strings.title;
  }
}

class _DefaultScaffold extends StatelessWidget {
  const _DefaultScaffold({required this.scope, required this.page});

  final MessengerScope scope;
  final LibredeskPageSpec page;

  /// With the inbox's look, the top bar takes the home screen's background
  /// (a gradient's first colour), so it runs to the top edge as the inbox's
  /// widget does, and its text the header colour set for it. Null: the page
  /// background.
  (Color, Color)? _barColors(BuildContext context) {
    if (!scope.theme.theme.followsInbox) return null;
    final look = scope.controller.settings?.branding.of(
      Theme.of(context).brightness,
    );
    final color = look?.homeGradient?.$1 ?? look?.homeBackground;
    if (look == null || color == null) return null;
    final light =
        look.homeHeaderLight ??
        ThemeData.estimateBrightnessForColor(color) == Brightness.dark;
    return (color, light ? const Color(0xFFFFFFFF) : const Color(0xFF09090B));
  }

  @override
  Widget build(BuildContext context) {
    final icons = scope.theme.theme.icons;
    final bar = _barColors(context);
    return Scaffold(
      backgroundColor: scope.theme.background,
      appBar: AppBar(
        backgroundColor: bar?.$1 ?? scope.theme.background,
        foregroundColor: bar?.$2,
        shape: bar == null ? null : const Border(),
        titleTextStyle: bar == null
            ? null
            : Theme.of(context).appBarTheme.titleTextStyle
                  ?.copyWith(color: bar.$2),
        iconTheme: bar == null ? null : IconThemeData(color: bar.$2),
        actionsIconTheme: bar == null ? null : IconThemeData(color: bar.$2),
        automaticallyImplyLeading: false,
        leading: page.onBack == null
            ? null
            : IconButton(
                onPressed: page.onBack,
                tooltip: scope.strings.back,
                icon: icons.back,
              ),
        title: page.subtitle.isEmpty
            ? Text(page.title, overflow: TextOverflow.ellipsis)
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(page.title, overflow: TextOverflow.ellipsis),
                  Text(
                    page.subtitle,
                    overflow: TextOverflow.ellipsis,
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    style: scope.theme.caption,
                  ),
                ],
              ),
        actions: [
          for (final action in page.actions)
            IconButton(
              onPressed: action.onPressed,
              tooltip: action.label,
              icon: action.icon,
            ),
          if (page.onClose != null)
            IconButton(
              onPressed: page.onClose,
              tooltip: scope.strings.close,
              icon: icons.close,
            ),
        ],
      ),
      body: SafeArea(child: page.child),
    );
  }
}

/// A loading that failed, with a way to try again.
class LoadFailure extends StatelessWidget {
  /// Creates the widget.
  const LoadFailure({
    super.key,
    required this.scope,
    required this.error,
    required this.onRetry,
  });

  /// The messenger around it.
  final MessengerScope scope;

  /// What failed.
  final LibredeskException error;

  /// Tries again.
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 16,
        children: [
          Text(
            scope.strings.error(error),
            textAlign: TextAlign.center,
            style: scope.theme.body,
          ),
          PrimaryButton(
            scope: scope,
            label: scope.strings.retry,
            onPressed: onRetry,
          ),
        ],
      ),
    ),
  );
}

/// The app's main button, or Material's.
class PrimaryButton extends StatelessWidget {
  /// Creates the widget.
  const PrimaryButton({
    super.key,
    required this.scope,
    required this.label,
    required this.onPressed,
  });

  /// The messenger around it.
  final MessengerScope scope;

  /// Its text.
  final String label;

  /// What it does; null while it cannot.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final build = scope.theme.theme.primaryButton;
    if (build != null) {
      return build(
        context,
        LibredeskButtonSpec(label: label, onPressed: onPressed),
      );
    }
    return FilledButton(
      onPressed: onPressed,
      style: FilledButton.styleFrom(
        backgroundColor: scope.theme.accent,
        foregroundColor: scope.theme.onAccent,
      ),
      child: Text(label),
    );
  }
}

/// The line under a conversation's title about office hours: what an AI
/// assistant in charge says, when support is back, or how long a reply
/// takes; empty when there is nothing to say.
String officeStatus(
  BuildContext context,
  LibredeskController controller,
  String uuid,
  LibredeskStrings strings, {
  DateTime? now,
}) {
  final assignee = controller.conversation(uuid)?.assignee;
  if (assignee != null && assignee.expectation.isNotEmpty) {
    return assignee.expectation;
  }
  final office = controller.officeHours(uuid, now: now);
  if (office == null) return '';
  final (_, status) = office;
  final expectation = controller.settings?.replyExpectation ?? '';
  if (status.isOpen) return assignee?.isAvailable ?? false ? '' : expectation;
  final next = status.nextOpening?.toLocal();
  if (next == null) return strings.offline;
  final time = MaterialLocalizations.of(context).formatTimeOfDay(
    TimeOfDay.fromDateTime(next),
    alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
  );
  final today = DateTime.now();
  final days = DateTime.utc(
    next.year,
    next.month,
    next.day,
  ).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
  final text = switch (days) {
    <= 0 => strings.backToday,
    1 => strings.backTomorrow,
    _ => strings.backOnDay,
  };
  return text
      .replaceAll('{time}', time)
      .replaceAll('{day}', strings.weekdays[next.weekday - 1]);
}
