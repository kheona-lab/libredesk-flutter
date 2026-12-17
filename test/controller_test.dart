import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:libredesk_flutter/libredesk_flutter.dart';

import 'fake_libredesk.dart';

Matcher failsWith(LibredeskErrorKind kind) => throwsA(
  isA<LibredeskException>().having((error) => error.kind, 'kind', kind),
);

/// Lets every pending answer and event through.
Future<void> settle() => pumpEventQueue(times: 50);

void main() {
  late FakeLibredesk server;
  late LibredeskController controller;

  setUp(() {
    server = FakeLibredesk();
    controller = server.controller();
    addTearDown(() => controller.dispose());
  });

  Future<void> signIn([String jwt = 'jwt-1']) async {
    controller.setUserJwt(jwt);
    await controller.loginIdentifiedUser();
    await settle();
  }

  group('identity', () {
    test('signs in and reads the conversations', () async {
      server.addConversation(unread: 2);
      await signIn();
      expect(controller.identity, LibredeskIdentity.user);
      expect(controller.user?.firstName, 'Sam');
      expect(controller.conversations, hasLength(1));
      expect(controller.unreadConversationCount, 1);
    });

    test('without a user token, nobody is signed in', () async {
      await expectLater(
        controller.loginIdentifiedUser(),
        failsWith(LibredeskErrorKind.unauthorized),
      );
      expect(controller.identity, LibredeskIdentity.none);
    });

    test('asks the provider when the first token has expired', () async {
      controller.setUserJwtProvider(() => 'jwt-2');
      await signIn('expired');
      expect(controller.identity, LibredeskIdentity.user);
    });

    test('a refused token signs nobody in', () async {
      controller
        ..setUserJwt('expired')
        ..setUserJwtProvider(() => null);
      await expectLater(
        controller.loginIdentifiedUser(),
        failsWith(LibredeskErrorKind.unauthorized),
      );
      expect(controller.identity, LibredeskIdentity.none);
    });

    test('offline, the sign-in finishes at the next refresh', () async {
      server
        ..addConversation()
        ..offline = true;
      controller.setUserJwt('jwt-1');
      await expectLater(
        controller.loginIdentifiedUser(),
        failsWith(LibredeskErrorKind.network),
      );
      server.offline = false;
      await controller.refresh();
      expect(controller.conversations, hasLength(1));
    });

    test('a provider that throws is a failure like another', () async {
      controller.setUserJwtProvider(() => throw StateError('backend down'));
      await expectLater(
        controller.loginIdentifiedUser(),
        failsWith(LibredeskErrorKind.network),
      );
    });

    test('an expired session is renewed once, and the call goes on', () async {
      var asked = 0;
      controller.setUserJwtProvider(() {
        asked++;
        return 'jwt-2';
      });
      final uuid = '${server.addConversation()['uuid']}';
      await signIn();
      server.sessions.clear();
      // Together: they must share one renewal.
      await Future.wait([
        controller.refresh(),
        controller.openConversation(uuid),
        controller.markSeen(uuid),
      ]);
      expect(asked, 1);
      expect(controller.messages(uuid), isEmpty);
    });

    test(
      'the messenger opened during the sign-in asks for no other token',
      () async {
        var asked = 0;
        final answer = Completer<String>();
        controller.setUserJwtProvider(() {
          asked++;
          return answer.future;
        });
        final login = controller.loginIdentifiedUser();
        final opening = controller.refresh();
        await settle();
        answer.complete('jwt-1');
        await Future.wait([login, opening]);
        expect(asked, 1);
        expect(
          server.paths.where((path) => path.endsWith('/auth/exchange')),
          hasLength(1),
        );
      },
    );

    test('a logout drops the answers still on their way', () async {
      final uuid = '${server.addConversation()['uuid']}';
      await signIn();
      final gate = server.gates[uuid] = Completer<void>();
      final opening = controller.openConversation(uuid);
      await controller.logout();
      gate.complete();
      await opening;
      expect(controller.conversations, isEmpty);
      expect(controller.messages(uuid), isNull);
      expect(controller.user, isNull);
    });

    test('a sign-in that outlives the logout brings nobody back', () async {
      final gate = server.gates['/auth/exchange'] = Completer<void>();
      controller.setUserJwt('jwt-1');
      final login = controller.loginIdentifiedUser();
      final outcome = expectLater(
        login,
        failsWith(LibredeskErrorKind.unauthorized),
      );
      await settle();
      await controller.logout();
      gate.complete();
      await outcome;
      expect(controller.identity, LibredeskIdentity.none);
      expect(controller.user, isNull);
    });

    test('the next customer starts from nothing', () async {
      final uuid = '${server.addConversation(unread: 1)['uuid']}';
      await signIn();
      await controller.openConversation(uuid);
      server.conversations.clear();
      await signIn('jwt-2');
      expect(controller.conversations, isEmpty);
      expect(controller.messages(uuid), isNull);
      expect(controller.unreadConversationCount, 0);
    });
  });

  group('visitor', () {
    test('has a session from the first message on, and keeps it', () async {
      final store = LibredeskMemorySessionStore();
      controller = server.controller(store: store);
      await controller.loginUnidentifiedUser();
      expect(server.paths, ['/chat/settings']);
      final uuid = await controller.startConversation('Hello');
      expect(controller.messages(uuid)!.single.content, 'Hello');
      expect(await store.read(), isNotNull);

      final later = server.controller(store: store);
      addTearDown(later.dispose);
      await later.loginUnidentifiedUser();
      expect(later.conversations, hasLength(1));
    });

    test('whose saved session has expired starts over', () async {
      final store = LibredeskMemorySessionStore();
      await store.write('gone');
      controller = server.controller(store: store);
      await controller.loginUnidentifiedUser();
      expect(controller.identity, LibredeskIdentity.visitor);
      expect(await store.read(), isNull);
      await controller.startConversation('Hello again');
      expect(controller.conversations, hasLength(1));
    });

    test('who signs in brings their conversation along, once', () async {
      final store = LibredeskMemorySessionStore();
      controller = server.controller(store: store);
      await controller.loginUnidentifiedUser();
      await controller.startConversation('Hello');
      final visitor = await store.read();
      server.requests.clear();
      await signIn();
      await controller.refresh();
      final sent = [
        for (final request in server.requests)
          ?request.headers['X-Libredesk-Visitor-Token'],
      ];
      expect(sent, [visitor]);
      expect(await store.read(), isNull);
    });

    test('signed out, leaves nothing behind', () async {
      final store = LibredeskMemorySessionStore();
      controller = server.controller(store: store);
      await controller.loginUnidentifiedUser();
      await controller.startConversation('Hello');
      await controller.logout();
      expect(await store.read(), isNull);
    });
  });

  group('messages', () {
    late String uuid;
    setUp(() async {
      uuid = '${server.addConversation()['uuid']}';
      await signIn();
      await controller.openConversation(uuid);
    });

    test('show at once, then as sent', () async {
      final gate = server.gates['/message'] = Completer<void>();
      final sending = controller.sendMessage(uuid, 'Hi');
      expect(
        controller.messages(uuid)!.single.delivery,
        LibredeskDelivery.sending,
      );
      gate.complete();
      await sending;
      final message = controller.messages(uuid)!.single;
      expect(message.delivery, LibredeskDelivery.sent);
      expect(message.uuid, startsWith('message-'));
      expect(controller.conversation(uuid)!.lastMessage, 'Hi');
    });

    test('stay when they fail, and can be sent again', () async {
      server.failures['/message'] = 500;
      await expectLater(
        controller.sendMessage(uuid, 'Hi'),
        failsWith(LibredeskErrorKind.server),
      );
      final failed = controller.messages(uuid)!.single;
      expect(failed.delivery, LibredeskDelivery.failed);
      // Reading the conversation again must not lose it.
      await controller.openConversation(uuid);
      expect(controller.messages(uuid), hasLength(1));
      server.failures.clear();
      await controller.retry(failed);
      expect(
        controller.messages(uuid)!.single.delivery,
        LibredeskDelivery.sent,
      );
    });

    test('are not doubled when the live update comes first', () async {
      final gate = server.gates['/message'] = Completer<void>();
      final sending = controller.sendMessage(uuid, 'Hi');
      gate.complete();
      await sending;
      server.sockets.last.push('new_message', server.messages[uuid]!.first);
      await settle();
      expect(controller.messages(uuid), hasLength(1));
    });

    test('a file shows with its address', () async {
      await controller.sendFile(
        uuid,
        LibredeskFile(name: 'proof.pdf', bytes: Uint8List(3)),
      );
      final file = controller.messages(uuid)!.single.attachments.single;
      expect(file.url, '/uploads/file-1?sig=abc');
    });

    test('over the limit are counted in bytes, as the server does', () {
      expect(LibredeskController.isTooLong('a' * 10000), isFalse);
      expect(LibredeskController.isTooLong('é' * 5001), isTrue);
    });
  });

  group('live updates', () {
    late String uuid;
    late List<int> unread;
    setUp(() async {
      uuid = '${server.addConversation()['uuid']}';
      unread = [];
      controller.unreadStream.listen(unread.add);
      await signIn();
    });

    void agentSays(String text) {
      final message = server.agentMessage(uuid, text);
      server.messages[uuid]!.insert(0, message);
      server.conversations[uuid]!['unread_message_count'] = 1;
      server.sockets.last.push('new_message', message);
    }

    test('count a reply as unread while nobody reads it', () async {
      agentSays('<p>Done</p>');
      await settle();
      expect(controller.conversation(uuid)!.unreadCount, 1);
      expect(controller.conversation(uuid)!.lastMessage, 'Done');
      expect(unread, [1]);
      await controller.openConversation(uuid);
      controller.enterConversation(uuid);
      await settle();
      expect(unread, [1, 0]);
    });

    test('mark a reply as seen when it is on screen', () async {
      await controller.openConversation(uuid);
      controller.enterConversation(uuid);
      server.requests.clear();
      agentSays('<p>Done</p>');
      await settle();
      expect(controller.messages(uuid), hasLength(1));
      expect(controller.unreadConversationCount, 0);
      expect(server.paths, contains(endsWith('/update-last-seen')));
    });

    test('leaving a conversation does not hide the one opened after', () async {
      final other = '${server.addConversation()['uuid']}';
      await controller.refresh();
      controller
        ..enterConversation(other)
        ..enterConversation(uuid)
        ..leaveConversation(other);
      agentSays('<p>Done</p>');
      await settle();
      expect(controller.unreadConversationCount, 0);
    });

    test('show an agent typing until their message comes', () async {
      server.sockets.last.push('typing', {
        'conversation_uuid': uuid,
        'is_typing': true,
      });
      await settle();
      expect(controller.isAgentTyping(uuid), isTrue);
      agentSays('<p>Done</p>');
      await settle();
      expect(controller.isAgentTyping(uuid), isFalse);
    });

    test('close a conversation', () async {
      server.settings['users'] = FakeLibredesk.audience(closed: true);
      await controller.refresh();
      expect(controller.canReply(uuid), isTrue);
      server.sockets.last.push('conversation_update', {
        'uuid': uuid,
        'status': 'Closed',
      });
      await settle();
      expect(controller.conversation(uuid)!.isClosed, isTrue);
      expect(controller.canReply(uuid), isFalse);
    });

    test('fetch a conversation they do not know', () async {
      final other = '${server.addConversation()['uuid']}';
      server.sockets.last.push(
        'new_message',
        server.agentMessage(other, '<p>Hello</p>'),
      );
      await settle();
      expect(controller.conversation(other), isNotNull);
    });

    test('stop in the background and catch up on return', () async {
      controller.setForeground(false);
      await settle();
      expect(server.sockets.last.closed, isTrue);
      server.conversations[uuid]!['unread_message_count'] = 3;
      controller.setForeground(true);
      await settle();
      expect(server.sockets, hasLength(2));
      expect(controller.conversation(uuid)!.unreadCount, 3);
    });

    test('stop at the logout', () async {
      await controller.logout();
      await settle();
      expect(server.sockets.last.closed, isTrue);
      expect(unread, isEmpty);
    });
  });

  test('no live connection for a customer who never wrote', () async {
    await signIn();
    expect(server.sockets, isEmpty);
    controller.setMessengerOpen(true);
    await settle();
    expect(server.sockets, hasLength(1));
    controller.setMessengerOpen(false);
    await settle();
    expect(server.sockets.single.closed, isTrue);
  });

  test("follows the inbox's rules for a new conversation", () async {
    server.settings['users'] = FakeLibredesk.audience(single: true);
    await signIn();
    expect(controller.canStartConversation, isTrue);
    server.addConversation();
    await controller.refresh();
    expect(controller.canStartConversation, isFalse);
    server.settings['users'] = FakeLibredesk.audience(start: false);
    await controller.refresh();
    expect(controller.canStartConversation, isFalse);
  });
}
