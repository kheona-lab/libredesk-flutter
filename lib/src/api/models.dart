import 'dart:ui' show Brightness, Color;

import 'package:flutter/foundation.dart';

import 'business_hours.dart';
import 'form_models.dart';
import 'help_models.dart';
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
    this.availabilityStatus = '',
    this.expectation = '',
  });

  /// Reads an author.
  factory LibredeskAuthor.fromJson(Map<String, Object?> json) =>
      LibredeskAuthor(
        id: json.integer('id'),
        firstName: json.string('first_name'),
        lastName: json.string('last_name'),
        avatarUrl: json.string('avatar_url'),
        type: json.string('type'),
        availabilityStatus: json.string('availability_status'),
        expectation: json.string('expectation').trim(),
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

  /// An assignee's availability: `online`, `away`, `offline`…; empty when
  /// unknown.
  final String availabilityStatus;

  /// What an AI assistant in charge says about the reply time, empty when
  /// nothing.
  final String expectation;

  /// Whether an assignee is at work now (online or away).
  bool get isAvailable =>
      availabilityStatus == 'online' || availabilityStatus.startsWith('away');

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
    this.suggestedReplies = const [],
    this.handoffFormPending = false,
    this.survey,
  });

  /// Reads a message.
  factory LibredeskMessage.fromJson(Map<String, Object?> json) {
    final meta = json.object('meta');
    return LibredeskMessage(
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
      suggestedReplies: [
        for (final reply in meta.strings('suggested_replies'))
          if (reply.trim().isNotEmpty) reply.trim(),
      ],
      handoffFormPending: meta.boolean('handoff_form_pending'),
      survey: LibredeskSurvey.fromMeta(meta),
    );
  }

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

  /// Answers an AI assistant offers, as buttons under its message.
  final List<String> suggestedReplies;

  /// Whether the AI assistant waits for the handoff form before passing the
  /// conversation to a person.
  final bool handoffFormPending;

  /// The satisfaction survey this message carries, once the conversation is
  /// resolved; null for any other message.
  final LibredeskSurvey? survey;

  /// The same message with another [delivery].
  LibredeskMessage withDelivery(LibredeskDelivery delivery) =>
      _copy(delivery: delivery);

  /// The same message, its handoff form answered.
  LibredeskMessage withHandoffFormDone() => _copy(handoffFormPending: false);

  /// The same message, its survey answered with [rating] and [feedback].
  LibredeskMessage withSurveyAnswered({int rating = 0, String feedback = ''}) =>
      _copy(
        survey: survey?.answered(rating: rating, feedback: feedback),
      );

  LibredeskMessage _copy({
    LibredeskDelivery? delivery,
    bool? handoffFormPending,
    LibredeskSurvey? survey,
  }) => LibredeskMessage(
    uuid: uuid,
    conversationUuid: conversationUuid,
    createdAt: createdAt,
    content: content,
    textContent: textContent,
    isHtml: isHtml,
    author: author,
    attachments: attachments,
    delivery: delivery ?? this.delivery,
    suggestedReplies: suggestedReplies,
    handoffFormPending: handoffFormPending ?? this.handoffFormPending,
    survey: survey ?? this.survey,
  );
}

/// A satisfaction survey (CSAT), sent as a message once a conversation is
/// resolved, when the inbox asks for one.
@immutable
class LibredeskSurvey {
  /// Creates a survey.
  const LibredeskSurvey({
    required this.uuid,
    this.submitted = false,
    this.rating = 0,
    this.feedback = '',
  });

  /// The survey in a message's `meta`; null when it carries none.
  static LibredeskSurvey? fromMeta(Map<String, Object?> meta) {
    if (!meta.boolean('is_csat')) return null;
    final uuid = meta.string('csat_uuid');
    final submitted = meta.boolean('csat_submitted');
    // Once answered, Libredesk drops the survey's id from the message.
    if (uuid.isEmpty && !submitted) return null;
    return LibredeskSurvey(
      uuid: uuid,
      submitted: submitted,
      rating: meta.integer('submitted_rating'),
      feedback: meta.string('submitted_feedback').trim(),
    );
  }

  /// The longest feedback the widget lets a customer type.
  static const maxFeedback = 500;

  /// Libredesk's id for the survey; empty once answered.
  final String uuid;

  /// Whether the customer has answered it.
  final bool submitted;

  /// The rating given, 1 (poor) to 5 (excellent); 0 for none.
  final int rating;

  /// The comment given; empty for none.
  final String feedback;

  /// The same survey, answered.
  LibredeskSurvey answered({int rating = 0, String feedback = ''}) =>
      LibredeskSurvey(
        uuid: uuid,
        submitted: true,
        rating: rating,
        feedback: feedback.trim(),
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
    this.quickReplies = const [],
    this.directToConversation,
  });

  /// Reads `users` or `visitors`.
  factory LibredeskAudience.fromJson(Map<String, Object?> json) =>
      LibredeskAudience(
        canStartConversation: json.boolean('allow_start_conversation'),
        singleConversation: json.boolean('prevent_multiple_conversations'),
        canReplyToClosed: !json.boolean('prevent_reply_to_closed_conversation'),
        startLabel: json.string('start_conversation_button_text').trim(),
        quickReplies: [
          for (final reply in json.strings('quick_replies'))
            if (reply.trim().isNotEmpty) reply.trim(),
        ],
        directToConversation: json['direct_to_conversation'] is bool
            ? json.boolean('direct_to_conversation')
            : null,
      );

  /// Whether a new conversation can be started.
  final bool canStartConversation;

  /// Whether a second conversation is refused while one exists.
  final bool singleConversation;

  /// Whether a closed conversation still takes messages.
  final bool canReplyToClosed;

  /// The text of the button that starts a conversation, empty when not set.
  final String startLabel;

  /// Messages offered as buttons in a new conversation: one tap sends it.
  final List<String> quickReplies;

  /// Whether the messenger opens on the conversation rather than the home
  /// screen; null to follow the inbox-wide setting.
  final bool? directToConversation;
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
    this.homeImageUrl = '',
    this.fadeBackground = false,
  });

  /// Reads `branding.light` or `branding.dark`.
  factory LibredeskBrandingColors.fromJson(Map<String, Object?> json) {
    final home = json.object('home_screen');
    final background = home.object('background');
    final start = parseHexColor(background.string('gradient_start'));
    final end = parseHexColor(background.string('gradient_end'));
    final type = background.string('type');
    final gradient = type == 'gradient';
    final image = type == 'image';
    return LibredeskBrandingColors(
      primary: parseHexColor(json.object('colors').string('primary')),
      logoUrl: json.string('logo_url').trim(),
      homeBackground: gradient || image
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
      homeImageUrl: image ? background.string('image_url').trim() : '',
      fadeBackground: home.boolean('fade_background'),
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

  /// The home screen's background, when it is a picture; empty otherwise.
  final String homeImageUrl;

  /// Whether the home screen's background fades into the page below it.
  final bool fadeBackground;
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

/// The live chat inbox's public settings, as set in Libredesk's admin.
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
    this.chatIntroduction = '',
    this.emoji = false,
    this.transcript = false,
    this.homeApps = const [],
    this.help = const LibredeskHelpSettings(),
    this.preChatForm = const LibredeskPreChatForm(),
    this.directToConversation = false,
    this.showPoweredBy = false,
    this.language = '',
    this.fallbackLanguage = '',
    this.websiteUrl = '',
    this.replyExpectation = '',
    this.showOfficeHours = false,
    this.officeHoursAfterAssignment = false,
    this.businessHours = const [],
    this.defaultBusinessHoursId = 0,
    this.workingHoursUtcOffset,
    this.hasCampaigns = false,
    this.campaignDelay = Duration.zero,
  });

  /// Reads the settings answer. A missing or malformed value takes its
  /// default: the messenger works with whatever the server sends.
  factory LibredeskSettings.fromJson(Map<String, Object?> json) {
    final notice = json.object('notice_banner');
    final features = json.object('features');
    final attributes = <int, List<String>>{
      for (final MapEntry(:key, :value)
          in json.object('custom_attributes').entries)
        if (int.tryParse(key) case final id?)
          if (value is Json) id: value.strings('values'),
    };
    return LibredeskSettings(
      brandName: json.string('brand_name'),
      greeting: json.string('greeting_message'),
      introduction: json.string('introduction_message'),
      notice: notice.boolean('enabled') ? notice.string('text').trim() : '',
      fileUpload: features.boolean('file_upload'),
      emoji: features.boolean('emoji'),
      transcript: features.boolean('transcript'),
      users: LibredeskAudience.fromJson(json.object('users')),
      visitors: LibredeskAudience.fromJson(json.object('visitors')),
      branding: LibredeskBranding.fromJson(json),
      chatIntroduction: json.string('chat_introduction').trim(),
      homeApps: [
        if (json['home_apps'] case final List<Object?> apps)
          for (final app in apps.whereType<Json>())
            ?LibredeskHomeApp.fromJson(app),
      ],
      help: LibredeskHelpSettings.fromJson(json.object('help')),
      preChatForm: LibredeskPreChatForm.fromJson(
        json.object('prechat_form'),
        attributes: attributes,
      ),
      directToConversation: json.boolean('direct_to_conversation'),
      showPoweredBy: json.boolean('show_powered_by'),
      language: json.string('language').trim(),
      fallbackLanguage: json.string('fallback_language').trim(),
      websiteUrl: json.string('website_url').trim(),
      replyExpectation: json.string('chat_reply_expectation_message').trim(),
      showOfficeHours: json.boolean('show_office_hours_in_chat'),
      officeHoursAfterAssignment: json.boolean(
        'show_office_hours_after_assignment',
      ),
      businessHours: [
        if (json['business_hours'] case final List<Object?> list)
          for (final item in list.whereType<Json>())
            LibredeskBusinessHours.fromJson(item),
      ],
      defaultBusinessHoursId: json.integer('default_business_hours_id'),
      workingHoursUtcOffset: json['working_hours_utc_offset'] is num
          ? json.integer('working_hours_utc_offset')
          : null,
      hasCampaigns: json.boolean('has_campaigns'),
      campaignDelay: Duration(
        seconds: json.integer('campaign_delay_seconds').clamp(0, 86400),
      ),
    );
  }

  /// The brand's name.
  final String brandName;

  /// The headline of the messenger, empty when not set. May hold
  /// `{{ .FirstName }}`-style fields: see [renderGreeting].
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

  /// A line at the top of every conversation, empty when not set.
  final String chatIntroduction;

  /// Whether the composer offers emoji.
  final bool emoji;

  /// Whether customers may get a conversation's transcript.
  final bool transcript;

  /// The home screen's cards, in order.
  final List<LibredeskHomeApp> homeApps;

  /// The help center attached to the inbox.
  final LibredeskHelpSettings help;

  /// The form asked before a first message, or at a handoff.
  final LibredeskPreChatForm preChatForm;

  /// Whether the messenger opens on the conversation rather than the home
  /// screen, unless the audience says otherwise.
  final bool directToConversation;

  /// Whether to say "Powered by Libredesk".
  final bool showPoweredBy;

  /// The messenger's language (`fr-FR`…), or `auto` to follow the device.
  final String language;

  /// The language when [language] is not available.
  final String fallbackLanguage;

  /// The website the inbox belongs to, empty when not set.
  final String websiteUrl;

  /// Said in a conversation during office hours, while nobody is online.
  final String replyExpectation;

  /// Whether a conversation says when support is closed and back.
  final bool showOfficeHours;

  /// Whether the hours of the team the conversation is assigned to win over
  /// the default ones.
  final bool officeHoursAfterAssignment;

  /// Every set of opening hours, when [showOfficeHours].
  final List<LibredeskBusinessHours> businessHours;

  /// The default opening hours' id, 0 when not set.
  final int defaultBusinessHoursId;

  /// How far support's clock is ahead of UTC, in minutes.
  final int? workingHoursUtcOffset;

  /// Whether proactive messages are on.
  final bool hasCampaigns;

  /// The shortest wait of the proactive messages that are on.
  final Duration campaignDelay;

  /// The rules for a visitor or an identified customer.
  LibredeskAudience audience({required bool visitor}) =>
      visitor ? visitors : users;

  /// Whether the messenger opens on the conversation for them.
  bool opensOnConversation({required bool visitor}) =>
      audience(visitor: visitor).directToConversation ?? directToConversation;

  /// Whether they get a help section of its own.
  bool helpTab({required bool visitor}) =>
      help.helpCenterId > 0 && (visitor ? help.visitorsTab : help.usersTab);

  /// Whether the help center may be asked for at all.
  bool get hasHelp =>
      help.helpCenterId > 0 &&
      (help.usersTab ||
          help.visitorsTab ||
          homeApps.any((app) => app.type == LibredeskHomeAppType.help));

  /// The opening hours a conversation follows: its team's when
  /// [officeHoursAfterAssignment] and it has some, else the default ones;
  /// null when office hours are not shown.
  LibredeskBusinessHours? hoursFor(int? conversationHoursId) {
    if (!showOfficeHours) return null;
    final id = officeHoursAfterAssignment && (conversationHoursId ?? 0) > 0
        ? conversationHoursId
        : defaultBusinessHoursId;
    return businessHours.where((hours) => hours.id == id).firstOrNull;
  }

  /// [greeting] or [introduction] with the customer's name in its fields:
  /// `{{ .FirstName }}`, `{{ .LastName }}`, with a fallback after a `|`.
  static String renderGreeting(
    String text, {
    String firstName = '',
    String lastName = '',
  }) => text.replaceAllMapped(_field, (match) {
    final value = switch (match[1]!.toLowerCase()) {
      'firstname' => firstName,
      'lastname' => lastName,
      _ => '',
    };
    return value.isNotEmpty ? value : (match[2] ?? '').trim();
  });

  static final _field = RegExp(
    r'\{\{\s*\.([A-Za-z]+)\s*(?:\|\s*([^}]*?))?\s*\}\}',
  );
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
  const LibredeskThread({
    required this.conversation,
    required this.messages,
    this.businessHoursId,
    this.workingHoursUtcOffset,
  });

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
        businessHoursId: json['business_hours_id'] is num
            ? json.integer('business_hours_id')
            : null,
        workingHoursUtcOffset: json['working_hours_utc_offset'] is num
            ? json.integer('working_hours_utc_offset')
            : null,
      );

  /// The opening hours of the team in charge, when there is one.
  final int? businessHoursId;

  /// How far that team's clock is ahead of UTC, in minutes.
  final int? workingHoursUtcOffset;

  /// The conversation.
  final LibredeskConversation conversation;

  /// Its messages, oldest first. The server sends the last 400 at most.
  final List<LibredeskMessage> messages;
}
