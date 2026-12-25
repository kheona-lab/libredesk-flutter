# libredesk_flutter

[![pub package](https://img.shields.io/pub/v/libredesk_flutter.svg)](https://pub.dev/packages/libredesk_flutter) [![pub likes](https://img.shields.io/pub/likes/libredesk_flutter)](https://pub.dev/packages/libredesk_flutter/score) [![license: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

An in-app messenger for [Libredesk](https://libredesk.io) live chat, for iOS, Android and web: conversations,
attachments, live replies, unread counts, the inbox's home cards and help center, pre-chat and handoff forms, quick
replies, office hours, transcripts and proactive messages. Written in Dart only, with an interface modelled on
Intercom's Flutter SDK.

**The inbox's settings drive it.** What support sets on the live chat inbox in Libredesk changes the messenger at its
next opening, with no app release: see [What the inbox's settings do](#what-the-inbox-settings-do).

Community project, not affiliated with Libredesk. Tested with Libredesk 2.10.

```dart
await Libredesk.instance.initialize(
  'https://support.example.com',
  inboxId: '<the live chat inbox UUID>',
  navigatorKey: navigatorKey, // the one of your MaterialApp or router
);

Libredesk.instance.setUserJwtProvider(myBackend.fetchLibredeskToken);
await Libredesk.instance.loginIdentifiedUser();
await Libredesk.instance.displayMessenger();
```

## Install

<!-- x-release-please-start-version -->
```yaml
dependencies:
  libredesk_flutter: ^0.1.0
```
<!-- x-release-please-end -->

Or `flutter pub add libredesk_flutter`.

Flutter 3.50 or later.

## Sign customers in

Your server says who the customer is: it signs a short-lived JWT with the inbox's secret (HS256). **The secret never goes
in the app.**

```json
{
  "external_user_id": "your own user id",
  "email": "ada@example.com",
  "first_name": "Ada",
  "last_name": "Lovelace",
  "contact_custom_attributes": { "plan": "gold" },
  "exp": 1767225600
}
```

`external_user_id`, `email`, `first_name` and `exp` are required. Names, email and attributes are updated from the token at
each sign-in, so there is no `updateUser`: Libredesk takes them from your server only.

`setUserJwtProvider` is asked for a token when there is none yet, and again when the session has expired. For someone who
is not signed in, call `loginUnidentifiedUser()` (the inbox must let visitors start a conversation). A visitor's
conversation lasts as long as the app runs; give `initialize` a `sessionStore` backed by secure storage to keep it longer.

Call `logout()` when your user signs out.

## Coming from Intercom

| `Intercom.instance` | `Libredesk.instance` |
|---|---|
| `initialize(appId, …)` | `initialize(baseUrl, inboxId: …)` |
| `setUserJwt`, `setUserJwtProvider`, `removeUserJwtProvider` | the same |
| `loginIdentifiedUser(userId/email)` | `loginIdentifiedUser()`: the token says who |
| `loginUnidentifiedUser`, `logout`, `isUserLoggedIn` | the same |
| `fetchLoggedInUserAttributes` | `fetchLoggedInUser` |
| `updateUser` | claims of the user token |
| `displayMessenger`, `displayMessages`, `displayMessageComposer`, `displayConversation`, `hideMessenger` | the same |
| `unreadConversationCount`, `getUnreadStream`, `getWindowDidHideStream` | the same, typed |
| `setLauncherVisibility` | the `LibredeskLauncher` widget, where you want it |
| `setThemeMode` | the same, with Flutter's `ThemeMode` |
| `sendTokenToIntercom` | `sendTokenToLibredesk`, see below |
| `isIntercomPush`, `handlePush` | `isLibredeskPush`, `handlePush` |
| Help center, articles | built in, from the inbox's help center |
| `logEvent` | `trackEvent`, with `trackScreen`, for proactive messages |
| Carousels, surveys, tickets | not available |

Every call that reaches the server throws a `LibredeskException`, with a `kind` to branch on.

## Make it yours

**By default the messenger looks like Libredesk's own web widget**, from the inbox's settings in Libredesk (Live chat →
appearance): its main colour, light or dark, the home screen's logo, background, greeting and button text, on
Libredesk's neutral greys (`LibredeskTheme.inbox()`). Support changes them in Libredesk, with no app release.

**Or draw it with your own design system**: pass a `LibredeskTheme(...)`. `LibredeskOptions` takes the look, the words,
how it comes up and what the SDK leaves to your app:

```dart
options: LibredeskOptions(
  theme: LibredeskTheme(
    accentColor: brand.gold,
    scaffold: (context, page) => MyPage(title: page.title, onBack: page.onBack, child: page.child),
    primaryButton: (context, button) => MyButton(button.label, onPressed: button.onPressed),
  ),
  strings: (locale) => LibredeskStrings.forLocale(locale), // English and French are built in
  pickFile: (context) async { /* your file picker; without it, no attachment button */ },
  onOpenUrl: (uri) { /* the browser by default; also the home screen's links */ },
  onTranscript: (context, transcript) { /* save or share transcript.bytes; copied to the clipboard by default */ },
  campaignBaseUrl: Uri.parse('https://app.example.com/'), // where trackScreen's paths live
  presentation: LibredeskPresentation.sheet, // a sheet over the app; a full-screen page by default
  sheetHeight: 0.85, // the share of the screen the sheet covers (the default)
  campaignDisplay: LibredeskCampaignDisplay.popup, // proactive messages over the app; .inMessenger keeps them inside it
),
```

The built-in words follow the inbox's language (English or French, else the device's); your own `strings` always win.
A custom `scaffold` gets `page.subtitle` (office hours) and `page.actions` (help, transcript) to draw in its bar; the new
icons are in `LibredeskTheme.icons` and the outline colour in `borderColor`.

With `LibredeskTheme(...)`, anything left out comes from your `ThemeData`. A wide window (700 points and more) always
gets a panel in the middle. To embed the messenger in a page of your own, use the `LibredeskMessenger`
widget. To draw everything yourself, use `LibredeskController`, which the built-in screens are made of.

## Pages and their bar

A conversation's bar is the web widget's: who answers (the assignee, else the inbox's brand name and logo), with the line about office hours or reply times under it, over a hairline; only the home screen takes the inbox's colours; the help centre and articles have the page's bar too. Pages slide as on iOS, a page pushed coming in from the trailing edge, and back in reverse; nothing moves with reduced motion. With your own `scaffold`, `LibredeskPageSpec.avatar` gives who answers.

## Proactive messages

Libredesk's proactive messages (Live chat → Proactive messages) work for customers and visitors. Tell the SDK where the
customer is, and what happens:

```dart
Libredesk.instance.trackScreen('cards');        // https://app.example.com/cards
Libredesk.instance.trackEvent('card_locked');   // a campaign set on this event may show
```

Nothing is asked before the first call, nor while nobody is signed in, the messenger is open, something is unread or
the inbox has no proactive message on. Time counts while the app is in front, after the inbox's delay; then the SDK
asks again after 2, 4, 8… up to 60 seconds on the same screen. A message shows over the app (sender, picture, text);
a tap opens the messenger to answer it, the cross closes it. Pass a `campaignKeyStore` to `initialize` to keep this
installation's key between launches, so a message shown once is not shown again; sign-out makes a new one.


To keep them inside the messenger instead, pass `campaignDisplay: LibredeskCampaignDisplay.inMessenger`: nothing pops up over the app; the message waits, `Libredesk.instance.hasWaitingCampaign()` (and `getWaitingCampaignStream()`) says so, for a dot on your support button, and opening the messenger opens it, ready for the reply. A message waits across screens, and no other is asked for meanwhile; signing out drops it.
## Satisfaction surveys

When the inbox asks for one (Libredesk → Inboxes → the inbox → CSAT), a resolved conversation ends on a survey, shown in it as on the web widget: five faces from poor to excellent, an optional comment (500 characters), then thanks with what was sent. A rating, a comment or both can be sent, once. `LibredeskController.answerSurvey` sends one from your own interface; `LibredeskMessage.survey` says whether a message carries one.

## Push notifications

Libredesk pushes the replies a customer gets while the app is closed. It reaches Android and iOS through your Firebase
project, or iOS directly through Apple, see below.
It needs a Libredesk that has **Push notifications** in the live chat inbox's settings.

1. In Firebase, *Project settings → Service accounts*, generate a private key. Paste the file in Libredesk: Inboxes → the
   live chat inbox → Setup → Push notifications. For iOS, also give Firebase your APNs key.
2. Add `firebase_messaging` to your app, ask for the permission, and give the SDK the phone's token. It goes with whoever
   is signed in, now or later, and leaves at sign-out:

   ```dart
   final messaging = FirebaseMessaging.instance;
   await messaging.requestPermission();
   Future<void> save(String? token) async {
     try {
       await Libredesk.instance.sendTokenToLibredesk(token);
     } on LibredeskException catch (error) {
       debugPrint('No pushes from support: $error'); // such as no key in the inbox
     }
   }

   await save(await messaging.getToken());
   messaging.onTokenRefresh.listen(save);
   ```

   A sign-out while offline is told to Libredesk once the SDK is online again, if the app is still running. To be sure
   that nothing shows on a phone that changes hands, also call `messaging.deleteToken()` at sign-out.

3. Open the conversation of a tapped push. `isLibredeskPush` tells Libredesk's pushes from your app's own:

   ```dart
   void onTap(RemoteMessage message) {
     if (Libredesk.instance.isLibredeskPush(message.data)) {
       Libredesk.instance.handlePush(message.data);
     } else {
       // your own push
     }
   }

   FirebaseMessaging.onMessageOpenedApp.listen(onTap);
   final first = await messaging.getInitialMessage(); // the app was closed
   if (first != null) onTap(first);
   ```

### iOS without Firebase

1. In your Apple developer account, *Keys*, create a key with Apple Push Notifications service. Paste the `.p8` file in the
   same settings as **Apple push key**, with its key ID, your team ID and the app's bundle ID. The key must work in
   Apple's *Production* environment, which App Store and TestFlight builds use.
2. Give the SDK the token iOS gives your app in `didRegisterForRemoteNotificationsWithDeviceToken`, in hexadecimal:

   ```dart
   await Libredesk.instance.sendTokenToLibredesk(token, service: LibredeskPushService.apple);
   ```

3. When a push is tapped, pass its `userInfo` to `isLibredeskPush` and `handlePush`.

The SDK has no native code: getting the token and the tap from iOS is up to your app or a plugin. Android can keep using
Firebase in the same inbox. Builds run from Xcode use Apple's sandbox: Libredesk tries it when production does not know the
phone, but the key must be valid there too.

When an app that used Firebase on iOS moves to Apple, call `FirebaseMessaging.instance.deleteToken()` once. Otherwise
its customers get each reply twice.

### Your own push service

To send the pushes yourself instead, leave the keys empty and use Libredesk's `contact.message_unread` webhook:
copy its `push_data` into the push's data. Do one or the other, or the customer gets each reply twice.

The SDK disconnects while the app is in the background: that is how Libredesk knows to push.

## On the web

Libredesk sends no CORS headers on its chat API, so a browser refuses to call it from another origin. Serve it under your
app's own address and use that as the `baseUrl` (its path is kept):

```nginx
location /support/ {
  proxy_pass https://support.example.com/;
  proxy_ssl_server_name on;
  proxy_http_version 1.1;
  proxy_set_header Upgrade $http_upgrade;
  proxy_set_header Connection "upgrade";
}
```

## Limits

- The server sends a conversation's last 400 messages, and 200 conversations.
- A file can be sent once the conversation exists, not with its first message.
- A proactive message pops up only over a `MaterialApp` whose `navigatorKey` was given to `initialize`; with `LibredeskCampaignDisplay.inMessenger` it needs none.

## What the inbox settings do

| Inbox setting | What the messenger does |
|---|---|
| Colours, light/dark, logo, home background (colour, gradient, picture), fade | the look with `LibredeskTheme.inbox()` |
| Greeting, introduction (`{{ .FirstName }}` fields filled) | the home screen's header |
| Home apps: announcements, external links | cards on the home screen; a link opens through `onOpenUrl` |
| Home apps: help center | a search card with the featured articles |
| Help center, per audience *tab* | a help button on the home screen: search, collections, articles |
| Chat introduction, notice banner | at the top of a conversation |
| Allow start conversation, prevent multiple conversations | the "new message" button |
| Prevent reply to closed conversation | no composer in a closed conversation |
| Start conversation button text | the button's text |
| Quick replies | chips that send their text, in a new conversation |
| Direct to conversation (per audience, else the inbox's) | opens on the last conversation, or a new one |
| Pre-chat form, per-audience overrides | asked before the first message; name, email and phone left out for a signed-in customer |
| Pre-chat form *handoff only* | the handoff form, when an AI assistant hands over |
| Reply expectation, office hours in chat, after assignment | under the conversation's title: when support is back, or how long a reply takes |
| Features: file upload, emoji, transcript | the attachment button (with `pickFile`), an emoji panel, a transcript button |
| Show powered by | "Powered by Libredesk" under the conversation |
| Language, fallback language | the built-in words and the help center's language; the app's `strings` win |
| Proactive messages, campaign delay | with `trackScreen` / `trackEvent`, see above |
| AI assistant's suggested replies | chips under its last message |
| Launcher (position, logo, spacing), widget's own colours | none: the app places `LibredeskLauncher` itself |
| Trusted domains, blocked IPs | none: they check a web page's origin and address, which an app has not |
| Session duration, conversation continuity | none: the app's token decides the session, and Libredesk's emails cover continuity |

## Try it

```bash
cd example
flutter run --dart-define=LIBREDESK_URL=https://support.example.com \
  --dart-define=LIBREDESK_INBOX=<uuid> --dart-define=LIBREDESK_USER_JWT=<jwt>
```

## Test against a real server

`flutter test` needs no server. `live/live_test.dart` checks the SDK against a real Libredesk, with an agent answering
through its API. It writes conversations: use a test server. Its push test needs a Firebase and an
Apple key in the inbox, any well-formed ones.

```bash
LIBREDESK_URL=http://127.0.0.1:9000 LIBREDESK_INBOX=<uuid> LIBREDESK_SECRET=<inbox secret> \
  LIBREDESK_AGENT=<agent email> LIBREDESK_PASSWORD=<password> flutter test live/live_test.dart
```

## Licence

MIT. Libredesk itself is AGPL-3.0: this SDK talks to it over its documented
[Widget API](https://docs.libredesk.io/api-reference/widget-api) and contains none of its code. **Keep it so: never copy
from Libredesk's sources into this repository.**
