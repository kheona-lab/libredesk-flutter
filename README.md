# libredesk_flutter

An in-app messenger for [Libredesk](https://libredesk.io) live chat, for iOS, Android and web: conversations,
attachments, live replies, unread counts. Written in Dart only, with an interface modelled on Intercom's Flutter SDK.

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

```yaml
dependencies:
  libredesk_flutter:
    git:
      url: https://github.com/kheona-lab/libredesk-flutter.git
      ref: v0.1.0
```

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
| `sendTokenToIntercom` | your own push service, see below |
| `isIntercomPush`, `handlePush` | `isLibredeskPush`, `handlePush` |
| Help center, articles, carousels, surveys, tickets, events | not available |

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
  onOpenUrl: (uri) { /* the browser by default */ },
  presentation: LibredeskPresentation.sheet, // a sheet over the app; a full-screen page by default
),
```

With `LibredeskTheme(...)`, anything left out comes from your `ThemeData`. A wide window (700 points and more) always
gets a panel in the middle. To embed the messenger in a page of your own, use the `LibredeskMessenger`
widget. To draw everything yourself, use `LibredeskController`, which the built-in screens are made of.

## Push notifications

Libredesk does not send pushes to customers' phones. Your server can, from its `message.created` webhook, with your own
push service:

1. Check `X-Libredesk-Signature`, and skip private notes and the customer's own messages.
2. Send a push to that customer with `libredesk_conversation: <conversation uuid>` in its data.
3. When it is tapped, call `Libredesk.instance.handlePush(data)`.

While the app is in the background the SDK disconnects, so Libredesk's own emails about unread replies work too.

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
- Pre-chat forms, satisfaction surveys, proactive messages and office hours are not shown.

## Try it

```bash
cd example
flutter run --dart-define=LIBREDESK_URL=https://support.example.com \
  --dart-define=LIBREDESK_INBOX=<uuid> --dart-define=LIBREDESK_USER_JWT=<jwt>
```

## Test against a real server

`flutter test` needs no server. `live/live_test.dart` checks the SDK against a real Libredesk, with an agent answering
through its API. It writes conversations: use a test server.

```bash
LIBREDESK_URL=http://127.0.0.1:9000 LIBREDESK_INBOX=<uuid> LIBREDESK_SECRET=<inbox secret> \
  LIBREDESK_AGENT=<agent email> LIBREDESK_PASSWORD=<password> flutter test live/live_test.dart
```

## Licence

MIT. Libredesk itself is AGPL-3.0: this SDK talks to it over its documented
[Widget API](https://docs.libredesk.io/api-reference/widget-api) and contains none of its code. **Keep it so: never copy
from Libredesk's sources into this repository.**
