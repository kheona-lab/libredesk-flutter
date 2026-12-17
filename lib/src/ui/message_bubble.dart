import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import 'libredesk_messenger.dart';
import 'message_html.dart';

/// One message.
class MessageBubble extends StatelessWidget {
  /// Creates the widget.
  const MessageBubble({
    super.key,
    required this.scope,
    required this.message,
    required this.showAuthor,
    required this.onRetry,
  });

  /// The messenger around it.
  final MessengerScope scope;

  /// The message.
  final LibredeskMessage message;

  /// Whether the author differs from the message above.
  final bool showAuthor;

  /// Sends it again, after a failure.
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = scope.theme;
    final mine = message.author.isCustomer;
    final failed = message.delivery == LibredeskDelivery.failed;
    final style = theme.body.copyWith(
      color: mine ? theme.onCustomerBubble : theme.onAgentBubble,
    );
    final linkColor = mine ? theme.onCustomerBubble : theme.accent;
    final resolve = scope.controller.client.resolve;
    final hasText = message.content.trim().isNotEmpty;
    final bubble = Container(
      constraints: const BoxConstraints(maxWidth: 480),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: mine ? theme.customerBubble : theme.agentBubble,
        borderRadius: BorderRadius.circular(theme.theme.bubbleRadius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          if (hasText && message.isHtml)
            MessageHtml(
              message.content,
              style: style,
              linkColor: linkColor,
              resolve: resolve,
              onOpenUrl: scope.openUrl,
            )
          else if (hasText)
            MessageText(
              message.content,
              style: style,
              linkColor: linkColor,
              onOpenUrl: scope.openUrl,
            ),
          for (final file in message.attachments)
            AttachmentView(scope: scope, file: file, style: style),
        ],
      ),
    );
    final name = message.author.name;
    return Padding(
      padding: EdgeInsets.only(top: showAuthor ? 12 : 4),
      child: Column(
        crossAxisAlignment: mine
            ? CrossAxisAlignment.end
            : CrossAxisAlignment.start,
        spacing: 4,
        children: [
          if (showAuthor && !mine && name.isNotEmpty)
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: [
                _Avatar(scope: scope, author: message.author),
                Flexible(child: Text(name, style: theme.caption)),
              ],
            ),
          FractionallySizedBox(
            widthFactor: 0.82,
            alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
            child: Align(
              alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
              child: failed
                  ? GestureDetector(onTap: onRetry, child: bubble)
                  : bubble,
            ),
          ),
          if (failed)
            Semantics(
              button: true,
              child: GestureDetector(
                onTap: onRetry,
                child: Text(
                  scope.strings.notSent,
                  style: theme.caption.copyWith(color: theme.error),
                ),
              ),
            )
          else
            Text(
              message.delivery == LibredeskDelivery.sending
                  ? scope.strings.sending
                  : MaterialLocalizations.of(context).formatTimeOfDay(
                      TimeOfDay.fromDateTime(message.createdAt),
                      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(
                        context,
                      ),
                    ),
              style: theme.caption,
            ),
        ],
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.scope, required this.author});

  final MessengerScope scope;
  final LibredeskAuthor author;

  @override
  Widget build(BuildContext context) {
    final uri = scope.controller.client.resolve(author.avatarUrl);
    return CircleAvatar(
      radius: 12,
      backgroundColor: scope.theme.accent,
      foregroundImage: uri == null
          ? null
          : NetworkImage(
              uri.toString(),
              webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
            ),
      // The initial stays when the picture cannot be read.
      onForegroundImageError: uri == null ? null : (_, _) {},
      child: Text(
        author.name.characters.first.toUpperCase(),
        style: scope.theme.caption.copyWith(color: scope.theme.onAccent),
      ),
    );
  }
}

/// A file in a message: a picture as itself, anything else by name.
class AttachmentView extends StatelessWidget {
  /// Creates the widget.
  const AttachmentView({
    super.key,
    required this.scope,
    required this.file,
    required this.style,
  });

  /// The messenger around it.
  final MessengerScope scope;

  /// The file.
  final LibredeskAttachment file;

  /// The text's style.
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final client = scope.controller.client;
    final uri = client.resolve(file.url);
    final named = _NamedFile(
      name: file.name.isEmpty ? scope.strings.attachment : file.name,
      size: file.size,
      icon: scope.theme.theme.icons.file,
      style: style,
      onTap: uri == null ? null : () => scope.openUrl(uri),
    );
    if (!file.isImage || uri == null) return named;
    return MessagePicture(
      client.resolve(file.thumbnailUrl) ?? uri,
      label: file.name,
      onTap: () => scope.openUrl(uri),
      fallback: named,
    );
  }
}

class _NamedFile extends StatelessWidget {
  const _NamedFile({
    required this.name,
    required this.size,
    required this.icon,
    required this.style,
    required this.onTap,
  });

  final String name;
  final int size;
  final Widget icon;
  final TextStyle style;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: onTap != null,
    child: GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          IconTheme.merge(
            data: IconThemeData(color: style.color, size: 20),
            child: icon,
          ),
          Flexible(
            child: Text(
              size > 0 ? '$name (${_size(size)})' : name,
              style: style,
            ),
          ),
        ],
      ),
    ),
  );

  static String _size(int bytes) => bytes < 1000000
      ? '${(bytes / 1000).ceil()} KB'
      : '${(bytes / 1000000).toStringAsFixed(1)} MB';
}
