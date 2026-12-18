import 'dart:ui' show Brightness, Color;
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:libredesk_flutter/libredesk_flutter.dart';

import 'fake_libredesk.dart';

Matcher failsWith(LibredeskErrorKind kind) => throwsA(
  isA<LibredeskException>().having((error) => error.kind, 'kind', kind),
);

LibredeskClient answering(int status, String body) => LibredeskClient(
  baseUrl: Uri.parse('https://support.example.com'),
  inboxId: FakeLibredesk.inbox,
  httpClient: MockClient((_) async => http.Response(body, status)),
);

void main() {
  late FakeLibredesk server;
  setUp(() => server = FakeLibredesk());

  test('names the inbox, the session and itself on every call', () async {
    final client = server.client();
    final session = await client.exchange('jwt-1');
    await client.conversations(session.token);
    final headers = server.requests.last.headers;
    expect(headers['X-Libredesk-Inbox-ID'], FakeLibredesk.inbox);
    expect(headers['Authorization'], 'Bearer ${session.token}');
    expect(headers['User-Agent'], startsWith('libredesk_flutter/'));
    expect(session.user.firstName, 'Sam');
    expect(session.user.isVisitor, isFalse);
  });

  test('keeps the path of a reverse proxy, with or without a slash', () async {
    for (final base in ['https://a.example/help', 'https://a.example/help/']) {
      final client = server.client(base);
      expect('${client.realtimeUrl}', 'wss://a.example/help/widget/ws');
      expect(
        '${client.resolve('/uploads/x?sig=1')}',
        'https://a.example/help/uploads/x?sig=1',
      );
    }
    expect(
      '${server.client('http://localhost:9000').realtimeUrl}',
      'ws://localhost:9000/widget/ws',
    );
  });

  test('leaves an absolute address as it is, and an empty one as none', () {
    final client = server.client();
    const signed = 'https://bucket.example/x?X-Sig=a%2Fb';
    expect('${client.resolve(signed)}', signed);
    expect(client.resolve(''), isNull);
  });

  test('reads an empty list sent as null', () async {
    final client = server.client();
    final session = await client.exchange('jwt-1');
    expect(await client.conversations(session.token), isEmpty);
  });

  test('puts the messages oldest first', () async {
    final uuid = '${server.addConversation()['uuid']}';
    server
      ..addMessage(uuid, 'one')
      ..addMessage(uuid, 'two', author: 'agent');
    final client = server.client();
    final session = await client.exchange('jwt-1');
    final thread = await client.conversation(session.token, uuid);
    expect(thread.messages.map((message) => message.content), ['one', 'two']);
    expect(thread.messages.first.author.isCustomer, isTrue);
    expect(thread.messages.last.author.isCustomer, isFalse);
  });

  test('sends a file with its name, its type and its conversation', () async {
    final uuid = '${server.addConversation()['uuid']}';
    final client = server.client();
    final session = await client.exchange('jwt-1');
    await client.sendFile(
      session.token,
      uuid,
      LibredeskFile(
        name: 'proof.pdf',
        bytes: Uint8List.fromList([1, 2, 3]),
        contentType: 'application/pdf',
      ),
    );
    final request = server.requests.last as http.MultipartRequest;
    expect(request.fields, {'conversation_uuid': uuid});
    expect(request.files.single.field, 'files');
    expect(request.files.single.filename, 'proof.pdf');
    expect('${request.files.single.contentType}', 'application/pdf');
  });

  test('names each failure', () async {
    const kinds = {
      400: LibredeskErrorKind.invalidRequest,
      401: LibredeskErrorKind.unauthorized,
      403: LibredeskErrorKind.forbidden,
      413: LibredeskErrorKind.fileTooLarge,
      429: LibredeskErrorKind.rateLimited,
      500: LibredeskErrorKind.server,
      502: LibredeskErrorKind.server,
    };
    for (final MapEntry(key: status, value: kind) in kinds.entries) {
      await expectLater(
        answering(status, '<html>').settings(),
        failsWith(kind),
      );
    }
  });

  test("keeps the server's explanation", () async {
    final client = answering(400, jsonEncode({'message': 'Too long'}));
    await expectLater(
      client.settings(),
      throwsA(
        isA<LibredeskException>()
            .having((error) => error.message, 'message', 'Too long')
            .having((error) => error.statusCode, 'statusCode', 400),
      ),
    );
  });

  test('no answer is a network failure', () async {
    server.offline = true;
    await expectLater(
      server.client().settings(),
      failsWith(LibredeskErrorKind.network),
    );
  });

  test('an answer in another shape is refused, never half read', () async {
    for (final body in ['', '[]', '{"data": 3}', '{"data": {"user": 1}}']) {
      await expectLater(
        answering(200, body).exchange('jwt-1'),
        failsWith(LibredeskErrorKind.invalidResponse),
        reason: body,
      );
    }
  });

  test('reads the inbox\'s look; anything unset or malformed is left out', () {
    final settings = LibredeskSettings.fromJson({
      'theme': 'dark',
      'users': {'start_conversation_button_text': ' Write to us '},
      'branding': {
        'dark': {
          'colors': {'primary': '#C9A227'},
          'logo_url': 'https://example.com/logo.png',
          'home_screen': {
            'header_text_color': 'white',
            'background': {
              'type': 'gradient',
              'gradient_start': '#000',
              'gradient_end': '#112233',
            },
          },
        },
        'light': {
          'colors': {'primary': 'gold'},
        },
      },
    });
    final branding = settings.branding;
    expect(branding.brightness, Brightness.dark);
    expect(branding.dark.primary, const Color(0xFFC9A227));
    expect(branding.dark.logoUrl, 'https://example.com/logo.png');
    expect(branding.dark.homeHeaderLight, isTrue);
    expect(branding.dark.homeGradient, (
      const Color(0xFF000000),
      const Color(0xFF112233),
    ));
    expect(branding.light.primary, isNull);
    expect(settings.users.startLabel, 'Write to us');
    expect(const LibredeskSettings().branding.brightness, isNull);
  });
}
