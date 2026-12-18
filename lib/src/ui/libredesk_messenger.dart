import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../api/libredesk_exception.dart';
import '../api/models.dart';
import '../core/libredesk_controller.dart';
import 'conversation_page.dart';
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
  });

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
    widget.destination?.removeListener(_follow);
    widget.controller.setMessengerOpen(false);
    super.dispose();
  }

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
      _destination = destination;
    });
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
    final strings = (widget.options.strings ?? LibredeskStrings.forLocale)(
      locale,
    );
    final theme = ResolvedLibredeskTheme(context, widget.options.theme);
    final scope = MessengerScope(
      controller: widget.controller,
      options: widget.options,
      theme: theme,
      strings: strings,
      go: _go,
      openUrl: _openUrl,
    );
    final destination = _destination;
    final atHome = destination is LibredeskHome;
    return PopScope(
      canPop: atHome,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _go(const LibredeskHome());
      },
      child: ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) {
          final page = LibredeskPageSpec(
            title: switch (destination) {
              LibredeskHome() => strings.title,
              LibredeskComposer() => strings.newMessage,
              LibredeskOpenConversation(:final uuid) => _title(uuid, strings),
            },
            onBack: atHome ? null : () => _go(const LibredeskHome()),
            onClose: widget.onClose,
            child: KeyedSubtree(
              key: ValueKey(_visit),
              child: switch (destination) {
                LibredeskHome() => HomePage(scope: scope),
                LibredeskComposer(:final message) => ConversationPage(
                  scope: scope,
                  uuid: null,
                  draft: message,
                ),
                LibredeskOpenConversation(:final uuid) => ConversationPage(
                  scope: scope,
                  uuid: uuid,
                ),
              },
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

  @override
  Widget build(BuildContext context) {
    final icons = scope.theme.theme.icons;
    return Scaffold(
      backgroundColor: scope.theme.background,
      appBar: AppBar(
        backgroundColor: scope.theme.background,
        automaticallyImplyLeading: false,
        leading: page.onBack == null
            ? null
            : IconButton(
                onPressed: page.onBack,
                tooltip: scope.strings.back,
                icon: icons.back,
              ),
        title: Text(page.title, overflow: TextOverflow.ellipsis),
        actions: [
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

  /// What it does.
  final VoidCallback onPressed;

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
