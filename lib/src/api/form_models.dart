import 'package:flutter/foundation.dart';

import 'json.dart';

/// The kind of a form field, as Libredesk's admin offers them.
enum LibredeskFieldType {
  /// One line of text.
  text,

  /// An email address.
  email,

  /// A number.
  number,

  /// Ticked or not.
  checkbox,

  /// A day, sent as `yyyy-mm-dd`.
  date,

  /// A web address.
  link,

  /// One of a few values, set on the custom attribute in Libredesk.
  list,

  /// A phone number and its country (ISO code, such as `FR`).
  phone;

  static LibredeskFieldType _parse(String value) => switch (value) {
    'email' => email,
    'number' => number,
    'checkbox' => checkbox,
    'date' => date,
    'link' => link,
    'list' => list,
    'phone' => phone,
    // An unknown kind is still a value to type.
    _ => text,
  };
}

/// One field of the pre-chat or handoff form.
@immutable
class LibredeskFormField {
  /// Creates a field.
  const LibredeskFormField({
    required this.key,
    this.type = LibredeskFieldType.text,
    this.label = '',
    this.placeholder = '',
    this.required = false,
    this.enabled = true,
    this.order = 0,
    this.isDefault = false,
    this.customAttributeId = 0,
    this.options = const [],
  });

  /// Reads a field; [attributes] holds the values of `list` fields, by
  /// custom attribute id.
  factory LibredeskFormField.fromJson(
    Map<String, Object?> json, {
    Map<int, List<String>> attributes = const {},
  }) {
    final attribute = json.integer('custom_attribute_id');
    return LibredeskFormField(
      key: json.string('key'),
      type: LibredeskFieldType._parse(json.string('type')),
      label: json.string('label'),
      placeholder: json.string('placeholder'),
      required: json.boolean('required'),
      enabled: json.boolean('enabled'),
      order: json.integer('order'),
      isDefault: json.boolean('is_default'),
      customAttributeId: attribute,
      options: attributes[attribute] ?? const [],
    );
  }

  /// The name of the value in `form_data`: `name`, `email`, `phone`, or a
  /// custom attribute's key.
  final String key;

  /// Its kind.
  final LibredeskFieldType type;

  /// Its label.
  final String label;

  /// The hint in the empty field.
  final String placeholder;

  /// Whether it must be filled. A checkbox never must.
  final bool required;

  /// Whether it is shown.
  final bool enabled;

  /// Its place in the form, smallest first.
  final int order;

  /// One of Libredesk's own fields (name, email, phone), as opposed to a
  /// custom attribute.
  final bool isDefault;

  /// The custom attribute it fills, 0 for none.
  final int customAttributeId;

  /// The values of a [LibredeskFieldType.list] field.
  final List<String> options;

  /// The key of a phone field's country code in `form_data`.
  String get countryCodeKey => '${key}_country_code';
}

/// A form, as it applies to one kind of customer.
@immutable
class LibredeskForm {
  /// Creates a form.
  const LibredeskForm({
    this.enabled = false,
    this.handoffOnly = false,
    this.title = '',
    this.fields = const [],
  });

  /// Whether the form is asked at all.
  final bool enabled;

  /// Whether it is asked only when the AI assistant hands over to a person,
  /// never before the first message.
  final bool handoffOnly;

  /// The text above the fields, empty when none.
  final String title;

  /// Its enabled fields, in order.
  final List<LibredeskFormField> fields;

  /// The fields left once Libredesk's own fields are taken out: someone with
  /// a session has given them already.
  List<LibredeskFormField> withoutDefaultFields() => [
    for (final field in fields)
      if (!const {'name', 'email', 'phone'}.contains(field.key)) field,
  ];
}

/// The pre-chat form set on the inbox, with what differs for visitors and
/// identified customers.
@immutable
class LibredeskPreChatForm {
  /// Creates the setting.
  const LibredeskPreChatForm({
    this.enabled = false,
    this.handoffOnly = false,
    this.title = '',
    this.fields = const [],
    this.users,
    this.visitors,
  });

  /// Reads `prechat_form`; [attributes] as for [LibredeskFormField.fromJson].
  factory LibredeskPreChatForm.fromJson(
    Map<String, Object?> json, {
    Map<int, List<String>> attributes = const {},
  }) => LibredeskPreChatForm(
    enabled: json.boolean('enabled'),
    handoffOnly: json.boolean('handoff_only'),
    title: json.string('title'),
    fields: _fields(json['fields'], attributes) ?? const [],
    users: _Override.read(json['users'], attributes),
    visitors: _Override.read(json['visitors'], attributes),
  );

  static List<LibredeskFormField>? _fields(
    Object? value,
    Map<int, List<String>> attributes,
  ) {
    if (value is! List<Object?>) return null;
    return [
      for (final item in value.whereType<Json>())
        LibredeskFormField.fromJson(item, attributes: attributes),
    ];
  }

  /// Whether the form is on for anyone.
  final bool enabled;

  /// See [LibredeskForm.handoffOnly].
  final bool handoffOnly;

  /// The title for everyone, unless overridden.
  final String title;

  /// The fields for everyone, unless overridden.
  final List<LibredeskFormField> fields;

  /// What differs for identified customers, if anything.
  final LibredeskFormOverride? users;

  /// What differs for visitors, if anything.
  final LibredeskFormOverride? visitors;

  /// The form for a visitor or an identified customer: their own title and
  /// fields where set, only enabled fields, in order.
  LibredeskForm resolve({required bool visitor}) {
    final audience = visitor ? visitors : users;
    final fields = [
      for (final field in audience?.fields ?? this.fields)
        if (field.enabled && field.key.isNotEmpty) field,
    ]..sort((a, b) => a.order.compareTo(b.order));
    return LibredeskForm(
      enabled: enabled && (audience?.enabled ?? true),
      handoffOnly: handoffOnly,
      title: audience?.title ?? title,
      fields: fields,
    );
  }
}

/// A pre-chat form's settings for one kind of customer; null values keep
/// the inbox-wide ones.
@immutable
class LibredeskFormOverride {
  /// Creates an override.
  const LibredeskFormOverride({this.enabled, this.title, this.fields});

  /// Turns the form off for them (never on when it is off for everyone).
  final bool? enabled;

  /// Their own title.
  final String? title;

  /// Their own fields.
  final List<LibredeskFormField>? fields;
}

extension _Override on LibredeskFormOverride {
  static LibredeskFormOverride? read(
    Object? value,
    Map<int, List<String>> attributes,
  ) {
    if (value is! Json) return null;
    return LibredeskFormOverride(
      enabled: value['enabled'] is bool ? value.boolean('enabled') : null,
      title: value['title'] is String ? value.string('title') : null,
      fields: LibredeskPreChatForm._fields(value['fields'], attributes),
    );
  }
}

/// What the customer typed in a form, checked against its fields.
///
/// Values are kept as typed; [formData] gives what the server takes.
class LibredeskFormValues {
  /// Creates empty values for [fields].
  LibredeskFormValues(this.fields, {String countryCode = ''})
    : _values = {
        for (final field in fields)
          field.key: field.type == LibredeskFieldType.checkbox ? false : '',
        for (final field in fields)
          if (field.type == LibredeskFieldType.phone)
            field.countryCodeKey: countryCode.toUpperCase(),
      };

  /// The fields.
  final List<LibredeskFormField> fields;

  final Map<String, Object> _values;

  static final _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');
  static final _phone = RegExp(r'^\+?[\d\s()-]*\d[\d\s()-]*$');
  static final _date = RegExp(r'^\d{4}-\d{2}-\d{2}$');

  /// A value: a [String], or a [bool] for a checkbox.
  Object? operator [](String key) => _values[key];

  /// Sets a value.
  void operator []=(String key, Object value) => _values[key] = value;

  /// Whether every required field has something in it.
  bool get requiredFilled => fields.every(
    (field) =>
        !field.required ||
        field.type == LibredeskFieldType.checkbox ||
        '${_values[field.key]}'.trim().isNotEmpty,
  );

  /// What is wrong with each field, by key; empty when the form can go.
  Map<String, LibredeskFieldProblem> validate() {
    final problems = <String, LibredeskFieldProblem>{};
    for (final field in fields) {
      if (field.type == LibredeskFieldType.checkbox) continue;
      final value = '${_values[field.key]}'.trim();
      final country = '${_values[field.countryCodeKey] ?? ''}'.trim();
      if (value.isEmpty) {
        if (field.required) problems[field.key] = LibredeskFieldProblem.missing;
        continue;
      }
      final problem = switch (field.type) {
        LibredeskFieldType.email
            when value.length > 254 || !_email.hasMatch(value) =>
          LibredeskFieldProblem.invalidEmail,
        LibredeskFieldType.number when _number(value) == null =>
          LibredeskFieldProblem.invalidNumber,
        LibredeskFieldType.date when !_date.hasMatch(value) =>
          LibredeskFieldProblem.invalidDate,
        LibredeskFieldType.link when !_isLink(value) =>
          LibredeskFieldProblem.invalidLink,
        LibredeskFieldType.phone
            when value.length > 20 || !_phone.hasMatch(value) =>
          LibredeskFieldProblem.invalidPhone,
        LibredeskFieldType.phone when country.isEmpty || country.length > 10 =>
          LibredeskFieldProblem.missing,
        LibredeskFieldType.text
            when value.length > (field.key == 'name' ? 128 : 1000) =>
          LibredeskFieldProblem.tooLong,
        LibredeskFieldType.link when value.length > 1000 =>
          LibredeskFieldProblem.tooLong,
        _ => null,
      };
      if (problem != null) problems[field.key] = problem;
    }
    return problems;
  }

  /// The `form_data` the server takes: filled fields only, numbers as
  /// numbers, checkboxes only when ticked.
  Map<String, Object> get formData {
    final data = <String, Object>{};
    for (final field in fields) {
      final value = _values[field.key];
      switch (field.type) {
        case LibredeskFieldType.checkbox:
          if (value == true) data[field.key] = true;
        case LibredeskFieldType.number:
          final number = _number('$value'.trim());
          if (number != null) data[field.key] = number;
        case LibredeskFieldType.phone:
          final text = '$value'.trim();
          if (text.isEmpty) continue;
          data[field.key] = text;
          data[field.countryCodeKey] = '${_values[field.countryCodeKey]}'
              .trim()
              .toUpperCase();
        default:
          final text = '$value'.trim();
          if (text.isNotEmpty) data[field.key] = text;
      }
    }
    return data;
  }

  static num? _number(String value) {
    final number = num.tryParse(value);
    return number == null || number.isNaN || number.isInfinite ? null : number;
  }

  static bool _isLink(String value) {
    final uri = Uri.tryParse(value);
    return uri != null && uri.hasScheme && uri.host.isNotEmpty;
  }
}

/// Why a form field is refused.
enum LibredeskFieldProblem {
  /// Required and empty.
  missing,

  /// Not an email address.
  invalidEmail,

  /// Not a number.
  invalidNumber,

  /// Not a `yyyy-mm-dd` date.
  invalidDate,

  /// Not a web address.
  invalidLink,

  /// Not a phone number.
  invalidPhone,

  /// Longer than the server keeps.
  tooLong,
}
