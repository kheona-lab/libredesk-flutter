import 'dart:async';

import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import 'api/libredesk_client.dart';
import 'api/libredesk_realtime.dart';
import 'api/campaign_models.dart';
import 'api/models.dart';
import 'core/campaign_tracker.dart';
import 'core/libredesk_controller.dart';
import 'core/session_store.dart';
import 'ui/campaign_banner.dart';
import 'ui/libredesk_messenger.dart';
import 'ui/libredesk_options.dart';
import 'ui/libredesk_strings.dart';
import 'ui/libredesk_theme.dart';

/// The in-app messenger of a Libredesk live chat inbox.
///
/// ```dart
/// await Libredesk.instance.initialize(
///   'https://support.example.com',
///   inboxId: '<inbox uuid>',
///   navigatorKey: navigatorKey,
/// );
/// Libredesk.instance.setUserJwtProvider(myBackend.libredeskToken);
/// await Libredesk.instance.loginIdentifiedUser();
/// await Libredesk.instance.displayMessenger();
/// ```
class Libredesk {
  Libredesk._();

  static final Libredesk _instance = Libredesk._();

  /// The one messenger of the app.
  static Libredesk get instance => _instance;

  /// The key a push carries: the id of the conversation to open.
  static const pushConversationKey = 'libredesk_conversation';

  LibredeskController? _controller;
  LibredeskOptions _options = const LibredeskOptions();
  GlobalKey<NavigatorState>? _navigatorKey;
  AppLifecycleListener? _lifecycle;
  final _themeMode = ValueNotifier(ThemeMode.system);
  final _destination = ValueNotifier<LibredeskDestination>(
    const LibredeskHome(),
  );
  final _unread = StreamController<int>.broadcast();
  final _hidden = StreamController<void>.broadcast();
  final _waitingChanges = StreamController<bool>.broadcast();
  LibredeskCampaignDelivery? _waiting;
  StreamSubscription<int>? _unreadSubscription;
  Route<void>? _route;
  LibredeskCampaignTracker? _tracker;
  OverlayEntry? _banner;

  /// Prepares the messenger. Call it once, before anything else; a second call
  /// replaces the first. It sends nothing to the server.
  ///
  /// [baseUrl] is your Libredesk, [inboxId] the live chat inbox's UUID. With a
  /// [navigatorKey] (the one of your `MaterialApp` or router), the `display…`
  /// methods need no context, and proactive messages can show.
  ///
  /// [campaignKeyStore] keeps this installation's key for proactive messages
  /// between launches, so a message shown once is not shown again; memory
  /// only by default.
  Future<void> initialize(
    String baseUrl, {
    required String inboxId,
    GlobalKey<NavigatorState>? navigatorKey,
    LibredeskOptions options = const LibredeskOptions(),
    LibredeskSessionStore? sessionStore,
    LibredeskSessionStore? campaignKeyStore,
    String? userAgent,
    http.Client? httpClient,
    LibredeskConnector? connector,
  }) async {
    final uri = Uri.parse(baseUrl);
    if (!{'https', 'http'}.contains(uri.scheme) || uri.host.isEmpty) {
      throw ArgumentError.value(baseUrl, 'baseUrl', 'Not a web address');
    }
    unawaited(_unreadSubscription?.cancel());
    _tracker?.dispose();
    _hideBanner();
    _controller?.dispose();
    final controller = LibredeskController(
      client: LibredeskClient(
        baseUrl: uri,
        inboxId: inboxId,
        userAgent: userAgent,
        httpClient: httpClient,
      ),
      sessionStore: sessionStore,
      connector: connector,
    );
    _controller = controller;
    _navigatorKey = navigatorKey;
    _options = options;
    _unreadSubscription = controller.unreadStream.listen(_unread.add);
    _setWaiting(null);
    final inMessenger =
        options.campaignDisplay == LibredeskCampaignDisplay.inMessenger;
    _tracker = LibredeskCampaignTracker(
      controller: controller,
      keyStore: campaignKeyStore,
      baseUrl: () => _campaignBase(controller, uri),
      canShow: () =>
          !controller.isMessengerOpen &&
          !(_route?.isActive ?? false) &&
          (inMessenger || _navigatorKey?.currentState?.overlay != null),
      onDelivery: inMessenger ? _setWaiting : _showBanner,
      keepAcrossScreens: inMessenger,
    );
    _lifecycle ??= AppLifecycleListener(
      onStateChange: (state) => _controller?.setForeground(
        state == AppLifecycleState.resumed ||
            state == AppLifecycleState.inactive,
      ),
    );
  }

  /// Whether [initialize] was called.
  bool get isInitialized => _controller != null;

  /// The state behind the messenger, for your own widgets.
  LibredeskController get controller =>
      _controller ??
      (throw StateError('Call Libredesk.instance.initialize first'));

  /// The options the messenger uses.
  LibredeskOptions get options => _options;

  /// The messenger's texts for [locale]: the app's, else the built-in ones
  /// in the inbox's language.
  LibredeskStrings stringsFor(Locale locale) {
    final strings = _options.strings;
    if (strings != null) return strings(locale);
    final settings = _controller?.settings;
    return LibredeskStrings.forInbox(
      locale,
      language: settings?.language ?? '',
      fallbackLanguage: settings?.fallbackLanguage ?? '',
    );
  }

  // ---------------------------------------------------------------- customer

  /// Sets the user token: a JWT your server signs with the inbox's secret.
  /// It says who the customer is, so nobody can pretend to be someone else.
  Future<void> setUserJwt(String jwt) async => controller.setUserJwt(jwt);

  /// Registers where fresh user tokens come from, asked when there is none yet
  /// or when the session has expired.
  void setUserJwtProvider(LibredeskUserJwtProvider provider) =>
      controller.setUserJwtProvider(provider);

  /// Stops asking for fresh user tokens.
  void removeUserJwtProvider() => controller.setUserJwtProvider(null);

  /// Signs in the customer named by the user token.
  ///
  /// The name, the email and the custom attributes come from the token too:
  /// Libredesk takes them from your server only.
  Future<void> loginIdentifiedUser() => controller.loginIdentifiedUser();

  /// Starts as a visitor. The inbox must let visitors start a conversation.
  Future<void> loginUnidentifiedUser() => controller.loginUnidentifiedUser();

  /// Signs out, and closes the messenger: the next person on this device sees
  /// nothing of the previous one.
  Future<void> logout() async {
    await hideMessenger();
    _hideBanner();
    _setWaiting(null);
    await controller.logout();
    await _tracker?.forgetIdentity();
  }

  /// Whether a customer is signed in.
  bool isUserLoggedIn() =>
      _controller?.identity == LibredeskIdentity.user &&
      _controller?.user != null;

  /// The signed-in customer, or null.
  LibredeskUser? fetchLoggedInUser() => _controller?.user;

  // ------------------------------------------------------------------ unread

  /// How many conversations have something unread.
  int unreadConversationCount() => _controller?.unreadConversationCount ?? 0;

  /// [unreadConversationCount], each time it changes.
  Stream<int> getUnreadStream() => _unread.stream;

  /// Whether a proactive message waits inside the messenger, with
  /// [LibredeskCampaignDisplay.inMessenger]: show it on your support button.
  bool hasWaitingCampaign() => _waiting != null;

  /// [hasWaitingCampaign], each time it changes.
  Stream<bool> getWaitingCampaignStream() => _waitingChanges.stream;

  void _setWaiting(LibredeskCampaignDelivery? delivery) {
    final changed = (_waiting == null) != (delivery == null);
    _waiting = delivery;
    if (changed) _waitingChanges.add(delivery != null);
  }

  // --------------------------------------------------------------- messenger

  /// Opens the messenger on the list of conversations.
  Future<void> displayMessenger({BuildContext? context}) =>
      _display(const LibredeskHome(), context);

  /// The same as [displayMessenger]: the list is the messenger's home.
  Future<void> displayMessages({BuildContext? context}) =>
      displayMessenger(context: context);

  /// Opens a new conversation with [message] ready to send.
  Future<void> displayMessageComposer(
    String message, {
    BuildContext? context,
  }) => _display(LibredeskComposer(message), context);

  /// Opens the conversation [uuid].
  Future<void> displayConversation(String uuid, {BuildContext? context}) =>
      _display(LibredeskOpenConversation(uuid), context);

  /// Closes the messenger.
  Future<void> hideMessenger() async {
    final route = _route;
    final navigator = route?.navigator;
    if (route == null || navigator == null) return;
    route.isCurrent ? navigator.pop() : navigator.removeRoute(route);
  }

  /// Emits each time the messenger closes.
  Stream<void> getWindowDidHideStream() => _hidden.stream;

  /// Light, dark, or like the app ([ThemeMode.system], the default).
  void setThemeMode(ThemeMode mode) => _themeMode.value = mode;

  // ---------------------------------------------------------------- campaigns

  /// Says the customer is on [path], a screen of your app, for proactive
  /// messages (Live chat → Proactive messages in Libredesk): `cards` becomes
  /// `https://app.example.com/cards` under [LibredeskOptions.campaignBaseUrl],
  /// which the campaigns' address rules match. A full `https://` address is
  /// kept as it is.
  ///
  /// Call it at each screen change. The time spent on the screen counts
  /// towards a campaign's delay; a message shows over the app when one
  /// applies. Nothing is asked before the first call, nor while nobody is
  /// signed in (visitor or customer), the messenger is open, something is
  /// unread, or the inbox has no proactive message on.
  void trackScreen(String path) => _tracker?.trackScreen(path);

  /// Says [name] happened on the current screen, such as `card_locked`: a
  /// campaign set on that event may show.
  void trackEvent(String name) => _tracker?.trackEvent(name);

  static Uri _campaignBase(LibredeskController controller, Uri server) {
    final configured = Libredesk.instance._options.campaignBaseUrl;
    if (configured != null) return configured;
    final website = Uri.tryParse(controller.settings?.websiteUrl ?? '');
    if (website != null &&
        {'https', 'http'}.contains(website.scheme) &&
        website.host.isNotEmpty) {
      return website;
    }
    return server;
  }

  void _showBanner(LibredeskCampaignDelivery delivery) {
    final overlay = _navigatorKey?.currentState?.overlay;
    final controller = _controller;
    if (overlay == null || controller == null) return;
    _hideBanner();
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (context) {
        final theme = _options.theme;
        final banner = CampaignBanner(
          delivery: delivery,
          theme: theme,
          strings: stringsFor(
            Localizations.maybeLocaleOf(context) ?? const Locale('en'),
          ),
          client: controller.client,
          onOpen: () {
            _hideBanner();
            unawaited(
              _tracker
                  ?.opened(delivery)
                  .then(
                    (_) => displayMessageComposer(''),
                    onError: (Object _) {},
                  ),
            );
          },
          onDismiss: () {
            _hideBanner();
            _tracker?.dismiss(delivery);
          },
        );
        if (!theme.followsInbox) return banner;
        return Theme(
          data: inboxThemeData(
            controller.settings?.branding ?? const LibredeskBranding(),
            Theme.of(context),
          ),
          child: banner,
        );
      },
    );
    _banner = entry;
    overlay.insert(entry);
  }

  void _hideBanner() {
    _banner?.remove();
    _banner = null;
  }

  // ------------------------------------------------------------------- pushes

  /// Gives Libredesk the phone's push token, so it can push the replies the
  /// customer gets while the app is closed. Null: no more pushes.
  ///
  /// The token is Firebase's, or Apple's own with
  /// [LibredeskPushService.apple]; the inbox's push settings need the key of
  /// that [service]. Call it at any time, and again when the token changes: it
  /// goes with whoever is signed in, now or later, and leaves at [logout].
  Future<void> sendTokenToLibredesk(
    String? token, {
    LibredeskPushService service = LibredeskPushService.firebase,
  }) => controller.setPushToken(token, service: service);

  /// Whether a push comes from Libredesk, and not from your app's own: it
  /// carries [pushConversationKey].
  bool isLibredeskPush(Map<String, dynamic> message) {
    final uuid = message[pushConversationKey];
    return uuid is String && uuid.isNotEmpty;
  }

  /// Opens the conversation of a tapped push.
  Future<void> handlePush(
    Map<String, dynamic> message, {
    BuildContext? context,
  }) async {
    if (!isLibredeskPush(message)) return;
    await displayConversation(
      message[pushConversationKey] as String, // why: checked just above
      context: context,
    );
  }

  // ------------------------------------------------------------------ helpers

  Future<void> _display(
    LibredeskDestination destination,
    BuildContext? context,
  ) async {
    final controller = this.controller;
    final waiting = _waiting;
    if (waiting != null && destination is LibredeskHome) {
      // The proactive message waiting inside: the messenger opens on it,
      // ready for a reply, as a pop-up tapped would.
      _setWaiting(null);
      unawaited(_tracker?.opened(waiting));
      destination = const LibredeskComposer('');
    } else if (waiting == null && destination is! LibredeskComposer) {
      // A proactive message is answered in the messenger, not over it.
      _tracker?.drop();
    }
    _hideBanner();
    _destination.value = destination;
    // Already open: it follows the destination.
    if (_route?.isActive ?? false) return;
    final navigator = context != null
        ? Navigator.of(context, rootNavigator: true)
        : _navigatorKey?.currentState;
    if (navigator == null) {
      throw StateError(
        'No navigator: give initialize a navigatorKey, or pass a context',
      );
    }
    final messenger = ValueListenableBuilder(
      valueListenable: _themeMode,
      builder: (context, mode, child) => _themed(context, mode, child!),
      child: LibredeskMessenger(
        controller: controller,
        options: _options,
        destination: _destination,
        onClose: () => unawaited(hideMessenger()),
      ),
    );
    final wide = MediaQuery.sizeOf(navigator.context).width >= 700;
    final Route<void> route = wide
        ? DialogRoute(
            context: navigator.context,
            builder: (_) => Dialog(
              clipBehavior: Clip.antiAlias,
              child: SizedBox(width: 460, height: 720, child: messenger),
            ),
          )
        : switch (_options.presentation) {
            LibredeskPresentation.page => MaterialPageRoute(
              fullscreenDialog: true,
              builder: (_) => messenger,
            ),
            LibredeskPresentation.sheet => ModalBottomSheetRoute(
              isScrollControlled: true,
              useSafeArea: true,
              showDragHandle: false,
              clipBehavior: Clip.antiAlias,
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
              ),
              // The messenger keeps the inbox's background to the edge.
              backgroundColor: Colors.transparent,
              builder: (_) => FractionallySizedBox(
                heightFactor: _options.sheetHeight,
                child: messenger,
              ),
            ),
          };
    _route = route;
    // Not awaited: like any display call, it returns once the messenger opens.
    unawaited(
      navigator.push(route).whenComplete(() {
        if (identical(_route, route)) _route = null;
        _hidden.add(null);
      }),
    );
  }

  static Widget _themed(BuildContext context, ThemeMode mode, Widget child) {
    final ambient = Theme.of(context);
    final brightness = switch (mode) {
      ThemeMode.system => ambient.brightness,
      ThemeMode.light => Brightness.light,
      ThemeMode.dark => Brightness.dark,
    };
    if (brightness == ambient.brightness) return child;
    return Theme(
      data: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: ambient.colorScheme.primary,
          brightness: brightness,
        ),
      ),
      child: child,
    );
  }
}
