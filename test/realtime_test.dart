import 'dart:async';
import 'dart:math';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:libredesk_flutter/src/api/libredesk_realtime.dart';

import 'fake_libredesk.dart';

void main() {
  late FakeLibredesk server;
  late List<LibredeskEvent> events;
  late List<bool> renewals;

  setUp(() {
    server = FakeLibredesk()..sessions.add('good');
    events = [];
    renewals = [];
  });

  LibredeskRealtime realtime({String? Function(bool renew)? token}) {
    final result = LibredeskRealtime(
      url: Uri.parse('wss://support.example.com/widget/ws'),
      inboxId: FakeLibredesk.inbox,
      connector: server.connect,
      random: Random(1),
      token: ({required renew}) async {
        renewals.add(renew);
        return token == null ? 'good' : token(renew);
      },
    );
    result.events.listen(events.add);
    return result;
  }

  test('joins with the session, then pings before the server gives up', () {
    fakeAsync((time) {
      final live = realtime()..start();
      time.flushMicrotasks();
      final socket = server.sockets.single;
      expect(socket.received.single, {
        'type': 'join',
        'token': 'good',
        'data': {'inbox_id': FakeLibredesk.inbox},
      });
      expect(live.isConnected, isTrue);
      expect(events.single, isA<LibredeskConnected>());
      time.elapse(const Duration(minutes: 2));
      expect(socket.received.where((f) => f['type'] == 'ping').length, 15);
      expect(server.sockets, hasLength(1));
      live.stop();
      time.flushMicrotasks();
      expect(socket.closed, isTrue);
      expect(time.pendingTimers, isEmpty);
    });
  });

  test('comes back after a drop, waiting longer each time', () {
    fakeAsync((time) {
      server.sessions.clear();
      final live = realtime(token: (_) => 'bad')..start();
      time.elapse(const Duration(minutes: 10));
      // 1+2+4+8+16+32+60+60… seconds: a handful, not hundreds.
      expect(server.sockets.length, inInclusiveRange(10, 17));
      live.stop();
      time.elapse(const Duration(minutes: 10));
      expect(time.pendingTimers, isEmpty);
    });
  });

  test('asks for a new session after a refused one', () {
    fakeAsync((time) {
      final live = realtime(token: (renew) => renew ? 'good' : 'old')..start();
      time.elapse(const Duration(seconds: 3));
      expect(renewals, [false, true]);
      expect(live.isConnected, isTrue);
      live.stop();
    });
  });

  test('a plain drop keeps the session', () {
    fakeAsync((time) {
      final live = realtime()..start();
      time.flushMicrotasks();
      unawaited(server.sockets.single.drop());
      time.elapse(const Duration(seconds: 3));
      expect(renewals, [false, false]);
      expect(events, hasLength(2));
      live.stop();
    });
  });

  test('notices a connection that died without a word', () {
    fakeAsync((time) {
      final live = realtime()..start();
      time.flushMicrotasks();
      server.sockets.single.mute = true;
      time.elapse(const Duration(seconds: 25));
      expect(server.sockets.length, 2);
      live.stop();
    });
  });

  test('stops for good without a session', () {
    fakeAsync((time) {
      realtime(token: (_) => null).start();
      time.elapse(const Duration(minutes: 5));
      expect(server.sockets, isEmpty);
      expect(time.pendingTimers, isEmpty);
    });
  });

  test('an event it does not know breaks nothing', () {
    fakeAsync((time) {
      final live = realtime()..start();
      time.flushMicrotasks();
      server.sockets.single
        ..pushRaw('not json')
        ..pushRaw('[1]')
        ..pushRaw([1, 2])
        ..push('new_message', {'uuid': 3})
        ..push('something_new', {})
        ..push('typing', {'conversation_uuid': 'c', 'is_typing': true});
      time.flushMicrotasks();
      expect(events.last, isA<LibredeskTyping>());
      expect(events, hasLength(2));
      expect(live.isConnected, isTrue);
      live.stop();
    });
  });
}
