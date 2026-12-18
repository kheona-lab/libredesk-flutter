import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'json.dart';

/// What a home screen card is.
enum LibredeskHomeAppType {
  /// A card with a title, a text, maybe a picture and a link.
  announcement,

  /// A link to a web page.
  externalLink,

  /// The help center: a search and featured articles.
  help,
}

/// A card of the messenger's home screen, set in Libredesk's admin
/// (Live chat → Home screen apps).
@immutable
class LibredeskHomeApp {
  /// Creates a card.
  const LibredeskHomeApp({
    required this.type,
    this.title = '',
    this.description = '',
    this.imageUrl = '',
    this.url = '',
    this.text = '',
  });

  /// Reads one entry of `home_apps`; null for a kind this SDK does not know.
  static LibredeskHomeApp? fromJson(Map<String, Object?> json) {
    final type = switch (json.string('type')) {
      'announcement' => LibredeskHomeAppType.announcement,
      'external_link' => LibredeskHomeAppType.externalLink,
      'help' => LibredeskHomeAppType.help,
      _ => null,
    };
    if (type == null) return null;
    return LibredeskHomeApp(
      type: type,
      title: json.string('title').trim(),
      description: json.string('description').trim(),
      imageUrl: json.string('image_url').trim(),
      url: json.string('url').trim(),
      text: json.string('text').trim(),
    );
  }

  /// Its kind.
  final LibredeskHomeAppType type;

  /// An announcement's title.
  final String title;

  /// An announcement's text.
  final String description;

  /// An announcement's picture, empty when none.
  final String imageUrl;

  /// Where it leads, empty when nowhere.
  final String url;

  /// An external link's text.
  final String text;
}

/// The help center attached to the inbox.
@immutable
class LibredeskHelpSettings {
  /// Creates the setting.
  const LibredeskHelpSettings({
    this.helpCenterId = 0,
    this.usersTab = false,
    this.visitorsTab = false,
    this.featuredIds = const [],
  });

  /// Reads `help`.
  factory LibredeskHelpSettings.fromJson(Map<String, Object?> json) =>
      LibredeskHelpSettings(
        helpCenterId: json.integer('help_center_id'),
        usersTab: json.object('users').boolean('tab'),
        visitorsTab: json.object('visitors').boolean('tab'),
        featuredIds: [
          if (json['featured_ids'] case final List<Object?> ids)
            for (final id in ids.whereType<num>()) id.toInt(),
        ],
      );

  /// The help center's id, 0 when there is none.
  final int helpCenterId;

  /// Whether identified customers get a help section.
  final bool usersTab;

  /// Whether visitors get a help section.
  final bool visitorsTab;

  /// The articles to show first.
  final List<int> featuredIds;
}

/// An article of the help center.
@immutable
class LibredeskArticle {
  /// Creates an article.
  const LibredeskArticle({
    required this.id,
    required this.slug,
    required this.title,
    this.locale = '',
    this.excerpt = '',
    this.content = '',
    this.collectionName = '',
    this.updatedAt,
  });

  /// Reads an article.
  factory LibredeskArticle.fromJson(Map<String, Object?> json) =>
      LibredeskArticle(
        id: json.integer('id'),
        slug: json.string('slug'),
        title: json.string('title'),
        locale: json.string('locale'),
        excerpt: json.string('excerpt'),
        content: json.string('content'),
        collectionName: json.string('collection_name'),
        updatedAt: json.date('updated_at'),
      );

  /// Its id.
  final int id;

  /// Its address in the help center.
  final String slug;

  /// Its title.
  final String title;

  /// Its language.
  final String locale;

  /// A short summary, empty when none.
  final String excerpt;

  /// Its text, as HTML. Empty in lists: read the article for it.
  final String content;

  /// The collection it is in.
  final String collectionName;

  /// When it last changed, in local time.
  final DateTime? updatedAt;
}

/// A collection of articles, with the collections inside it.
@immutable
class LibredeskHelpCollection {
  /// Creates a collection.
  const LibredeskHelpCollection({
    required this.id,
    required this.name,
    this.description = '',
    this.articles = const [],
    this.children = const [],
  });

  /// Reads a node of `tree`.
  factory LibredeskHelpCollection.fromJson(Map<String, Object?> json) =>
      LibredeskHelpCollection(
        id: json.integer('id'),
        name: json.string('name'),
        description: json.string('description'),
        articles: [
          for (final item in _objects(json['articles']))
            LibredeskArticle.fromJson(item),
        ],
        children: [
          for (final item in _objects(json['children']))
            LibredeskHelpCollection.fromJson(item),
        ],
      );

  /// Its id.
  final int id;

  /// Its name.
  final String name;

  /// Its description.
  final String description;

  /// Its own articles.
  final List<LibredeskArticle> articles;

  /// The collections inside it.
  final List<LibredeskHelpCollection> children;

  /// Its articles and those of every collection inside it.
  Iterable<LibredeskArticle> get allArticles sync* {
    yield* articles;
    for (final child in children) {
      yield* child.allArticles;
    }
  }
}

/// The help center as the messenger shows it.
@immutable
class LibredeskHelpCenter {
  /// Creates a help center.
  const LibredeskHelpCenter({
    this.name = '',
    this.locale = '',
    this.url = '',
    this.collections = const [],
    this.popular = const [],
    this.featuredIds = const [],
    this.tab = false,
  });

  /// Reads the `chat/help` answer.
  factory LibredeskHelpCenter.fromJson(Map<String, Object?> json) =>
      LibredeskHelpCenter(
        name: json.string('name'),
        locale: json.string('locale'),
        url: json.string('url'),
        collections: [
          for (final item in _objects(json['tree']))
            LibredeskHelpCollection.fromJson(item),
        ],
        popular: [
          for (final item in _objects(json['popular']))
            LibredeskArticle.fromJson(item),
        ],
        featuredIds: [
          if (json['featured_ids'] case final List<Object?> ids)
            for (final id in ids.whereType<num>()) id.toInt(),
        ],
        tab: json.object('audience').boolean('tab'),
      );

  /// Its name.
  final String name;

  /// The language it answered in.
  final String locale;

  /// Its public address.
  final String url;

  /// Its collections.
  final List<LibredeskHelpCollection> collections;

  /// The most read articles.
  final List<LibredeskArticle> popular;

  /// The articles support put first.
  final List<int> featuredIds;

  /// Whether this customer gets a help section of its own.
  final bool tab;

  /// Every article.
  List<LibredeskArticle> get articles => [
    for (final collection in collections) ...collection.allArticles,
  ];

  /// Whether there is anything to read.
  bool get hasArticles => articles.isNotEmpty;

  /// The featured articles found in this language, else the most read.
  List<LibredeskArticle> get featured {
    final all = articles;
    final picked = [
      for (final id in featuredIds)
        ?all.where((article) => article.id == id).firstOrNull,
    ];
    return picked.isNotEmpty ? picked : popular;
  }
}

/// A conversation's transcript, as plain text.
@immutable
class LibredeskTranscript {
  /// Creates a transcript.
  const LibredeskTranscript({
    required this.conversationUuid,
    required this.fileName,
    required this.bytes,
  });

  /// The conversation.
  final String conversationUuid;

  /// The name the server gives the file.
  final String fileName;

  /// UTF-8 text.
  final Uint8List bytes;

  /// The text.
  String get text => utf8.decode(bytes, allowMalformed: true);
}

List<Json> _objects(Object? value) => switch (value) {
  final List<Object?> list => list.whereType<Json>().toList(),
  _ => const [],
};
