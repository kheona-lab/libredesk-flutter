import 'package:material_ui/material_ui.dart';

import '../api/campaign_models.dart';
import '../api/libredesk_client.dart';
import 'libredesk_strings.dart';
import 'libredesk_theme.dart';

/// A proactive message over the app: who it is from and what they say.
/// Tapping it opens the messenger to answer; the cross closes it.
class CampaignBanner extends StatelessWidget {
  /// Creates the banner.
  const CampaignBanner({
    super.key,
    required this.delivery,
    required this.theme,
    required this.strings,
    required this.client,
    required this.onOpen,
    required this.onDismiss,
  });

  /// The message.
  final LibredeskCampaignDelivery delivery;

  /// The look.
  final LibredeskTheme theme;

  /// The texts.
  final LibredeskStrings strings;

  /// Resolves the sender's picture.
  final LibredeskClient client;

  /// Opens the messenger on it.
  final VoidCallback onOpen;

  /// Closes it.
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final look = ResolvedLibredeskTheme(context, theme);
    final avatar = client.resolve(delivery.avatarUrl);
    final initial = delivery.sender.trim().isEmpty
        ? ''
        : delivery.sender.trim().characters.first.toUpperCase();
    return SafeArea(
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Semantics(
              liveRegion: true,
              child: Material(
                color: look.background,
                elevation: 6,
                clipBehavior: Clip.antiAlias,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(color: look.border),
                ),
                child: InkWell(
                  onTap: onOpen,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 4, 14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 12,
                      children: [
                        CircleAvatar(
                          radius: 18,
                          backgroundColor: look.accent,
                          foregroundImage: avatar == null
                              ? null
                              : NetworkImage(
                                  avatar.toString(),
                                  webHtmlElementStrategy:
                                      WebHtmlElementStrategy.fallback,
                                ),
                          onForegroundImageError: avatar == null
                              ? null
                              : (_, _) {},
                          child: Text(
                            initial,
                            style: look.caption.copyWith(color: look.onAccent),
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 4,
                            children: [
                              if (delivery.sender.isNotEmpty)
                                Text(
                                  delivery.sender,
                                  style: look.caption.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              Text(
                                delivery.message,
                                maxLines: 4,
                                overflow: TextOverflow.ellipsis,
                                style: look.body,
                              ),
                              Text(
                                strings.reply,
                                style: look.caption.copyWith(
                                  color: look.accent,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: onDismiss,
                          tooltip: strings.dismiss,
                          color: look.secondaryText,
                          icon: theme.icons.close,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
