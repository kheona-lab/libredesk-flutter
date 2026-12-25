import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:libredesk_flutter/libredesk_flutter.dart';
import 'package:material_ui/material_ui.dart';

import 'package:libredesk_flutter/src/ui/conversation_page.dart';
import 'package:libredesk_flutter/src/ui/home_page.dart';
import 'package:libredesk_flutter/src/ui/libredesk_messenger.dart'
    show PageSlide;

import 'fake_libredesk.dart';

void main() {
  late FakeLibredesk server;
  late GlobalKey<NavigatorState> navigator;
  late List<Uri> opened;
  final libredesk = Libredesk.instance;

  setUp(() {
    server = FakeLibredesk();
    navigator = GlobalKey();
    opened = [];
  });

  Future<void> start(
    WidgetTester tester, {
    bool signIn = true,
    LibredeskTheme theme = const LibredeskTheme(),
    LibredeskStrings Function(Locale)? strings,
    Size size = const Size(400, 800),
    LibredeskPresentation presentation = LibredeskPresentation.page,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await libredesk.initialize(
      'https://support.example.com',
      inboxId: FakeLibredesk.inbox,
      navigatorKey: navigator,
      httpClient: server.httpClient,
      connector: server.connect,
      options: LibredeskOptions(
        theme: theme,
        strings: strings,
        onOpenUrl: opened.add,
        pickFile: (_) => LibredeskFile(name: 'proof.pdf', bytes: Uint8List(3)),
        presentation: presentation,
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        home: const Scaffold(
          body: Text('The app'),
          floatingActionButton: LibredeskLauncher(),
        ),
      ),
    );
    if (signIn) {
      await libredesk.setUserJwt('jwt-1');
      await libredesk.loginIdentifiedUser();
    }
  }

  // Live connections hold timers a test must not leave behind.
  Future<void> finish(WidgetTester tester) async {
    await libredesk.logout();
    await tester.pumpAndSettle();
  }

  testWidgets('writes a first message', (tester) async {
    await start(tester);
    await libredesk.displayMessenger();
    await tester.pumpAndSettle();
    expect(find.text('No conversations yet'), findsOneWidget);
    expect(find.text('Hello'), findsOneWidget); // the inbox's greeting
    await tester.tap(find.text('New message'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Where is my card?');
    await tester.pump();
    await tester.tap(find.byTooltip('Send'));
    await tester.pumpAndSettle();
    expect(find.text('Where is my card?'), findsOneWidget);
    expect(server.conversations, hasLength(1));
    // A file can be sent now that the conversation exists.
    await tester.tap(find.byTooltip('Attach a file'));
    await tester.pumpAndSettle();
    expect(find.text('proof.pdf (2 KB)'), findsOneWidget);
    await tester.tap(find.text('proof.pdf (2 KB)'));
    expect(
      '${opened.single}',
      'https://support.example.com/uploads/file-1?sig=abc',
    );
    await finish(tester);
  });

  testWidgets('shows an agent’s formatted reply, live', (tester) async {
    final uuid = '${server.addConversation(subject: 'My card')['uuid']}';
    server.addMessage(uuid, 'Where is it?');
    await start(tester);
    await libredesk.displayConversation(uuid);
    await tester.pumpAndSettle();
    server.sockets.last.push(
      'new_message',
      server.agentMessage(
        uuid,
        '<p>On its <b>way</b>.</p><ul><li>Track it</li></ul>'
        '<script>alert(1)</script>'
        '<p><a href="javascript:alert(1)">bad</a></p>',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('On its way.', findRichText: true), findsOneWidget);
    expect(find.text('Track it', findRichText: true), findsOneWidget);
    expect(find.text('Ada'), findsOneWidget);
    expect(find.textContaining('alert', findRichText: true), findsNothing);
    await tester.tap(find.text('bad', findRichText: true));
    expect(opened, isEmpty);
    await finish(tester);
  });

  testWidgets('opens links, and only web links', (tester) async {
    final uuid = '${server.addConversation()['uuid']}';
    server
      ..addMessage(uuid, 'See https://a.example/x.', author: 'contact')
      ..addMessage(
        uuid,
        '<a href="https://b.example">Help</a>',
        author: 'agent',
        type: 'html',
      );
    await start(tester);
    await libredesk.displayConversation(uuid);
    await tester.pumpAndSettle();
    await tester.tapOnText(find.textRange.ofSubstring('https://a.example/x'));
    await tester.tapOnText(find.textRange.ofSubstring('Help'));
    expect(opened.map((uri) => '$uri'), [
      'https://a.example/x',
      'https://b.example',
    ]);
    await finish(tester);
  });

  testWidgets('a failed message says so and goes again', (tester) async {
    final uuid = '${server.addConversation()['uuid']}';
    await start(tester);
    await libredesk.displayConversation(uuid);
    await tester.pumpAndSettle();
    server.failures['/message'] = 500;
    await tester.enterText(find.byType(TextField), 'Hi');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.tap(find.byTooltip('Send'));
    await tester.pumpAndSettle();
    expect(find.text('Something went wrong. Try again.'), findsOneWidget);
    server.failures.clear();
    await tester.tap(find.text('Not sent. Tap to try again.'));
    await tester.pumpAndSettle();
    expect(find.text('Not sent. Tap to try again.'), findsNothing);
    expect(server.messages[uuid], hasLength(1));
    await finish(tester);
  });

  testWidgets('a closed conversation takes no reply', (tester) async {
    server.settings['users'] = FakeLibredesk.audience(closed: true);
    final uuid = '${server.addConversation(status: 'Closed')['uuid']}';
    await start(tester);
    await libredesk.displayConversation(uuid);
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(find.text('This conversation is closed.'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('offline, offers to try again', (tester) async {
    await start(tester);
    server.offline = true;
    await libredesk.displayMessenger();
    await tester.pumpAndSettle();
    expect(find.textContaining('No connection'), findsOneWidget);
    server.offline = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('No conversations yet'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('back goes to the list, then out', (tester) async {
    final uuid = '${server.addConversation(subject: 'My card')['uuid']}';
    await start(tester);
    var hidden = 0;
    final subscription = libredesk.getWindowDidHideStream().listen(
      (_) => hidden++,
    );
    addTearDown(subscription.cancel);
    await libredesk.handlePush({Libredesk.pushConversationKey: uuid});
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    await navigator.currentState!.maybePop();
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
    expect(find.text('My card'), findsOneWidget);
    await navigator.currentState!.maybePop();
    await tester.pumpAndSettle();
    expect(find.text('The app'), findsOneWidget);
    expect(hidden, 1);
    await finish(tester);
  });

  testWidgets('a push for the open conversation keeps the draft', (
    tester,
  ) async {
    final uuid = '${server.addConversation()['uuid']}';
    final other = '${server.addConversation(subject: 'Other')['uuid']}';
    await start(tester);
    await libredesk.displayConversation(uuid);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Half a sent');
    await libredesk.displayConversation(uuid);
    await tester.pumpAndSettle();
    expect(find.text('Half a sent'), findsOneWidget);
    await libredesk.displayConversation(other);
    await tester.pumpAndSettle();
    expect(find.text('Half a sent'), findsNothing);
    await finish(tester);
  });

  testWidgets('the composer starts from the given message', (tester) async {
    await start(tester);
    await libredesk.displayMessageComposer('My application was refused');
    await tester.pumpAndSettle();
    expect(find.text('My application was refused'), findsOneWidget);
    expect(server.conversations, isEmpty);
    await finish(tester);
  });

  // An app's widget tests sign out inside runAsync, after a sign-in outside it:
  // without a push token, nothing may be left waiting on the sign-in's zone.
  testWidgets('without a push token, a sign-out waits for no push work', (
    tester,
  ) async {
    await start(tester);
    var done = false;
    await tester.runAsync(() async {
      unawaited(libredesk.logout().whenComplete(() => done = true));
      await pumpEventQueue();
    });
    expect(done, isTrue);
    await finish(tester);
  });

  testWidgets('signed out, the messenger closes and says so', (tester) async {
    await start(tester);
    await libredesk.displayMessenger();
    await tester.pumpAndSettle();
    await libredesk.logout();
    await tester.pumpAndSettle();
    expect(find.text('The app'), findsOneWidget);
    await libredesk.displayMessenger();
    await tester.pumpAndSettle();
    expect(find.text('Chat is not available.'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('the launcher shows what is unread', (tester) async {
    server.addConversation(unread: 2);
    await start(tester);
    await tester.pump();
    expect(find.text('1'), findsOneWidget);
    await tester.tap(find.byType(LibredeskLauncher));
    await tester.pumpAndSettle();
    expect(find.text('2'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('a wide window gets a panel, not the whole screen', (
    tester,
  ) async {
    await start(tester, size: const Size(1200, 900));
    await libredesk.displayMessenger();
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(LibredeskMessenger)).width, 460);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(LibredeskMessenger), findsNothing);
    await finish(tester);
  });

  testWidgets('a sheet over the app, inside the safe areas', (tester) async {
    await start(tester, presentation: LibredeskPresentation.sheet);
    await libredesk.displayMessenger();
    await tester.pumpAndSettle();
    expect(find.byType(LibredeskMessenger), findsOneWidget);
    expect(find.text('The app'), findsOneWidget); // still behind it
    expect(
      ModalRoute.of(tester.element(find.byType(LibredeskMessenger))),
      isA<ModalBottomSheetRoute<void>>(),
    );
    // 85 % of the screen by default: the app stays in sight above it.
    expect(tester.getSize(find.byType(LibredeskMessenger)).height, 680);
    expect(tester.getTopLeft(find.byType(LibredeskMessenger)).dy, 120);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(LibredeskMessenger), findsNothing);
    await finish(tester);
  });

  testWidgets('the inbox\'s look: its colour, theme and button text', (
    tester,
  ) async {
    server.settings = {
      ...server.settings,
      'theme': 'light',
      'users': {
        ...FakeLibredesk.audience(),
        'start_conversation_button_text': 'Write to us',
      },
      'branding': {
        'light': {
          'colors': {'primary': '#3366ff'},
          'home_screen': {
            'header_text_color': 'black',
            'background': {'type': 'solid', 'color': '#eef2ff'},
          },
        },
        'dark': {
          'colors': {'primary': '#ff0000'},
        },
      },
    };
    server.addConversation(subject: 'My card');
    await start(tester, theme: const LibredeskTheme.inbox());
    await libredesk.displayMessenger();
    await tester.pumpAndSettle();
    final context = tester.element(find.text('My card'));
    expect(Theme.of(context).brightness, Brightness.light);
    expect(Theme.of(context).colorScheme.primary, const Color(0xFF3366FF));
    expect(find.text('Write to us'), findsOneWidget);
    expect(find.text('New message'), findsNothing);
    await finish(tester);
  });

  testWidgets('the top bar takes the home background up to the top edge', (
    tester,
  ) async {
    server.settings = {
      ...server.settings,
      'theme': 'light',
      'branding': {
        'light': {
          'home_screen': {
            'background': {
              'type': 'gradient',
              'gradient_start': '#e8b868',
              'gradient_end': '#d9a250',
            },
          },
        },
      },
    };
    await start(tester, theme: const LibredeskTheme.inbox());
    await libredesk.displayMessenger();
    await tester.pumpAndSettle();
    final bar = tester.widget<AppBar>(find.byType(AppBar));
    expect(bar.backgroundColor, const Color(0xFFE8B868));
    expect(bar.foregroundColor, const Color(0xFF09090B)); // dark on gold
    // Only the home screen: any other page has the page's bar.
    await libredesk.displayMessageComposer('');
    await tester.pumpAndSettle();
    final other = tester.widget<AppBar>(find.byType(AppBar));
    expect(other.backgroundColor, isNot(const Color(0xFFE8B868)));
    await finish(tester);
  });

  testWidgets('a conversation\'s bar is the web widget\'s: who answers', (
    tester,
  ) async {
    server.settings = {
      ...server.settings,
      'show_office_hours_in_chat': true,
      'default_business_hours_id': 1,
      'business_hours': [
        {'id': 1, 'is_always_open': true},
      ],
      'chat_reply_expectation_message': 'We usually answer within the day.',
    };
    await start(tester, theme: const LibredeskTheme.inbox());
    await libredesk.displayMessenger();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('libredesk-bar-avatar')), findsNothing);
    await libredesk.displayMessageComposer('');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('libredesk-bar-avatar')), findsOneWidget);
    expect(find.text('Example'), findsOneWidget);
    final line = tester.widget<Text>(
      find.byKey(const ValueKey('libredesk-bar-subtitle')),
    );
    expect(line.data, 'We usually answer within the day.');
    expect(line.maxLines, 2);
    final bar = tester.widget<AppBar>(find.byType(AppBar));
    expect(bar.centerTitle, isFalse);
    expect(bar.foregroundColor, isNull); // the page's, not the home's
    await finish(tester);
  });

  testWidgets('pages slide as on iOS, and not with reduced motion', (
    tester,
  ) async {
    await start(tester);
    await libredesk.displayMessenger();
    await tester.pumpAndSettle();
    await libredesk.displayMessageComposer('');
    await tester.pump();
    await tester.pump(PageSlide.duration ~/ 3);
    // Halfway: both pages are there, the new one coming in from the right.
    expect(find.byType(HomePage), findsOneWidget);
    final x = tester.getTopLeft(find.byType(ConversationPage)).dx;
    expect(x, greaterThan(0));
    await tester.pumpAndSettle();
    expect(find.byType(HomePage), findsNothing);
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.pump();
    await tester.tap(find.byTooltip('Back'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));
    expect(find.byType(ConversationPage), findsNothing);
    await finish(tester);
  });

  testWidgets("the app's own look keeps its own top bar", (tester) async {
    await start(tester);
    await libredesk.displayMessenger();
    await tester.pumpAndSettle();
    expect(tester.widget<AppBar>(find.byType(AppBar)).foregroundColor, isNull);
    await finish(tester);
  });

  testWidgets('the app draws its own frame, button and words', (tester) async {
    await start(
      tester,
      strings: (_) => LibredeskStrings.fr,
      theme: LibredeskTheme(
        scaffold: (_, page) => Material(
          child: Column(
            children: [
              Text('Frame ${page.title}'),
              Expanded(child: page.child),
            ],
          ),
        ),
        primaryButton: (_, button) => TextButton(
          onPressed: button.onPressed,
          child: Text('* ${button.label}'),
        ),
      ),
    );
    await libredesk.displayMessenger();
    await tester.pumpAndSettle();
    expect(find.text('Frame Support'), findsOneWidget);
    await tester.tap(find.text('* Nouveau message'));
    await tester.pumpAndSettle();
    // Who answers, as on the web widget: the inbox's brand.
    expect(find.text('Frame Example'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('large text on a small phone overflows nowhere', (tester) async {
    final uuid =
        '${server.addConversation(unread: 3, subject: 'A long subject that does not fit')['uuid']}';
    server
      ..addMessage(uuid, 'word ' * 80)
      ..addMessage(
        uuid,
        '<ol><li>${'item ' * 30}</li></ol>',
        author: 'agent',
        type: 'html',
      );
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await start(tester, size: const Size(320, 568));
    await libredesk.displayMessenger();
    await tester.pumpAndSettle();
    await libredesk.displayConversation(uuid);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await finish(tester);
  });

  test('tells its pushes from the others', () {
    expect(libredesk.isLibredeskPush({'type': 'card'}), isFalse);
    expect(libredesk.isLibredeskPush({'libredesk_conversation': ''}), isFalse);
    expect(libredesk.isLibredeskPush({'libredesk_conversation': 'x'}), isTrue);
  });

  test('refuses an address that is not one', () async {
    await expectLater(
      libredesk.initialize('support.example.com', inboxId: 'x'),
      throwsArgumentError,
    );
  });
}
