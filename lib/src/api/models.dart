import 'dart:ui' show Brightness, Color;

import 'package:flutter/foundation.dart';

import 'json.dart';

/// The signed-in customer, as Libredesk knows them.
@immutable
class LibredeskUser {
  /// Creates a user.
  const LibredeskUser({
    required this.id,
    required this.isVisitor,
    this.firstName = '',
    this.lastName = '',
  });

  /// Reads the `user` of a session answer.
  factory LibredeskUser.fromJson(Map<String, Object?> json) => LibredeskUser(
    id: json.integer('user_id'),
    isVisitor: json.boolean('is_visitor'),
    firstName: json.string('first_name'),
    lastName: json.string('last_name'),
  );

  /// Libredesk's own id.
  final int id;

  /// True for someone who has not been identified by a user token.
  final bool isVisitor;

  /// The customer's first name.
  final String firstName;

  /// The customer's last name.
  final String lastName;
}

/// Who wrote a message, or who a conversation is assigned to.
@immutable
class LibredeskAuthor {
  /// Creates an author.
  const LibredeskAuthor({
    this.id = 0,
    this.firstName = '',
    this.lastName = '',
    this.avatarUrl = '',
    this.type = '',
  });

  /// Reads an author.
  factory LibredeskAuthor.fromJson(Map<String, Object?> json) =>
      LibredeskAuthor(
        id: json.integer('id'),
        firstName: json.string('first_name'),
        lastName: json.string('last_name'),
        avatarUrl: json.string('avatar_url'),
        type: json.string('type'),
      );

  /// Libredesk's own id, 0 when there is nobody.
  final int id;

  /// First name.
  final String firstName;

  /// Last name.
  final String lastName;

  /// Where the picture is, possibly relative to the server; empty when none.
  final String avatarUrl;

  /// `contact`, `visitor`, `agent` or `ai_assistant`.
  final String type;

  /// True for the customer's side of the conversation.
  bool get isCustomer => type == 'contact' || type == 'visitor';

  /// First and last name, as one string.
  String get name => '$firstName $lastName'.trim();
}

/// A file in a message.
@immutable
class LibredeskAttachment {
  /// Creates an attachment.
  const LibredeskAttachment({
    required this.uuid,
    required this.name,
    this.size = 0,
    this.contentType = '',
    this.url = '',
    this.thumbnailUrl = '',
  });

  /// Reads an attachment.
  factory LibredeskAttachment.fromJson(Map<String, Object?> json) =>
      LibredeskAttachment(
        uuid: json.string('uuid'),
        name: json.string('name'),
        size: json.integer('size'),
        contentType: json.string('content_type'),
        url: json.string('url'),
        thumbnailUrl: json.string('thumbnail_url'),
      );

  /// The file's id.
  final String uuid;

  /// The file's name.
  final String name;

  /// Size in bytes.
  final int size;

  /// MIME type.
  final String contentType;

  /// A signed, temporary address, possibly relative to the server.
  final String url;

  /// The small version of a picture, like [url].
  final String thumbnailUrl;

  /// True for a picture.
  bool get isImage => contentType.startsWith('image/');
}

/// Where one of the customer's own messages stands.
enum LibredeskDelivery {
  /// On its way to the server.
  sending,

  /// The server has it.
  sent,

  /// It did not reach the server; it can be sent again.
  failed,
}

/// One message of a conversation.
@immutable
class LibredeskMessage {
  /// Creates a message.
  const LibredeskMessage({
    required this.uuid,
    required this.conversationUuid,
    required this.createdAt,
    required this.content,
    required this.author,
    this.textContent = '',
    this.isHtml = false,
    this.attachments = const [],
    this.delivery = LibredeskDelivery.sent,
  });

  /// Reads a message.
  factory LibredeskMessage.fromJson(Map<String, Object?> json) =>
      LibredeskMessage(
        uuid: json.requiredString('uuid'),
        conversationUuid: json.requiredString('conversation_uuid'),
        createdAt: json.date('created_at') ?? DateTime.now(),
        content: json.string('content'),
        textContent: json.string('text_content'),
        isHtml: json.string('content_type') == 'html',
        author: LibredeskAuthor.fromJson(json.object('author')),
        attachments: [
          for (final item in asObjects(json['attachments'], 'attachments'))
            LibredeskAttachment.fromJson(item),
        ],
      );

  /// The message's id.
  final String uuid;

  /// The conversation it belongs to.
  final String conversationUuid;

  /// When it was sent, in local time.
  final DateTime createdAt;

  /// The text, as HTML when [isHtml].
  final String content;

  /// The text without markup.
  final String textContent;

  /// Whether [content] is HTML.
  final bool isHtml;

  /// Who wrote it.
  final LibredeskAuthor author;

  /// Its files.
  final List<LibredeskAttachment> attachments;

  /// Where it stands, for the customer's own messages.
  final LibredeskDelivery delivery;

  /// The same message with another [delivery].
  LibredeskMessage withDelivery(LibredeskDelivery delivery) => LibredeskMessage(
    uuid: uuid,
    conversationUuid: conversationUuid,
    createdAt: createdAt,
    content: content,
    textContent: textContent,
    isHtml: isHtml,
    author: author,
    attachments: attachments,
    delivery: delivery,
  );
}

/// A conversation, without its messages.
@immutable
class LibredeskConversation {
  /// Creates a conversation.
  const LibredeskConversation({
    required this.uuid,
    required this.createdAt,
    this.subject = '',
    this.status = '',
    this.lastMessage = '',
    this.lastMessageAt,
    this.lastAuthor = const LibredeskAuthor(),
    this.unreadCount = 0,
    this.assignee,
  });

  /// Reads a conversation.
  factory LibredeskConversation.fromJson(Map<String, Object?> json) {
    final last = json.object('last_message');
    return LibredeskConversation(
      uuid: json.requiredString('uuid'),
      createdAt: json.date('created_at') ?? DateTime.now(),
      subject: json.string('subject'),
      status: json.string('status'),
      lastMessage: last.string('content'),
      lastMessageAt: last.date('created_at'),
      lastAuthor: LibredeskAuthor.fromJson(last.object('author')),
      unreadCount: json.integer('unread_message_count'),
      assignee: _assignee(json['assignee']),
    );
  }

  static LibredeskAuthor? _assignee(Object? json) {
    if (json is! Map<String, Object?>) return null;
    final author = LibredeskAuthor.fromJson(json);
    return author.id == 0 ? null : author;
  }

  /// The conversation's id.
  final String uuid;

  /// When it started, in local time.
  final DateTime createdAt;

  /// Its subject, often empty.
  final String subject;

  /// The server's status name: `Open`, `Resolved`, `Closed`…
  final String status;

  /// The last message's text.
  final String lastMessage;

  /// When the last message was sent, in local time.
  final DateTime? lastMessageAt;

  /// Who wrote the last message.
  final LibredeskAuthor lastAuthor;

  /// Messages the customer has not seen. The server stops counting at 10.
  final int unreadCount;

  /// The agent in charge, when there is one.
  final LibredeskAuthor? assignee;

  /// Whether support has closed it.
  bool get isClosed => status == 'Closed';

  /// Sorts a list, most recent first.
  DateTime get activityAt => lastMessageAt ?? createdAt;

  /// This conversation with what a live `conversation_update` carries.
  LibredeskConversation merge(Map<String, Object?> update) => copyWith(
    status: update['status'] is String ? update.string('status') : null,
    assignee: _assignee(update['assignee']),
  );

  /// A copy with some values replaced.
  LibredeskConversation copyWith({
    String? status,
    String? lastMessage,
    DateTime? lastMessageAt,
    LibredeskAuthor? lastAuthor,
    int? unreadCount,
    LibredeskAuthor? assignee,
  }) => LibredeskConversation(
    uuid: uuid,
    createdAt: createdAt,
    subject: subject,
    status: status ?? this.status,
    lastMessage: lastMessage ?? this.lastMessage,
    lastMessageAt: lastMessageAt ?? this.lastMessageAt,
    lastAuthor: lastAuthor ?? this.lastAuthor,
    unreadCount: unreadCount ?? this.unreadCount,
    assignee: assignee ?? this.assignee,
  );
}

/// What one kind of customer may do, as set on the inbox.
@immutable
class LibredeskAudience {
  /// Creates the rules.
  const LibredeskAudience({
    this.canStartConversation = true,
    this.singleConversation = false,
    this.canReplyToClosed = true,
    this.startLabel = '',
  });

  /// Reads `users` or `visitors`.
  factory LibredeskAudience.fromJson(Map<String, Object?> json) =>
      LibredeskAudience(
        canStartConversation: json.boolean('allow_start_conversation'),
        singleConversation: json.boolean('prevent_multiple_conversations'),
        canReplyToClosed: !json.boolean('prevent_reply_to_closed_conversation'),
        startLabel: json.string('start_conversation_button_text').trim(),
      );

  /// Whether a new conversation can be started.
  final bool canStartConversation;

  /// Whether a second conversation is refused while one exists.
  final bool singleConversation;

  /// Whether a closed conversation still takes messages.
  final bool canReplyToClosed;

  /// The text of the button that starts a conversation, empty when not set.
  final String startLabel;
}

/// The inbox's look for one brightness, as set in Libredesk's admin.
@immutable
class LibredeskBrandingColors {
  /// Creates a look.
  const LibredeskBrandingColors({
    this.primary,
    this.logoUrl = '',
    this.homeBackground,
    this.homeGradient,
    this.homeHeaderLight,
  });

  /// Reads `branding.light` or `branding.dark`.
  factory LibredeskBrandingColors.fromJson(Map<String, Object?> json) {
    final home = json.object('home_screen');
    final background = home.object('background');
    final start = parseHexColor(background.string('gradient_start'));
    final end = parseHexColor(background.string('gradient_end'));
    final gradient = background.string('type') == 'gradient';
    return LibredeskBrandingColors(
      primary: parseHexColor(json.object('colors').string('primary')),
      logoUrl: json.string('logo_url').trim(),
      homeBackground: gradient
          ? null
          : parseHexColor(background.string('color')),
      homeGradient: gradient && start != null && end != null
          ? (start, end)
          : null,
      homeHeaderLight: switch (home.string('header_text_color')) {
        'white' => true,
        'black' => false,
        _ => null,
      },
    );
  }

  /// The main colour: buttons, the customer's messages, links.
  final Color? primary;

  /// The logo above the greeting, empty when there is none.
  final String logoUrl;

  /// The home screen's background, when it is one colour.
  final Color? homeBackground;

  /// The home screen's background, when it is a gradient (top, bottom).
  final (Color, Color)? homeGradient;

  /// Whether the home screen's headline is white (true) or black (false).
  final bool? homeHeaderLight;
}

/// The inbox's look, as set in Libredesk's admin.
@immutable
class LibredeskBranding {
  /// Creates a look.
  const LibredeskBranding({
    this.brightness,
    this.light = const LibredeskBrandingColors(),
    this.dark = const LibredeskBrandingColors(),
  });

  /// Reads the settings answer.
  factory LibredeskBranding.fromJson(Map<String, Object?> json) {
    final branding = json.object('branding');
    return LibredeskBranding(
      brightness: switch (json.string('theme')) {
        'dark' => Brightness.dark,
        'light' => Brightness.light,
        _ => null,
      },
      light: LibredeskBrandingColors.fromJson(branding.object('light')),
      dark: LibredeskBrandingColors.fromJson(branding.object('dark')),
    );
  }

  /// Light or dark; null to follow the device.
  final Brightness? brightness;

  /// The look in light mode.
  final LibredeskBrandingColors light;

  /// The look in dark mode.
  final LibredeskBrandingColors dark;

  /// The look for [brightness].
  LibredeskBrandingColors of(Brightness brightness) =>
      brightness == Brightness.dark ? dark : light;
}

/// `#rgb` or `#rrggbb`, or null.
Color? parseHexColor(String value) {
  var hex = value.trim();
  if (hex.startsWith('#')) hex = hex.substring(1);
  if (hex.length == 3) hex = hex.split('').map((c) => '$c$c').join();
  if (hex.length != 6) return null;
  final rgb = int.tryParse(hex, radix: 16);
  return rgb == null ? null : Color(0xFF000000 | rgb);
}

/// The live chat inbox's public settings.
@immutable
class LibredeskSettings {
  /// Creates settings.
  const LibredeskSettings({
    this.brandName = '',
    this.greeting = '',
    this.introduction = '',
    this.notice = '',
    this.fileUpload = false,
    this.users = const LibredeskAudience(),
    this.visitors = const LibredeskAudience(),
    this.branding = const LibredeskBranding(),
  });

  /// Reads the settings answer.
  factory LibredeskSettings.fromJson(Map<String, Object?> json) {
    final notice = json.object('notice_banner');
    return LibredeskSettings(
      brandName: json.string('brand_name'),
      greeting: json.string('greeting_message'),
      introduction: json.string('introduction_message'),
      notice: notice.boolean('enabled') ? notice.string('text') : '',
      fileUpload: json.object('features').boolean('file_upload'),
      users: LibredeskAudience.fromJson(json.object('users')),
      visitors: LibredeskAudience.fromJson(json.object('visitors')),
      branding: LibredeskBranding.fromJson(json),
    );
  }

  /// The brand's name.
  final String brandName;

  /// The headline of the messenger, empty when not set.
  final String greeting;

  /// The line under [greeting], empty when not set.
  final String introduction;

  /// A notice to show above the conversations, empty when there is none.
  final String notice;

  /// Whether customers may send files.
  final bool fileUpload;

  /// The rules for identified customers.
  final LibredeskAudience users;

  /// The rules for visitors.
  final LibredeskAudience visitors;

  /// The look set in Libredesk's admin.
  final LibredeskBranding branding;
}

/// A file the customer picked.
@immutable
class LibredeskFile {
  /// Creates a file.
  const LibredeskFile({
    required this.name,
    required this.bytes,
    this.contentType = 'application/octet-stream',
  });

  /// The name, with its extension: the server accepts files by extension.
  final String name;

  /// The content.
  final Uint8List bytes;

  /// MIME type, such as `image/png`.
  final String contentType;
}

/// A session, as the server opens it.
@immutable
class LibredeskSession {
  /// Creates a session.
  const LibredeskSession({required this.token, required this.user});

  /// Reads `session_token` and `user`.
  factory LibredeskSession.fromJson(Map<String, Object?> json) =>
      LibredeskSession(
        token: json.requiredString('session_token'),
        user: LibredeskUser.fromJson(asObject(json['user'], 'user')),
      );

  /// The bearer token. Never log it.
  final String token;

  /// Who it belongs to.
  final LibredeskUser user;
}

/// A conversation with its messages, oldest first.
@immutable
class LibredeskThread {
  /// Creates a thread.
  const LibredeskThread({required this.conversation, required this.messages});

  /// Reads a conversation answer, putting the messages oldest first.
  factory LibredeskThread.fromJson(Map<String, Object?> json) =>
      LibredeskThread(
        conversation: LibredeskConversation.fromJson(
          asObject(json['conversation'], 'conversation'),
        ),
        messages: [
          for (final item in asObjects(json['messages'], 'messages'))
            LibredeskMessage.fromJson(item),
        ]..sort((a, b) => a.createdAt.compareTo(b.createdAt)),
      );

  /// The conversation.
  final LibredeskConversation conversation;

  /// Its messages, oldest first. The server sends the last 400 at most.
  final List<LibredeskMessage> messages;
}
