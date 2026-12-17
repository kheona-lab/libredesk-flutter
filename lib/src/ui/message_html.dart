import 'package:flutter/gestures.dart';
import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;
import 'package:material_ui/material_ui.dart';

/// Draws an agent's message: the small HTML a support editor writes
/// (paragraphs, bold, links, lists, quotes, code, pictures).
///
/// Anything else is drawn as its text. Nothing in it can run: scripts and
/// styles are dropped, and a link only opens when tapped.
class MessageHtml extends StatefulWidget {
  /// Creates the widget.
  const MessageHtml(
    this.content, {
    super.key,
    required this.style,
    required this.linkColor,
    required this.resolve,
    required this.onOpenUrl,
  });

  /// The HTML.
  final String content;

  /// The text's style.
  final TextStyle style;

  /// The links' colour.
  final Color linkColor;

  /// Makes a picture's address absolute.
  final Uri? Function(String reference) resolve;

  /// Opens a link.
  final ValueChanged<Uri> onOpenUrl;

  /// The only links that open.
  static const linkSchemes = {'https', 'http', 'mailto', 'tel'};

  @override
  State<MessageHtml> createState() => _MessageHtmlState();
}

class _MessageHtmlState extends State<MessageHtml> {
  static const _blocks = {
    'address', 'article', 'blockquote', 'div', 'dl', 'figure', 'footer', //
    'h1', 'h2', 'h3', 'h4', 'h5', 'h6', 'header', 'hr', 'img', 'li', 'ol',
    'p', 'pre', 'section', 'table', 'tr', 'ul',
  };
  static const _dropped = {
    'script', 'style', 'head', 'title', 'iframe', 'object', 'template', //
  };

  final _recognizers = <TapGestureRecognizer>[];

  void _disposeRecognizers() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _disposeRecognizers();
    final blocks = _children(html.parseFragment(widget.content).nodes);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: blocks,
    );
  }

  /// Splits [nodes] into one widget per block, with the text between blocks
  /// gathered into paragraphs.
  List<Widget> _children(List<dom.Node> nodes) {
    final result = <Widget>[];
    var inline = <InlineSpan>[];
    void flush() {
      final span = TextSpan(children: inline, style: widget.style);
      final text = span.toPlainText(includePlaceholders: false);
      if (text.trim().isNotEmpty) result.add(Text.rich(_trimEnd(inline)));
      inline = [];
    }

    for (final node in nodes) {
      if (_holdsBlock(node)) {
        flush();
        result.addAll(_block(node as dom.Element));
      } else {
        inline.addAll(_inline(node));
      }
    }
    flush();
    return result;
  }

  TextSpan _trimEnd(List<InlineSpan> spans) {
    final kept = [...spans];
    while (kept.isNotEmpty) {
      final last = kept.last;
      final blank = last is TextSpan && last.toPlainText().trim().isEmpty;
      if (!blank) break;
      kept.removeLast();
    }
    return TextSpan(children: kept, style: widget.style);
  }

  static bool _holdsBlock(dom.Node node) =>
      node is dom.Element &&
      !_dropped.contains(node.localName) &&
      (_blocks.contains(node.localName) || node.nodes.any(_holdsBlock));

  List<Widget> _block(dom.Element element) {
    switch (element.localName) {
      case 'img':
        final uri = widget.resolve(element.attributes['src'] ?? '');
        if (uri == null || !{'https', 'http'}.contains(uri.scheme)) return [];
        return [MessagePicture(uri, onTap: () => widget.onOpenUrl(uri))];
      case 'hr':
        return [Divider(color: widget.style.color?.withValues(alpha: 0.3))];
      case 'ul' || 'ol':
        var number = int.tryParse(element.attributes['start'] ?? '') ?? 1;
        return [
          for (final item in element.children.where(
            (child) => child.localName == 'li',
          ))
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 22,
                  child: Text(
                    element.localName == 'ol' ? '${number++}.' : '•',
                    style: widget.style,
                  ),
                ),
                Flexible(child: _column(item)),
              ],
            ),
        ];
      case 'blockquote':
        return [
          DecoratedBox(
            decoration: BoxDecoration(
              border: BorderDirectional(
                start: BorderSide(
                  color: (widget.style.color ?? widget.linkColor).withValues(
                    alpha: 0.4,
                  ),
                  width: 3,
                ),
              ),
            ),
            child: Padding(
              padding: const EdgeInsetsDirectional.only(start: 10),
              child: _column(element),
            ),
          ),
        ];
      case 'pre':
        return [
          Text(
            element.text.trimRight(),
            style: widget.style.copyWith(fontFamily: 'monospace'),
          ),
        ];
      case 'h1' || 'h2' || 'h3' || 'h4' || 'h5' || 'h6':
        return [
          Text.rich(
            TextSpan(
              style: widget.style.copyWith(fontWeight: FontWeight.w700),
              children: [for (final node in element.nodes) ..._inline(node)],
            ),
          ),
        ];
      default:
        return _children(element.nodes);
    }
  }

  Widget _column(dom.Element element) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    spacing: 4,
    children: _children(element.nodes),
  );

  List<InlineSpan> _inline(dom.Node node, [TapGestureRecognizer? link]) {
    if (node is dom.Text) {
      final text = node.text.replaceAll(RegExp(r'[ \t\r\n]+'), ' ');
      return [TextSpan(text: text, recognizer: link)];
    }
    if (node is! dom.Element || _dropped.contains(node.localName)) return [];
    if (node.localName == 'br') return [const TextSpan(text: '\n')];
    var recognizer = link;
    TextStyle? style;
    switch (node.localName) {
      case 'b' || 'strong':
        style = const TextStyle(fontWeight: FontWeight.w700);
      case 'i' || 'em':
        style = const TextStyle(fontStyle: FontStyle.italic);
      case 'u':
        style = const TextStyle(decoration: TextDecoration.underline);
      case 's' || 'del' || 'strike':
        style = const TextStyle(decoration: TextDecoration.lineThrough);
      case 'code':
        style = const TextStyle(fontFamily: 'monospace');
      case 'a':
        final uri = Uri.tryParse(node.attributes['href'] ?? '');
        if (uri != null && MessageHtml.linkSchemes.contains(uri.scheme)) {
          recognizer = TapGestureRecognizer()
            ..onTap = () => widget.onOpenUrl(uri);
          _recognizers.add(recognizer);
          style = TextStyle(
            color: widget.linkColor,
            decoration: TextDecoration.underline,
            decorationColor: widget.linkColor,
          );
        }
    }
    return [
      TextSpan(
        style: style,
        children: [
          for (final child in node.nodes) ..._inline(child, recognizer),
        ],
      ),
    ];
  }
}

/// Plain text with its web addresses as links.
class MessageText extends StatefulWidget {
  /// Creates the widget.
  const MessageText(
    this.text, {
    super.key,
    required this.style,
    required this.linkColor,
    required this.onOpenUrl,
  });

  /// The text.
  final String text;

  /// Its style.
  final TextStyle style;

  /// The links' colour.
  final Color linkColor;

  /// Opens a link.
  final ValueChanged<Uri> onOpenUrl;

  @override
  State<MessageText> createState() => _MessageTextState();
}

class _MessageTextState extends State<MessageText> {
  // The last character is never punctuation: "see https://a.example." works.
  static final _address = RegExp(r'https?://[^\s<>"]*[^\s<>".,;:!?)\]]');

  final _recognizers = <TapGestureRecognizer>[];

  void _disposeRecognizers() {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _disposeRecognizers();
    final spans = <InlineSpan>[];
    var start = 0;
    for (final match in _address.allMatches(widget.text)) {
      final uri = Uri.tryParse(match[0]!);
      if (uri == null) continue;
      final recognizer = TapGestureRecognizer()
        ..onTap = () => widget.onOpenUrl(uri);
      _recognizers.add(recognizer);
      spans
        ..add(TextSpan(text: widget.text.substring(start, match.start)))
        ..add(
          TextSpan(
            text: match[0],
            recognizer: recognizer,
            style: TextStyle(
              color: widget.linkColor,
              decoration: TextDecoration.underline,
              decorationColor: widget.linkColor,
            ),
          ),
        );
      start = match.end;
    }
    spans.add(TextSpan(text: widget.text.substring(start)));
    return Text.rich(TextSpan(style: widget.style, children: spans));
  }
}

/// A picture in a message.
class MessagePicture extends StatelessWidget {
  /// Creates the widget.
  const MessagePicture(
    this.uri, {
    super.key,
    required this.onTap,
    this.label,
    this.fallback = const SizedBox.shrink(),
  });

  /// Where it is.
  final Uri uri;

  /// Opens it.
  final VoidCallback onTap;

  /// What screen readers say.
  final String? label;

  /// In its place when it cannot be read.
  final Widget fallback;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    image: true,
    label: label,
    child: GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 260),
          child: Image.network(
            uri.toString(),
            fit: BoxFit.contain,
            // A picture from a host without CORS headers still shows on web.
            webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
            errorBuilder: (_, _, _) => fallback,
          ),
        ),
      ),
    ),
  );
}
