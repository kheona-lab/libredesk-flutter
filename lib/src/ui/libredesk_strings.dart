import 'package:flutter/widgets.dart';

import '../api/libredesk_exception.dart';

/// Every text of the messenger. English and French are built in; pass your
/// own for another language or another wording.
@immutable
class LibredeskStrings {
  /// Creates the texts. Any left out is in English.
  const LibredeskStrings({
    this.title = 'Support',
    this.newMessage = 'New message',
    this.noConversations = 'No conversations yet',
    this.noConversationsHint = 'Write to us, we will answer here.',
    this.messageHint = 'Your message…',
    this.send = 'Send',
    this.attach = 'Attach a file',
    this.back = 'Back',
    this.close = 'Close',
    this.retry = 'Try again',
    this.today = 'Today',
    this.yesterday = 'Yesterday',
    this.you = 'You',
    this.typing = 'Writing…',
    this.sending = 'Sending…',
    this.notSent = 'Not sent. Tap to try again.',
    this.conversationClosed = 'This conversation is closed.',
    this.unavailable = 'Chat is not available.',
    this.attachment = 'Attachment',
    this.errorNetwork = 'No connection. Check your internet and try again.',
    this.errorTooLong = 'This message is too long.',
    this.errorFileTooLarge = 'This file is too large.',
    this.errorFileRefused = 'This file was not accepted.',
    this.errorTooMany = 'Too many messages. Wait a moment and try again.',
    this.errorUnauthorized = 'Your session has ended. Sign in again.',
    this.errorOther = 'Something went wrong. Try again.',
  });

  /// English.
  static const en = LibredeskStrings();

  /// French.
  static const fr = LibredeskStrings(
    title: 'Support',
    newMessage: 'Nouveau message',
    noConversations: 'Aucune conversation',
    noConversationsHint: 'Écrivez-nous, nous vous répondrons ici.',
    messageHint: 'Votre message…',
    send: 'Envoyer',
    attach: 'Joindre un fichier',
    back: 'Retour',
    close: 'Fermer',
    retry: 'Réessayer',
    today: 'Aujourd’hui',
    yesterday: 'Hier',
    you: 'Vous',
    typing: 'Écrit…',
    sending: 'Envoi…',
    notSent: 'Non envoyé. Touchez pour réessayer.',
    conversationClosed: 'Cette conversation est fermée.',
    unavailable: 'Le chat n’est pas disponible.',
    attachment: 'Pièce jointe',
    errorNetwork:
        'Pas de connexion. Vérifiez votre accès internet et '
        'réessayez.',
    errorTooLong: 'Ce message est trop long.',
    errorFileTooLarge: 'Ce fichier est trop volumineux.',
    errorFileRefused: 'Ce fichier n’a pas été accepté.',
    errorTooMany: 'Trop de messages. Patientez un instant et réessayez.',
    errorUnauthorized: 'Votre session a expiré. Reconnectez-vous.',
    errorOther: 'Une erreur est survenue. Réessayez.',
  );

  /// The built-in texts for [locale]: French, or English for any other.
  static LibredeskStrings forLocale(Locale locale) =>
      locale.languageCode == 'fr' ? fr : en;

  /// The messenger's title.
  final String title;

  /// Starts a conversation.
  final String newMessage;

  /// The empty list.
  final String noConversations;

  /// Under [noConversations].
  final String noConversationsHint;

  /// In the empty message field.
  final String messageHint;

  /// The send button, for screen readers.
  final String send;

  /// The attachment button, for screen readers.
  final String attach;

  /// The back button, for screen readers.
  final String back;

  /// The close button, for screen readers.
  final String close;

  /// Tries a failed loading again.
  final String retry;

  /// Above today's messages.
  final String today;

  /// Above yesterday's messages.
  final String yesterday;

  /// Before the customer's own last message in the list.
  final String you;

  /// While an agent is typing.
  final String typing;

  /// Under a message on its way.
  final String sending;

  /// Under a message that failed.
  final String notSent;

  /// In place of the message field, when no reply is accepted.
  final String conversationClosed;

  /// When nobody is signed in, or the inbox takes no conversation.
  final String unavailable;

  /// A file without a name.
  final String attachment;

  /// No answer from the server.
  final String errorNetwork;

  /// Over the server's limit.
  final String errorTooLong;

  /// Over the server's limit.
  final String errorFileTooLarge;

  /// A kind of file the server does not take.
  final String errorFileRefused;

  /// The server's rate limit.
  final String errorTooMany;

  /// The user token was refused.
  final String errorUnauthorized;

  /// Any other failure.
  final String errorOther;

  /// The text for [error].
  String error(Object error, {bool file = false}) =>
      switch (error is LibredeskException ? error.kind : null) {
        LibredeskErrorKind.network => errorNetwork,
        LibredeskErrorKind.fileTooLarge => errorFileTooLarge,
        LibredeskErrorKind.rateLimited => errorTooMany,
        LibredeskErrorKind.unauthorized => errorUnauthorized,
        LibredeskErrorKind.invalidRequest when file => errorFileRefused,
        _ => errorOther,
      };
}
