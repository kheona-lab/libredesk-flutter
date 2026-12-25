# libredesk-flutter

Community Flutter SDK for Libredesk live chat. Current state only. Human entry point: [README.md](README.md).

## Rules

- **Never name an app, a company, a host or a person that uses it**, anywhere: code, tests, docs, commits, PRs. Use
  `support.example.com`.
- **Never copy from Libredesk's sources** (AGPL-3.0; this repository is MIT). Work from its documented Widget API and from
  what a server answers.
- **No native code and no plugin that adds a permission.** A file picker, secure storage and Firebase stay the app's, through
  `LibredeskOptions.pickFile`, `LibredeskSessionStore`, `sendTokenToLibredesk` and `handlePush`.
- **Intercom's Flutter SDK is the model** for names and behaviour of `Libredesk.instance`. Depart from it only where
  Libredesk works differently, and say so in the README's table.
- Never log a user token or a session token.
- Every colour, text style and icon of `lib/src/ui` comes from `ResolvedLibredeskTheme`; every text from `LibredeskStrings`.
- Tests: `flutter test`. Flutter has no coverage target. After a change in `lib/src/api` or `lib/src/core`, run
  `live/live_test.dart` too, against a test server.

## Layout

| Path | What |
|---|---|
| `lib/src/libredesk.dart` | `Libredesk.instance`, the Intercom-style interface |
| `lib/src/api/` | One method per HTTP route (`LibredeskClient`), live updates (`LibredeskRealtime`), models, errors |
| `lib/src/core/` | `LibredeskController`: session, conversations, unread count, help, forms, office hours; `LibredeskCampaignTracker`: proactive messages; no widget |
| `lib/src/ui/` | The messenger, its theme and its words |
| `test/fake_libredesk.dart` | A Libredesk in memory, answering as 2.10 does |
| `live/` | The same SDK against a real server, by hand |
| `example/` | An app |

## Behaviour worth knowing (Libredesk 2.10)

- The server drops a WebSocket silent for 20 s: ping every 8 s.
- `auth/exchange` returns the customer's existing session when there is one: two devices share a token, so a sign-out
  never ends it on the server.
- A live `new_message` may carry files without an address: the conversation is read again.
- An upload's answer has no file address either.
- `conversations` is `null`, not `[]`, when empty.
- A message's limit (10 000) is in bytes.
- No CORS headers on the chat API: README, "On the web".
- The session is checked by epoch (`_epoch`): an answer for the previous customer is dropped.
- `help`, `help/search`, `help/articles/…`, `campaigns/next`, `campaigns/event` take an optional token: without one
  the server counts a visitor. `help` answers `data: null` when the inbox has no help center.
- `handoff-form` and `campaigns/event` answer `true`, not an object (`_postAny`). `transcript` is `text/plain` with a
  `Content-Disposition` filename, 403 when the inbox's transcript feature is off.
- `browser_key` and `session_key` must be UUIDs. A reply to a proactive message (`conversations/init` with
  `delivery_id` + `browser_key`) is taken only after `displayed` was reported, and `displayed` fails (409) after a
  minute: the SDK reports it before showing the message, and drops the message if that fails.
- `default_business_hours_id` is left out of the settings when unset (omitempty): office hours then show only for a
  conversation whose team carries business hours.
- `LibredeskErrorKind` is not extended (a new value breaks apps' exhaustive switches): 404 and 409 are `invalidRequest`.
- `push-devices` (POST, DELETE) is newer than 2.10: an inbox without the key of that service (`fcm` or `apns`), or an older server, refuses it, and
  the SDK stays quiet except to the app's own `sendTokenToLibredesk` call. A sign-out must call DELETE, since the server
  keeps the session; DELETE needs no session, so it works after expiry and is retried until answered (`_pushStopped`,
  in memory only).

## Releases

release-please: one `vX.Y.Z` tag per release. It also moves the version in `example/pubspec.lock` (CI enforces it) and
the README's install line.

Merging the release PR publishes to [pub.dev](https://pub.dev/packages/libredesk_flutter): its tag starts
`.github/workflows/publish.yml`. No secret: the package's Admin page on pub.dev must have GitHub Actions publishing on
for this repository, tag pattern `v{{version}}`. A published version cannot be replaced. 0.1.0 was published by hand;
0.2.0 was tagged before the workflow existed, so it can only be published by hand.

`libredeskSdkVersion` (`lib/src/api/libredesk_client.dart`) is moved by release-please.

## Open items

- Satisfaction surveys (CSAT): not built.
- `live/live_test.dart` not run against a server with a help center, forms, office hours or proactive messages:
  the new routes are checked against `test/fake_libredesk.dart` only.
