// Internal to the SDK, never exported.
// ignore_for_file: public_member_api_docs
import 'libredesk_exception.dart';

/// A JSON object from the server. Every reader checks the type it needs, so a
/// changed API fails as [LibredeskErrorKind.invalidResponse], never as a cast.
typedef Json = Map<String, Object?>;

Never _invalid(String what) => throw LibredeskException(
  LibredeskErrorKind.invalidResponse,
  message: 'Unexpected $what in the answer',
);

Json asObject(Object? value, String what) =>
    value is Json ? value : _invalid(what);

/// A list of objects. Go sends an empty list as `null`.
List<Json> asObjects(Object? value, String what) => switch (value) {
  null => const [],
  final List<Object?> list => [for (final item in list) asObject(item, what)],
  _ => _invalid(what),
};

extension JsonReaders on Json {
  String requiredString(String key) {
    final value = this[key];
    return value is String && value.isNotEmpty ? value : _invalid(key);
  }

  String string(String key) => switch (this[key]) {
    final String value => value,
    _ => '',
  };

  int integer(String key) => switch (this[key]) {
    final num value => value.toInt(),
    _ => 0,
  };

  bool boolean(String key) => this[key] == true;

  DateTime? date(String key) => switch (this[key]) {
    final String value => DateTime.tryParse(value)?.toLocal(),
    _ => null,
  };

  Json object(String key) => switch (this[key]) {
    final Json value => value,
    _ => const {},
  };

  List<String> strings(String key) => switch (this[key]) {
    final List<Object?> list => list.whereType<String>().toList(),
    _ => const [],
  };
}
