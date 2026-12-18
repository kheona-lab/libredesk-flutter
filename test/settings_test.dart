import 'dart:ui' show Color;

import 'package:flutter_test/flutter_test.dart';
import 'package:libredesk_flutter/libredesk_flutter.dart';

/// The shape a 2.10 server answers on `chat/settings`, every section set.
Map<String, Object?> fullSettings() => {
  'has_campaigns': true,
  'campaign_delay_seconds': 30,
  'help': {
    'help_center_id': 3,
    'visitors': {'tab': false},
    'users': {'tab': true},
    'featured_ids': [12, 14],
  },
  'brand_name': 'Example',
  'website_url': 'https://www.example.com',
  'theme': 'system',
  'show_powered_by': true,
  'language': 'fr-FR',
  'fallback_language': 'en-US',
  'users': {
    'allow_start_conversation': true,
    'prevent_multiple_conversations': false,
    'prevent_reply_to_closed_conversation': true,
    'start_conversation_button_text': ' Write to us ',
    'quick_replies': ['My card', ' ', 'A transfer'],
    'direct_to_conversation': true,
  },
  'visitors': {
    'allow_start_conversation': false,
    'prevent_multiple_conversations': true,
    'prevent_reply_to_closed_conversation': false,
    'start_conversation_button_text': '',
    'quick_replies': [],
  },
  'branding': {
    'light': {
      'colors': {'primary': '#C9A227'},
      'home_screen': {
        'header_text_color': 'black',
        'background': {
          'type': 'image',
          'color': '#ffffff',
          'image_url': 'https://cdn.example.com/home.png',
        },
        'fade_background': true,
      },
    },
    'dark': {
      'colors': {'primary': '#e1ad5a'},
      'home_screen': {
        'header_text_color': 'white',
        'background': {
          'type': 'gradient',
          'gradient_start': '#e8b868',
          'gradient_end': '#d9a250',
        },
        'fade_background': false,
      },
    },
  },
  'features': {'emoji': true, 'file_upload': true, 'transcript': true},
  'notice_banner': {'text': ' Never share a code. ', 'enabled': true},
  'home_apps': [
    {
      'type': 'announcement',
      'title': 'New cards',
      'description': 'Metal, at last.',
      'image_url': 'https://cdn.example.com/card.png',
      'url': 'https://www.example.com/cards',
    },
    {'type': 'external_link', 'text': 'Fees', 'url': 'https://example.com/f'},
    {'type': 'help', 'url': ''},
    {'type': 'carousel', 'url': 'https://example.com'},
  ],
  'direct_to_conversation': false,
  'greeting_message': 'Hello {{ .FirstName | there }}!',
  'chat_introduction': ' We answer within the day. ',
  'introduction_message': 'Ask us anything.',
  'show_office_hours_in_chat': true,
  'show_office_hours_after_assignment': true,
  'chat_reply_expectation_message': 'We usually answer within an hour.',
  'prechat_form': {
    'enabled': true,
    'handoff_only': false,
    'title': 'About you',
    'fields': [
      {
        'key': 'email',
        'type': 'email',
        'label': 'Email',
        'required': true,
        'enabled': true,
        'order': 2,
        'is_default': true,
      },
      {
        'key': 'name',
        'type': 'text',
        'label': 'Name',
        'required': true,
        'enabled': true,
        'order': 1,
        'is_default': true,
      },
      {
        'key': 'plan',
        'type': 'list',
        'label': 'Plan',
        'enabled': true,
        'order': 3,
        'custom_attribute_id': 9,
      },
      {'key': 'hidden', 'type': 'text', 'enabled': false, 'order': 4},
    ],
    'users': {'enabled': false},
    'visitors': {
      'title': 'Before we start',
      'fields': [
        {
          'key': 'phone',
          'type': 'phone',
          'label': 'Phone',
          'enabled': true,
          'is_default': true,
        },
      ],
    },
  },
  'custom_attributes': {
    '9': {
      'id': 9,
      'values': ['Free', 'Gold'],
    },
  },
  'business_hours': [
    {
      'id': 1,
      'name': 'Default',
      'is_always_open': false,
      'holidays': [
        {'name': 'New year', 'date': '2027-01-01'},
      ],
      'hours': {
        'Monday': {'open': '08:00', 'close': '20:00'},
        'Friday': {'open': '08:00', 'close': '18:00'},
      },
    },
    {'id': 2, 'name': 'Always', 'is_always_open': true},
  ],
  'default_business_hours_id': 1,
  'working_hours_utc_offset': 60,
};

void main() {
  group('settings', () {
    test('reads every setting a 2.10 server sends', () {
      final settings = LibredeskSettings.fromJson(fullSettings());
      expect(settings.brandName, 'Example');
      expect(settings.notice, 'Never share a code.');
      expect(settings.chatIntroduction, 'We answer within the day.');
      expect(settings.emoji, isTrue);
      expect(settings.transcript, isTrue);
      expect(settings.fileUpload, isTrue);
      expect(settings.showPoweredBy, isTrue);
      expect(settings.language, 'fr-FR');
      expect(settings.fallbackLanguage, 'en-US');
      expect(settings.websiteUrl, 'https://www.example.com');
      expect(settings.replyExpectation, 'We usually answer within an hour.');
      expect(settings.showOfficeHours, isTrue);
      expect(settings.officeHoursAfterAssignment, isTrue);
      expect(settings.defaultBusinessHoursId, 1);
      expect(settings.workingHoursUtcOffset, 60);
      expect(settings.hasCampaigns, isTrue);
      expect(settings.campaignDelay, const Duration(seconds: 30));
      expect(settings.users.quickReplies, ['My card', 'A transfer']);
      expect(settings.users.startLabel, 'Write to us');
      expect(settings.users.directToConversation, isTrue);
      expect(settings.visitors.directToConversation, isNull);
      expect(settings.users.canReplyToClosed, isFalse);
      expect(settings.visitors.canStartConversation, isFalse);
    });

    test('reads the home screen apps it knows, in order', () {
      final apps = LibredeskSettings.fromJson(fullSettings()).homeApps;
      expect(apps.map((app) => app.type), [
        LibredeskHomeAppType.announcement,
        LibredeskHomeAppType.externalLink,
        LibredeskHomeAppType.help,
      ]);
      expect(apps.first.title, 'New cards');
      expect(apps.first.description, 'Metal, at last.');
      expect(apps.first.imageUrl, 'https://cdn.example.com/card.png');
      expect(apps.first.url, 'https://www.example.com/cards');
      expect(apps[1].text, 'Fees');
    });

    test('reads the help center setting per audience', () {
      final settings = LibredeskSettings.fromJson(fullSettings());
      expect(settings.help.helpCenterId, 3);
      expect(settings.help.featuredIds, [12, 14]);
      expect(settings.helpTab(visitor: false), isTrue);
      expect(settings.helpTab(visitor: true), isFalse);
      expect(settings.hasHelp, isTrue);
    });

    test('reads a picture or a gradient behind the home screen', () {
      final branding = LibredeskSettings.fromJson(fullSettings()).branding;
      expect(branding.brightness, isNull); // `system`: the device decides
      expect(branding.light.homeImageUrl, 'https://cdn.example.com/home.png');
      expect(branding.light.homeBackground, isNull);
      expect(branding.light.fadeBackground, isTrue);
      expect(branding.dark.homeImageUrl, isEmpty);
      expect(branding.dark.homeGradient, (
        const Color(0xFFE8B868),
        const Color(0xFFD9A250),
      ));
    });

    test('a missing or malformed answer gives the defaults', () {
      for (final json in <Map<String, Object?>>[
        {},
        {
          'home_apps': 'none',
          'help': [],
          'prechat_form': {'fields': 'x', 'users': 3},
          'business_hours': {'id': 1},
          'features': null,
          'users': {'quick_replies': 'hi', 'direct_to_conversation': 'yes'},
          'working_hours_utc_offset': '60',
          'campaign_delay_seconds': -5,
          'custom_attributes': {'x': 1, '2': 'y'},
        },
      ]) {
        final settings = LibredeskSettings.fromJson(json);
        expect(settings.homeApps, isEmpty);
        expect(settings.hasHelp, isFalse);
        expect(settings.preChatForm.resolve(visitor: true).enabled, isFalse);
        expect(settings.businessHours, isEmpty);
        expect(settings.emoji, isFalse);
        expect(settings.users.quickReplies, isEmpty);
        expect(settings.users.directToConversation, isNull);
        expect(settings.workingHoursUtcOffset, isNull);
        expect(settings.campaignDelay, Duration.zero);
        expect(settings.hoursFor(null), isNull);
      }
    });

    test('the audience opens on the conversation, else the inbox does', () {
      final settings = LibredeskSettings.fromJson({
        ...fullSettings(),
        'direct_to_conversation': true,
      });
      expect(settings.opensOnConversation(visitor: false), isTrue);
      expect(settings.opensOnConversation(visitor: true), isTrue);
      final off = LibredeskSettings.fromJson({
        ...fullSettings(),
        'users': {'direct_to_conversation': false},
        'direct_to_conversation': true,
      });
      expect(off.opensOnConversation(visitor: false), isFalse);
    });

    test('puts the customer’s name in the greeting', () {
      expect(
        LibredeskSettings.renderGreeting(
          'Hello {{ .FirstName | there }}!',
          firstName: 'Ada',
        ),
        'Hello Ada!',
      );
      expect(
        LibredeskSettings.renderGreeting('Hello {{ .FirstName | there }}!'),
        'Hello there!',
      );
      expect(
        LibredeskSettings.renderGreeting('{{.lastname}} {{ .Unknown }}x'),
        ' x',
      );
      expect(LibredeskSettings.renderGreeting('No fields'), 'No fields');
    });
  });

  group('pre-chat form', () {
    final form = LibredeskSettings.fromJson(fullSettings()).preChatForm;

    test('identified customers can have it off', () {
      expect(form.resolve(visitor: false).enabled, isFalse);
    });

    test('visitors get their own title and fields', () {
      final visitors = form.resolve(visitor: true);
      expect(visitors.enabled, isTrue);
      expect(visitors.title, 'Before we start');
      expect(visitors.fields.single.type, LibredeskFieldType.phone);
    });

    test('without an override: enabled fields in order, list values', () {
      final everyone = LibredeskPreChatForm.fromJson(
        fullSettings()['prechat_form']! as Map<String, Object?>
          ..remove('users')
          ..remove('visitors'),
        attributes: const {
          9: ['Free', 'Gold'],
        },
      ).resolve(visitor: false);
      expect(everyone.title, 'About you');
      expect(everyone.fields.map((field) => field.key), [
        'name',
        'email',
        'plan',
      ]);
      expect(everyone.fields.last.options, ['Free', 'Gold']);
      expect(everyone.withoutDefaultFields().map((field) => field.key), [
        'plan',
      ]);
    });

    test('takes the list values from the settings answer', () {
      final settings = LibredeskSettings.fromJson({
        ...fullSettings(),
        'prechat_form': {
          'enabled': true,
          'fields': [
            {
              'key': 'plan',
              'type': 'list',
              'enabled': true,
              'custom_attribute_id': 9,
            },
          ],
        },
      });
      expect(
        settings.preChatForm.resolve(visitor: true).fields.single.options,
        ['Free', 'Gold'],
      );
    });

    test('an unknown field type is text', () {
      final field = LibredeskFormField.fromJson({'key': 'x', 'type': 'color'});
      expect(field.type, LibredeskFieldType.text);
    });
  });

  group('form values', () {
    const fields = [
      LibredeskFormField(key: 'name', required: true, isDefault: true),
      LibredeskFormField(
        key: 'email',
        type: LibredeskFieldType.email,
        isDefault: true,
      ),
      LibredeskFormField(key: 'age', type: LibredeskFieldType.number),
      LibredeskFormField(key: 'ok', type: LibredeskFieldType.checkbox),
      LibredeskFormField(key: 'day', type: LibredeskFieldType.date),
      LibredeskFormField(key: 'site', type: LibredeskFieldType.link),
      LibredeskFormField(
        key: 'phone',
        type: LibredeskFieldType.phone,
        isDefault: true,
      ),
    ];

    test('a required field must be filled', () {
      final values = LibredeskFormValues(fields);
      expect(values.requiredFilled, isFalse);
      expect(values.validate(), {'name': LibredeskFieldProblem.missing});
      values['name'] = ' Ada ';
      expect(values.requiredFilled, isTrue);
      expect(values.validate(), isEmpty);
      expect(values.formData, {'name': 'Ada'});
    });

    test('checks each kind of field', () {
      final values = LibredeskFormValues(fields, countryCode: '')
        ..['name'] = 'Ada'
        ..['email'] = 'not an email'
        ..['age'] = 'old'
        ..['day'] = '1 May'
        ..['site'] = 'example'
        ..['phone'] = 'call me';
      expect(values.validate(), {
        'email': LibredeskFieldProblem.invalidEmail,
        'age': LibredeskFieldProblem.invalidNumber,
        'day': LibredeskFieldProblem.invalidDate,
        'site': LibredeskFieldProblem.invalidLink,
        'phone': LibredeskFieldProblem.invalidPhone,
      });
      values['phone'] = '+33 6 12 34 56 78';
      expect(values.validate()['phone'], LibredeskFieldProblem.missing);
    });

    test('sends what the server takes', () {
      final values = LibredeskFormValues(fields, countryCode: 'fr')
        ..['name'] = 'Ada'
        ..['email'] = 'ada@example.com'
        ..['age'] = '36'
        ..['ok'] = true
        ..['day'] = '2026-05-01'
        ..['site'] = 'https://example.com'
        ..['phone'] = '06 12 34 56 78';
      expect(values.validate(), isEmpty);
      expect(values.formData, {
        'name': 'Ada',
        'email': 'ada@example.com',
        'age': 36,
        'ok': true,
        'day': '2026-05-01',
        'site': 'https://example.com',
        'phone': '06 12 34 56 78',
        'phone_country_code': 'FR',
      });
    });

    test('an unticked box and empty fields are left out', () {
      final values = LibredeskFormValues(fields, countryCode: 'FR')
        ..['name'] = 'Ada';
      expect(values.formData, {'name': 'Ada'});
    });

    test('a name over 128 characters is too long', () {
      final values = LibredeskFormValues(fields)..['name'] = 'a' * 129;
      expect(values.validate(), {'name': LibredeskFieldProblem.tooLong});
    });
  });

  group('business hours', () {
    final hours = LibredeskSettings.fromJson(
      fullSettings(),
    ).businessHours.first;

    // Monday 2026-12-14, in UTC; the business is at UTC+1.
    DateTime utc(int day, int hour, [int minute = 0]) =>
        DateTime.utc(2026, 12, day, hour, minute);

    test('open between its hours, closing minute included', () {
      expect(hours.isOpen(utc(14, 7), utcOffsetMinutes: 60), isTrue); // 08:00
      expect(hours.isOpen(utc(14, 6, 59), utcOffsetMinutes: 60), isFalse);
      expect(hours.isOpen(utc(14, 19), utcOffsetMinutes: 60), isTrue); // 20:00
      expect(hours.isOpen(utc(14, 19, 1), utcOffsetMinutes: 60), isFalse);
      expect(hours.isOpen(utc(15, 10), utcOffsetMinutes: 60), isFalse); // Tue
    });

    test('closed on a holiday', () {
      // Friday 2027-01-01, 10:00 at the business.
      expect(
        hours.isOpen(DateTime.utc(2027, 1, 1, 9), utcOffsetMinutes: 60),
        isFalse,
      );
    });

    test('says when it opens next', () {
      // Before opening on Monday: Monday 08:00, that is 07:00 UTC.
      expect(hours.nextOpening(utc(14, 5), utcOffsetMinutes: 60), utc(14, 7));
      // Monday evening: Friday 08:00.
      expect(hours.nextOpening(utc(14, 20), utcOffsetMinutes: 60), utc(18, 7));
      // Open: now.
      expect(hours.nextOpening(utc(14, 9), utcOffsetMinutes: 60), utc(14, 9));
      // Friday 2027-01-01 is a holiday: Monday 2027-01-04.
      expect(
        hours.nextOpening(DateTime.utc(2026, 12, 28, 20), utcOffsetMinutes: 60),
        DateTime.utc(2027, 1, 4, 7),
      );
    });

    test('nothing open for two weeks: no next opening', () {
      const closed = LibredeskBusinessHours(id: 3);
      expect(closed.isOpen(utc(14, 9)), isFalse);
      expect(closed.nextOpening(utc(14, 9)), isNull);
    });

    test('always open is always open', () {
      final always = LibredeskSettings.fromJson(
        fullSettings(),
      ).businessHours.last;
      expect(always.isOpen(utc(20, 3)), isTrue);
    });

    test('a conversation follows its team’s hours, else the default', () {
      final settings = LibredeskSettings.fromJson(fullSettings());
      expect(settings.hoursFor(null)?.id, 1);
      expect(settings.hoursFor(2)?.id, 2);
      final noTeam = LibredeskSettings.fromJson({
        ...fullSettings(),
        'show_office_hours_after_assignment': false,
      });
      expect(noTeam.hoursFor(2)?.id, 1);
      final off = LibredeskSettings.fromJson({
        ...fullSettings(),
        'show_office_hours_in_chat': false,
      });
      expect(off.hoursFor(2), isNull);
    });
  });

  group('messages', () {
    test('reads an AI assistant’s suggested replies and handoff form', () {
      final message = LibredeskMessage.fromJson({
        'uuid': 'm',
        'conversation_uuid': 'c',
        'content': 'Pick one',
        'author': {'type': 'ai_assistant', 'id': 3},
        'meta': {
          'suggested_replies': ['Yes', '', 'No'],
          'handoff_form_pending': true,
        },
      });
      expect(message.suggestedReplies, ['Yes', 'No']);
      expect(message.handoffFormPending, isTrue);
      final done = message.withHandoffFormDone();
      expect(done.handoffFormPending, isFalse);
      expect(done.suggestedReplies, ['Yes', 'No']);
      expect(
        done.withDelivery(LibredeskDelivery.failed).handoffFormPending,
        isFalse,
      );
    });

    test('a message without meta has none', () {
      final message = LibredeskMessage.fromJson({
        'uuid': 'm',
        'conversation_uuid': 'c',
        'meta': null,
      });
      expect(message.suggestedReplies, isEmpty);
      expect(message.handoffFormPending, isFalse);
    });

    test('reads an assignee’s availability', () {
      final author = LibredeskAuthor.fromJson({
        'id': 2,
        'availability_status': 'away_manual',
        'expectation': 'Back in an hour',
      });
      expect(author.isAvailable, isTrue);
      expect(author.expectation, 'Back in an hour');
      expect(const LibredeskAuthor().isAvailable, isFalse);
    });

    test('a thread carries its team’s opening hours', () {
      final thread = LibredeskThread.fromJson({
        'conversation': {'uuid': 'c'},
        'messages': null,
        'business_hours_id': 2,
        'working_hours_utc_offset': -300,
      });
      expect(thread.businessHoursId, 2);
      expect(thread.workingHoursUtcOffset, -300);
    });
  });

  group('help center', () {
    test('reads the tree, and the featured articles found in it', () {
      final help = LibredeskHelpCenter.fromJson({
        'name': 'Help',
        'locale': 'en',
        'url': 'https://help.example.com/en',
        'audience': {'tab': true},
        'featured_ids': [3, 99],
        'popular': [
          {'id': 1, 'slug': 'one', 'title': 'One'},
        ],
        'tree': [
          {
            'id': 10,
            'name': 'Cards',
            'articles': [
              {'id': 1, 'slug': 'one', 'title': 'One'},
            ],
            'children': [
              {
                'id': 11,
                'name': 'Lost card',
                'articles': [
                  {'id': 3, 'slug': 'three', 'title': 'Three'},
                ],
                'children': null,
              },
            ],
          },
        ],
      });
      expect(help.tab, isTrue);
      expect(help.hasArticles, isTrue);
      expect(help.articles.map((article) => article.slug), ['one', 'three']);
      expect(help.featured.single.title, 'Three');
      expect(help.collections.single.children.single.name, 'Lost card');
    });

    test('no featured article found: the most read ones', () {
      final help = LibredeskHelpCenter.fromJson({
        'featured_ids': [99],
        'popular': [
          {'id': 1, 'slug': 'one', 'title': 'One'},
        ],
        'tree': 'broken',
      });
      expect(help.hasArticles, isFalse);
      expect(help.featured.single.slug, 'one');
    });
  });

  group('campaigns', () {
    test('reads a delivery', () {
      final delivery = LibredeskCampaignDelivery.fromJson({
        'id': 'd',
        'campaign_id': 'c',
        'snapshot': {'message': 'Need help?', 'sender': 'Ada', 'avatar': '/a'},
      });
      expect(delivery.message, 'Need help?');
      expect(delivery.sender, 'Ada');
      expect(delivery.avatarUrl, '/a');
    });

    test('sends its context as the server reads it', () {
      expect(
        const LibredeskCampaignContext(
          url: 'https://app.example.com/cards',
          browserKey: 'b',
          sessionKey: 's',
          event: 'card_locked',
          activeSeconds: 12,
        ).toJson(),
        {
          'url': 'https://app.example.com/cards',
          'browser_key': 'b',
          'session_key': 's',
          'event': 'card_locked',
          'active_seconds': 12,
          'mobile': true,
        },
      );
    });
  });
}
