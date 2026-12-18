import 'package:material_ui/material_ui.dart';

import '../api/models.dart';

/// A button the messenger needs. [onPressed] null means disabled.
class LibredeskButtonSpec {
  /// Creates a button description.
  const LibredeskButtonSpec({required this.label, required this.onPressed});

  /// Its text.
  final String label;

  /// What it does.
  final VoidCallback? onPressed;
}

/// A page of the messenger, for [LibredeskTheme.scaffold] to frame.
class LibredeskPageSpec {
  /// Creates a page description.
  const LibredeskPageSpec({
    required this.title,
    required this.child,
    required this.onBack,
    required this.onClose,
    this.subtitle = '',
    this.actions = const [],
    this.avatar,
  });

  /// The page's title.
  final String title;

  /// The content. It fills the height it is given and scrolls by itself.
  final Widget child;

  /// Goes back to the list; null on the list itself.
  final VoidCallback? onBack;

  /// Closes the messenger; null when it is embedded in a page of the app.
  final VoidCallback? onClose;

  /// A line under the title, such as when support is back; empty when none.
  final String subtitle;

  /// Buttons for the page's bar, such as the help center or the transcript.
  final List<LibredeskPageAction> actions;

  /// Who answers, beside the title of a conversation: its assignee, or the
  /// inbox itself. Null on the other pages.
  final LibredeskPageAvatar? avatar;
}

/// The picture beside a conversation's title.
class LibredeskPageAvatar {
  /// Creates an avatar.
  const LibredeskPageAvatar({required this.name, this.url});

  /// Whose it is: its first letter stands in when there is no picture.
  final String name;

  /// The picture, resolved against the server; null when there is none.
  final Uri? url;
}

/// A button in a page's bar, such as the transcript's.
class LibredeskPageAction {
  /// Creates an action.
  const LibredeskPageAction({
    required this.label,
    required this.icon,
    required this.onPressed,
  });

  /// Its name, for screen readers and tooltips.
  final String label;

  /// Its icon.
  final Widget icon;

  /// What it does; null while it cannot.
  final VoidCallback? onPressed;
}

/// Frames a page.
typedef LibredeskScaffoldBuilder =
    Widget Function(BuildContext context, LibredeskPageSpec page);

/// Draws a button.
typedef LibredeskButtonBuilder =
    Widget Function(BuildContext context, LibredeskButtonSpec button);

/// The icons of the messenger.
class LibredeskIcons {
  /// Creates the set; Material's by default.
  const LibredeskIcons({
    this.back = const Icon(Icons.arrow_back),
    this.close = const Icon(Icons.close),
    this.send = const Icon(Icons.send),
    this.attach = const Icon(Icons.attach_file),
    this.file = const Icon(Icons.insert_drive_file_outlined),
    this.launcher = const Icon(Icons.chat_bubble_outline),
    this.emoji = const Icon(Icons.emoji_emotions_outlined),
    this.keyboard = const Icon(Icons.keyboard_outlined),
    this.externalLink = const Icon(Icons.open_in_new),
    this.help = const Icon(Icons.help_outline),
    this.search = const Icon(Icons.search),
    this.transcript = const Icon(Icons.download_outlined),
    this.forward = const Icon(Icons.chevron_right),
  });

  /// Back to the list.
  final Widget back;

  /// Close the messenger.
  final Widget close;

  /// Send the message.
  final Widget send;

  /// Pick a file.
  final Widget attach;

  /// A file in a message.
  final Widget file;

  /// The launcher.
  final Widget launcher;

  /// Open the emoji.
  final Widget emoji;

  /// Back to the keyboard from the emoji.
  final Widget keyboard;

  /// A link that leaves the app.
  final Widget externalLink;

  /// The help center.
  final Widget help;

  /// Search the help center.
  final Widget search;

  /// Get a conversation's transcript.
  final Widget transcript;

  /// Opens what a row leads to.
  final Widget forward;
}

/// The messenger's look. [LibredeskTheme.inbox] (the default) takes it from
/// the inbox's settings in Libredesk; [LibredeskTheme.new] lets the app draw
/// it with its own design system, anything left out coming from the ambient
/// [ThemeData].
class LibredeskTheme {
  /// Creates a look.
  const LibredeskTheme({
    this.scaffold,
    this.primaryButton,
    this.icons = const LibredeskIcons(),
    this.accentColor,
    this.onAccentColor,
    this.backgroundColor,
    this.surfaceColor,
    this.customerBubbleColor,
    this.onCustomerBubbleColor,
    this.agentBubbleColor,
    this.onAgentBubbleColor,
    this.secondaryTextColor,
    this.errorColor,
    this.borderColor,
    this.titleStyle,
    this.bodyStyle,
    this.captionStyle,
    this.bubbleRadius = 18,
    this.fieldRadius = 22,
  }) : followsInbox = false;

  /// The look set in Libredesk's admin for the inbox, close to Libredesk's
  /// own web widget: its main colour, light or dark, the home screen's
  /// background and logo, on Libredesk's neutral greys. Support changes it in
  /// Libredesk, with no app release. Until the inbox's settings are read, the
  /// app's own colours stand in.
  const LibredeskTheme.inbox({this.icons = const LibredeskIcons()})
    : followsInbox = true,
      scaffold = null,
      primaryButton = null,
      accentColor = null,
      onAccentColor = null,
      backgroundColor = null,
      surfaceColor = null,
      customerBubbleColor = null,
      onCustomerBubbleColor = null,
      agentBubbleColor = null,
      onAgentBubbleColor = null,
      secondaryTextColor = null,
      errorColor = null,
      borderColor = null,
      titleStyle = null,
      bodyStyle = null,
      captionStyle = null,
      bubbleRadius = 14,
      fieldRadius = 10;

  /// Whether the look comes from the inbox's settings ([LibredeskTheme.inbox]).
  final bool followsInbox;

  /// Frames every page; a [Scaffold] with an [AppBar] by default.
  final LibredeskScaffoldBuilder? scaffold;

  /// The main button; a [FilledButton] by default.
  final LibredeskButtonBuilder? primaryButton;

  /// The icons.
  final LibredeskIcons icons;

  /// Send button, unread badge and links.
  final Color? accentColor;

  /// On [accentColor].
  final Color? onAccentColor;

  /// Behind the pages.
  final Color? backgroundColor;

  /// The message field and the notice.
  final Color? surfaceColor;

  /// The customer's messages.
  final Color? customerBubbleColor;

  /// On [customerBubbleColor].
  final Color? onCustomerBubbleColor;

  /// The agents' messages.
  final Color? agentBubbleColor;

  /// On [agentBubbleColor].
  final Color? onAgentBubbleColor;

  /// Times, names and hints.
  final Color? secondaryTextColor;

  /// Failures.
  final Color? errorColor;

  /// The outline of cards and fields.
  final Color? borderColor;

  /// Headlines and conversation titles.
  final TextStyle? titleStyle;

  /// Messages.
  final TextStyle? bodyStyle;

  /// Times, names and hints.
  final TextStyle? captionStyle;

  /// The corners of a message.
  final double bubbleRadius;

  /// The corners of the message field.
  final double fieldRadius;
}

/// [LibredeskTheme] with every gap filled from the ambient theme.
class ResolvedLibredeskTheme {
  /// Resolves [theme] where [context] is.
  ResolvedLibredeskTheme(BuildContext context, this.theme)
    : _ambient = Theme.of(context);

  /// What the app gave.
  final LibredeskTheme theme;

  final ThemeData _ambient;

  ColorScheme get _colors => _ambient.colorScheme;

  /// See [LibredeskTheme.accentColor].
  Color get accent => theme.accentColor ?? _colors.primary;

  /// See [LibredeskTheme.onAccentColor].
  Color get onAccent => theme.onAccentColor ?? _colors.onPrimary;

  /// See [LibredeskTheme.backgroundColor].
  Color get background => theme.backgroundColor ?? _colors.surface;

  /// See [LibredeskTheme.surfaceColor].
  Color get surface => theme.surfaceColor ?? _colors.surfaceContainerHighest;

  /// See [LibredeskTheme.customerBubbleColor].
  Color get customerBubble => theme.customerBubbleColor ?? accent;

  /// See [LibredeskTheme.onCustomerBubbleColor].
  Color get onCustomerBubble => theme.onCustomerBubbleColor ?? onAccent;

  /// See [LibredeskTheme.agentBubbleColor].
  Color get agentBubble => theme.agentBubbleColor ?? surface;

  /// See [LibredeskTheme.onAgentBubbleColor].
  Color get onAgentBubble => theme.onAgentBubbleColor ?? _colors.onSurface;

  /// See [LibredeskTheme.secondaryTextColor].
  Color get secondaryText =>
      theme.secondaryTextColor ?? _colors.onSurfaceVariant;

  /// See [LibredeskTheme.errorColor].
  Color get error => theme.errorColor ?? _colors.error;

  /// See [LibredeskTheme.borderColor].
  Color get border => theme.borderColor ?? _colors.outlineVariant;

  /// See [LibredeskTheme.titleStyle].
  TextStyle get title =>
      theme.titleStyle ?? _ambient.textTheme.titleMedium ?? const TextStyle();

  /// See [LibredeskTheme.bodyStyle].
  TextStyle get body =>
      theme.bodyStyle ?? _ambient.textTheme.bodyMedium ?? const TextStyle();

  /// See [LibredeskTheme.captionStyle].
  TextStyle get caption =>
      (theme.captionStyle ?? _ambient.textTheme.bodySmall ?? const TextStyle())
          .copyWith(color: secondaryText);
}

/// Libredesk's neutral greys, light and dark, and the inbox's main colour:
/// the [ThemeData] the messenger draws with under [LibredeskTheme.inbox].
ThemeData inboxThemeData(LibredeskBranding branding, ThemeData ambient) {
  final brightness = branding.brightness ?? ambient.brightness;
  final dark = brightness == Brightness.dark;
  final primary =
      branding.of(brightness).primary ?? ambient.colorScheme.primary;
  final onPrimary =
      ThemeData.estimateBrightnessForColor(primary) == Brightness.dark
      ? const Color(0xFFFAFAFA)
      : const Color(0xFF18181B);
  final foreground = dark ? const Color(0xFFFAFAFA) : const Color(0xFF09090B);
  final muted = dark ? const Color(0xFF27272A) : const Color(0xFFF4F4F5);
  final mutedForeground = dark
      ? const Color(0xFFA1A1AA)
      : const Color(0xFF71717A);
  final border = dark ? const Color(0xFF27272A) : const Color(0xFFE4E4E7);
  final background = dark ? const Color(0xFF09090B) : const Color(0xFFFFFFFF);
  final scheme = ColorScheme(
    brightness: brightness,
    primary: primary,
    onPrimary: onPrimary,
    secondary: primary,
    onSecondary: onPrimary,
    error: dark ? const Color(0xFFF87171) : const Color(0xFFDC2626),
    onError: const Color(0xFFFFFFFF),
    surface: background,
    onSurface: foreground,
    surfaceContainerHighest: muted,
    onSurfaceVariant: mutedForeground,
    outline: border,
    outlineVariant: border,
  );
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: background,
    dividerColor: border,
    appBarTheme: AppBarTheme(
      backgroundColor: background,
      foregroundColor: foreground,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      shape: Border(bottom: BorderSide(color: border)),
    ),
  );
}
