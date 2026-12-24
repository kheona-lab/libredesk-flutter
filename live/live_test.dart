// The SDK against a real Libredesk, with an agent answering through its API.
// Run by hand, never in CI: see "Test against a real server" in README.md.
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:libredesk_flutter/libredesk_flutter.dart';

String _env(String name) =>
    Platform.environment[name] ?? (throw StateError('Set $name'));

String _base64(List<int> bytes) => base64Url.encode(bytes).replaceAll('=', '');

String userJwt(
  String id, {
  Duration life = const Duration(minutes: 5),
  String? secret,
}) {
  final expiry = DateTime.now().add(life).millisecondsSinceEpoch ~/ 1000;
  final content = [
    {'alg': 'HS256', 'typ': 'JWT'},
    {
      'external_user_id': id,
      'email': '$id@customer.example',
      'first_name': 'Sam',
      'last_name': 'Lee',
      'exp': expiry,
    },
  ].map((part) => _base64(utf8.encode(jsonEncode(part)))).join('.');
  final signature = Hmac(
    sha256,
    utf8.encode(secret ?? _env('LIBREDESK_SECRET')),
  ).convert(utf8.encode(content));
  return '$content.${_base64(signature.bytes)}';
}

/// An agent, through the same API as Libredesk's own pages.
class Agent {
  final _cookies = <String, String>{};

  Future<Object?> call(String method, String path, Object body) async {
    final request =
        http.Request(method, Uri.parse('${_env('LIBREDESK_URL')}$path'))
          ..headers.addAll({
            'Content-Type': 'application/json',
            'Cookie': _cookies.entries
                .map((cookie) => '${cookie.key}=${cookie.value}')
                .join('; '),
            'X-CSRFTOKEN': ?_cookies['csrf_token'],
          })
          ..body = jsonEncode(body);
    final response = await http.Response.fromStream(await request.send());
    for (final line
        in response.headersSplitValues['set-cookie'] ?? const <String>[]) {
      final cookie = Cookie.fromSetCookieValue(line);
      _cookies[cookie.name] = cookie.value;
    }
    if (response.statusCode != 200) {
      throw StateError('$method $path: ${response.statusCode}');
    }
    return (jsonDecode(response.body) as Map<String, Object?>)['data'];
  }

  Future<void> login() => call('POST', '/api/v1/auth/login', {
    'email': _env('LIBREDESK_AGENT'),
    'password': _env('LIBREDESK_PASSWORD'),
  });

  Future<void> reply(String uuid, String html, {bool private = false}) =>
      call('POST', '/api/v1/conversations/$uuid/messages', {
        'message': html,
        'private': private,
        'attachments': <int>[],
        'to': <String>[],
        'cc': <String>[],
        'bcc': <String>[],
        'sender_type': 'agent',
      });

  Future<void> setStatus(String uuid, String status) =>
      call('PUT', '/api/v1/conversations/$uuid/status', {'status': status});
}

Future<void> until(bool Function() done, String what) async {
  final limit = DateTime.now().add(const Duration(seconds: 15));
  while (!done()) {
    if (DateTime.now().isAfter(limit)) fail('Timed out waiting for: $what');
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
}

void main() {
  final agent = Agent();
  late String id;
  final controllers = <LibredeskController>[];

  LibredeskController controller() {
    final result = LibredeskController(
      client: LibredeskClient(
        baseUrl: Uri.parse(_env('LIBREDESK_URL')),
        inboxId: _env('LIBREDESK_INBOX'),
      ),
    );
    controllers.add(result);
    return result;
  }

  Future<LibredeskController> signedIn(String id) async {
    final result = controller()..setUserJwtProvider(() => userJwt(id));
    await result.loginIdentifiedUser();
    return result;
  }

  setUpAll(agent.login);
  setUp(() => id = 'live-${DateTime.now().microsecondsSinceEpoch}');
  tearDown(() {
    for (final item in controllers) {
      item.dispose();
    }
    controllers.clear();
  });

  test('a conversation from the first message to the last', () async {
    final customer = await signedIn(id);
    expect(customer.user!.firstName, 'Sam');
    expect(customer.conversations, isEmpty);

    final uuid = await customer.startConversation('Où est ma carte ? 💳');
    expect(customer.messages(uuid)!.single.content, 'Où est ma carte ? 💳');
    expect(customer.messages(uuid)!.single.author.isCustomer, isTrue);

    await Future<void>.delayed(const Duration(seconds: 1));
    await agent.reply(uuid, '<p>Elle est <b>partie</b>.</p>');
    await until(() => customer.unreadConversationCount == 1, 'the reply');
    // The server's own text version, which may double the full stop.
    expect(customer.conversation(uuid)!.lastMessage, startsWith('Elle est'));

    await customer.openConversation(uuid);
    customer.enterConversation(uuid);
    await until(() => customer.unreadConversationCount == 0, 'seen');
    final reply = customer.messages(uuid)!.last;
    expect(reply.isHtml, isTrue);
    expect(reply.content, contains('<b>partie</b>'));
    expect(reply.author.isCustomer, isFalse);
    expect(reply.author.name, isNotEmpty);

    await customer.sendMessage(uuid, 'Merci');
    expect(customer.messages(uuid), hasLength(3));
    expect(customer.messages(uuid)!.last.delivery, LibredeskDelivery.sent);

    await agent.reply(uuid, '<p>secret note</p>', private: true);
    await agent.reply(uuid, '<p>Avec plaisir</p>');
    await until(() => customer.messages(uuid)!.length == 4, 'second reply');
    await customer.openConversation(uuid);
    expect(
      customer.messages(uuid)!.map((message) => message.content).join(),
      isNot(contains('secret')),
    );

    // Read again from the server: what another device would see.
    final other = await signedIn(id);
    expect(other.conversations.single.unreadCount, 0);
    expect(other.conversations.single.uuid, uuid);
  });

  // Needs an inbox with a Firebase and an Apple key.
  test('a phone is saved, then removed after the session is gone', () async {
    final customer = await signedIn(id);
    await customer.setPushToken('phone-$id');
    final apple = id.codeUnits.map((unit) => unit.toRadixString(16)).join();
    await customer.setPushToken(
      apple.padRight(64, '0'),
      service: LibredeskPushService.apple,
    );
    await customer.logout();
    await customer.client.unregisterPushDevice(apple.padRight(64, '0'));
  });

  test('a file goes and can be read back', () async {
    final customer = await signedIn(id);
    final uuid = await customer.startConversation('A file');
    final png = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwAD'
      'hgGAWjR9awAAAABJRU5ErkJggg==',
    );
    await customer.sendFile(
      uuid,
      LibredeskFile(name: 'été.png', bytes: png, contentType: 'image/png'),
    );
    final file = customer.messages(uuid)!.last.attachments.single;
    expect(file.isImage, isTrue);
    final response = await http.get(customer.client.resolve(file.url)!);
    expect(response.statusCode, 200);
    expect(response.bodyBytes, png);
  });

  test('a closed conversation says so, live', () async {
    final customer = await signedIn(id);
    final uuid = await customer.startConversation('Bye');
    await until(() => customer.isLive, 'the live connection');
    await agent.setStatus(uuid, 'Closed');
    await until(() => customer.conversation(uuid)!.isClosed, 'closed');
  });

  test('a forged or expired user token is refused', () async {
    for (final jwt in [
      userJwt(id, secret: 'wrong'),
      userJwt(id, life: const Duration(minutes: -5)),
    ]) {
      final customer = controller()..setUserJwt(jwt);
      await expectLater(
        customer.loginIdentifiedUser(),
        throwsA(
          isA<LibredeskException>().having(
            (error) => error.kind,
            'kind',
            LibredeskErrorKind.unauthorized,
          ),
        ),
      );
    }
  });

  test('nobody reads another customer’s conversation', () async {
    final customer = await signedIn(id);
    final uuid = await customer.startConversation('Private');
    final stranger = await signedIn('$id-other');
    await expectLater(
      stranger.openConversation(uuid),
      throwsA(isA<LibredeskException>()),
    );
    expect(stranger.conversations, isEmpty);
  });

  test('a visitor’s conversation follows them when they sign in', () async {
    final customer = controller();
    await customer.loginUnidentifiedUser();
    final uuid = await customer.startConversation('Before signing in');
    expect(customer.user!.isVisitor, isTrue);
    customer.setUserJwtProvider(() => userJwt(id));
    await customer.loginIdentifiedUser();
    expect(customer.conversations.map((item) => item.uuid), [uuid]);
  });
}
