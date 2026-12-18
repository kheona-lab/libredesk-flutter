import 'package:flutter/foundation.dart';

import 'json.dart';

/// A proactive message Libredesk picked for this customer now: support
/// writes first (Live chat → Proactive messages).
@immutable
class LibredeskCampaignDelivery {
  /// Creates a delivery.
  const LibredeskCampaignDelivery({
    required this.id,
    required this.message,
    this.campaignId = '',
    this.sender = '',
    this.avatarUrl = '',
  });

  /// Reads the `campaigns/next` answer.
  factory LibredeskCampaignDelivery.fromJson(Map<String, Object?> json) {
    final snapshot = json.object('snapshot');
    return LibredeskCampaignDelivery(
      id: json.requiredString('id'),
      campaignId: json.string('campaign_id'),
      message: snapshot.string('message'),
      sender: snapshot.string('sender'),
      avatarUrl: snapshot.string('avatar'),
    );
  }

  /// This delivery's id, which a reply names.
  final String id;

  /// The campaign it comes from.
  final String campaignId;

  /// The text, plain.
  final String message;

  /// Who it is from: an agent, or the brand.
  final String sender;

  /// The sender's picture, possibly relative to the server; empty when none.
  final String avatarUrl;
}

/// What the customer did with a proactive message, for its statistics.
enum LibredeskCampaignEvent {
  /// It was shown.
  displayed,

  /// It was tapped.
  opened,

  /// It was closed.
  dismissed,
}

/// Where the customer is, for Libredesk to pick a proactive message.
@immutable
class LibredeskCampaignContext {
  /// Creates a context.
  const LibredeskCampaignContext({
    required this.url,
    required this.browserKey,
    required this.sessionKey,
    this.event = '',
    this.activeSeconds = 0,
    this.mobile = true,
  });

  /// The screen, as a web address the campaign's address rules match.
  final String url;

  /// This installation's key (a UUID), the same across launches.
  final String browserKey;

  /// This launch's key (a UUID).
  final String sessionKey;

  /// The last event the app reported on this screen, empty when none.
  final String event;

  /// How long the customer has been on this screen, app in front.
  final int activeSeconds;

  /// Whether the device is a phone or tablet.
  final bool mobile;

  /// The request's body.
  Map<String, Object?> toJson() => {
    'url': url,
    'browser_key': browserKey,
    'session_key': sessionKey,
    'event': event,
    'active_seconds': activeSeconds,
    'mobile': mobile,
  };
}
