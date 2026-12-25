import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

import 'campaign_models.dart';
import 'help_models.dart';
import 'json.dart';
import 'libredesk_exception.dart';
import 'models.dart';

/// This SDK's version, sent in the `User-Agent`.
const libredeskSdkVersion = '0.2.0'; // x-release-please-version

/// Who gave the phone its push token, and so who Libredesk sends through.
enum LibredeskPushService {
  /// Firebase, for Android and iOS.
  firebase('fcm'),

  /// Apple directly, for an iOS app without Firebase.
  apple('apns');

  const LibredeskPushService(this.platform);

  /// Its name on the server.
  final String platform;
}

/// Libredesk's live chat HTTP API ("Widget API"), one method per route.
///
/// It keeps no state: every call takes the session token it needs.
class LibredeskClient {
  /// Talks to the Libredesk at [baseUrl], for the live chat inbox [inboxId].
  LibredeskClient({
    required this.baseUrl,
    required this.inboxId,
    http.Client? httpClient,
    String? userAgent,
    this.timeout = const Duration(seconds: 30),
  }) : _http = httpClient ?? http.Client(),
       _userAgent = userAgent ?? 'libredesk_flutter/$libredeskSdkVersion';

  /// Where Libredesk is. A path is kept, so a reverse proxy works.
  final Uri baseUrl;

  /// The live chat inbox's UUID.
  final String inboxId;

  /// How long a call may take. An upload gets four times as long.
  final Duration timeout;

  final http.Client _http;
  final String _userAgent;

  /// [reference] as an absolute address: the server sends files and pictures
  /// relative to itself or absolute.
  Uri? resolve(String reference) {
    if (reference.isEmpty) return null;
    final uri = Uri.tryParse(reference);
    if (uri == null || uri.hasScheme) return uri;
    if (uri.hasAuthority) return uri.replace(scheme: baseUrl.scheme);
    return _url(uri.path).replace(query: uri.hasQuery ? uri.query : null);
  }

  /// The live updates address.
  Uri get realtimeUrl => _url(
    '/widget/ws',
  ).replace(scheme: baseUrl.scheme == 'http' ? 'ws' : 'wss');

  /// The inbox's public settings.
  Future<LibredeskSettings> settings() async =>
      LibredeskSettings.fromJson(await _get('/chat/settings', null));

  /// Opens a session from a user token signed by your server.
  Future<LibredeskSession> exchange(String jwt) async =>
      LibredeskSession.fromJson(
        await _post('/chat/auth/exchange', null, {'jwt': jwt}),
      );

  /// The customer's conversations, most recent first.
  ///
  /// [visitorToken] hands over what the customer wrote before signing in.
  Future<List<LibredeskConversation>> conversations(
    String token, {
    String? visitorToken,
  }) async {
    final data = await _send(
      _request('GET', '/chat/conversations', token)
        ..headers.addAll({'X-Libredesk-Visitor-Token': ?visitorToken}),
    );
    return [
      for (final item in asObjects(data, 'conversations'))
        LibredeskConversation.fromJson(item),
    ]..sort((a, b) => b.activityAt.compareTo(a.activityAt));
  }

  /// One conversation and its messages.
  Future<LibredeskThread> conversation(String token, String uuid) async =>
      LibredeskThread.fromJson(await _get('/chat/conversations/$uuid', token));

  /// Starts a conversation. Without a [token] the server creates a visitor
  /// and returns their session too.
  ///
  /// [formData] is the pre-chat form's answers. With a [campaignDeliveryId]
  /// and its [browserKey], the message replies to a proactive message.
  Future<(LibredeskThread, LibredeskSession?)> startConversation(
    String? token,
    String message, {
    Map<String, Object>? formData,
    String? campaignDeliveryId,
    String? browserKey,
  }) async {
    final data = await _post('/chat/conversations/init', token, {
      'message': message,
      if (formData != null && formData.isNotEmpty) 'form_data': formData,
      if (campaignDeliveryId != null) ...{
        'delivery_id': campaignDeliveryId,
        'browser_key': browserKey,
      },
    });
    return (
      LibredeskThread.fromJson(data),
      data['session_token'] == null ? null : LibredeskSession.fromJson(data),
    );
  }

  /// Sends a text message.
  Future<LibredeskMessage> sendMessage(
    String token,
    String uuid,
    String message,
  ) async => LibredeskMessage.fromJson(
    await _post('/chat/conversations/$uuid/message', token, {
      'message': message,
    }),
  );

  /// Sends a file, as a message of its own.
  Future<LibredeskMessage> sendFile(
    String token,
    String uuid,
    LibredeskFile file,
  ) async {
    final request =
        http.MultipartRequest('POST', _url('/api/v1/widget/media/upload'))
          ..headers.addAll(_headers(token))
          ..fields['conversation_uuid'] = uuid
          ..files.add(
            http.MultipartFile.fromBytes(
              'files',
              file.bytes,
              filename: file.name,
              contentType: _mediaType(file.contentType),
            ),
          );
    return LibredeskMessage.fromJson(
      asObject(await _send(request, timeout: timeout * 4), 'message'),
    );
  }

  /// Sends the handoff form's answers: the AI assistant then passes the
  /// conversation to a person.
  Future<void> submitHandoffForm(
    String token,
    String uuid,
    Map<String, Object> formData,
  ) => _postAny('/chat/conversations/$uuid/handoff-form', token, {
    'form_data': formData,
  });

  /// Answers a satisfaction survey: a [rating] from 1 to 5 (0 for none)
  /// and/or [feedback]; at least one of them.
  Future<void> answerSurvey(
    String surveyUuid, {
    int rating = 0,
    String feedback = '',
  }) {
    assert(rating >= 0 && rating <= 5, 'A rating is 0 to 5.');
    assert(rating > 0 || feedback.trim().isNotEmpty, 'Nothing to send.');
    // Not a chat route: Libredesk's public survey route, the web widget's.
    return _send(
      http.Request('POST', _url('/api/v1/csat/$surveyUuid/response'))
        ..headers.addAll(_headers(null))
        ..headers['Content-Type'] = 'application/json'
        ..body = jsonEncode({'rating': rating, 'feedback': feedback.trim()}),
    );
  }

  /// A conversation's transcript, as plain text.
  Future<LibredeskTranscript> transcript(String token, String uuid) async {
    final response = await _raw(
      _request('GET', '/chat/conversations/$uuid/transcript', token)
        ..headers['Accept'] = 'text/plain',
    );
    final disposition = response.headers['content-disposition'] ?? '';
    final name = RegExp(
      r'filename="?([^";]+)"?',
    ).firstMatch(disposition)?.group(1);
    return LibredeskTranscript(
      conversationUuid: uuid,
      fileName: name ?? 'transcript-$uuid.txt',
      bytes: response.bodyBytes,
    );
  }

  /// The help center for this customer, or null when the inbox shows them
  /// none. [token] says who they are; a visitor without a session has none.
  Future<LibredeskHelpCenter?> help({
    String? token,
    String? locale,
    String? fallbackLocale,
  }) async {
    final data = await _send(
      _request('GET', '/chat/help', token, {
        'locale': ?locale,
        'fallback_locale': ?fallbackLocale,
      }),
    );
    return data == null
        ? null
        : LibredeskHelpCenter.fromJson(asObject(data, 'help'));
  }

  /// The articles matching [query].
  Future<List<LibredeskArticle>> searchHelp(
    String query, {
    String? token,
    String? locale,
  }) async {
    final data = await _send(
      _request('GET', '/chat/help/search', token, {
        'q': query,
        'locale': ?locale,
      }),
    );
    return [
      for (final item in asObjects(data, 'articles'))
        LibredeskArticle.fromJson(item),
    ];
  }

  /// One article, with its text.
  Future<LibredeskArticle> article(
    String slug, {
    String? token,
    String? locale,
  }) async => LibredeskArticle.fromJson(
    asObject(
      await _send(
        _request(
          'GET',
          '/chat/help/articles/${Uri.encodeComponent(slug)}',
          token,
          {'locale': ?locale},
        ),
      ),
      'article',
    ),
  );

  /// The proactive message to show now, or null.
  Future<LibredeskCampaignDelivery?> nextCampaign(
    String? token,
    LibredeskCampaignContext context,
  ) async {
    final data = await _send(
      _request('POST', '/chat/campaigns/next', token)
        ..headers['Content-Type'] = 'application/json'
        ..body = jsonEncode(context.toJson()),
    );
    return data == null
        ? null
        : LibredeskCampaignDelivery.fromJson(asObject(data, 'delivery'));
  }

  /// Says what the customer did with a proactive message.
  Future<void> campaignEvent(
    String? token, {
    required String deliveryId,
    required String browserKey,
    required LibredeskCampaignEvent event,
  }) => _postAny('/chat/campaigns/event', token, {
    'delivery_id': deliveryId,
    'browser_key': browserKey,
    'event': event.name,
  });

  /// Sends the customer's pushes to the phone with this [device] token, given
  /// by [service]. A phone receives for one customer at a time: the last one
  /// saved.
  Future<void> registerPushDevice(
    String token,
    String device, {
    LibredeskPushService service = LibredeskPushService.firebase,
  }) => _postAny('/chat/push-devices', token, {
    'platform': service.platform,
    'token': device,
  });

  /// Stops the pushes to that phone. It needs no session: a customer may sign
  /// out after theirs has expired.
  Future<void> unregisterPushDevice(String device) => _send(
    _request('DELETE', '/chat/push-devices', null)
      ..headers['Content-Type'] = 'application/json'
      ..body = jsonEncode({'token': device}),
  );

  /// Marks everything in the conversation as seen by the customer.
  Future<void> markSeen(String token, String uuid) => _send(
    _request('POST', '/chat/conversations/$uuid/update-last-seen', token),
  );

  /// Closes the connections.
  void close() => _http.close();

  static http.MediaType _mediaType(String value) {
    try {
      return http.MediaType.parse(value);
    } on FormatException {
      return http.MediaType('application', 'octet-stream');
    }
  }

  Uri _url(String path) {
    final prefix = baseUrl.path.endsWith('/')
        ? baseUrl.path.substring(0, baseUrl.path.length - 1)
        : baseUrl.path;
    return Uri(
      scheme: baseUrl.scheme,
      host: baseUrl.host,
      port: baseUrl.hasPort ? baseUrl.port : null,
      path: '$prefix$path',
    );
  }

  Map<String, String> _headers(String? token) => {
    'Accept': 'application/json',
    'X-Libredesk-Inbox-ID': inboxId,
    // A browser sends its own and refuses this one.
    if (!kIsWeb) 'User-Agent': _userAgent,
    if (token != null) 'Authorization': 'Bearer $token',
  };

  http.Request _request(
    String method,
    String path,
    String? token, [
    Map<String, String>? query,
  ]) {
    final url = _url('/api/v1/widget$path');
    return http.Request(
      method,
      query == null || query.isEmpty
          ? url
          : url.replace(queryParameters: query),
    )..headers.addAll(_headers(token));
  }

  Future<Json> _get(String path, String? token) async =>
      asObject(await _send(_request('GET', path, token)), 'answer');

  Future<Json> _post(String path, String? token, Json body) async =>
      asObject(await _postAny(path, token, body), 'answer');

  /// Posts [body] and returns `data`, whatever it is (often `true`).
  Future<Object?> _postAny(String path, String? token, Json body) => _send(
    _request('POST', path, token)
      ..headers['Content-Type'] = 'application/json'
      ..body = jsonEncode(body),
  );

  /// Sends [request] and returns the envelope's `data`.
  Future<Object?> _send(http.BaseRequest request, {Duration? timeout}) async {
    final response = await _raw(request, timeout: timeout);
    return asObject(_decode(response), 'answer')['data'];
  }

  /// Sends [request] and returns a successful answer as it is.
  Future<http.Response> _raw(
    http.BaseRequest request, {
    Duration? timeout,
  }) async {
    final http.Response response;
    try {
      response = await _http
          .send(request)
          .then(http.Response.fromStream)
          .timeout(timeout ?? this.timeout);
    } on TimeoutException {
      throw const LibredeskException(LibredeskErrorKind.network);
    } on Exception catch (error) {
      // SocketException, ClientException, HandshakeException: no answer.
      throw LibredeskException(LibredeskErrorKind.network, message: '$error');
    }
    final status = response.statusCode;
    if (status < 200 || status >= 300) {
      final body = _decode(response);
      throw LibredeskException(
        _kind(status),
        statusCode: status,
        message: body is Json ? body.string('message') : null,
      );
    }
    return response;
  }

  static Object? _decode(http.Response response) {
    try {
      return jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      return null;
    }
  }

  static LibredeskErrorKind _kind(int status) => switch (status) {
    401 => LibredeskErrorKind.unauthorized,
    403 => LibredeskErrorKind.forbidden,
    413 => LibredeskErrorKind.fileTooLarge,
    429 => LibredeskErrorKind.rateLimited,
    >= 500 => LibredeskErrorKind.server,
    _ => LibredeskErrorKind.invalidRequest,
  };
}
