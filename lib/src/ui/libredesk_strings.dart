import 'package:flutter/widgets.dart';

import '../api/form_models.dart';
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
    this.help = 'Help',
    this.searchHelp = 'Search for help',
    this.noArticles = 'No article matches.',
    this.poweredBy = 'Powered by Libredesk',
    this.emoji = 'Emoji',
    this.keyboard = 'Keyboard',
    this.transcript = 'Get the transcript',
    this.transcriptCopied = 'Transcript copied.',
    this.startConversation = 'Start the conversation',
    this.continueToAgent = 'Continue',
    this.formMessage = 'Message',
    this.choose = 'Choose…',
    this.country = 'Country',
    this.fieldMissing = 'Fill this in.',
    this.invalidEmail = 'Enter a valid email address.',
    this.invalidNumber = 'Enter a number.',
    this.invalidDate = 'Enter a date.',
    this.invalidLink = 'Enter a web address, starting with https://.',
    this.invalidPhone = 'Enter a phone number.',
    this.fieldTooLong = 'This is too long.',
    this.backToday = 'Back today at {time}',
    this.backTomorrow = 'Back tomorrow at {time}',
    this.backOnDay = 'Back {day} at {time}',
    this.offline = 'Currently offline',
    this.weekdays = const [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ],
    this.reply = 'Reply',
    this.dismiss = 'Dismiss',
    this.rateConversation = 'Please rate this conversation',
    this.ratings = const ['Poor', 'Fair', 'Good', 'Great', 'Excellent'],
    this.surveyFeedback = 'Additional feedback (optional)',
    this.surveyFeedbackHint = 'Tell us more…',
    this.sendFeedback = 'Send feedback',
    this.surveyThanks = 'Thank you for your feedback!',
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
    help: 'Aide',
    searchHelp: 'Rechercher dans l’aide',
    noArticles: 'Aucun article ne correspond.',
    poweredBy: 'Propulsé par Libredesk',
    emoji: 'Emoji',
    keyboard: 'Clavier',
    transcript: 'Obtenir la transcription',
    transcriptCopied: 'Transcription copiée.',
    startConversation: 'Démarrer la conversation',
    continueToAgent: 'Continuer',
    formMessage: 'Message',
    choose: 'Choisir…',
    country: 'Pays',
    fieldMissing: 'Renseignez ce champ.',
    invalidEmail: 'Saisissez une adresse e-mail valide.',
    invalidNumber: 'Saisissez un nombre.',
    invalidDate: 'Saisissez une date.',
    invalidLink: 'Saisissez une adresse web, commençant par https://.',
    invalidPhone: 'Saisissez un numéro de téléphone.',
    fieldTooLong: 'C’est trop long.',
    backToday: 'De retour aujourd’hui à {time}',
    backTomorrow: 'De retour demain à {time}',
    backOnDay: 'De retour {day} à {time}',
    offline: 'Hors ligne pour le moment',
    weekdays: [
      'lundi',
      'mardi',
      'mercredi',
      'jeudi',
      'vendredi',
      'samedi',
      'dimanche',
    ],
    reply: 'Répondre',
    dismiss: 'Fermer',
    rateConversation: 'Notez cette conversation',
    ratings: ['Mauvais', 'Passable', 'Bien', 'Très bien', 'Excellent'],
    surveyFeedback: 'Commentaire (facultatif)',
    surveyFeedbackHint: 'Dites-nous en plus…',
    sendFeedback: 'Envoyer mon avis',
    surveyThanks: 'Merci pour votre avis !',
  );

  /// The languages built in.
  static const languages = {'en', 'fr'};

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

  /// The help center.
  final String help;

  /// The help center's search field.
  final String searchHelp;

  /// A search that found nothing.
  final String noArticles;

  /// Under a conversation, when the inbox says so.
  final String poweredBy;

  /// The emoji button, for screen readers.
  final String emoji;

  /// Back to the keyboard from the emoji, for screen readers.
  final String keyboard;

  /// Gets a conversation's transcript.
  final String transcript;

  /// The transcript went to the clipboard.
  final String transcriptCopied;

  /// Sends the pre-chat form and the first message.
  final String startConversation;

  /// Sends the handoff form.
  final String continueToAgent;

  /// The message field of the pre-chat form.
  final String formMessage;

  /// An empty choice in a form.
  final String choose;

  /// A phone number's country.
  final String country;

  /// A required field left empty.
  final String fieldMissing;

  /// Not an email address.
  final String invalidEmail;

  /// Not a number.
  final String invalidNumber;

  /// Not a date.
  final String invalidDate;

  /// Not a web address.
  final String invalidLink;

  /// Not a phone number.
  final String invalidPhone;

  /// Longer than the server keeps.
  final String fieldTooLong;

  /// Support is closed and opens later today; `{time}` is replaced.
  final String backToday;

  /// Support opens tomorrow; `{time}` is replaced.
  final String backTomorrow;

  /// Support opens another day; `{day}` and `{time}` are replaced.
  final String backOnDay;

  /// Support is closed with no opening in sight.
  final String offline;

  /// Monday to Sunday.
  final List<String> weekdays;

  /// Answers a proactive message.
  final String reply;

  /// Closes a proactive message.
  final String dismiss;

  /// Asks for a rating, at the top of a satisfaction survey.
  final String rateConversation;

  /// The five ratings' names, from 1 (poor) to 5 (excellent).
  final List<String> ratings;

  /// The comment field of a satisfaction survey.
  final String surveyFeedback;

  /// The comment field's hint.
  final String surveyFeedbackHint;

  /// Sends a satisfaction survey.
  final String sendFeedback;

  /// A satisfaction survey answered.
  final String surveyThanks;

  /// The text for a form field's [problem].
  String fieldProblem(LibredeskFieldProblem problem) => switch (problem) {
    LibredeskFieldProblem.missing => fieldMissing,
    LibredeskFieldProblem.invalidEmail => invalidEmail,
    LibredeskFieldProblem.invalidNumber => invalidNumber,
    LibredeskFieldProblem.invalidDate => invalidDate,
    LibredeskFieldProblem.invalidLink => invalidLink,
    LibredeskFieldProblem.invalidPhone => invalidPhone,
    LibredeskFieldProblem.tooLong => fieldTooLong,
  };

  /// The built-in texts in the inbox's [language] (`fr-FR`…), else in its
  /// [fallbackLanguage], else in [device]'s language; `auto` or nothing
  /// follows the device.
  static LibredeskStrings forInbox(
    Locale device, {
    String language = '',
    String fallbackLanguage = '',
  }) {
    String? code(String tag) {
      final value = tag.split(RegExp('[-_]')).first.toLowerCase();
      return languages.contains(value) ? value : null;
    }

    final wanted = language.isEmpty || language == 'auto'
        ? device.languageCode
        : code(language) ?? code(fallbackLanguage) ?? device.languageCode;
    return forLocale(Locale(wanted));
  }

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
