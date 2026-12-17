import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../libredesk.dart';
import 'libredesk_theme.dart';

/// A round button that opens the messenger, with the number of unread
/// conversations. Put it where you want it, typically as a
/// `Scaffold.floatingActionButton`.
class LibredeskLauncher extends StatelessWidget {
  /// Creates the launcher.
  const LibredeskLauncher({super.key});

  @override
  Widget build(BuildContext context) {
    final libredesk = Libredesk.instance;
    final theme = ResolvedLibredeskTheme(context, libredesk.options.theme);
    final locale = Localizations.maybeLocaleOf(context) ?? const Locale('en');
    final strings = libredesk.stringsFor(locale);
    return ListenableBuilder(
      listenable: libredesk.controller,
      builder: (context, _) {
        final count = libredesk.unreadConversationCount();
        return Badge.count(
          count: count,
          isLabelVisible: count > 0,
          child: FloatingActionButton(
            backgroundColor: theme.accent,
            foregroundColor: theme.onAccent,
            tooltip: strings.title,
            onPressed: () =>
                unawaited(libredesk.displayMessenger(context: context)),
            child: theme.theme.icons.launcher,
          ),
        );
      },
    );
  }
}
