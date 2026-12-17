/// Keeps a visitor's session between launches, so they find their
/// conversation again. Back it with secure storage: the value is a credential.
///
/// Only visitors need it. An identified customer signs in again with a user
/// token, and nothing of theirs is stored.
abstract interface class LibredeskSessionStore {
  /// The saved session, or null.
  Future<String?> read();

  /// Saves [session].
  Future<void> write(String session);

  /// Forgets it.
  Future<void> delete();
}

/// Keeps the session for as long as the app runs. The default.
class LibredeskMemorySessionStore implements LibredeskSessionStore {
  String? _session;

  @override
  Future<String?> read() async => _session;

  @override
  Future<void> write(String session) async => _session = session;

  @override
  Future<void> delete() async => _session = null;
}
