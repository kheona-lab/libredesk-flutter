import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:web_socket_channel/web_socket_channel.dart';

import 'json.dart';
import 'libredesk_exception.dart';
import 'models.dart';

/// Something the server pushed.
sealed class LibredeskEvent {
  const LibredeskEvent();
}

/// The connection is up. Anything missed meanwhile has to be fetched.
class LibredeskConnected extends LibredeskEvent {
  /// Creates the event.
  const LibredeskConnected();
}

/// A message arrived, from an agent or from the customer's other device.
class LibredeskMessageReceived extends LibredeskEvent {
  /// Creates the event.
  const LibredeskMessageReceived(this.message);

  /// The message. Its files may come without an address.
  final LibredeskMessage message;
}

/// An agent started or stopped typing.
class LibredeskTyping extends LibredeskEvent {
  /// Creates the event.
  const LibredeskTyping(this.conversationUuid, {required this.isTyping});

  /// Where.
  final String conversationUuid;

  /// Whether they are typing.
  final bool isTyping;
}

/// Some of a conversation's values changed.
class LibredeskConversationChanged extends LibredeskEvent {
  /// Creates the event.
  const LibredeskConversationChanged(this.conversationUuid, this.changes);

  /// Which conversation.
  final String conversationUuid;

  /// The raw values that changed.
  final Map<String, Object?> changes;
}

/// Opens a WebSocket. Tests replace it.
typedef LibredeskConnector = WebSocketChannel Function(Uri url);

/// Libredesk's live updates: joins, pings, and reconnects until [stop].
class LibredeskRealtime {
  /// Creates a stopped connection.
  ///
  /// [token] gives the session token for each attempt; `renew` is true after
  /// the server refused the last one.
  LibredeskRealtime({
    required this.url,
    required this.inboxId,
    required this.token,
    LibredeskConnector? connector,
    Random? random,
  }) : _connect = connector ?? WebSocketChannel.connect,
       _random = random ?? Random();

  /// The server drops a connection that is silent for 20 seconds.
  static const pingInterval = Duration(seconds: 8);

  /// Without an answer for this long, the connection is taken as lost.
  static const silenceLimit = Duration(seconds: 20);

  /// The longest wait between two attempts.
  static const maxBackoff = Duration(seconds: 60);

  /// The address to connect to.
  final Uri url;

  /// The live chat inbox's UUID.
  final String inboxId;

  /// The session token for the next attempt.
  final Future<String?> Function({required bool renew}) token;

  final LibredeskConnector _connect;
  final Random _random;
  final _events = StreamController<LibredeskEvent>.broadcast();

  WebSocketChannel? _channel;
  StreamSubscription<Object?>? _subscription;
  Timer? _ping;
  Timer? _silence;
  Timer? _retry;
  bool _running = false;
  bool _joined = false;
  bool _renew = false;
  int _failures = 0;
  // Changes at every start, stop and drop, so a slow attempt knows it is stale.
  int _attempt = 0;

  /// What the server pushes.
  Stream<LibredeskEvent> get events => _events.stream;

  /// Whether the server accepted the connection.
  bool get isConnected => _joined;

  /// Connects, and stays connected.
  void start() {
    if (_running) return;
    _running = true;
    _failures = 0;
    unawaited(_open());
  }

  /// Disconnects.
  void stop() {
    _running = false;
    _close();
  }

  /// Disconnects for good.
  Future<void> dispose() {
    stop();
    return _events.close();
  }

  /// Tells agents whether the customer is typing. Dropped when offline.
  void sendTyping(String conversationUuid, {required bool isTyping}) {
    if (!_joined) return;
    _write({
      'type': 'typing',
      'data': {'conversation_uuid': conversationUuid, 'is_typing': isTyping},
    });
  }

  Future<void> _open() async {
    final attempt = ++_attempt;
    try {
      final renew = _renew;
      _renew = false;
      final sessionToken = await token(renew: renew);
      if (attempt != _attempt) return;
      if (sessionToken == null) return stop();
      final channel = _connect(url);
      _channel = channel;
      _watchSilence();
      _subscription = channel.stream.listen(
        _onData,
        onError: (Object _) => _drop(),
        onDone: _drop,
        cancelOnError: true,
      );
      await channel.ready;
      if (attempt != _attempt) return;
      _write({
        'type': 'join',
        'token': sessionToken,
        'data': {'inbox_id': inboxId},
      });
    } on Exception {
      if (attempt == _attempt) _drop();
    }
  }

  void _onData(Object? data) {
    if (data is! String) return;
    _watchSilence();
    try {
      final frame = asObject(jsonDecode(data), 'event');
      final payload = frame.object('data');
      switch (frame.string('type')) {
        case 'joined':
          _joined = true;
          _failures = 0;
          _ping = Timer.periodic(pingInterval, (_) => _write({'type': 'ping'}));
          _events.add(const LibredeskConnected());
        case 'new_message':
          _events.add(
            LibredeskMessageReceived(LibredeskMessage.fromJson(payload)),
          );
        case 'typing':
          _events.add(
            LibredeskTyping(
              payload.requiredString('conversation_uuid'),
              isTyping: payload.boolean('is_typing'),
            ),
          );
        case 'conversation_update':
          _events.add(
            LibredeskConversationChanged(
              payload.requiredString('uuid'),
              payload,
            ),
          );
        case 'error' when !_joined:
          // The join was refused: the session has most likely expired.
          _renew = true;
          _drop();
      }
    } on FormatException {
      return; // Not JSON: nothing this SDK knows.
    } on LibredeskException {
      return; // An event in a shape this SDK does not know.
    }
  }

  void _watchSilence() {
    _silence?.cancel();
    _silence = Timer(silenceLimit, _drop);
  }

  void _write(Json frame) => _channel?.sink.add(jsonEncode(frame));

  /// Closes, then tries again after 1, 2, 4… seconds, up to [maxBackoff].
  void _drop() {
    _close();
    if (!_running) return;
    final seconds = min(1 << min(_failures++, 6), maxBackoff.inSeconds);
    // Up to a quarter more, so many apps do not return at the same instant.
    final wait = Duration(
      milliseconds: seconds * 1000 + _random.nextInt(seconds * 250),
    );
    _retry = Timer(wait, () => unawaited(_open()));
  }

  void _close() {
    _attempt++;
    _joined = false;
    _ping?.cancel();
    _silence?.cancel();
    _retry?.cancel();
    unawaited(_subscription?.cancel());
    _subscription = null;
    final channel = _channel;
    _channel = null;
    if (channel != null) {
      // Closing a connection that never opened reports the same failure again.
      unawaited(channel.ready.then((_) {}, onError: (_) {}));
      unawaited(channel.sink.close().then((_) {}, onError: (_) {}));
    }
  }
}
