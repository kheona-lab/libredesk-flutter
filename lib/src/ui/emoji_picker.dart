import 'package:material_ui/material_ui.dart';

import 'libredesk_messenger.dart';

/// A grid of common emoji, in place of the keyboard.
class EmojiPicker extends StatelessWidget {
  /// Creates the picker.
  const EmojiPicker({super.key, required this.scope, required this.onPicked});

  /// The messenger around it.
  final MessengerScope scope;

  /// Takes the emoji tapped.
  final ValueChanged<String> onPicked;

  /// The emoji offered: faces, hands, hearts and a few everyday things.
  static const emoji = [
    '😀', '😃', '😄', '😁', '😆', '😅', '😂', '🙂', '😉', '😊', //
    '😇', '🥰', '😍', '🤩', '😘', '😋', '😜', '🤗', '🤔', '🤨',
    '😐', '😑', '😶', '🙄', '😏', '😌', '😔', '😴', '😷', '🤒',
    '😎', '🤓', '😕', '😟', '🙁', '😮', '😲', '😳', '🥺', '😢',
    '😭', '😱', '😖', '😞', '😓', '😩', '😤', '😡', '🤯', '🥳',
    '👍', '👎', '👌', '✌️', '🤞', '👏', '🙌', '🙏', '💪', '👋',
    '❤️', '🧡', '💛', '💚', '💙', '💜', '🖤', '💔', '✨', '🔥',
    '✅', '❌', '⚠️', '❓', '❗', '💡', '📎', '📄', '📅', '⏰',
    '💳', '💶', '💰', '🏦', '🔒', '🔑', '📱', '💻', '✉️', '🎉',
  ];

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 220,
    child: GridView.extent(
      maxCrossAxisExtent: 44,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      children: [
        for (final item in emoji)
          Semantics(
            button: true,
            label: item,
            child: InkResponse(
              onTap: () => onPicked(item),
              radius: 20,
              child: Center(
                child: Text(
                  item,
                  style: scope.theme.body.copyWith(fontSize: 24, height: 1.2),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
