import 'dart:async';
import 'dart:math';

import '../api/campaign_models.dart';
import '../api/libredesk_exception.dart';
import 'libredesk_controller.dart';
import 'session_store.dart';

/// Asks Libredesk for proactive messages as the customer moves through the
/// app, the way its web widget does on a site: each screen is a page with an
/// address, the time spent on it counts, and the app's events can trigger a
/// message.
///
/// Nothing runs until the app reports a screen or an event. It asks only
/// while the inbox has proactive messages on, someone is signed in (visitor
/// or customer), the app is in front, the messenger is closed, nothing is
/// unread and no message is on screen.
class LibredeskCampaignTracker {
  /// Creates a tracker for [controller].
  ///
  /// [keyStore] keeps this installation's key between launches; [baseUrl]
  /// gives the address screens are under; [canShow] says whether a message
  /// could be shown now; [onDelivery] shows one.
  LibredeskCampaignTracker({
    required this.controller,
    required this.onDelivery,
    required Uri Function() baseUrl,
    LibredeskSessionStore? keyStore,
    bool Function()? canShow,
    Random? random,
    this.keepAcrossScreens = false,
  }) : _baseUrl = baseUrl,
       _keyStore = keyStore ?? LibredeskMemorySessionStore(),
       _canShow = canShow ?? _always,
       _random = random ?? Random.secure() {
    sessionKey = newKey(_random);
  }

  static bool _always() => true;

  /// The shortest wait between two questions, and the first one.
  static const minGap = 2;

  /// The longest wait between two questions on the same screen.
  static const maxGap = 60;

  /// The longest event name the server takes.
  static const maxEventLength = 128;

  /// Whether a message received stays when the screen changes: one waiting
  /// inside the messenger does, a pop-up over a screen does not.
  final bool keepAcrossScreens;

  /// The state the tracker reads and asks through.
  final LibredeskController controller;

  /// Shows a delivery; the tracker waits until it is [dismiss]ed or
  /// [opened].
  final void Function(LibredeskCampaignDelivery delivery) onDelivery;

  final Uri Function() _baseUrl;
  final LibredeskSessionStore _keyStore;
  final bool Function() _canShow;
  final Random _random;

  /// This launch's key.
  late String sessionKey;

  /// The message on screen, if any.
  LibredeskCampaignDelivery? get showing => _showing;

  /// The address of the current screen, once one is reported.
  String? get url => _url;

  Timer? _ticker;
  String? _url;
  String _event = '';
  int _active = 0;
  int _elapsed = 0;
  int _gap = minGap;
  bool _asked = false;
  bool _busy = false;
  bool _loadingSettings = false;
  int _page = 0;
  LibredeskCampaignDelivery? _showing;
  Future<String>? _browserKey;

  /// A random UUID (version 4), as the server wants its keys.
  static String newKey(Random random) {
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = [
      for (final byte in bytes) byte.toRadixString(16).padLeft(2, '0'),
    ].join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }

  /// The customer is on [path], a screen of the app: `cards/123` or
  /// `/cards`, under [baseUrl]; or a full `https://` address.
  void trackScreen(String path) {
    _start();
    final url = _resolve(path);
    if (url == _url) return;
    _url = url;
    _page++;
    _active = 0;
    _elapsed = 0;
    _event = '';
    _asked = false;
    _gap = _firstGap;
    if (!keepAcrossScreens) _drop();
  }

  /// Something happened on the current screen, such as `card_locked`; a
  /// campaign set on that event may answer.
  void trackEvent(String name) {
    _start();
    _url ??= _resolve('');
    if (name.length <= maxEventLength) _event = name;
  }

  /// The message on screen was closed.
  void dismiss(LibredeskCampaignDelivery delivery) {
    if (!identical(_showing, delivery)) return;
    _showing = null;
    unawaited(_report(delivery, LibredeskCampaignEvent.dismissed));
  }

  /// The message on screen was tapped: the messenger opens on it.
  Future<void> opened(LibredeskCampaignDelivery delivery) async {
    if (identical(_showing, delivery)) _showing = null;
    await _report(delivery, LibredeskCampaignEvent.opened);
  }

  /// Forgets the message on screen without telling the server, as when the
  /// screen changes or the messenger opens.
  void drop() => _drop();

  /// A new person on this device: a new installation key, nothing shown.
  Future<void> forgetIdentity() async {
    _drop();
    // Nothing is asked until the app reports a screen again.
    _ticker?.cancel();
    _ticker = null;
    _url = null;
    final key = newKey(_random);
    _browserKey = Future.value(key);
    controller.campaignBrowserKey = key;
    await _keyStore.write(key);
  }

  /// Stops asking.
  void dispose() {
    _ticker?.cancel();
    _ticker = null;
  }

  int get _firstGap {
    final delay = controller.settings?.campaignDelay.inSeconds ?? 0;
    return max(minGap, delay);
  }

  void _start() {
    if (_ticker != null) return;
    _gap = _firstGap;
    unawaited(_ensureBrowserKey());
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void _drop() {
    _showing = null;
  }

  Future<String> _ensureBrowserKey() => _browserKey ??= () async {
    var key = await _keyStore.read();
    if (key == null || key.length != 36) {
      key = newKey(_random);
      await _keyStore.write(key);
    }
    controller.campaignBrowserKey = key;
    return key;
  }();

  String _resolve(String path) {
    final direct = Uri.tryParse(path);
    if (direct != null &&
        {'https', 'http'}.contains(direct.scheme) &&
        direct.host.isNotEmpty) {
      return '$direct';
    }
    final base = _baseUrl();
    final prefix = base.path.endsWith('/') ? base.path : '${base.path}/';
    final relative = path.startsWith('/') ? path.substring(1) : path;
    return '${base.replace(path: prefix, query: null, fragment: null)}'
        '$relative';
  }

  void _tick() {
    if (controller.identity == LibredeskIdentity.none) return;
    final settings = controller.settings;
    if (settings == null) {
      if (!_loadingSettings) {
        _loadingSettings = true;
        unawaited(
          controller
              .loadSettings()
              .then<void>(
                (_) => _gap = _firstGap,
                // Asked again at the next tick.
                onError: (Object _) {},
              )
              .whenComplete(() => _loadingSettings = false),
        );
      }
      return;
    }
    if (!settings.hasCampaigns || _url == null) return;
    // The time on a screen counts while it is in front and seen.
    if (!controller.isForeground || !_canShow()) return;
    _active++;
    _elapsed++;
    if (_elapsed < _gap ||
        _busy ||
        _showing != null ||
        controller.pendingCampaign != null ||
        controller.unreadConversationCount > 0) {
      return;
    }
    _elapsed = 0;
    _gap = _asked ? min(_gap * 2, maxGap) : minGap;
    _asked = true;
    unawaited(_ask());
  }

  Future<void> _ask() async {
    _busy = true;
    final page = _page;
    try {
      final key = await _ensureBrowserKey();
      final delivery = await controller.nextCampaign(
        LibredeskCampaignContext(
          url: _url!,
          browserKey: key,
          sessionKey: sessionKey,
          event: _event,
          activeSeconds: _active,
        ),
      );
      // Too late: another screen, or the messenger opened meanwhile.
      if (delivery == null || page != _page || !_canShow()) return;
      // The server takes a reply only to a message it knows was shown.
      await controller.reportCampaign(
        delivery,
        LibredeskCampaignEvent.displayed,
      );
      if (page != _page || !_canShow()) return;
      _showing = delivery;
      onDelivery(delivery);
    } on LibredeskException {
      return;
    } finally {
      _busy = false;
    }
  }

  Future<void> _report(
    LibredeskCampaignDelivery delivery,
    LibredeskCampaignEvent event,
  ) async {
    try {
      await controller.reportCampaign(delivery, event);
    } on LibredeskException {
      // Statistics only; the customer's action stands.
    }
  }
}
