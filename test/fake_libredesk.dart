import 'dart:async';
import 'dart:convert';

import 'package:async/async.dart' show DelegatingStreamSink;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:libredesk_flutter/libredesk_flutter.dart';
import 'package:stream_channel/stream_channel.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// A Libredesk in memory: the routes the SDK uses, answering in the shapes a
/// real 2.10 server sends (see tool/live_test.dart, which checks the same SDK
/// against one).
class FakeLibredesk {
  static const inbox = '11111111-1111-4111-8111-111111111111';

  final requests = <http.BaseRequest>[];
  final sockets = <FakeSocket>[];
  final conversations = <String, Map<String, Object?>>{};
  final messages = <String, List<Map<String, Object?>>>{};

  /// User token -> accepted. Session tokens are `session-<n>`.
  final acceptedJwts = <String>{'jwt-1', 'jwt-2'};
  final sessions = <String>{};
  Map<String, Object?> settings = {
    'brand_name': 'Example',
    'greeting_message': 'Hello',
    'introduction_message': '',
    'notice_banner': {'enabled': false, 'text': 'hidden'},
    'features': {'file_upload': true},
    'users': _audience(),
    'visitors': _audience(),
  };

  /// The `chat/help` answer; null: the inbox shows no help center.
  Map<String, Object?>? help;

  /// Articles by slug, for `help/articles` and `help/search`.
  final articles = <String, Map<String, Object?>>{};

  /// The next `campaigns/next` answers, in order; none left: null.
  final campaigns = <Map<String, Object?>>[];

  /// Every `campaigns/next` body, `campaigns/event` body, `init` body and
  /// `handoff-form` body received.
  final campaignContexts = <Map<String, Object?>>[];
  final campaignEvents = <Map<String, Object?>>[];
  final initBodies = <Map<String, Object?>>[];
  final handoffForms = <Map<String, Object?>>[];

  /// The session each phone receives pushes for, by the phone's push token.
  final pushDevices = <String, String>{};
  final pushPlatforms = <String, String>{};
  bool pushRefused = false;

  /// Every survey answer received, with its survey's id as `uuid`.
  final surveyAnswers = <Map<String, Object?>>[];

  /// A satisfaction survey message in [conversation], as Libredesk sends it
  /// once the conversation is resolved.
  Map<String, Object?> addSurvey(
    String conversation, {
    String uuid = 'csat-1',
  }) {
    final message = agentMessage(
      conversation,
      'Please rate this conversation',
      author: 'system',
      type: 'text',
    )..['meta'] = {'is_csat': true, 'csat_uuid': uuid};
    messages[conversation]!.insert(0, message);
    return message;
  }

  /// Who asked for help or a campaign: `visitor` without a session, else the
  /// session token.
  final optionalCallers = <String>[];

  /// More keys for a conversation's answer, such as `business_hours_id`.
  final threadExtras = <String, Map<String, Object?>>{};

  /// Set to answer a path (by suffix) with an error status.
  final failures = <String, int>{};

  /// Set to hold the answers of a path (by suffix) until completed.
  final gates = <String, Completer<void>>{};
  bool offline = false;
  int _ids = 0;

  static Map<String, Object?> _audience({
    bool start = true,
    bool single = false,
    bool closed = false,
  }) => {
    'allow_start_conversation': start,
    'prevent_multiple_conversations': single,
    'prevent_reply_to_closed_conversation': closed,
  };

  static Map<String, Object?> audience({
    bool start = true,
    bool single = false,
    bool closed = false,
  }) => _audience(start: start, single: single, closed: closed);

  http.Client get httpClient => MockClient.streaming((request, body) async {
    requests.add(request);
    final bytes = await body.toBytes();
    if (offline) throw http.ClientException('offline', request.url);
    final response = await _answer(request, bytes);
    return http.StreamedResponse(
      Stream.value(response.bodyBytes),
      response.statusCode,
      headers: response.headers,
    );
  });

  LibredeskClient client([String baseUrl = 'https://support.example.com']) =>
      LibredeskClient(
        baseUrl: Uri.parse(baseUrl),
        inboxId: inbox,
        httpClient: httpClient,
      );

  WebSocketChannel connect(Uri url) {
    final socket = FakeSocket(url, accept: (token) => sessions.contains(token));
    sockets.add(socket);
    return socket;
  }

  LibredeskController controller({LibredeskSessionStore? store}) =>
      LibredeskController(
        client: client(),
        connector: connect,
        sessionStore: store,
      );

  Iterable<String> get paths => requests.map(
    (request) => request.url.path.replaceFirst('/api/v1/widget', ''),
  );

  Map<String, Object?> addConversation({
    String status = 'Open',
    int unread = 0,
    String subject = '',
    Map<String, Object?>? assignee,
  }) {
    final uuid = 'conversation-${_ids++}';
    messages[uuid] = [];
    return conversations[uuid] = {
      'uuid': uuid,
      'created_at': '2026-01-01T10:00:00Z',
      'subject': subject,
      'status': status,
      'unread_message_count': unread,
      'last_message': {
        'content': 'Hello',
        'created_at': '2026-01-01T10:00:00Z',
        'author': {'id': 1, 'type': 'contact'},
      },
      'assignee': assignee ?? {'id': 0},
    };
  }

  Map<String, Object?> addMessage(
    String conversation,
    String content, {
    String author = 'contact',
    String type = 'text',
    List<Map<String, Object?>> attachments = const [],
  }) {
    final message = agentMessage(
      conversation,
      content,
      author: author,
      type: type,
      attachments: attachments,
    );
    messages[conversation]!.insert(0, message); // newest first, as the server
    return message;
  }

  Map<String, Object?> agentMessage(
    String conversation,
    String content, {
    String author = 'agent',
    String type = 'html',
    List<Map<String, Object?>> attachments = const [],
  }) {
    final id = _ids++;
    return {
      'id': id,
      'uuid': 'message-$id',
      'conversation_uuid': conversation,
      'created_at': DateTime.utc(2026, 1, 1, 10, id).toIso8601String(),
      'content': content,
      'text_content': content.replaceAll(RegExp('<[^>]+>'), ''),
      'content_type': type,
      'author': {
        'id': author == 'agent' ? 7 : 1,
        'type': author,
        'first_name': author == 'agent' ? 'Ada' : 'Sam',
        'last_name': '',
        'avatar_url': null,
        'email': null,
      },
      'attachments': attachments,
    };
  }

  Future<http.Response> _answer(http.BaseRequest request, List<int> raw) async {
    final path = request.url.path.replaceFirst('/api/v1/widget', '');
    for (final MapEntry(:key, :value) in gates.entries) {
      if (path.endsWith(key)) await value.future;
    }
    for (final MapEntry(:key, :value) in failures.entries) {
      if (path.endsWith(key)) return _error(value);
    }
    if (request.headers['X-Libredesk-Inbox-ID'] != inbox) return _error(400);
    final json = request is http.Request || request is! http.MultipartRequest
        ? raw.isEmpty
              ? const <String, Object?>{}
              : _decode(raw)
        : const <String, Object?>{};

    if (path == '/chat/settings') return _ok(settings);
    // Libredesk's public survey route, outside the chat API.
    final survey = RegExp(r'^/api/v1/csat/([^/]+)/response$').firstMatch(path);
    if (survey != null) {
      final rating = json['rating'];
      final feedback = '${json['feedback'] ?? ''}';
      if (rating is! int || rating < 0 || rating > 5) return _error(400);
      if (rating == 0 && feedback.isEmpty) return _error(400);
      surveyAnswers.add({...json, 'uuid': survey.group(1)});
      return _ok(true);
    }
    if (path == '/chat/auth/exchange') {
      if (!acceptedJwts.contains(json['jwt'])) return _error(401);
      final token = _session();
      return _ok({'session_token': token, 'user': _user(visitor: false)});
    }

    final token = request.headers['Authorization']?.replaceFirst('Bearer ', '');
    if (path.startsWith('/chat/help') || path.startsWith('/chat/campaigns')) {
      if (token != null && !sessions.contains(token)) return _error(401);
      optionalCallers.add(token ?? 'visitor');
      return _optional(path, request.url, json);
    }
    if (path == '/chat/conversations/init') initBodies.add(json);
    if (path == '/chat/conversations/init' && token == null) {
      return _ok({
        ..._start('${json['message']}'),
        'session_token': _session(),
        'user': _user(visitor: true),
      });
    }
    if (path == '/chat/push-devices' && request.method == 'DELETE') {
      pushDevices.remove('${json['token']}');
      return _ok(true);
    }
    if (!sessions.contains(token)) return _error(401);
    if (path == '/chat/push-devices') {
      final device = '${json['token']}';
      if (pushRefused || !{'fcm', 'apns'}.contains(json['platform'])) {
        return _error(400);
      }
      pushPlatforms[device] = '${json['platform']}';
      pushDevices[device] = token!; // why: sessions.contains checked it
      return _ok(true);
    }
    if (path == '/chat/conversations/init') {
      return _ok(_start('${json['message']}'));
    }
    if (path == '/chat/conversations') {
      return _ok(conversations.isEmpty ? null : conversations.values.toList());
    }
    if (path == '/media/upload') {
      final body = utf8.decode(raw, allowMalformed: true);
      final uuid = conversations.keys.firstWhere(body.contains);
      final message = addMessage(
        uuid,
        '',
        attachments: [
          {
            'uuid': 'file-1',
            'name': 'proof.pdf',
            'size': 2000,
            'content_type': 'application/pdf',
            'url': '/uploads/file-1?sig=abc',
          },
        ],
      );
      return _ok({
        ...message,
        'attachments': [
          {'uuid': 'file-1', 'name': 'proof.pdf', 'url': ''},
        ],
      });
    }
    final parts = path.split('/'); // '', chat, conversations, uuid, action
    final uuid = parts[3];
    final conversation = conversations[uuid];
    if (conversation == null) return _error(404);
    switch (parts.elementAtOrNull(4)) {
      case null:
        return _ok({
          'conversation': conversation,
          'messages': messages[uuid],
          ...?threadExtras[uuid],
        });
      case 'message':
        return _ok(addMessage(uuid, '${json['message']}'));
      case 'update-last-seen':
        conversation['unread_message_count'] = 0;
        return _ok(true);
      case 'handoff-form':
        handoffForms.add(json);
        return _ok(true);
      case 'transcript':
        if (settings['features'] case {'transcript': true}) {
          return http.Response.bytes(
            utf8.encode('Conversation $uuid\nSam: Hello'),
            200,
            headers: {
              'content-type': 'text/plain; charset=utf-8',
              'content-disposition': 'attachment; filename=transcript-42.txt',
            },
          );
        }
        return _error(403);
    }
    return _error(404);
  }

  Future<http.Response> _optional(
    String path,
    Uri url,
    Map<String, Object?> json,
  ) async {
    switch (path) {
      case '/chat/help':
        return _ok(help);
      case '/chat/help/search':
        final query = url.queryParameters['q']!.toLowerCase();
        return _ok([
          for (final article in articles.values)
            if ('${article['title']}'.toLowerCase().contains(query))
              {...article, 'content': ''},
        ]);
      case '/chat/campaigns/next':
        campaignContexts.add(json);
        return _ok(campaigns.isEmpty ? null : campaigns.removeAt(0));
      case '/chat/campaigns/event':
        campaignEvents.add(json);
        return _ok(true);
    }
    if (path.startsWith('/chat/help/articles/')) {
      final slug = Uri.decodeComponent(path.split('/').last);
      final article = articles[slug];
      return article == null ? _error(404) : _ok(article);
    }
    return _error(404);
  }

  static Map<String, Object?> _decode(List<int> raw) {
    try {
      return jsonDecode(utf8.decode(raw)) as Map<String, Object?>;
    } on FormatException {
      return const {};
    }
  }

  Map<String, Object?> _start(String text) {
    final conversation = addConversation();
    final uuid = '${conversation['uuid']}';
    addMessage(uuid, text);
    return {'conversation': conversation, 'messages': messages[uuid]};
  }

  String _session() {
    final token = 'session-${_ids++}';
    sessions.add(token);
    return token;
  }

  static Map<String, Object?> _user({required bool visitor}) => {
    'user_id': 1,
    'is_visitor': visitor,
    'first_name': 'Sam',
    'last_name': 'Lee',
  };

  static http.Response _ok(Object? data) => http.Response.bytes(
    utf8.encode(jsonEncode({'status': 'success', 'data': data})),
    200,
  );

  static http.Response _error(int status) => http.Response.bytes(
    utf8.encode(jsonEncode({'status': 'error', 'message': 'refused $status'})),
    status,
  );
}

/// One WebSocket, seen from the server.
class FakeSocket extends StreamChannelMixin<dynamic>
    implements WebSocketChannel {
  FakeSocket(this.url, {required this.accept}) {
    _outgoing.stream.listen((data) {
      final frame = jsonDecode('$data') as Map<String, Object?>;
      received.add(frame);
      if (mute) return;
      switch (frame['type']) {
        case 'join':
          accept('${frame['token']}')
              ? push('joined', {'message': 'hi'})
              : push('error', {'message': 'Failed to join conversation'});
        case 'ping':
          push('pong', null);
      }
    }, onDone: () => closed = true);
  }

  final Uri url;
  final bool Function(String token) accept;
  final received = <Map<String, Object?>>[];
  final _incoming = StreamController<dynamic>();
  final _outgoing = StreamController<dynamic>();
  bool closed = false;

  /// Stops answering, as a connection lost without notice.
  bool mute = false;

  void push(String type, Object? data) {
    if (!_incoming.isClosed) {
      _incoming.add(jsonEncode({'type': type, 'data': data}));
    }
  }

  void pushRaw(Object data) => _incoming.add(data);

  Future<void> drop() => _incoming.close();

  @override
  Future<void> get ready => Future.value();

  @override
  Stream<dynamic> get stream => _incoming.stream;

  @override
  WebSocketSink get sink => _FakeSink(_outgoing.sink);

  @override
  int? get closeCode => null;

  @override
  String? get closeReason => null;

  @override
  String? get protocol => null;
}

class _FakeSink extends DelegatingStreamSink<dynamic> implements WebSocketSink {
  _FakeSink(super.sink);

  @override
  Future<void> close([int? closeCode, String? closeReason]) => super.close();
}
