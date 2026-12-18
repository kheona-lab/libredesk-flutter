import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api/help_models.dart';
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
    final scope = widget.scope;
    final controller = scope.controller;
    LibredeskException? error;
    try {
      await controller.refresh();
    } on LibredeskException catch (failure) {
      error = failure;
    }
    if (!mounted) return;
    setState(() {
      _loading = false;
      _error = error;
    });
    final settings = controller.settings;
    if (error != null || settings == null) return;
    if (settings.hasHelp && controller.helpCenter == null) {
      unawaited(_loadHelp());
    }
    // The inbox may want the conversation rather than the home screen.
    if (scope.takeDirect() &&
        settings.opensOnConversation(visitor: controller.isVisitor)) {
      final latest = controller.conversations.firstOrNull;
      if (latest != null) {
        scope.go(LibredeskOpenConversation(latest.uuid));
      } else if (controller.canStartConversation) {
        scope.go(const LibredeskComposer());
      }
    }
  }

  Future<void> _loadHelp() async {
    final scope = widget.scope;
    try {
      await scope.controller.loadHelp(
        locale: scope.helpLocale,
        fallbackLocale: scope.controller.settings?.fallbackLanguage,
      );
    } on LibredeskException {
      // No help card this time; the next opening tries again.
    }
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
    final apps = _HomeApps(scope: scope, settings: settings);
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
                  SliverToBoxAdapter(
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
                              scope: scope,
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
                SliverToBoxAdapter(child: apps),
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
    final greeting = scope.personal(settings.greeting).trim();
    final introduction = scope.personal(settings.introduction).trim();
    final lines = [
      if (greeting.isNotEmpty) Text(greeting, style: theme.title),
      if (introduction.isNotEmpty) Text(introduction, style: theme.body),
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
    final greeting = scope.personal(settings.greeting).trim();
    final introduction = scope.personal(settings.introduction).trim();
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
      if (greeting.isNotEmpty) Text(greeting, style: large),
      if (introduction.isNotEmpty)
        Text(
          introduction,
          style: large.copyWith(color: headline.withValues(alpha: 0.7)),
        ),
    ];
    final image = scope.controller.client.resolve(look.homeImageUrl);
    final painted = gradient != null || background != null || image != null;
    final page = scope.theme.background;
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
        image: image == null
            ? null
            : DecorationImage(
                image: NetworkImage(
                  image.toString(),
                  webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
                ),
                fit: BoxFit.cover,
                onError: (_, _) {},
              ),
      ),
      // The background melts into the page, as set on the inbox.
      position: DecorationPosition.background,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: painted && look.fadeBackground
              ? LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0.55, 0.7, 0.85, 1],
                  colors: [
                    page.withValues(alpha: 0),
                    page.withValues(alpha: 0.3),
                    page.withValues(alpha: 0.72),
                    page,
                  ],
                )
              : null,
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
                    scope: scope,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(settings.notice, style: scope.theme.body),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A rounded, outlined card, as in Libredesk's web widget.
class _Card extends StatelessWidget {
  const _Card({required this.scope, required this.child});

  final MessengerScope scope;
  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
    color: scope.theme.background,
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: BorderSide(color: scope.theme.border),
    ),
    child: child,
  );
}

/// The home screen's cards set on the inbox: announcements, links and the
/// help center, in their order.
class _HomeApps extends StatelessWidget {
  const _HomeApps({required this.scope, required this.settings});

  final MessengerScope scope;
  final LibredeskSettings? settings;

  @override
  Widget build(BuildContext context) {
    final help = scope.controller.helpCenter;
    final cards = [
      for (final app in settings?.homeApps ?? const <LibredeskHomeApp>[])
        switch (app.type) {
          LibredeskHomeAppType.announcement => _Announcement(scope, app),
          LibredeskHomeAppType.externalLink when app.text.isNotEmpty =>
            _ExternalLink(scope, app),
          LibredeskHomeAppType.help when help?.hasArticles ?? false =>
            _HelpCard(scope, help!),
          _ => null,
        },
    ].nonNulls.toList();
    if (cards.isEmpty) return const SizedBox(height: 8);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: cards,
      ),
    );
  }
}

/// Opens [url] when it is a web address.
VoidCallback? _opener(MessengerScope scope, String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || !{'https', 'http'}.contains(uri.scheme)) return null;
  return () => scope.openUrl(uri);
}

class _Announcement extends StatelessWidget {
  const _Announcement(this.scope, this.app);

  final MessengerScope scope;
  final LibredeskHomeApp app;

  @override
  Widget build(BuildContext context) {
    final theme = scope.theme;
    final image = scope.controller.client.resolve(app.imageUrl);
    final open = _opener(scope, app.url);
    return Semantics(
      link: open != null,
      child: _Card(
        scope: scope,
        child: InkWell(
          onTap: open,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (image != null)
                Image.network(
                  image.toString(),
                  fit: BoxFit.fitWidth,
                  semanticLabel: app.title,
                  webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              if (app.title.isNotEmpty || app.description.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 4,
                    children: [
                      if (app.title.isNotEmpty)
                        Text(
                          app.title,
                          style: theme.body.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      if (app.description.isNotEmpty)
                        Text(app.description, style: theme.caption),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ExternalLink extends StatelessWidget {
  const _ExternalLink(this.scope, this.app);

  final MessengerScope scope;
  final LibredeskHomeApp app;

  @override
  Widget build(BuildContext context) {
    final theme = scope.theme;
    final open = _opener(scope, app.url);
    return Semantics(
      link: open != null,
      child: _Card(
        scope: scope,
        child: InkWell(
          onTap: open,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              spacing: 12,
              children: [
                Expanded(
                  child: Text(
                    app.text,
                    style: theme.body.copyWith(fontWeight: FontWeight.w500),
                  ),
                ),
                IconTheme.merge(
                  data: IconThemeData(color: theme.secondaryText, size: 18),
                  child: theme.theme.icons.externalLink,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HelpCard extends StatelessWidget {
  const _HelpCard(this.scope, this.help);

  final MessengerScope scope;
  final LibredeskHelpCenter help;

  @override
  Widget build(BuildContext context) {
    final theme = scope.theme;
    return _Card(
      scope: scope,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Material(
              color: theme.surface,
              borderRadius: BorderRadius.circular(8),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: scope.openHelp,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          scope.strings.searchHelp,
                          style: theme.body.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      IconTheme.merge(
                        data: IconThemeData(color: theme.accent, size: 20),
                        child: theme.theme.icons.search,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            for (final article in help.featured)
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => scope.openHelp(article: article.slug),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  child: Text(article.title, style: theme.body),
                ),
              ),
          ],
        ),
      ),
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
