/// Why a call to Libredesk failed.
enum LibredeskErrorKind {
  /// The server could not be reached, or did not answer in time.
  network,

  /// The user token or the session was refused.
  unauthorized,

  /// The server refuses this action, such as a reply to a closed conversation.
  forbidden,

  /// Too many requests or conversations.
  rateLimited,

  /// The file is larger than the server accepts.
  fileTooLarge,

  /// The server refuses the request as it was sent.
  invalidRequest,

  /// The server failed.
  server,

  /// The server's answer is not one this SDK understands.
  invalidResponse,
}

/// A failed call to Libredesk.
class LibredeskException implements Exception {
  /// Creates a failure of [kind].
  const LibredeskException(this.kind, {this.message, this.statusCode});

  /// What went wrong, to branch on.
  final LibredeskErrorKind kind;

  /// The server's own explanation, in the server's language.
  final String? message;

  /// The HTTP status, when the server answered.
  final int? statusCode;

  @override
  String toString() =>
      'LibredeskException(${kind.name}'
      '${statusCode == null ? '' : ', $statusCode'}'
      '${message == null ? '' : ', $message'})';
}
