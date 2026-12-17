import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../api/libredesk_exception.dart';
import '../api/models.dart';
import '../core/libredesk_controller.dart';
import 'home_page.dart';
import 'libredesk_messenger.dart';
import 'message_bubble.dart';

/// A conversation, or a new one while [uuid] is null.
class ConversationPage extends StatefulWidget {
  /// Creates the page.
  const ConversationPage({
    super.key,
    required this.scope,
    required this.uuid,
    this.draft = '',
  });

  /// The messenger around it.
  final MessengerScope scope;

  /// The conversation; null until the first message is sent.
  final String? uuid;

  /// The text to start from.
  final String draft;

  @override
  State<ConversationPage> createState() => _ConversationPageState();
}

class _ConversationPageState extends State<ConversationPage> {
  /// How long after the last key the customer stops "typing".
  static const _typingPause = Duration(seconds: 3);

  late final _text = TextEditingController(text: widget.draft);
  late final _focus = FocusNode(onKeyEvent: _onKey);
  late String? _uuid = widget.uuid;
  late final LibredeskController _controller = widget.scope.controller;

  LibredeskException? _loadError;
  String? _problem;
  bool _busy = false;
  Timer? _typing;

  @override
  void initState() {
    super.initState();
    if (_uuid != null) unawaited(_load());
  }

  @override
  void dispose() {
    _stopTyping();
    if (_uuid case final uuid?) _controller.leaveConversation(uuid);
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final uuid = _uuid!;
    _controller.enterConversation(uuid);
    LibredeskException? error;
    try {
      // Opened from a push before anything was read: the rules are missing.
      if (_controller.settings == null) await _controller.refresh();
      await _controller.openConversation(uuid);
    } on LibredeskException catch (failure) {
      error = failure;
    }
    if (mounted) setState(() => _loadError = error);
  }

  /// With a hardware keyboard, Enter sends and Shift+Enter breaks the line.
  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    final mobile =
        !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
    if (mobile ||
        event is! KeyDownEvent ||
        event.logicalKey != LogicalKeyboardKey.enter ||
        HardwareKeyboard.instance.isShiftPressed ||
        // An input method is choosing a word: Enter is for it.
        _text.value.composing.isValid) {
      return KeyEventResult.ignored;
    }
    unawaited(_send());
    return KeyEventResult.handled;
  }

  void _onChanged(String text) {
    if (_problem != null) setState(() => _problem = null);
    final uuid = _uuid;
    if (uuid == null) return;
    if (text.isEmpty) return _stopTyping();
    if (_typing == null) _controller.setTyping(uuid, isTyping: true);
    _typing?.cancel();
    _typing = Timer(_typingPause, _stopTyping);
  }

  void _stopTyping() {
    if (_typing == null) return;
    _typing!.cancel();
    _typing = null;
    _controller.setTyping(_uuid!, isTyping: false);
  }

  Future<void> _send() async {
    final text = _text.text.trim();
    if (text.isEmpty || _busy) return;
    final strings = widget.scope.strings;
    if (LibredeskController.isTooLong(text)) {
      setState(() => _problem = strings.errorTooLong);
      return;
    }
    final uuid = _uuid;
    if (uuid != null) {
      _stopTyping();
      _text.clear();
      setState(() => _problem = null);
      // The message itself shows whether it was sent.
      await _report(() => _controller.sendMessage(uuid, text));
      return;
    }
    setState(() {
      _busy = true;
      _problem = null;
    });
    final started = await _report(() async {
      final created = await _controller.startConversation(text);
      if (!mounted) return;
      _uuid = created;
      _controller.enterConversation(created);
      _text.clear();
    });
    if (mounted) setState(() => _busy = false);
    if (started && mounted) _focus.requestFocus();
  }

  Future<void> _attach() async {
    final uuid = _uuid!;
    final file = await widget.scope.options.pickFile!(context);
    if (file == null || !mounted) return;
    setState(() {
      _busy = true;
      _problem = null;
    });
    await _report(() => _controller.sendFile(uuid, file), file: true);
    if (mounted) setState(() => _busy = false);
  }

  Future<bool> _report(
    Future<void> Function() action, {
    bool file = false,
  }) async {
    try {
      await action();
      return true;
    } on LibredeskException catch (error) {
      if (mounted) {
        setState(
          () => _problem = widget.scope.strings.error(error, file: file),
        );
      }
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final scope = widget.scope;
    final uuid = _uuid;
    final messages = uuid == null
        ? const <LibredeskMessage>[]
        : _controller.messages(uuid);
    if (messages == null) {
      final error = _loadError;
      if (error == null) {
        return Center(
          child: CircularProgressIndicator(color: scope.theme.accent),
        );
      }
      return LoadFailure(
        scope: scope,
        error: error,
        onRetry: () {
          setState(() => _loadError = null);
          unawaited(_load());
        },
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: _Messages(
            scope: scope,
            messages: messages,
            typing: uuid != null && _controller.isAgentTyping(uuid),
            onRetry: (message) =>
                unawaited(_report(() => _controller.retry(message))),
          ),
        ),
        if (_problem != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Semantics(
              liveRegion: true,
              child: Text(
                _problem!,
                style: scope.theme.caption.copyWith(color: scope.theme.error),
              ),
            ),
          ),
        if (uuid == null || _controller.canReply(uuid))
          _composer(context)
        else
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              scope.strings.conversationClosed,
              textAlign: TextAlign.center,
              style: scope.theme.caption,
            ),
          ),
      ],
    );
  }

  Widget _composer(BuildContext context) {
    final scope = widget.scope;
    final theme = scope.theme;
    // The server takes a file only once the conversation exists.
    final canAttach =
        _uuid != null &&
        scope.options.pickFile != null &&
        (_controller.settings?.fileUpload ?? false);
    return Material(
      type: MaterialType.transparency,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (canAttach)
              IconButton(
                onPressed: _busy ? null : () => unawaited(_attach()),
                tooltip: scope.strings.attach,
                color: theme.secondaryText,
                icon: theme.theme.icons.attach,
              )
            else
              const SizedBox(width: 8),
            Expanded(
              child: TextField(
                controller: _text,
                focusNode: _focus,
                autofocus: _uuid == null,
                minLines: 1,
                maxLines: 5,
                textCapitalization: TextCapitalization.sentences,
                keyboardType: TextInputType.multiline,
                style: theme.body,
                onChanged: _onChanged,
                cursorColor: theme.accent,
                decoration: InputDecoration(
                  isDense: true,
                  hintText: scope.strings.messageHint,
                  hintStyle: theme.body.copyWith(color: theme.secondaryText),
                  filled: true,
                  fillColor: theme.surface,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(
                      theme.theme.fieldRadius,
                    ),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 4),
            if (_busy)
              Padding(
                padding: const EdgeInsets.all(12),
                child: SizedBox.square(
                  dimension: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: theme.accent,
                  ),
                ),
              )
            else
              ValueListenableBuilder(
                valueListenable: _text,
                builder: (context, value, _) => IconButton(
                  onPressed: value.text.trim().isEmpty
                      ? null
                      : () => unawaited(_send()),
                  tooltip: scope.strings.send,
                  color: theme.accent,
                  icon: theme.theme.icons.send,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Messages extends StatelessWidget {
  const _Messages({
    required this.scope,
    required this.messages,
    required this.typing,
    required this.onRetry,
  });

  final MessengerScope scope;
  final List<LibredeskMessage> messages;
  final bool typing;
  final ValueChanged<LibredeskMessage> onRetry;

  @override
  Widget build(BuildContext context) {
    final extra = typing ? 1 : 0;
    return SelectionArea(
      child: ListView.builder(
        // From the bottom: the last message shows, and stays put when the
        // keyboard opens.
        reverse: true,
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        itemCount: messages.length + extra,
        itemBuilder: (context, position) {
          if (position < extra) {
            return Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Semantics(
                liveRegion: true,
                child: Text(scope.strings.typing, style: scope.theme.caption),
              ),
            );
          }
          final index = messages.length - 1 - (position - extra);
          final message = messages[index];
          final previous = index == 0 ? null : messages[index - 1];
          final newDay =
              previous == null ||
              daysAgo(previous.createdAt) != daysAgo(message.createdAt);
          return Column(
            key: ValueKey(message.uuid),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (newDay)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(
                    _day(context, message.createdAt),
                    textAlign: TextAlign.center,
                    style: scope.theme.caption,
                  ),
                ),
              MessageBubble(
                scope: scope,
                message: message,
                showAuthor:
                    newDay ||
                    previous.author.isCustomer != message.author.isCustomer ||
                    previous.author.id != message.author.id,
                onRetry: () => onRetry(message),
              ),
            ],
          );
        },
      ),
    );
  }

  String _day(BuildContext context, DateTime date) => switch (daysAgo(date)) {
    <= 0 => scope.strings.today,
    1 => scope.strings.yesterday,
    _ => MaterialLocalizations.of(context).formatFullDate(date),
  };
}
