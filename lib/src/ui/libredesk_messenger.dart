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

  /// Whether the last move went deeper (a push) or back (a pop): which way
  /// the pages slide.
  bool _forward = true;

  void _follow() => _go(widget.destination!.value);

  void _go(LibredeskDestination destination) {
    // A push about the conversation on screen must not restart the page, nor
    // lose what is being typed.
    if ((_destination, destination) case (
      LibredeskOpenConversation(uuid: final current),
      LibredeskOpenConversation(uuid: final next),
    ) when current == next) {
      return;
    }
    setState(() {
      _visit++;
      _direct = false;
      _help = null;
      _forward = destination is! LibredeskHome;
      _destination = destination;
    });
  }

  void _openHelp({String? article}) => setState(() {
    _direct = false;
    _forward = true;
    _help = (article: article);
  });

  bool _takeDirect() {
    final direct = _direct;
    _direct = false;
    return direct;
  }

  void _back() {
    _forward = false;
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
                    LibredeskComposer() => _title(null, strings),
                    LibredeskOpenConversation(:final uuid) => _title(
                      uuid,
                      strings,
                    ),
                  },
            subtitle: switch (destination) {
              LibredeskOpenConversation(:final uuid) when help == null =>
                officeStatus(context, controller, uuid, strings),
              LibredeskComposer() when help == null => officeStatus(
                context,
                controller,
                null,
                strings,
              ),
              _ => '',
            },
            avatar: help != null
                ? null
                : switch (destination) {
                    LibredeskHome() => null,
                    LibredeskComposer() => _avatar(null, strings),
                    LibredeskOpenConversation(:final uuid) => _avatar(
                      uuid,
                      strings,
                    ),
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
          return PageSlide(
            forward: _forward,
            child: KeyedSubtree(
              key: ValueKey((_visit, help)),
              child: scaffold != null
                  ? scaffold(context, page)
                  : _DefaultScaffold(scope: scope, page: page, home: atHome),
            ),
          );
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

  /// Who answers a conversation, as the inbox's web widget names them: its
  /// assignee, else the inbox's brand.
  String _title(String? uuid, LibredeskStrings strings) {
    final controller = widget.controller;
    final assignee = uuid == null
        ? ''
        : controller.conversation(uuid)?.assignee?.name ?? '';
    if (assignee.isNotEmpty) return assignee;
    final brand = controller.settings?.brandName.trim() ?? '';
    return brand.isNotEmpty ? brand : strings.title;
  }

  /// The assignee's picture, else the inbox's logo.
  LibredeskPageAvatar _avatar(String? uuid, LibredeskStrings strings) {
    final controller = widget.controller;
    final assignee = uuid == null
        ? null
        : controller.conversation(uuid)?.assignee;
    final client = controller.client;
    if (assignee != null && assignee.name.isNotEmpty) {
      return LibredeskPageAvatar(
        name: assignee.name,
        url: client.resolve(assignee.avatarUrl),
      );
    }
    final logo = controller.settings?.branding
        .of(Theme.of(context).brightness)
        .logoUrl;
    return LibredeskPageAvatar(
      name: _title(null, strings),
      url: logo == null ? null : client.resolve(logo),
    );
  }
}

class _DefaultScaffold extends StatelessWidget {
  const _DefaultScaffold({
    required this.scope,
    required this.page,
    required this.home,
  });

  final MessengerScope scope;
  final LibredeskPageSpec page;

  /// The home screen: the only page whose bar takes the inbox's colours.
  final bool home;

  /// With the inbox's look, the top bar takes the home screen's background
  /// (a gradient's first colour), so it runs to the top edge as the inbox's
  /// widget does, and its text the header colour set for it. Null: the page
  /// background.
  (Color, Color)? _barColors(BuildContext context) {
    // Every other page's bar is the page's, as on the web widget.
    if (!home) return null;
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
    final avatar = page.avatar;
    if (avatar != null) return _withAvatar(context, avatar);
    return Scaffold(
      backgroundColor: scope.theme.background,
      appBar: AppBar(
        backgroundColor: bar?.$1 ?? scope.theme.background,
        foregroundColor: bar?.$2,
        surfaceTintColor: home ? null : Colors.transparent,
        // Off the home screen, a hairline under the bar, as on the web widget.
        shape: bar != null
            ? const Border()
            : home
            ? null
            : Border(bottom: BorderSide(color: scope.theme.border)),
        titleTextStyle: bar == null
            ? null
            : Theme.of(
                context,
              ).appBarTheme.titleTextStyle?.copyWith(color: bar.$2),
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

extension on _DefaultScaffold {
  /// A conversation's bar, as the inbox's web widget draws it: who answers,
  /// their name and the line under it, against the start edge, over a
  /// hairline.
  Widget _withAvatar(BuildContext context, LibredeskPageAvatar avatar) {
    final theme = scope.theme;
    final icons = theme.theme.icons;
    final url = avatar.url;
    return Scaffold(
      backgroundColor: theme.background,
      appBar: AppBar(
        backgroundColor: theme.background,
        surfaceTintColor: Colors.transparent,
        shape: Border(bottom: BorderSide(color: theme.border)),
        automaticallyImplyLeading: false,
        toolbarHeight: page.subtitle.isEmpty ? 64 : 76,
        titleSpacing: page.onBack == null ? 16 : 0,
        centerTitle: false,
        leading: page.onBack == null
            ? null
            : IconButton(
                onPressed: page.onBack,
                tooltip: scope.strings.back,
                icon: icons.back,
              ),
        title: Row(
          children: [
            CircleAvatar(
              key: const ValueKey('libredesk-bar-avatar'),
              radius: 22,
              backgroundColor: theme.surface,
              foregroundImage: url == null
                  ? null
                  : NetworkImage(
                      url.toString(),
                      webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
                    ),
              onForegroundImageError: url == null ? null : (_, _) {},
              child: Text(
                avatar.name.characters.firstOrNull?.toUpperCase() ?? '',
                style: theme.title,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    page.title,
                    overflow: TextOverflow.ellipsis,
                    style: theme.title.copyWith(fontWeight: FontWeight.w700),
                  ),
                  if (page.subtitle.isNotEmpty)
                    Text(
                      page.subtitle,
                      key: const ValueKey('libredesk-bar-subtitle'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.body.copyWith(color: theme.secondaryText),
                    ),
                ],
              ),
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
  String? uuid,
  LibredeskStrings strings, {
  DateTime? now,
}) {
  final assignee = uuid == null
      ? null
      : controller.conversation(uuid)?.assignee;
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

/// Pages coming and going as on iOS: a page pushed slides in from the
/// trailing edge over the last one, which drifts a third of the way back and
/// dims; going back runs it in reverse. A new [child] key is a new page.
/// Nothing moves with reduced motion.
class PageSlide extends StatelessWidget {
  /// Creates the transition.
  const PageSlide({super.key, required this.forward, required this.child});

  /// Whether [child] is pushed (true) or uncovered by a pop (false).
  final bool forward;

  /// The page, keyed.
  final Widget child;

  /// How long a slide takes.
  static const duration = Duration(milliseconds: 350);

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final side = rtl ? -1.0 : 1.0;
    return ClipRect(
      child: AnimatedSwitcher(
        duration: duration,
        switchInCurve: Curves.linear,
        switchOutCurve: Curves.linear,
        layoutBuilder: (current, previous) => Stack(
          fit: StackFit.expand,
          children: forward ? [...previous, ?current] : [?current, ...previous],
        ),
        transitionBuilder: (page, animation) {
          final incoming = page.key == child.key;
          // The page on top travels the whole width; the one beneath a third.
          final top = incoming == forward;
          final from = Offset(side * (top ? 1 : -1 / 3), 0);
          final position = CurvedAnimation(
            parent: animation,
            curve: Curves.fastEaseInToSlowEaseOut,
            reverseCurve: Curves.fastEaseInToSlowEaseOut.flipped,
          );
          final slide = SlideTransition(
            position: Tween(begin: from, end: Offset.zero).animate(position),
            child: top
                // Its leading edge casts a shadow on the page beneath.
                ? DecoratedBox(
                    decoration: const BoxDecoration(
                      boxShadow: [
                        BoxShadow(color: Color(0x33000000), blurRadius: 16),
                      ],
                    ),
                    child: page,
                  )
                : page,
          );
          if (top) return slide;
          // Beneath: dims as it is covered.
          return Stack(
            fit: StackFit.expand,
            children: [
              slide,
              IgnorePointer(
                child: FadeTransition(
                  opacity: Tween(begin: 0.2, end: 0.0).animate(animation),
                  child: const ColoredBox(color: Color(0xFF000000)),
                ),
              ),
            ],
          );
        },
        child: child,
      ),
    );
  }
}
