import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api/help_models.dart';
import '../api/libredesk_exception.dart';
import 'libredesk_messenger.dart';
import 'message_html.dart';

/// The help center: a search, the featured articles and the collections; or
/// one [article] (its slug).
class HelpPage extends StatefulWidget {
  /// Creates the page.
  const HelpPage({super.key, required this.scope, this.article});

  /// The messenger around it.
  final MessengerScope scope;

  /// The slug of the article to read; null for the list.
  final String? article;

  @override
  State<HelpPage> createState() => _HelpPageState();
}

class _HelpPageState extends State<HelpPage> {
  static const _searchPause = Duration(milliseconds: 300);

  final _query = TextEditingController();
  Timer? _searchTimer;
  List<LibredeskArticle>? _results;
  LibredeskArticle? _article;
  LibredeskException? _error;
  bool _loading = true;
  final _open = <int>{};
  int _search = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _searchTimer?.cancel();
    _query.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final controller = widget.scope.controller;
    final slug = widget.article;
    LibredeskException? error;
    LibredeskArticle? article;
    try {
      if (slug != null) {
        article = await controller.article(
          slug,
          locale: controller.helpCenter?.locale ?? widget.scope.helpLocale,
        );
      } else {
        await controller.loadHelp(
          locale: widget.scope.helpLocale,
          fallbackLocale: controller.settings?.fallbackLanguage,
        );
      }
    } on LibredeskException catch (failure) {
      error = failure;
    }
    if (!mounted) return;
    setState(() {
      _loading = false;
      _error = error;
      _article = article;
    });
  }

  void _retry() {
    setState(() {
      _loading = true;
      _error = null;
    });
    unawaited(_load());
  }

  void _onQuery(String text) {
    _searchTimer?.cancel();
    if (text.trim().isEmpty) {
      setState(() => _results = null);
      return;
    }
    _searchTimer = Timer(_searchPause, () => unawaited(_find(text.trim())));
  }

  Future<void> _find(String query) async {
    final search = ++_search;
    List<LibredeskArticle> found;
    try {
      found = await widget.scope.controller.searchHelp(query);
    } on LibredeskException {
      found = const [];
    }
    if (mounted && search == _search) setState(() => _results = found);
  }

  @override
  Widget build(BuildContext context) {
    final scope = widget.scope;
    final theme = scope.theme;
    if (_loading) {
      return Center(child: CircularProgressIndicator(color: theme.accent));
    }
    final error = _error;
    if (error != null) {
      return LoadFailure(scope: scope, error: error, onRetry: _retry);
    }
    final article = _article;
    if (article != null) return _reader(article);
    final help = scope.controller.helpCenter;
    final results = _results;
    final canStart = scope.controller.canStartConversation;
    final startLabel = scope.controller.audience.startLabel;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: TextField(
            controller: _query,
            autofocus: true,
            style: theme.body,
            cursorColor: theme.accent,
            textInputAction: TextInputAction.search,
            onChanged: _onQuery,
            onSubmitted: (text) {
              _searchTimer?.cancel();
              if (text.trim().isNotEmpty) unawaited(_find(text.trim()));
            },
            decoration: InputDecoration(
              isDense: true,
              hintText: scope.strings.searchHelp,
              hintStyle: theme.body.copyWith(color: theme.secondaryText),
              prefixIcon: IconTheme.merge(
                data: IconThemeData(color: theme.secondaryText, size: 20),
                child: theme.theme.icons.search,
              ),
              filled: true,
              fillColor: theme.surface,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(theme.theme.fieldRadius),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            children: [
              if (results != null) ...[
                if (results.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      scope.strings.noArticles,
                      textAlign: TextAlign.center,
                      style: theme.caption,
                    ),
                  ),
                for (final item in results) _ArticleRow(scope, item),
              ] else if (help != null) ...[
                for (final item in help.featured) _ArticleRow(scope, item),
                if (help.featured.isNotEmpty) Divider(color: theme.border),
                for (final collection in help.collections)
                  ..._collection(collection, 0),
              ],
            ],
          ),
        ),
        if (canStart)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: PrimaryButton(
              scope: scope,
              label: startLabel.isNotEmpty
                  ? startLabel
                  : scope.strings.newMessage,
              onPressed: () => scope.go(const LibredeskComposer()),
            ),
          ),
      ],
    );
  }

  Iterable<Widget> _collection(LibredeskHelpCollection collection, int depth) {
    final theme = widget.scope.theme;
    final open = _open.contains(collection.id);
    return [
      Semantics(
        button: true,
        expanded: open,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => setState(
            () => open ? _open.remove(collection.id) : _open.add(collection.id),
          ),
          child: Padding(
            padding: EdgeInsets.fromLTRB(8.0 + 16 * depth, 12, 8, 12),
            child: Row(
              spacing: 8,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Text(collection.name, style: theme.title),
                      if (collection.description.isNotEmpty)
                        Text(collection.description, style: theme.caption),
                    ],
                  ),
                ),
                AnimatedRotation(
                  turns: open ? 0.25 : 0,
                  duration: const Duration(milliseconds: 150),
                  child: IconTheme.merge(
                    data: IconThemeData(color: theme.secondaryText),
                    child: theme.theme.icons.forward,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      if (open) ...[
        for (final item in collection.articles)
          Padding(
            padding: EdgeInsets.only(left: 16.0 * (depth + 1)),
            child: _ArticleRow(widget.scope, item),
          ),
        for (final child in collection.children)
          ..._collection(child, depth + 1),
      ],
    ];
  }

  Widget _reader(LibredeskArticle article) {
    final scope = widget.scope;
    final theme = scope.theme;
    return SelectionArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        children: [
          Text(
            article.title,
            style: theme.title.copyWith(
              fontSize: (theme.title.fontSize ?? 16) * 1.4,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (article.collectionName.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(article.collectionName, style: theme.caption),
            ),
          const SizedBox(height: 16),
          MessageHtml(
            article.content,
            style: theme.body,
            linkColor: theme.accent,
            resolve: scope.controller.client.resolve,
            onOpenUrl: scope.openUrl,
          ),
        ],
      ),
    );
  }
}

class _ArticleRow extends StatelessWidget {
  const _ArticleRow(this.scope, this.article);

  final MessengerScope scope;
  final LibredeskArticle article;

  @override
  Widget build(BuildContext context) {
    final theme = scope.theme;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => scope.openHelp(article: article.slug),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          child: Row(
            spacing: 8,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    Text(article.title, style: theme.body),
                    if (article.excerpt.isNotEmpty)
                      Text(
                        article.excerpt,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.caption,
                      ),
                  ],
                ),
              ),
              IconTheme.merge(
                data: IconThemeData(color: theme.secondaryText, size: 20),
                child: theme.theme.icons.forward,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
