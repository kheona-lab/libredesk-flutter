import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api/libredesk_exception.dart';
import '../api/models.dart';
import '../core/libredesk_controller.dart';
import 'libredesk_messenger.dart';

/// The list of conversations.
class HomePage extends StatefulWidget {
  /// Creates the page.
  const HomePage({super.key, required this.scope});

  /// The messenger around it.
  final MessengerScope scope;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  bool _loading = true;
  LibredeskException? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    LibredeskException? error;
    try {
      await widget.scope.controller.refresh();
    } on LibredeskException catch (failure) {
      error = failure;
    }
    if (!mounted) return;
    setState(() {
      _loading = false;
      _error = error;
    });
  }

  void _retry() {
    setState(() {
      _loading = true;
      _error = null;
    });
    unawaited(_load());
  }

  @override
  Widget build(BuildContext context) {
    final scope = widget.scope;
    final LibredeskController(:conversations, :settings, :identity) =
        scope.controller;
    final strings = scope.strings;
    final theme = scope.theme;
    if (identity == LibredeskIdentity.none) {
      return _Message(scope: scope, title: strings.unavailable);
    }
    // What is known already stays on screen while it is read again.
    if (conversations.isEmpty && _error != null) {
      return LoadFailure(scope: scope, error: _error!, onRetry: _retry);
    }
    if (conversations.isEmpty && _loading) {
      return Center(child: CircularProgressIndicator(color: theme.accent));
    }
    final canStart = scope.controller.canStartConversation;
    final inbox = theme.theme.followsInbox;
    final audience = identity == LibredeskIdentity.visitor
        ? settings?.visitors
        : settings?.users;
    final startLabel = inbox && (audience?.startLabel.isNotEmpty ?? false)
        ? audience!.startLabel
        : strings.newMessage;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: RefreshIndicator(
            color: theme.accent,
            onRefresh: _load,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(
                  child: inbox
                      ? _InboxWelcome(scope: scope, settings: settings)
                      : _Welcome(scope: scope, settings: settings),
                ),
                if (conversations.isEmpty)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: _Message(
                      scope: scope,
                      title: canStart
                          ? strings.noConversations
                          : strings.unavailable,
                      hint: canStart ? strings.noConversationsHint : null,
                    ),
                  )
                else
                  SliverList.builder(
                    itemCount: conversations.length,
                    itemBuilder: (context, index) => inbox
                        ? Padding(
                            key: ValueKey(conversations[index].uuid),
                            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                            child: _Card(
                              child: ConversationTile(
                                scope: scope,
                                conversation: conversations[index],
                              ),
                            ),
                          )
                        : ConversationTile(
                            key: ValueKey(conversations[index].uuid),
                            scope: scope,
                            conversation: conversations[index],
                          ),
                  ),
              ],
            ),
          ),
        ),
        if (canStart)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: PrimaryButton(
              scope: scope,
              label: startLabel,
              onPressed: () => scope.go(const LibredeskComposer()),
            ),
          ),
      ],
    );
  }
}

class _Welcome extends StatelessWidget {
  const _Welcome({required this.scope, required this.settings});

  final MessengerScope scope;
  final LibredeskSettings? settings;

  @override
  Widget build(BuildContext context) {
    final settings = this.settings ?? const LibredeskSettings();
    final theme = scope.theme;
    final lines = [
      if (settings.greeting.isNotEmpty)
        Text(settings.greeting, style: theme.title),
      if (settings.introduction.isNotEmpty)
        Text(settings.introduction, style: theme.body),
      if (settings.notice.isNotEmpty)
        DecoratedBox(
          decoration: BoxDecoration(
            color: theme.surface,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Text(settings.notice, style: theme.body),
          ),
        ),
    ];
    if (lines.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: lines,
      ),
    );
  }
}

/// The home screen's header as Libredesk's web widget draws it: the logo,
/// the greeting and the introduction in large type, on the background set
/// for the inbox.
class _InboxWelcome extends StatelessWidget {
  const _InboxWelcome({required this.scope, required this.settings});

  final MessengerScope scope;
  final LibredeskSettings? settings;

  @override
  Widget build(BuildContext context) {
    final settings = this.settings ?? const LibredeskSettings();
    final ambient = Theme.of(context);
    final look = settings.branding.of(ambient.brightness);
    final background = look.homeBackground;
    final gradient = look.homeGradient;
    final light = look.homeHeaderLight;
    final headline = light == null
        ? ambient.colorScheme.onSurface
        : light
        ? const Color(0xFFFFFFFF)
        : const Color(0xFF09090B);
    final large = TextStyle(
      fontSize: 28,
      height: 1.15,
      fontWeight: FontWeight.w600,
      letterSpacing: -0.4,
      color: headline,
    );
    final header = [
      if (look.logoUrl.isNotEmpty)
        Align(
          alignment: Alignment.centerLeft,
          child: SizedBox(
            height: 28,
            child: Image.network(
              look.logoUrl,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
        ),
      if (settings.greeting.isNotEmpty) Text(settings.greeting, style: large),
      if (settings.introduction.isNotEmpty)
        Text(
          settings.introduction,
          style: large.copyWith(color: headline.withValues(alpha: 0.7)),
        ),
    ];
    return DecoratedBox(
      decoration: BoxDecoration(
        color: gradient == null ? background : null,
        gradient: gradient == null
            ? null
            : LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [gradient.$1, gradient.$2],
              ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            ...header,
            if (settings.notice.isNotEmpty)
              Padding(
                padding: EdgeInsets.only(top: header.isEmpty ? 0 : 12),
                child: _Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(settings.notice, style: scope.theme.body),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// A rounded, outlined card, as in Libredesk's web widget.
class _Card extends StatelessWidget {
  const _Card({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.outline),
      ),
      child: child,
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.scope, required this.title, this.hint});

  final MessengerScope scope;
  final String title;
  final String? hint;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          Text(title, style: scope.theme.title, textAlign: TextAlign.center),
          if (hint != null)
            Text(
              hint!,
              style: scope.theme.caption,
              textAlign: TextAlign.center,
            ),
        ],
      ),
    ),
  );
}

/// One line of the list.
class ConversationTile extends StatelessWidget {
  /// Creates the widget.
  const ConversationTile({
    super.key,
    required this.scope,
    required this.conversation,
  });

  /// The messenger around it.
  final MessengerScope scope;

  /// The conversation.
  final LibredeskConversation conversation;

  @override
  Widget build(BuildContext context) {
    final theme = scope.theme;
    final strings = scope.strings;
    final unread = conversation.unreadCount > 0;
    final weight = unread ? FontWeight.w700 : null;
    final author = conversation.lastAuthor.isCustomer
        ? strings.you
        : conversation.lastAuthor.firstName;
    final last = conversation.lastMessage.trim().isEmpty
        ? strings.attachment
        : conversation.lastMessage.trim().replaceAll(RegExp(r'\s+'), ' ');
    final assignee = conversation.assignee?.name ?? '';
    final title = conversation.subject.isNotEmpty
        ? conversation.subject
        : assignee.isNotEmpty
        ? assignee
        : strings.title;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: () => scope.go(LibredeskOpenConversation(conversation.uuid)),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.title.copyWith(fontWeight: weight),
                    ),
                    Text(
                      scope.controller.isAgentTyping(conversation.uuid)
                          ? strings.typing
                          : author.isEmpty
                          ? last
                          : '$author: $last',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.caption.copyWith(fontWeight: weight),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                spacing: 6,
                children: [
                  Text(
                    shortDate(
                      context,
                      conversation.activityAt,
                      strings.yesterday,
                    ),
                    style: theme.caption,
                  ),
                  if (unread)
                    UnreadBadge(scope: scope, count: conversation.unreadCount),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// How many unread messages.
class UnreadBadge extends StatelessWidget {
  /// Creates the widget.
  const UnreadBadge({super.key, required this.scope, required this.count});

  /// The messenger around it.
  final MessengerScope scope;

  /// How many. The server stops counting at 10.
  final int count;

  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minWidth: 20),
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: ShapeDecoration(
      color: scope.theme.accent,
      shape: const StadiumBorder(),
    ),
    child: Text(
      count > 9 ? '9+' : '$count',
      textAlign: TextAlign.center,
      style: scope.theme.caption.copyWith(
        color: scope.theme.onAccent,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}

/// The time today, [yesterday], or the date.
String shortDate(BuildContext context, DateTime date, String yesterday) {
  final localizations = MaterialLocalizations.of(context);
  return switch (daysAgo(date)) {
    <= 0 => localizations.formatTimeOfDay(
      TimeOfDay.fromDateTime(date),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    ),
    1 => yesterday,
    _ => localizations.formatCompactDate(date),
  };
}

/// Calendar days between [date] and now.
int daysAgo(DateTime date) {
  final now = DateTime.now();
  return DateTime.utc(
    now.year,
    now.month,
    now.day,
  ).difference(DateTime.utc(date.year, date.month, date.day)).inDays;
}
