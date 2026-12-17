import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;

import 'json.dart';
import 'libredesk_exception.dart';
import 'models.dart';

/// This SDK's version, sent in the `User-Agent`.
const libredeskSdkVersion = '0.1.0'; // x-release-please-version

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
  Future<(LibredeskThread, LibredeskSession?)> startConversation(
    String? token,
    String message,
  ) async {
    final data = await _post('/chat/conversations/init', token, {
      'message': message,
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

  http.Request _request(String method, String path, String? token) =>
      http.Request(method, _url('/api/v1/widget$path'))
        ..headers.addAll(_headers(token));

  Future<Json> _get(String path, String? token) async =>
      asObject(await _send(_request('GET', path, token)), 'answer');

  Future<Json> _post(String path, String? token, Json body) async => asObject(
    await _send(
      _request('POST', path, token)
        ..headers['Content-Type'] = 'application/json'
        ..body = jsonEncode(body),
    ),
    'answer',
  );

  /// Sends [request] and returns the envelope's `data`.
  Future<Object?> _send(http.BaseRequest request, {Duration? timeout}) async {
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
    Object? body;
    try {
      body = jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      body = null;
    }
    final status = response.statusCode;
    if (status < 200 || status >= 300) {
      throw LibredeskException(
        _kind(status),
        statusCode: status,
        message: body is Json ? body.string('message') : null,
      );
    }
    return asObject(body, 'answer')['data'];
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
