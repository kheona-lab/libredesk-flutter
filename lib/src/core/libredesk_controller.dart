import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../api/business_hours.dart';
import '../api/campaign_models.dart';
import '../api/form_models.dart';
import '../api/help_models.dart';
import '../api/libredesk_client.dart';
import '../api/libredesk_exception.dart';
import '../api/libredesk_realtime.dart';
import '../api/models.dart';
import 'session_store.dart';

/// Gives a fresh user token (a JWT signed by your server), or null when it
/// cannot.
typedef LibredeskUserJwtProvider = FutureOr<String?> Function();

/// Who is using the messenger.
enum LibredeskIdentity {
  /// Nobody: the messenger has nothing to show.
  none,

  /// Someone your server has not identified.
  visitor,

  /// A customer identified by a user token.
  user,
}

/// The messenger's state and everything it can do, without any widget.
///
/// The built-in screens use nothing else, so an app can draw its own.
class LibredeskController extends ChangeNotifier {
  /// Creates a controller for one inbox.
  LibredeskController({
    required this.client,
    LibredeskSessionStore? sessionStore,
    LibredeskConnector? connector,
  }) : _store = sessionStore ?? LibredeskMemorySessionStore() {
    _realtime = LibredeskRealtime(
      url: client.realtimeUrl,
      inboxId: client.inboxId,
      connector: connector,
      token: _realtimeToken,
    );
    _subscription = _realtime.events.listen(_onEvent);
  }

  /// The longest message the server accepts, in UTF-8 bytes.
  static const maxMessageBytes = 10000;

  /// How long a typing notice stays without news.
  static const typingTimeout = Duration(seconds: 10);

  /// The HTTP API.
  final LibredeskClient client;

  final LibredeskSessionStore _store;
  late final LibredeskRealtime _realtime;
  late final StreamSubscription<LibredeskEvent> _subscription;
  final _unread = StreamController<int>.broadcast();

  LibredeskIdentity _identity = LibredeskIdentity.none;
  LibredeskSession? _session;
  LibredeskSettings? _settings;
  List<LibredeskConversation> _conversations = const [];
  final _threads = <String, List<LibredeskMessage>>{};
  final _hours = <String, ({int? id, int? offset})>{};
  LibredeskHelpCenter? _help;
  Future<LibredeskHelpCenter?>? _loadingHelp;
  LibredeskCampaignDelivery? _pendingCampaign;
  final _typing = <String, Timer>{};
  String? _jwt;
  LibredeskUserJwtProvider? _jwtProvider;
  String? _visitorToken;
  String? _pushToken;
  LibredeskPushService _pushService = LibredeskPushService.firebase;
  // The session and the push token the server knows together.
  (String, String, LibredeskPushService)? _pushSaved;
  // Phones to stop: kept until the server has answered.
  final _pushStopped = <String>{};
  Future<void> _pushWork = Future.value();
  Future<String>? _renewing;
  Future<String?>? _providing;
  String? _visible;
  bool _foreground = true;
  bool _messengerOpen = false;
  bool _disposed = false;
  int _lastUnread = 0;
  int _localIds = 0;
  // Changes at each login and logout: an answer for the previous customer is
  // dropped, never shown to the next one.
  int _epoch = 0;

  /// Who is using the messenger.
  LibredeskIdentity get identity => _identity;

  /// The signed-in customer. A visitor has none before their first message.
  LibredeskUser? get user => _session?.user;

  /// The inbox's settings, once read.
  LibredeskSettings? get settings => _settings;

  /// The customer's conversations, most recent first.
  List<LibredeskConversation> get conversations => _conversations;

  /// How many conversations have something unread.
  int get unreadConversationCount =>
      _conversations.where((item) => item.unreadCount > 0).length;

  /// [unreadConversationCount], each time it changes.
  Stream<int> get unreadStream => _unread.stream;

  /// A conversation of the list, by its id.
  LibredeskConversation? conversation(String uuid) =>
      _conversations.where((item) => item.uuid == uuid).firstOrNull;

  /// A conversation's messages, oldest first; null before [openConversation].
  List<LibredeskMessage>? messages(String uuid) => _threads[uuid];

  /// Whether an agent is typing.
  bool isAgentTyping(String uuid) => _typing.containsKey(uuid);

  /// Whether live updates are coming in.
  bool get isLive => _realtime.isConnected;

  /// The inbox's rules for the current customer.
  LibredeskAudience get audience {
    final settings = _settings ?? const LibredeskSettings();
    return _identity == LibredeskIdentity.user
        ? settings.users
        : settings.visitors;
  }

  /// Whether a new conversation can be started now.
  bool get canStartConversation =>
      _identity != LibredeskIdentity.none &&
      audience.canStartConversation &&
      !(audience.singleConversation && _conversations.isNotEmpty);

  /// Whether [uuid] still takes messages.
  bool canReply(String uuid) =>
      audience.canReplyToClosed || !(conversation(uuid)?.isClosed ?? false);

  /// Whether the inbox's rules for visitors apply: anyone not identified by
  /// a user token.
  bool get isVisitor => _identity != LibredeskIdentity.user;

  /// Whether the server knows the customer already: an identified customer,
  /// or a visitor after their first message.
  bool get hasSession =>
      _session != null || _identity == LibredeskIdentity.user;

  /// Whether the app is in front.
  bool get isForeground => _foreground;

  /// The fields to ask before a new conversation's first message; empty when
  /// there is no pre-chat form for this customer. Someone the server knows
  /// already is not asked for their name, email or phone again.
  List<LibredeskFormField> get preChatFields {
    final form = (_settings ?? const LibredeskSettings()).preChatForm.resolve(
      visitor: isVisitor,
    );
    if (!form.enabled || form.handoffOnly) return const [];
    return hasSession ? form.withoutDefaultFields() : form.fields;
  }

  /// The pre-chat form's title for this customer.
  String get preChatTitle => (_settings ?? const LibredeskSettings())
      .preChatForm
      .resolve(visitor: isVisitor)
      .title;

  /// The form the AI assistant asks before handing over to a person; null
  /// when the inbox has none.
  LibredeskForm? get handoffForm {
    final form = (_settings ?? const LibredeskSettings()).preChatForm.resolve(
      visitor: isVisitor,
    );
    return form.enabled && form.handoffOnly && form.fields.isNotEmpty
        ? form
        : null;
  }

  /// The opening hours that apply to [uuid], or to a new conversation when
  /// null, and whether support is open at [now]. Null when the inbox does not
  /// show office hours.
  (LibredeskBusinessHours, LibredeskOfficeStatus)? officeHours(
    String? uuid, {
    DateTime? now,
  }) {
    final settings = _settings;
    if (settings == null) return null;
    final known = uuid == null ? null : _hours[uuid];
    final hours = settings.hoursFor(known?.id);
    if (hours == null) return null;
    final offset = known?.offset ?? settings.workingHoursUtcOffset ?? 0;
    final at = now ?? DateTime.now();
    final open = hours.isOpen(at, utcOffsetMinutes: offset);
    return (
      hours,
      LibredeskOfficeStatus(
        isOpen: open,
        nextOpening: open
            ? null
            : hours.nextOpening(at, utcOffsetMinutes: offset),
      ),
    );
  }

  /// The help center, once [loadHelp] found one for this customer.
  LibredeskHelpCenter? get helpCenter => _help;

  // ---------------------------------------------------------------- identity

  /// Sets the user token for the next login or renewal.
  void setUserJwt(String jwt) => _jwt = jwt;

  /// Sets where fresh user tokens come from. Null: nowhere.
  void setUserJwtProvider(LibredeskUserJwtProvider? provider) =>
      _jwtProvider = provider;

  /// Signs in the customer named by the user token, and reads their
  /// conversations.
  ///
  /// Throws when it fails. Offline, the customer stays signed in here and the
  /// next opening of the messenger finishes the job; a refused token does not.
  Future<void> loginIdentifiedUser() async {
    final visitorToken = _identity == LibredeskIdentity.visitor
        ? _session?.token
        : null;
    _reset();
    final epoch = _epoch;
    try {
      _identity = LibredeskIdentity.user;
      final jwt = _jwt ?? await _provideJwt();
      _ensure(epoch);
      if (jwt == null) {
        throw const LibredeskException(
          LibredeskErrorKind.unauthorized,
          message: 'No user token: call setUserJwt or setUserJwtProvider',
        );
      }
      _jwt = jwt;
      // Through the renewal path: a token that has expired is replaced.
      _visitorToken = visitorToken;
      await _renew(preferCurrentJwt: true);
      _ensure(epoch);
      await refresh();
      if (visitorToken != null) await _store.delete();
    } on LibredeskException catch (error) {
      if (epoch == _epoch && error.kind == LibredeskErrorKind.unauthorized) {
        _reset();
      }
      rethrow;
    }
  }

  /// Starts as a visitor: the server knows them from their first message on.
  Future<void> loginUnidentifiedUser() async {
    _reset();
    final epoch = _epoch;
    _identity = LibredeskIdentity.visitor;
    final saved = await _store.read();
    if (epoch != _epoch) return;
    if (saved != null) {
      _session = LibredeskSession(
        token: saved,
        user: const LibredeskUser(id: 0, isVisitor: true),
      );
    }
    try {
      await refresh();
    } on LibredeskException catch (error) {
      // The saved session had expired: they start over, with nothing to say.
      final expired =
          error.kind == LibredeskErrorKind.unauthorized && saved != null;
      if (!expired) rethrow;
      await refresh();
    }
  }

  /// Forgets the customer, their conversations and their tokens.
  Future<void> logout() async {
    _jwt = null;
    _reset();
    await _store.delete();
    await _quietly(_syncPush);
  }

  /// Sets the phone's push token, for the pushes Libredesk sends about unread
  /// replies through [service]. Null: none.
  ///
  /// Call it at any time, and again when the token changes. It is
  /// saved for whoever is signed in, now or later, and removed at sign-out.
  /// Throws when a customer is signed in and the server refuses it, as it
  /// does while the inbox has no mobile push.
  Future<void> setPushToken(
    String? token, {
    LibredeskPushService service = LibredeskPushService.firebase,
  }) async {
    final previous = _pushToken;
    if (previous != null && previous != token) _pushStopped.add(previous);
    _pushToken = token;
    _pushService = service;
    await _syncPush();
  }

  /// Tells the server which phone receives. One call at a time: an answer
  /// late for the previous customer never undoes the next one's.
  Future<void> _syncPush() {
    // An app without pushes waits for nothing here, at sign-out above all.
    if (_pushToken == null && _pushStopped.isEmpty) return Future.value();
    final work = _pushWork.then((_) => _savePush());
    _pushWork = work.catchError((Object _) {});
    return work;
  }

  Future<void> _savePush() async {
    // First, so that the previous customer's pushes end even when the next
    // customer's phone cannot be saved.
    for (final stopped in _pushStopped.toList()) {
      await client.unregisterPushDevice(stopped);
      _pushStopped.remove(stopped);
      if (_pushSaved?.$2 == stopped) _pushSaved = null;
    }
    final device = _pushToken;
    final session = _session?.token;
    final service = _pushService;
    if (device == null ||
        session == null ||
        _pushSaved == (session, device, service)) {
      return;
    }
    final epoch = _epoch;
    await _authorized(
      (token) => client.registerPushDevice(token, device, service: service),
    );
    if (epoch == _epoch) {
      _pushSaved = (_session?.token ?? session, device, service);
    }
  }

  void _reset() {
    _epoch++;
    final device = _pushToken;
    if (device != null && _session != null) {
      _pushStopped.add(device);
      unawaited(_quietly(_syncPush));
    }
    _identity = LibredeskIdentity.none;
    _visible = null;
    _session = null;
    _visitorToken = null;
    _pushSaved = null;
    _renewing = null;
    _providing = null;
    _conversations = const [];
    _threads.clear();
    _hours.clear();
    _help = null;
    _loadingHelp = null;
    _pendingCampaign = null;
    for (final timer in _typing.values) {
      timer.cancel();
    }
    _typing.clear();
    _realtime.stop();
    _changed();
  }

  // ------------------------------------------------------------ conversations

  /// Reads the inbox's settings, even before anyone signs in.
  Future<LibredeskSettings> loadSettings() async {
    final epoch = _epoch;
    final fresh = await client.settings();
    if (epoch == _epoch) {
      _settings = fresh;
      _changed();
    }
    return fresh;
  }

  /// Reads the conversations again, and the inbox's settings unless
  /// [settings] is false.
  Future<void> refresh({bool settings = true}) async {
    if (_identity == LibredeskIdentity.none) return;
    final epoch = _epoch;
    if (settings || _settings == null) {
      final fresh = await client.settings();
      if (epoch != _epoch) return;
      _settings = fresh;
      _changed();
    }
    // A visitor has no session, so no conversation, before their first message.
    if (_session == null && _identity == LibredeskIdentity.visitor) {
      unawaited(_quietly(_syncPush));
      return;
    }
    final fresh = await _authorized(
      (token) => client.conversations(token, visitorToken: _visitorToken),
    );
    if (epoch != _epoch) return;
    _visitorToken = null;
    _conversations = fresh;
    _changed();
    unawaited(_quietly(_syncPush));
  }

  /// Reads a conversation's messages.
  Future<void> openConversation(String uuid) async {
    final epoch = _epoch;
    final thread = await _authorized(
      (token) => client.conversation(token, uuid),
    );
    if (epoch != _epoch) return;
    // Keep what the answer cannot have: messages on their way, and the ones
    // that arrived live while it was being read.
    final fetched = {for (final message in thread.messages) message.uuid};
    final newest = thread.messages.lastOrNull?.createdAt;
    final extra = (_threads[uuid] ?? const <LibredeskMessage>[]).where(
      (message) =>
          !fetched.contains(message.uuid) &&
          (message.delivery != LibredeskDelivery.sent ||
              newest == null ||
              message.createdAt.isAfter(newest)),
    );
    _threads[uuid] = [...thread.messages, ...extra];
    _noteHours(uuid, thread);
    _putConversation(thread.conversation);
    _changed();
    if (_visible == uuid) await markSeen(uuid);
  }

  /// Says that [uuid] is on screen, so its messages count as seen.
  void enterConversation(String uuid) {
    _visible = uuid;
    if ((conversation(uuid)?.unreadCount ?? 0) > 0) unawaited(markSeen(uuid));
  }

  /// Says that [uuid] left the screen. Nothing changes when another
  /// conversation has taken its place already.
  void leaveConversation(String uuid) {
    if (_visible == uuid) _visible = null;
  }

  /// Marks the conversation as seen. A failure is retried at the next one.
  Future<void> markSeen(String uuid) async {
    final epoch = _epoch;
    try {
      await _authorized((token) => client.markSeen(token, uuid));
    } on LibredeskException {
      return;
    }
    final current = conversation(uuid);
    if (epoch != _epoch || current == null || current.unreadCount == 0) return;
    _putConversation(current.copyWith(unreadCount: 0));
    _changed();
  }

  /// Starts a conversation with [text] and returns its id.
  ///
  /// [formData] is the pre-chat form's answers. While a proactive message is
  /// open ([pendingCampaign]), [text] replies to it.
  Future<String> startConversation(
    String text, {
    Map<String, Object>? formData,
  }) async {
    final epoch = _epoch;
    final campaign = _pendingCampaign;
    final browserKey = campaignBrowserKey;
    final reply = campaign != null && browserKey != null;
    final (thread, session) = await _optionallyAuthorized(
      (token) => client.startConversation(
        token,
        text,
        formData: formData,
        campaignDeliveryId: reply ? campaign.id : null,
        browserKey: reply ? browserKey : null,
      ),
    );
    _ensure(epoch);
    if (session != null) {
      _session = session;
      await _store.write(session.token);
      _ensure(epoch);
      unawaited(_quietly(_syncPush));
    }
    final uuid = thread.conversation.uuid;
    if (identical(_pendingCampaign, campaign)) _pendingCampaign = null;
    _threads[uuid] = thread.messages;
    _noteHours(uuid, thread);
    _putConversation(thread.conversation);
    _changed();
    return uuid;
  }

  /// Sends the handoff form's answers for [uuid]; the AI assistant then
  /// passes the conversation to a person.
  Future<void> submitHandoffForm(
    String uuid,
    Map<String, Object> formData,
  ) async {
    final epoch = _epoch;
    await _authorized(
      (token) => client.submitHandoffForm(token, uuid, formData),
    );
    if (epoch != _epoch) return;
    final thread = _threads[uuid];
    if (thread != null) {
      _threads[uuid] = [
        for (final message in thread)
          message.handoffFormPending ? message.withHandoffFormDone() : message,
      ];
    }
    _changed();
  }

  /// Answers [message]'s satisfaction survey with a [rating] (1 to 5, 0 for
  /// none) and/or [feedback]; the message then shows it answered.
  Future<void> answerSurvey(
    LibredeskMessage message, {
    int rating = 0,
    String feedback = '',
  }) async {
    final survey = message.survey;
    if (survey == null || survey.submitted) return;
    final epoch = _epoch;
    await client.answerSurvey(survey.uuid, rating: rating, feedback: feedback);
    if (epoch != _epoch) return;
    final thread = _threads[message.conversationUuid];
    if (thread != null) {
      _threads[message.conversationUuid] = [
        for (final item in thread)
          item.uuid == message.uuid
              ? item.withSurveyAnswered(rating: rating, feedback: feedback)
              : item,
      ];
    }
    _changed();
  }

  /// [uuid]'s transcript, when the inbox offers transcripts.
  Future<LibredeskTranscript> transcript(String uuid) =>
      _authorized((token) => client.transcript(token, uuid));

  // --------------------------------------------------------------------- help

  /// Reads the help center for this customer, once; null when the inbox shows
  /// them none. [locale] and [fallbackLocale] pick its language.
  Future<LibredeskHelpCenter?> loadHelp({
    String? locale,
    String? fallbackLocale,
    bool again = false,
  }) {
    if (!again && _help != null) return Future.value(_help);
    return _loadingHelp ??= _readHelp(locale, fallbackLocale);
  }

  Future<LibredeskHelpCenter?> _readHelp(
    String? locale,
    String? fallbackLocale,
  ) async {
    final epoch = _epoch;
    try {
      final settings = _settings ?? await loadSettings();
      if (!settings.hasHelp) return null;
      final help = await _optionallyAuthorized(
        (token) => client.help(
          token: token,
          locale: locale,
          fallbackLocale: fallbackLocale,
        ),
      );
      if (epoch != _epoch) return null;
      _help = help;
      _changed();
      return help;
    } finally {
      if (epoch == _epoch) _loadingHelp = null;
    }
  }

  /// The help center's articles matching [query].
  Future<List<LibredeskArticle>> searchHelp(String query, {String? locale}) =>
      _optionallyAuthorized(
        (token) => client.searchHelp(
          query,
          token: token,
          locale: locale ?? _help?.locale,
        ),
      );

  /// One article of the help center, with its text.
  Future<LibredeskArticle> article(String slug, {String? locale}) =>
      _optionallyAuthorized(
        (token) =>
            client.article(slug, token: token, locale: locale ?? _help?.locale),
      );

  // ---------------------------------------------------------------- campaigns

  /// The proactive message the customer opened and may answer; the next
  /// [startConversation] replies to it.
  LibredeskCampaignDelivery? get pendingCampaign => _pendingCampaign;

  /// This installation's key for proactive messages (a UUID), set by the
  /// SDK; a reply to one needs it.
  String? campaignBrowserKey;

  /// Asks Libredesk whether a proactive message should show now.
  Future<LibredeskCampaignDelivery?> nextCampaign(
    LibredeskCampaignContext context,
  ) => _optionallyAuthorized((token) => client.nextCampaign(token, context));

  /// Says what the customer did with [delivery]. Opening it makes it the
  /// [pendingCampaign].
  Future<void> reportCampaign(
    LibredeskCampaignDelivery delivery,
    LibredeskCampaignEvent event,
  ) async {
    if (event == LibredeskCampaignEvent.opened) {
      _pendingCampaign = delivery;
      _changed();
    }
    final key = campaignBrowserKey;
    if (key == null) return;
    await _optionallyAuthorized(
      (token) => client.campaignEvent(
        token,
        deliveryId: delivery.id,
        browserKey: key,
        event: event,
      ),
    );
  }

  /// Forgets the open proactive message, left without an answer.
  void abandonCampaign() {
    if (_pendingCampaign == null) return;
    _pendingCampaign = null;
    _changed();
  }

  /// Sends [text]. It shows at once; a failure leaves it there as
  /// [LibredeskDelivery.failed], for [retry].
  Future<void> sendMessage(String uuid, String text) {
    final draft = LibredeskMessage(
      uuid: 'local-${_localIds++}',
      conversationUuid: uuid,
      createdAt: DateTime.now(),
      content: text,
      author: const LibredeskAuthor(type: 'contact'),
      delivery: LibredeskDelivery.sending,
    );
    _threads[uuid] = [...?_threads[uuid], draft];
    _changed();
    return _deliver(draft);
  }

  /// Sends a failed message again.
  Future<void> retry(LibredeskMessage message) {
    if (message.delivery != LibredeskDelivery.failed) return Future.value();
    final again = message.withDelivery(LibredeskDelivery.sending);
    _replace(message.conversationUuid, message.uuid, again);
    return _deliver(again);
  }

  Future<void> _deliver(LibredeskMessage draft) async {
    final epoch = _epoch;
    final uuid = draft.conversationUuid;
    try {
      final sent = await _authorized(
        (token) => client.sendMessage(token, uuid, draft.content),
      );
      if (epoch != _epoch) return;
      _replace(uuid, draft.uuid, sent);
      _noteLastMessage(sent);
      _changed();
    } on LibredeskException {
      if (epoch == _epoch) {
        _replace(
          uuid,
          draft.uuid,
          draft.withDelivery(LibredeskDelivery.failed),
        );
      }
      rethrow;
    }
  }

  /// Sends a file to an existing conversation.
  Future<void> sendFile(String uuid, LibredeskFile file) async {
    final epoch = _epoch;
    await _authorized((token) => client.sendFile(token, uuid, file));
    // The answer has no address for the file; the conversation does.
    if (epoch == _epoch) await openConversation(uuid);
  }

  /// Tells agents whether the customer is typing.
  void setTyping(String uuid, {required bool isTyping}) =>
      _realtime.sendTyping(uuid, isTyping: isTyping);

  /// Whether [text] is longer than the server accepts.
  static bool isTooLong(String text) =>
      utf8.encode(text).length > maxMessageBytes;

  // ------------------------------------------------------------- live updates

  /// Tells the controller whether the app is in front. Live updates stop in
  /// the background, which also lets Libredesk email unread replies.
  void setForeground(bool foreground) {
    if (foreground == _foreground) return;
    _foreground = foreground;
    _updateRealtime();
    if (foreground) unawaited(_refreshQuietly());
  }

  /// Whether a messenger is on screen.
  bool get isMessengerOpen => _messengerOpen;

  /// Tells the controller whether the messenger is on screen.
  void setMessengerOpen(bool open) {
    _messengerOpen = open;
    _updateRealtime();
  }

  /// Connected only while it can matter: someone is signed in, the app is in
  /// front, and there is a conversation or an open messenger.
  void _updateRealtime() {
    final wanted =
        !_disposed &&
        _foreground &&
        _session != null &&
        (_messengerOpen || _conversations.isNotEmpty);
    wanted ? _realtime.start() : _realtime.stop();
  }

  Future<String?> _realtimeToken({required bool renew}) async {
    if (!renew) return _session?.token;
    try {
      return await _renew();
    } on LibredeskException catch (error) {
      // Refused: no session to come back with. Anything else is tried again.
      if (error.kind == LibredeskErrorKind.unauthorized) return null;
      rethrow;
    }
  }

  void _onEvent(LibredeskEvent event) {
    switch (event) {
      case LibredeskConnected():
        unawaited(_refreshQuietly());
      case LibredeskMessageReceived(:final message):
        _onMessage(message);
      case LibredeskTyping(:final conversationUuid, :final isTyping):
        _typing.remove(conversationUuid)?.cancel();
        if (isTyping) {
          _typing[conversationUuid] = Timer(typingTimeout, () {
            _typing.remove(conversationUuid);
            _changed();
          });
        }
        _changed();
      case LibredeskConversationChanged(
        :final conversationUuid,
        :final changes,
      ):
        final current = conversation(conversationUuid);
        if (current == null) {
          unawaited(_refreshQuietly());
        } else {
          _putConversation(current.merge(changes));
          _changed();
        }
    }
  }

  void _onMessage(LibredeskMessage message) {
    final uuid = message.conversationUuid;
    final current = conversation(uuid);
    if (current == null) {
      unawaited(_refreshQuietly());
      return;
    }
    final thread = _threads[uuid];
    final known = thread?.any((item) => item.uuid == message.uuid) ?? false;
    if (thread != null && !known) _threads[uuid] = [...thread, message];
    if (!message.author.isCustomer) _typing.remove(uuid)?.cancel();
    _noteLastMessage(message);
    final seen = _visible == uuid && _foreground;
    if (!known && !message.author.isCustomer && !seen) {
      _putConversation(
        conversation(uuid)!.copyWith(unreadCount: current.unreadCount + 1),
      );
    }
    _changed();
    if (thread != null && message.attachments.any((file) => file.url.isEmpty)) {
      unawaited(_quietly(() => openConversation(uuid)));
    } else if (seen && !message.author.isCustomer) {
      unawaited(markSeen(uuid));
    }
  }

  Future<void> _refreshQuietly() => _quietly(() async {
    await refresh(settings: false);
    final visible = _visible;
    // Other threads are read again when they are opened.
    _threads.removeWhere(
      (uuid, messages) =>
          uuid != visible &&
          messages.every((item) => item.delivery == LibredeskDelivery.sent),
    );
    if (visible != null) await openConversation(visible);
  });

  /// Background work: the next event or the next opening tries again.
  static Future<void> _quietly(Future<void> Function() work) async {
    try {
      await work();
    } on LibredeskException {
      return;
    }
  }

  // ------------------------------------------------------------------ helpers

  /// Runs [call] with the session token when there is one, or with none for
  /// a visitor the server does not know yet.
  Future<T> _optionallyAuthorized<T>(Future<T> Function(String? token) call) =>
      _session == null && _identity == LibredeskIdentity.visitor
      ? call(null)
      : _authorized(call);

  void _noteHours(String uuid, LibredeskThread thread) {
    if (thread.businessHoursId == null &&
        thread.workingHoursUtcOffset == null) {
      return;
    }
    _hours[uuid] = (
      id: thread.businessHoursId,
      offset: thread.workingHoursUtcOffset,
    );
  }

  /// Runs [call] with the session token, once more after a renewal when the
  /// server refuses it.
  Future<T> _authorized<T>(Future<T> Function(String token) call) async {
    final epoch = _epoch;
    final token = _session?.token ?? await _renew();
    _ensure(epoch);
    try {
      return await call(token);
    } on LibredeskException catch (error) {
      if (error.kind != LibredeskErrorKind.unauthorized) rethrow;
      _ensure(epoch);
      // Another call may have renewed it meanwhile.
      final current = _session?.token;
      final next = current != null && current != token
          ? current
          : await _renew();
      _ensure(epoch);
      return call(next);
    }
  }

  /// A new session token. Concurrent callers share one renewal.
  Future<String> _renew({bool preferCurrentJwt = false}) {
    final running = _renewing;
    if (running != null) return running;
    final renewal = _exchange(preferCurrentJwt: preferCurrentJwt);
    _renewing = renewal;
    void done() {
      if (identical(_renewing, renewal)) _renewing = null;
    }

    unawaited(renewal.then((_) => done(), onError: (_) => done()));
    return renewal;
  }

  Future<String> _exchange({required bool preferCurrentJwt}) async {
    final epoch = _epoch;
    if (_identity != LibredeskIdentity.user) {
      if (_identity == LibredeskIdentity.visitor && _session != null) {
        // A visitor's session cannot be renewed: they start over.
        await _startOverAsVisitor();
      }
      throw const LibredeskException(LibredeskErrorKind.unauthorized);
    }
    final current = _jwt;
    LibredeskException? refused;
    if (current != null && (preferCurrentJwt || _jwtProvider == null)) {
      try {
        return await _openSession(current, epoch);
      } on LibredeskException catch (error) {
        if (error.kind != LibredeskErrorKind.unauthorized) rethrow;
        refused = error;
      }
    }
    final fresh = await _provideJwt();
    _ensure(epoch);
    if (fresh == null || fresh == current && refused != null) {
      throw refused ??
          const LibredeskException(LibredeskErrorKind.unauthorized);
    }
    _jwt = fresh;
    return _openSession(fresh, epoch);
  }

  /// Drops a visitor session the server no longer knows.
  Future<void> _startOverAsVisitor() async {
    _reset();
    _identity = LibredeskIdentity.visitor;
    await _store.delete();
  }

  Future<String> _openSession(String jwt, int epoch) async {
    final session = await client.exchange(jwt);
    _ensure(epoch);
    _session = session;
    return session.token;
  }

  /// A fresh user token from the app. Concurrent callers share one request.
  Future<String?> _provideJwt() {
    final running = _providing;
    if (running != null) return running;
    final request = _askForJwt();
    _providing = request;
    void done() {
      if (identical(_providing, request)) _providing = null;
    }

    unawaited(request.then((_) => done(), onError: (_) => done()));
    return request;
  }

  Future<String?> _askForJwt() async {
    final provider = _jwtProvider;
    if (provider == null) return null;
    try {
      final jwt = await provider();
      return jwt == null || jwt.isEmpty ? null : jwt;
    } catch (error) {
      // The app's own code: whatever it throws means "no token now".
      throw LibredeskException(
        LibredeskErrorKind.network,
        message: 'The user token provider failed: $error',
      );
    }
  }

  void _ensure(int epoch) {
    if (epoch != _epoch) {
      throw const LibredeskException(
        LibredeskErrorKind.unauthorized,
        message: 'The customer changed meanwhile',
      );
    }
  }

  void _replace(String uuid, String oldId, LibredeskMessage message) {
    final thread = _threads[uuid];
    if (thread == null) return;
    _threads[uuid] = [
      for (final item in thread)
        // The live update may have brought the same message already.
        if (item.uuid == oldId)
          message
        else if (item.uuid != message.uuid)
          item,
    ];
    _changed();
  }

  void _noteLastMessage(LibredeskMessage message) {
    final current = conversation(message.conversationUuid);
    if (current == null) return;
    _putConversation(
      current.copyWith(
        lastMessage: switch (message) {
          LibredeskMessage(:final textContent) when textContent.isNotEmpty =>
            textContent,
          LibredeskMessage(isHtml: false, :final content)
              when content.isNotEmpty =>
            content,
          _ => message.attachments.map((file) => file.name).join(', '),
        },
        lastMessageAt: message.createdAt,
        lastAuthor: message.author,
      ),
    );
  }

  void _putConversation(LibredeskConversation conversation) {
    _conversations = [
      conversation,
      for (final item in _conversations)
        if (item.uuid != conversation.uuid) item,
    ]..sort((a, b) => b.activityAt.compareTo(a.activityAt));
  }

  void _changed() {
    if (_disposed) return;
    _updateRealtime();
    if (unreadConversationCount != _lastUnread) {
      _lastUnread = unreadConversationCount;
      _unread.add(_lastUnread);
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _reset();
    _disposed = true;
    _realtime.stop();
    unawaited(_subscription.cancel());
    unawaited(_realtime.dispose());
    unawaited(_unread.close());
    client.close();
    super.dispose();
  }
}
