import 'dart:async';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:libredesk_flutter/libredesk_flutter.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_libredesk.dart';

/// The inbox features of the messenger, in both looks.
void main() {
  late FakeLibredesk server;
  late GlobalKey<NavigatorState> navigator;
  late List<Uri> opened;
  late List<LibredeskTranscript> transcripts;
  final libredesk = Libredesk.instance;

  const looks = {
    'the app’s look': LibredeskTheme(),
    'the inbox’s look': LibredeskTheme.inbox(),
  };

  setUp(() {
    server = FakeLibredesk();
    navigator = GlobalKey();
    opened = [];
    transcripts = [];
  });

  Future<void> start(
    WidgetTester tester, {
    LibredeskTheme theme = const LibredeskTheme(),
    bool signIn = true,
    bool visitor = false,
    bool handleTranscript = true,
    LibredeskStrings Function(Locale)? strings,
    LibredeskCampaignDisplay campaignDisplay = LibredeskCampaignDisplay.popup,
  }) async {
    tester.view
      ..physicalSize = const Size(400, 800)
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
        onTranscript: handleTranscript
            ? (_, transcript) => transcripts.add(transcript)
            : null,
        campaignBaseUrl: Uri.parse('https://app.example.com/'),
        campaignDisplay: campaignDisplay,
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        home: const Scaffold(body: Text('The app')),
      ),
    );
    if (visitor) {
      await libredesk.loginUnidentifiedUser();
    } else if (signIn) {
      await libredesk.setUserJwt('jwt-1');
      await libredesk.loginIdentifiedUser();
    }
  }

  Future<void> finish(WidgetTester tester) async {
    await libredesk.logout();
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester) async {
    await libredesk.displayMessenger();
    await tester.pumpAndSettle();
  }

  void helpCenter() {
    server.settings
      ..['help'] = {
        'help_center_id': 1,
        'users': {'tab': true},
        'visitors': {'tab': false},
        'featured_ids': [3],
      }
      ..['home_apps'] = [
        {'type': 'help'},
      ];
    server.help = {
      'name': 'Help',
      'locale': 'en',
      'audience': {'tab': true},
      'featured_ids': [3],
      'tree': [
        {
          'id': 1,
          'name': 'Cards',
          'description': 'Ordering, locking, PIN',
          'articles': [
            {'id': 2, 'slug': 'order', 'title': 'Order a card'},
            {'id': 3, 'slug': 'lost', 'title': 'Lost card'},
          ],
        },
      ],
    };
    server.articles['lost'] = {
      'id': 3,
      'slug': 'lost',
      'title': 'Lost card',
      'collection_name': 'Cards',
      'content': '<p>Lock it <b>at once</b>.</p>',
    };
  }

  for (final MapEntry(key: look, value: theme) in looks.entries) {
    group(look, () {
      testWidgets('home screen cards open their links', (tester) async {
        server.settings['home_apps'] = [
          {
            'type': 'announcement',
            'title': 'Metal cards are here',
            'description': 'Order yours today.',
            'url': 'https://www.example.com/metal',
          },
          {
            'type': 'external_link',
            'text': 'Our fees',
            'url': 'https://www.example.com/fees',
          },
          {'type': 'external_link', 'text': 'Not a link', 'url': 'mailto:x'},
        ];
        await start(tester, theme: theme);
        await open(tester);
        expect(find.text('Order yours today.'), findsOneWidget);
        await tester.tap(find.text('Metal cards are here'));
        await tester.tap(find.text('Our fees'));
        await tester.tap(find.text('Not a link'));
        expect(opened.map((uri) => '$uri'), [
          'https://www.example.com/metal',
          'https://www.example.com/fees',
        ]);
        await finish(tester);
      });

      testWidgets('the help center: card, search, collection, article', (
        tester,
      ) async {
        helpCenter();
        await start(tester, theme: theme);
        await open(tester);
        // The card lists the featured article.
        expect(find.text('Search for help'), findsOneWidget);
        await tester.tap(find.text('Lost card'));
        await tester.pumpAndSettle();
        expect(find.text('Lock it at once.', findRichText: true), findsOne);
        expect(find.text('Help'), findsOneWidget);
        // The page's bar over a hairline, as on the web widget.
        final bar = tester.widget<AppBar>(find.byType(AppBar));
        expect((bar.shape! as Border).bottom.width, greaterThan(0));
        expect(bar.foregroundColor, isNull);
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        // The list: a collection, opened to its articles.
        await tester.tap(find.text('Cards'));
        await tester.pumpAndSettle();
        expect(find.text('Order a card'), findsOneWidget);
        await tester.enterText(find.byType(TextField), 'order');
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pumpAndSettle();
        expect(server.paths, contains('/chat/help/search'));
        await tester.enterText(find.byType(TextField), 'nothing');
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pumpAndSettle();
        expect(find.text('No article matches.'), findsOneWidget);
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        // The help section has its own button for this audience.
        await tester.tap(find.byTooltip('Help'));
        await tester.pumpAndSettle();
        expect(find.text('Lost card'), findsOneWidget);
        await finish(tester);
      });

      testWidgets('a conversation starts with the introduction and notice', (
        tester,
      ) async {
        server.settings
          ..['chat_introduction'] = 'We answer within the day.'
          ..['notice_banner'] = {'enabled': true, 'text': 'Never share a code'}
          ..['show_powered_by'] = true;
        await start(tester, theme: theme);
        await libredesk.displayMessageComposer('');
        await tester.pumpAndSettle();
        expect(find.text('We answer within the day.'), findsOneWidget);
        expect(find.text('Never share a code'), findsOneWidget);
        expect(find.text('Powered by Libredesk'), findsOneWidget);
        await finish(tester);
      });

      testWidgets('a quick reply starts the conversation', (tester) async {
        server.settings['users'] = {
          ...FakeLibredesk.audience(),
          'quick_replies': ['Where is my card?', 'A transfer'],
        };
        await start(tester, theme: theme);
        await libredesk.displayMessageComposer('');
        await tester.pumpAndSettle();
        await tester.tap(find.text('Where is my card?'));
        await tester.pumpAndSettle();
        expect(server.initBodies.single['message'], 'Where is my card?');
        // Only for a new conversation.
        expect(find.text('A transfer'), findsNothing);
        await finish(tester);
      });

      testWidgets('the pre-chat form checks, then sends with the message', (
        tester,
      ) async {
        server.settings['prechat_form'] = {
          'enabled': true,
          'title': 'About you',
          'fields': [
            {
              'key': 'name',
              'type': 'text',
              'label': 'Name',
              'required': true,
              'enabled': true,
              'is_default': true,
            },
            {
              'key': 'order_ref',
              'type': 'number',
              'label': 'Order number',
              'required': true,
              'enabled': true,
              'order': 1,
              'custom_attribute_id': 4,
            },
            {
              'key': 'newsletter',
              'type': 'checkbox',
              'label': 'Send me news',
              'enabled': true,
              'order': 2,
              'custom_attribute_id': 5,
            },
          ],
        };
        await start(tester, theme: theme, visitor: true);
        await libredesk.displayMessageComposer('');
        await tester.pumpAndSettle();
        expect(find.text('About you'), findsOneWidget);
        final fields = find.byType(TextField);
        expect(fields, findsNWidgets(3)); // name, order number, message
        final button = find.widgetWithText(
          FilledButton,
          'Start the conversation',
        );
        expect(tester.widget<FilledButton>(button).onPressed, isNull);
        await tester.enterText(fields.at(0), 'Ada');
        await tester.enterText(fields.at(1), 'twelve');
        await tester.enterText(fields.at(2), 'My card is lost');
        await tester.tap(find.text('Send me news'));
        await tester.pump();
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(find.text('Enter a number.'), findsOneWidget);
        expect(server.initBodies, isEmpty);
        await tester.enterText(fields.at(1), '12');
        await tester.pump();
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(server.initBodies.single, {
          'message': 'My card is lost',
          'form_data': {'name': 'Ada', 'order_ref': 12, 'newsletter': true},
        });
        expect(find.text('My card is lost'), findsOneWidget);
        expect(find.text('About you'), findsNothing);
        await finish(tester);
      });

      testWidgets('the handoff form stands in for the composer', (
        tester,
      ) async {
        server.settings['prechat_form'] = {
          'enabled': true,
          'handoff_only': true,
          'title': 'Before a person takes over',
          'fields': [
            {
              'key': 'email',
              'type': 'email',
              'label': 'Email',
              'required': true,
              'enabled': true,
              'is_default': true,
            },
          ],
        };
        final uuid = '${server.addConversation()['uuid']}';
        server.addMessage(uuid, 'I want a person');
        server.addMessage(
          uuid,
          'Sure, one thing first.',
          author: 'ai_assistant',
        )['meta'] = {
          'handoff_form_pending': true,
        };
        await start(tester, theme: theme);
        await libredesk.displayConversation(uuid);
        await tester.pumpAndSettle();
        expect(find.text('Before a person takes over'), findsOneWidget);
        expect(find.byTooltip('Send'), findsNothing);
        await tester.enterText(find.byType(TextField), 'ada@example.com');
        await tester.pump();
        await tester.tap(find.text('Continue'));
        await tester.pumpAndSettle();
        expect(server.handoffForms.single, {
          'form_data': {'email': 'ada@example.com'},
        });
        expect(find.byTooltip('Send'), findsOneWidget);
        await finish(tester);
      });

      testWidgets('an AI assistant’s suggestions are sent in one tap', (
        tester,
      ) async {
        final uuid = '${server.addConversation()['uuid']}';
        server.addMessage(
          uuid,
          'Which card?',
          author: 'ai_assistant',
        )['meta'] = {
          'suggested_replies': ['The physical one', 'The virtual one'],
        };
        await start(tester, theme: theme);
        await libredesk.displayConversation(uuid);
        await tester.pumpAndSettle();
        await tester.tap(find.text('The virtual one'));
        await tester.pumpAndSettle();
        expect(server.messages[uuid]!.first['content'], 'The virtual one');
        await finish(tester);
      });

      testWidgets('emoji go where the cursor is', (tester) async {
        server.settings['features'] = {'file_upload': false, 'emoji': true};
        await start(tester, theme: theme);
        await libredesk.displayMessageComposer('Thanks');
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Emoji'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('😀'));
        await tester.pump();
        expect(find.text('Thanks😀'), findsOneWidget);
        expect(find.byTooltip('Keyboard'), findsOneWidget);
        await finish(tester);
      });

      testWidgets('no emoji button unless the inbox offers emoji', (
        tester,
      ) async {
        await start(tester, theme: theme);
        await libredesk.displayMessageComposer('');
        await tester.pumpAndSettle();
        expect(find.byTooltip('Emoji'), findsNothing);
        await finish(tester);
      });

      testWidgets('a survey on a narrow phone shows every rating name whole', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(320, 700);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final uuid = '${server.addConversation()['uuid']}';
        server.addSurvey(uuid);
        await start(tester, theme: theme);
        await libredesk.displayConversation(uuid);
        await tester.pumpAndSettle();
        for (final name in ['Poor', 'Fair', 'Good', 'Great', 'Excellent']) {
          final text = tester.renderObject<RenderParagraph>(
            find.descendant(
              of: find.text(name),
              matching: find.byType(RichText),
            ),
          );
          expect(text.didExceedMaxLines, isFalse, reason: name);
        }
        await finish(tester);
      });

      testWidgets('a satisfaction survey: faces, a comment, thanks', (
        tester,
      ) async {
        final uuid = '${server.addConversation()['uuid']}';
        server.addSurvey(uuid);
        await start(tester, theme: theme);
        await libredesk.displayConversation(uuid);
        await tester.pumpAndSettle();
        expect(find.text('Please rate this conversation'), findsOneWidget);
        final send = find.widgetWithText(FilledButton, 'Send feedback');
        expect(tester.widget<FilledButton>(send).onPressed, isNull);
        await tester.tap(find.byKey(const ValueKey('libredesk-survey-4')));
        await tester.pump();
        expect(
          tester.getSemantics(find.bySemanticsLabel('Great')),
          isSemantics(isSelected: true, isButton: true),
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Tell us more…'),
          'Quick and kind',
        );
        await tester.pump();
        // A failure says so and keeps what was chosen.
        server.failures['/response'] = 500;
        await tester.tap(send);
        await tester.pumpAndSettle();
        expect(find.text('Something went wrong. Try again.'), findsOneWidget);
        server.failures.remove('/response');
        await tester.tap(send);
        await tester.pumpAndSettle();
        expect(server.surveyAnswers.single, {
          'rating': 4,
          'feedback': 'Quick and kind',
          'uuid': 'csat-1',
        });
        expect(find.text('Thank you for your feedback!'), findsOneWidget);
        expect(find.text('“Quick and kind”'), findsOneWidget);
        expect(find.byType(TextField), findsOneWidget); // the composer only
        await finish(tester);
      });

      testWidgets('the transcript goes to the app', (tester) async {
        server.settings['features'] = {'transcript': true};
        final uuid = '${server.addConversation()['uuid']}';
        await start(tester, theme: theme);
        await libredesk.displayConversation(uuid);
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Get the transcript'));
        await tester.pumpAndSettle();
        expect(transcripts.single.fileName, 'transcript-42.txt');
        await finish(tester);
      });

      testWidgets('says when support is back, or how long it takes', (
        tester,
      ) async {
        server.settings
          ..['show_office_hours_in_chat'] = true
          ..['default_business_hours_id'] = 1
          ..['business_hours'] = [
            {'id': 1, 'hours': <String, Object?>{}},
          ];
        final uuid = '${server.addConversation()['uuid']}';
        await start(tester, theme: theme);
        await libredesk.displayConversation(uuid);
        await tester.pumpAndSettle();
        expect(find.text('Currently offline'), findsOneWidget);
        await libredesk.hideMessenger();
        await tester.pumpAndSettle();
        server.settings
          ..['chat_reply_expectation_message'] = 'We answer within an hour.'
          ..['business_hours'] = [
            {'id': 1, 'is_always_open': true},
          ];
        await libredesk.displayMessenger();
        await tester.pumpAndSettle();
        await libredesk.displayConversation(uuid);
        await tester.pumpAndSettle();
        expect(find.text('We answer within an hour.'), findsOneWidget);
        await finish(tester);
      });

      testWidgets('opens on the conversation when the inbox says so', (
        tester,
      ) async {
        server.settings['users'] = {
          ...FakeLibredesk.audience(),
          'direct_to_conversation': true,
        };
        final uuid = '${server.addConversation(subject: 'My card')['uuid']}';
        server.addMessage(uuid, 'Where is it?');
        await start(tester, theme: theme);
        await open(tester);
        expect(find.text('Where is it?'), findsOneWidget);
        // Back goes home, and stays there.
        await tester.tap(find.byTooltip('Back'));
        await tester.pumpAndSettle();
        expect(find.text('My card'), findsOneWidget);
        await finish(tester);
      });

      testWidgets('a proactive message over the app, answered', (tester) async {
        server.settings
          ..['has_campaigns'] = true
          ..['campaign_delay_seconds'] = 5;
        server.campaigns.add({
          'id': '33333333-3333-4333-8333-333333333333',
          'campaign_id': 'c',
          'snapshot': {
            'message': 'Need a hand with your card?',
            'sender': 'Ada',
          },
        });
        await start(tester, theme: theme);
        libredesk.trackScreen('cards');
        await tester.pump(const Duration(seconds: 4));
        expect(server.campaignContexts, isEmpty); // the delay first
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();
        final asked = server.campaignContexts.single;
        expect(asked['url'], 'https://app.example.com/cards');
        expect(asked['mobile'], isTrue);
        expect(asked['active_seconds'], 5);
        expect('${asked['browser_key']}', hasLength(36));
        expect(find.text('Need a hand with your card?'), findsOneWidget);
        expect(server.campaignEvents.single['event'], 'displayed');
        await tester.tap(find.text('Need a hand with your card?'));
        await tester.pumpAndSettle();
        expect(server.campaignEvents.last['event'], 'opened');
        // The messenger opens on it, ready for the answer.
        expect(find.byType(LibredeskMessenger), findsOneWidget);
        expect(find.text('Need a hand with your card?'), findsOneWidget);
        await tester.enterText(find.byType(TextField), 'Yes please');
        await tester.pump();
        await tester.tap(find.byTooltip('Send'));
        await tester.pumpAndSettle();
        expect(server.initBodies.single, {
          'message': 'Yes please',
          'delivery_id': '33333333-3333-4333-8333-333333333333',
          'browser_key': asked['browser_key'],
        });
        await finish(tester);
      });
    });
  }

  testWidgets('a proactive message closed is reported, and asks go on', (
    tester,
  ) async {
    server.settings['has_campaigns'] = true;
    server.campaigns.add({
      'id': '44444444-4444-4444-8444-444444444444',
      'snapshot': {'message': 'Hello there', 'sender': ''},
    });
    await start(tester, visitor: true);
    libredesk.trackScreen('/home');
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(server.optionalCallers.first, 'visitor');
    await tester.tap(find.byTooltip('Dismiss'));
    await tester.pumpAndSettle();
    expect(find.text('Hello there'), findsNothing);
    expect(server.campaignEvents.last['event'], 'dismissed');
    // Then two, four, eight seconds… between questions.
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(server.campaignContexts, hasLength(2));
    libredesk.trackEvent('card_locked');
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(server.campaignContexts.last['event'], 'card_locked');
    // A new screen starts the count again.
    libredesk.trackScreen('https://app.example.com/other');
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(
      server.campaignContexts.last['url'],
      'https://app.example.com/other',
    );
    expect(server.campaignContexts.last['event'], '');
    expect(server.campaignContexts.last['active_seconds'], 2);
    await finish(tester);
  });

  testWidgets('inside the messenger: it waits there, and opens it', (
    tester,
  ) async {
    server.settings['has_campaigns'] = true;
    server.campaigns.add({
      'id': '55555555-5555-4555-8555-555555555555',
      'campaign_id': 'c',
      'snapshot': {'message': 'Need a hand?', 'sender': 'Ada'},
    });
    await start(tester, campaignDisplay: LibredeskCampaignDisplay.inMessenger);
    final waiting = <bool>[];
    final subscription = libredesk.getWaitingCampaignStream().listen(
      waiting.add,
    );
    libredesk.trackScreen('cards');
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    // Nothing over the app: it waits, and the app is told.
    expect(server.campaignEvents.single['event'], 'displayed');
    expect(find.text('Need a hand?'), findsNothing);
    expect(libredesk.hasWaitingCampaign(), isTrue);
    expect(waiting, [true]);
    // Another screen keeps it, and asks for no other.
    libredesk.trackScreen('transfers');
    await tester.pump(const Duration(seconds: 10));
    expect(libredesk.hasWaitingCampaign(), isTrue);
    expect(server.campaignContexts, hasLength(1));
    // Opening the messenger opens it, ready for the answer.
    await open(tester);
    expect(find.text('Need a hand?'), findsOneWidget);
    expect(server.campaignEvents.last['event'], 'opened');
    expect(libredesk.hasWaitingCampaign(), isFalse);
    expect(waiting, [true, false]);
    await tester.enterText(find.byType(TextField), 'Yes');
    await tester.pump();
    await tester.tap(find.byTooltip('Send'));
    await tester.pumpAndSettle();
    expect(
      server.initBodies.single['delivery_id'],
      '55555555-5555-4555-8555-555555555555',
    );
    // Not awaited: under the test's fake time it never completes.
    unawaited(subscription.cancel());
    await finish(tester);
  });

  testWidgets('a waiting message goes with the customer', (tester) async {
    server.settings['has_campaigns'] = true;
    server.campaigns.add({
      'id': '66666666-6666-4666-8666-666666666666',
      'snapshot': {'message': 'Hi', 'sender': ''},
    });
    await start(tester, campaignDisplay: LibredeskCampaignDisplay.inMessenger);
    libredesk.trackScreen('cards');
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();
    expect(libredesk.hasWaitingCampaign(), isTrue);
    await finish(tester);
    expect(libredesk.hasWaitingCampaign(), isFalse);
  });

  testWidgets('no proactive message is asked for when the inbox has none', (
    tester,
  ) async {
    await start(tester);
    libredesk.trackScreen('cards');
    await tester.pump(const Duration(seconds: 30));
    expect(server.campaignContexts, isEmpty);
    await finish(tester);
  });

  testWidgets('nothing is asked before the app reports a screen', (
    tester,
  ) async {
    server.settings['has_campaigns'] = true;
    await start(tester);
    await tester.pump(const Duration(seconds: 30));
    expect(server.campaignContexts, isEmpty);
    await finish(tester);
  });

  testWidgets('without a handler, the transcript is copied', (tester) async {
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add('${(call.arguments as Map<Object?, Object?>)['text']}');
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    server.settings['features'] = {'transcript': true};
    final uuid = '${server.addConversation()['uuid']}';
    await start(tester, handleTranscript: false);
    await libredesk.displayConversation(uuid);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Get the transcript'));
    await tester.pumpAndSettle();
    expect(copied.single, contains('Sam: Hello'));
    expect(find.text('Transcript copied.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    expect(find.text('Transcript copied.'), findsNothing);
    await finish(tester);
  });

  testWidgets('the built-in words follow the inbox’s language', (tester) async {
    server.settings
      ..['language'] = 'fr-FR'
      ..['greeting_message'] = 'Bonjour {{ .FirstName | à vous }} !';
    await start(tester);
    await open(tester);
    expect(find.text('Nouveau message'), findsOneWidget);
    expect(find.text('Bonjour Sam !'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('the app’s own words win over the inbox’s language', (
    tester,
  ) async {
    server.settings['language'] = 'fr-FR';
    await start(tester, strings: (_) => LibredeskStrings.en);
    await open(tester);
    expect(find.text('New message'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('a picture behind the home screen, faded', (tester) async {
    server.settings
      ..['theme'] = 'light'
      ..['branding'] = {
        'light': {
          'home_screen': {
            'background': {'type': 'image', 'image_url': '/uploads/home.png'},
            'fade_background': true,
          },
        },
      };
    await start(tester, theme: const LibredeskTheme.inbox());
    await open(tester);
    final decorated = tester
        .widgetList<DecoratedBox>(find.byType(DecoratedBox))
        .map((box) => box.decoration)
        .whereType<BoxDecoration>();
    final image = decorated.firstWhere((box) => box.image != null).image!;
    expect(
      (image.image as NetworkImage).url,
      'https://support.example.com/uploads/home.png',
    );
    expect(decorated.where((box) => box.gradient != null), isNotEmpty);
    await finish(tester);
  });
}
