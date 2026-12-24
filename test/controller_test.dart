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

  group('push token', () {
    String? receiver([String phone = 'phone-1']) => server.pushDevices[phone];

    test('given before the sign-in, is saved with it', () async {
      await controller.setPushToken('phone-1');
      expect(server.pushDevices, isEmpty);
      await signIn();
      expect(receiver(), 'session-0');
    });

    test('given after the sign-in, is saved at once', () async {
      await signIn();
      await controller.setPushToken('phone-1');
      expect(receiver(), 'session-0');
    });

    test('is saved once a visitor has written', () async {
      await controller.loginUnidentifiedUser();
      await controller.setPushToken('phone-1');
      expect(server.pushDevices, isEmpty);
      await controller.startConversation('Hello');
      await settle();
      expect(receiver(), isNotNull);
    });

    test('replaces the previous one', () async {
      await signIn();
      await controller.setPushToken('phone-1');
      await controller.setPushToken('phone-2');
      expect(server.pushDevices.keys, ['phone-2']);
      await controller.setPushToken(null);
      expect(server.pushDevices, isEmpty);
    });

    test('is removed at sign-out, and follows the next customer', () async {
      await controller.setPushToken('phone-1');
      await signIn();
      await controller.logout();
      expect(server.pushDevices, isEmpty);
      await signIn('jwt-2');
      expect(receiver(), 'session-1');
    });

    test('a sign-out works offline', () async {
      await controller.setPushToken('phone-1');
      await signIn();
      server.offline = true;
      await controller.logout();
      expect(controller.identity, LibredeskIdentity.none);
      expect(receiver(), isNotNull);
      server.offline = false;
      await controller.loginUnidentifiedUser();
      await settle();
      expect(server.pushDevices, isEmpty);
    });

    test('is removed at sign-out after the session has expired', () async {
      await controller.setPushToken('phone-1');
      await signIn();
      await settle();
      server.sessions.clear();
      await controller.logout();
      expect(server.pushDevices, isEmpty);
    });

    test('a save still on its way does not outlive the sign-out', () async {
      final gate = server.gates['push-devices'] = Completer();
      await signIn();
      final saving = controller.setPushToken('phone-1');
      unawaited(saving.catchError((Object _) {}));
      await settle();
      final out = controller.logout();
      await settle();
      gate.complete();
      await out;
      await settle();
      expect(server.pushDevices, isEmpty);
    });

    test('a customer who becomes a visitor stops receiving', () async {
      await controller.setPushToken('phone-1');
      await signIn();
      await settle();
      await controller.loginUnidentifiedUser();
      await settle();
      expect(server.pushDevices, isEmpty);
    });

    test(
      'a next customer who cannot be saved still ends the previous one',
      () async {
        await controller.setPushToken('phone-1');
        await signIn();
        await settle();
        server.offline = true;
        await controller.logout();
        server
          ..offline = false
          ..pushRefused = true;
        await signIn();
        await settle();
        expect(server.pushDevices, isEmpty);
      },
    );

    test('goes through Firebase, or straight to Apple when asked', () async {
      await signIn();
      await controller.setPushToken('phone-1');
      await controller.setPushToken(
        'phone-2',
        service: LibredeskPushService.apple,
      );
      expect(server.pushDevices.keys, ['phone-2']);
      expect(server.pushPlatforms, {'phone-1': 'fcm', 'phone-2': 'apns'});
    });

    test('is saved again when only the service changes', () async {
      await signIn();
      await controller.setPushToken('phone-1');
      await controller.setPushToken(
        'phone-1',
        service: LibredeskPushService.apple,
      );
      expect(server.pushPlatforms, {'phone-1': 'apns'});
    });

    test('is saved again after being turned off', () async {
      await signIn();
      await controller.setPushToken('phone-1');
      server.offline = true;
      await controller.setPushToken(null).catchError((Object _) {});
      server.offline = false;
      await controller.setPushToken('phone-1');
      expect(server.pushDevices.keys, ['phone-1']);
    });

    test('is tried again at the next refresh after a failure', () async {
      server.failures['push-devices'] = 500;
      await controller.setPushToken('phone-1');
      await signIn();
      expect(controller.identity, LibredeskIdentity.user);
      server.failures.clear();
      await controller.refresh();
      await settle();
      expect(receiver(), 'session-0');
    });

    test('a refusal is said to the app that gives it', () async {
      server.failures['push-devices'] = 400;
      await signIn();
      await expectLater(
        controller.setPushToken('phone-1'),
        failsWith(LibredeskErrorKind.invalidRequest),
      );
    });
  });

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
  group('audience rules', () {
    test('visitors and identified customers follow their own rules', () async {
      server.settings['users'] = FakeLibredesk.audience(closed: true);
      server.settings['visitors'] = FakeLibredesk.audience(start: false);
      await controller.loginUnidentifiedUser();
      expect(controller.isVisitor, isTrue);
      expect(controller.canStartConversation, isFalse);
      await signIn();
      expect(controller.isVisitor, isFalse);
      expect(controller.canStartConversation, isTrue);
      final uuid = '${server.addConversation(status: 'Closed')['uuid']}';
      await controller.refresh();
      expect(controller.canReply(uuid), isFalse);
    });

    test('nobody signed in can start nothing', () async {
      await controller.loadSettings();
      expect(controller.settings, isNotNull);
      expect(controller.canStartConversation, isFalse);
    });
  });

  group('pre-chat form', () {
    Map<String, Object?> field(String key, {bool isDefault = false}) => {
      'key': key,
      'type': key == 'email' ? 'email' : 'text',
      'label': key,
      'enabled': true,
      'required': true,
      'is_default': isDefault,
    };

    setUp(() {
      server.settings['prechat_form'] = {
        'enabled': true,
        'title': 'About you',
        'fields': [
          field('name', isDefault: true),
          field('email', isDefault: true),
          field('order_ref'),
        ],
      };
    });

    test('a new visitor fills every field', () async {
      await controller.loginUnidentifiedUser();
      expect(controller.preChatTitle, 'About you');
      expect(controller.preChatFields.map((field) => field.key), [
        'name',
        'email',
        'order_ref',
      ]);
      await controller.startConversation(
        'Hello',
        formData: {'name': 'Ada', 'email': 'ada@example.com'},
      );
      expect(server.initBodies.single['form_data'], {
        'name': 'Ada',
        'email': 'ada@example.com',
      });
      // Known now: not asked for their name again.
      expect(controller.preChatFields.single.key, 'order_ref');
    });

    test('an identified customer is not asked who they are', () async {
      await signIn();
      expect(controller.preChatFields.single.key, 'order_ref');
    });

    test('off for an audience, or kept for the handoff', () async {
      server.settings['prechat_form'] = {
        ...server.settings['prechat_form']! as Map<String, Object?>,
        'users': {'enabled': false},
      };
      await signIn();
      expect(controller.preChatFields, isEmpty);
      expect(controller.handoffForm, isNull);
      server.settings['prechat_form'] = {
        ...server.settings['prechat_form']! as Map<String, Object?>,
        'users': null,
        'handoff_only': true,
      };
      await controller.refresh();
      expect(controller.preChatFields, isEmpty);
      expect(controller.handoffForm?.fields, hasLength(3));
    });

    test('the handoff form goes, and the assistant stops waiting', () async {
      await signIn();
      final uuid = '${server.addConversation()['uuid']}';
      final message = server.addMessage(uuid, 'Before I pass you on…');
      message['meta'] = {'handoff_form_pending': true};
      await controller.refresh();
      controller.enterConversation(uuid);
      await controller.openConversation(uuid);
      await settle();
      expect(controller.messages(uuid)!.last.handoffFormPending, isTrue);
      await controller.submitHandoffForm(uuid, {'email': 'ada@example.com'});
      expect(server.handoffForms.single, {
        'form_data': {'email': 'ada@example.com'},
      });
      expect(controller.messages(uuid)!.last.handoffFormPending, isFalse);
    });
  });

  group('satisfaction survey', () {
    test('read from the message, answered once, shown answered', () async {
      await signIn();
      final uuid = '${server.addConversation()['uuid']}';
      server.addMessage(uuid, 'Thanks!');
      server.addSurvey(uuid, uuid: 'csat-9');
      await controller.refresh();
      controller.enterConversation(uuid);
      await controller.openConversation(uuid);
      await settle();
      final message = controller.messages(uuid)!.last;
      expect(message.survey?.uuid, 'csat-9');
      expect(message.survey?.submitted, isFalse);
      expect(controller.messages(uuid)!.first.survey, isNull);
      await controller.answerSurvey(message, rating: 4, feedback: ' Quick ');
      expect(server.surveyAnswers.single, {
        'rating': 4,
        'feedback': 'Quick',
        'uuid': 'csat-9',
      });
      final answered = controller.messages(uuid)!.last.survey!;
      expect(answered.submitted, isTrue);
      expect(answered.rating, 4);
      expect(answered.feedback, 'Quick');
      // Answered: nothing is sent again.
      await controller.answerSurvey(controller.messages(uuid)!.last, rating: 1);
      expect(server.surveyAnswers, hasLength(1));
    });

    test('an answered survey reads as answered', () {
      // As Libredesk sends it back once answered: no id any more.
      final survey = LibredeskSurvey.fromMeta({
        'is_csat': true,
        'csat_submitted': true,
        'submitted_rating': 5,
        'submitted_feedback': 'Great',
      })!;
      expect(
        (survey.submitted, survey.rating, survey.feedback),
        (true, 5, 'Great'),
      );
      expect(LibredeskSurvey.fromMeta({'is_csat': true}), isNull);
      expect(LibredeskSurvey.fromMeta({'csat_uuid': 'c'}), isNull);
    });
  });

  group('office hours', () {
    setUp(() {
      server.settings
        ..['show_office_hours_in_chat'] = true
        ..['show_office_hours_after_assignment'] = true
        ..['default_business_hours_id'] = 1
        ..['working_hours_utc_offset'] = 0
        ..['business_hours'] = [
          {
            'id': 1,
            'hours': {
              'Monday': {'open': '09:00', 'close': '17:00'},
            },
          },
          {'id': 2, 'is_always_open': true},
        ];
    });

    final monday9 = DateTime.utc(2026, 12, 14, 9);
    final sunday = DateTime.utc(2026, 12, 13, 12);

    test('the default hours, then the team’s once assigned', () async {
      await signIn();
      final uuid = '${server.addConversation()['uuid']}';
      await controller.refresh();
      await controller.openConversation(uuid);
      final (hours, status) = controller.officeHours(uuid, now: sunday)!;
      expect(hours.id, 1);
      expect(status.isOpen, isFalse);
      expect(status.nextOpening, DateTime.utc(2026, 12, 14, 9));
      expect(controller.officeHours(uuid, now: monday9)!.$2.isOpen, isTrue);
      server.threadExtras[uuid] = {
        'business_hours_id': 2,
        'working_hours_utc_offset': 60,
      };
      await controller.openConversation(uuid);
      final (team, open) = controller.officeHours(uuid, now: sunday)!;
      expect(team.id, 2);
      expect(open.isOpen, isTrue);
    });

    test(
      'a new conversation takes the default hours; none when not shown',
      () async {
        server.settings
          ..['show_office_hours_in_chat'] = true
          ..['default_business_hours_id'] = 1
          ..['business_hours'] = [
            {'id': 1, 'is_always_open': true},
          ];
        await signIn();
        expect(controller.officeHours(null)?.$2.isOpen, isTrue);
        final uuid = '${server.addConversation()['uuid']}';
        server.settings['show_office_hours_in_chat'] = false;
        await controller.refresh();
        expect(controller.officeHours(uuid), isNull);
      },
    );
  });

  group('transcript', () {
    test('reads it with the session', () async {
      server.settings['features'] = {'transcript': true};
      await signIn();
      final uuid = '${server.addConversation()['uuid']}';
      final transcript = await controller.transcript(uuid);
      expect(transcript.text, contains('Sam: Hello'));
    });
  });

  group('help center', () {
    setUp(() {
      server.settings['help'] = {
        'help_center_id': 1,
        'users': {'tab': true},
        'visitors': {'tab': false},
      };
      server.help = {
        'name': 'Help',
        'locale': 'en',
        'audience': {'tab': true},
        'tree': [
          {
            'id': 1,
            'name': 'Cards',
            'articles': [
              {'id': 2, 'slug': 'lost', 'title': 'Lost card'},
            ],
          },
        ],
      };
      server.articles['lost'] = {
        'id': 2,
        'slug': 'lost',
        'title': 'Lost card',
        'content': '<p>Lock it.</p>',
      };
    });

    test('a visitor asks without a session, a customer with', () async {
      await controller.loginUnidentifiedUser();
      expect((await controller.loadHelp())!.hasArticles, isTrue);
      expect(server.optionalCallers, ['visitor']);
      await signIn();
      expect(controller.helpCenter, isNull); // read again for them
      await controller.loadHelp();
      expect(server.optionalCallers.last, startsWith('session-'));
    });

    test('read once, searched and opened', () async {
      await signIn();
      await Future.wait([controller.loadHelp(), controller.loadHelp()]);
      await controller.loadHelp();
      expect(server.paths.where((path) => path == '/chat/help'), hasLength(1));
      expect((await controller.searchHelp('lost')).single.slug, 'lost');
      expect(server.requests.last.url.queryParameters['locale'], 'en');
      expect((await controller.article('lost')).content, '<p>Lock it.</p>');
    });

    test('no help center on the inbox: nothing asked', () async {
      server.settings['help'] = {'help_center_id': 0};
      await signIn();
      expect(await controller.loadHelp(), isNull);
      expect(server.paths, isNot(contains('/chat/help')));
    });
  });

  group('campaigns', () {
    const context = LibredeskCampaignContext(
      url: 'https://app.example.com/cards',
      browserKey: '11111111-1111-4111-8111-111111111111',
      sessionKey: '22222222-2222-4222-8222-222222222222',
    );
    final delivery = {
      'id': '33333333-3333-4333-8333-333333333333',
      'campaign_id': 'c',
      'snapshot': {'message': 'Need a hand with your card?', 'sender': 'Ada'},
    };

    test('a visitor without a session asks without one', () async {
      await controller.loginUnidentifiedUser();
      server.campaigns.add(delivery);
      final found = await controller.nextCampaign(context);
      expect(found!.sender, 'Ada');
      expect(server.optionalCallers.single, 'visitor');
    });

    test('a reply names the delivery and opens the conversation', () async {
      await signIn();
      controller.campaignBrowserKey = context.browserKey;
      server.campaigns.add(delivery);
      final found = (await controller.nextCampaign(context))!;
      expect(server.optionalCallers.single, startsWith('session-'));
      await controller.reportCampaign(found, LibredeskCampaignEvent.displayed);
      await controller.reportCampaign(found, LibredeskCampaignEvent.opened);
      expect(controller.pendingCampaign, same(found));
      expect(server.campaignEvents.map((event) => event['event']), [
        'displayed',
        'opened',
      ]);
      final uuid = await controller.startConversation('Yes please');
      expect(server.initBodies.single, {
        'message': 'Yes please',
        'delivery_id': found.id,
        'browser_key': context.browserKey,
      });
      expect(controller.pendingCampaign, isNull);
      expect(controller.conversation(uuid), isNotNull);
    });

    test('left unanswered, the next conversation is not a reply', () async {
      await signIn();
      controller.campaignBrowserKey = context.browserKey;
      server.campaigns.add(delivery);
      final found = (await controller.nextCampaign(context))!;
      await controller.reportCampaign(found, LibredeskCampaignEvent.opened);
      controller.abandonCampaign();
      await controller.startConversation('Something else');
      expect(server.initBodies.single, {'message': 'Something else'});
    });

    test('a sign-out forgets the open message', () async {
      await signIn();
      server.campaigns.add(delivery);
      final found = (await controller.nextCampaign(context))!;
      await controller.reportCampaign(found, LibredeskCampaignEvent.opened);
      await controller.logout();
      expect(controller.pendingCampaign, isNull);
    });
  });
}
