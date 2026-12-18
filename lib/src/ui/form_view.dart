import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../api/form_models.dart';
import 'libredesk_messenger.dart';

/// The pre-chat form, with the first message, or the handoff form.
class FormView extends StatefulWidget {
  /// Creates the form.
  const FormView({
    super.key,
    required this.scope,
    required this.fields,
    required this.submitLabel,
    required this.onSubmit,
    this.title = '',
    this.withMessage = false,
    this.busy = false,
    this.message = '',
  });

  /// The messenger around it.
  final MessengerScope scope;

  /// The fields, in order.
  final List<LibredeskFormField> fields;

  /// The text above them.
  final String title;

  /// Whether it ends with the first message.
  final bool withMessage;

  /// The first message to start from.
  final String message;

  /// The button's text.
  final String submitLabel;

  /// Whether it is being sent.
  final bool busy;

  /// Sends the answers, and the message when [withMessage].
  final void Function(Map<String, Object> formData, String message) onSubmit;

  @override
  State<FormView> createState() => _FormViewState();
}

class _FormViewState extends State<FormView> {
  late final LibredeskFormValues _values = LibredeskFormValues(
    widget.fields,
    countryCode:
        WidgetsBinding.instance.platformDispatcher.locale.countryCode ?? '',
  );
  late final _message = TextEditingController(text: widget.message);
  final _dates = <String, TextEditingController>{};
  Map<String, LibredeskFieldProblem> _problems = const {};

  @override
  void dispose() {
    _message.dispose();
    for (final controller in _dates.values) {
      controller.dispose();
    }
    super.dispose();
  }

  bool get _ready =>
      !widget.busy &&
      _values.requiredFilled &&
      (!widget.withMessage || _message.text.trim().isNotEmpty);

  void _set(String key, Object value) {
    setState(() {
      _values[key] = value;
      // A fixed problem goes at once; new ones wait for the next send.
      if (_problems.containsKey(key) && !_values.validate().containsKey(key)) {
        _problems = {..._problems}..remove(key);
      }
    });
  }

  void _submit() {
    final problems = _values.validate();
    setState(() => _problems = problems);
    if (problems.isNotEmpty || !_ready) return;
    widget.onSubmit(_values.formData, _message.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final scope = widget.scope;
    final theme = scope.theme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        if (widget.title.isNotEmpty)
          Text(widget.title, style: theme.title, textAlign: TextAlign.center),
        for (final field in widget.fields) _field(context, field),
        if (widget.withMessage)
          _Labelled(
            scope: scope,
            label: scope.strings.formMessage,
            required: true,
            child: TextField(
              controller: _message,
              minLines: 3,
              maxLines: 6,
              style: theme.body,
              cursorColor: theme.accent,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => setState(() {}),
              decoration: _decoration(scope, hint: scope.strings.messageHint),
            ),
          ),
        if (widget.busy)
          Center(child: CircularProgressIndicator(color: theme.accent))
        else
          PrimaryButton(
            scope: scope,
            label: widget.submitLabel,
            onPressed: _ready ? _submit : null,
          ),
      ],
    );
  }

  Widget _field(BuildContext context, LibredeskFormField field) {
    final scope = widget.scope;
    final theme = scope.theme;
    final problem = _problems[field.key];
    final error = problem == null ? null : scope.strings.fieldProblem(problem);
    final label = field.label.isEmpty ? field.key : field.label;
    switch (field.type) {
      case LibredeskFieldType.checkbox:
        return Row(
          children: [
            Checkbox(
              value: _values[field.key] == true,
              activeColor: theme.accent,
              checkColor: theme.onAccent,
              onChanged: (value) => _set(field.key, value ?? false),
            ),
            Expanded(
              child: GestureDetector(
                onTap: () => _set(field.key, _values[field.key] != true),
                child: Text(label, style: theme.body),
              ),
            ),
          ],
        );
      case LibredeskFieldType.list:
        final value = '${_values[field.key]}';
        return _Labelled(
          scope: scope,
          label: label,
          required: field.required,
          child: DropdownButtonFormField<String>(
            initialValue: field.options.contains(value) ? value : null,
            isExpanded: true,
            style: theme.body,
            dropdownColor: theme.background,
            hint: Text(
              field.placeholder.isEmpty
                  ? scope.strings.choose
                  : field.placeholder,
              style: theme.body.copyWith(color: theme.secondaryText),
            ),
            decoration: _decoration(scope, error: error),
            items: [
              for (final option in field.options)
                DropdownMenuItem(value: option, child: Text(option)),
            ],
            onChanged: (value) => _set(field.key, value ?? ''),
          ),
        );
      case LibredeskFieldType.phone:
        return _Labelled(
          scope: scope,
          label: label,
          required: field.required,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              SizedBox(
                width: 76,
                child: TextFormField(
                  initialValue: '${_values[field.countryCodeKey]}',
                  maxLength: 2,
                  textCapitalization: TextCapitalization.characters,
                  style: theme.body,
                  cursorColor: theme.accent,
                  onChanged: (value) =>
                      _set(field.countryCodeKey, value.toUpperCase()),
                  decoration: _decoration(
                    scope,
                    hint: scope.strings.country,
                  ).copyWith(counterText: ''),
                ),
              ),
              Expanded(
                child: TextFormField(
                  keyboardType: TextInputType.phone,
                  style: theme.body,
                  cursorColor: theme.accent,
                  onChanged: (value) => _set(field.key, value),
                  decoration: _decoration(
                    scope,
                    hint: field.placeholder,
                    error: error,
                  ),
                ),
              ),
            ],
          ),
        );
      case LibredeskFieldType.date:
        final controller = _dates[field.key] ??= TextEditingController();
        return _Labelled(
          scope: scope,
          label: label,
          required: field.required,
          child: TextField(
            controller: controller,
            readOnly: true,
            style: theme.body,
            onTap: () => unawaited(_pickDate(field, controller)),
            decoration: _decoration(
              scope,
              hint: field.placeholder.isEmpty
                  ? 'YYYY-MM-DD'
                  : field.placeholder,
              error: error,
            ),
          ),
        );
      case LibredeskFieldType.text ||
          LibredeskFieldType.email ||
          LibredeskFieldType.number ||
          LibredeskFieldType.link:
        return _Labelled(
          scope: scope,
          label: label,
          required: field.required,
          child: TextFormField(
            style: theme.body,
            cursorColor: theme.accent,
            autocorrect: field.type == LibredeskFieldType.text,
            keyboardType: switch (field.type) {
              LibredeskFieldType.email => TextInputType.emailAddress,
              LibredeskFieldType.number =>
                const TextInputType.numberWithOptions(
                  decimal: true,
                  signed: true,
                ),
              LibredeskFieldType.link => TextInputType.url,
              _ => TextInputType.text,
            },
            textCapitalization: field.key == 'name'
                ? TextCapitalization.words
                : TextCapitalization.none,
            onChanged: (value) => _set(field.key, value),
            decoration: _decoration(
              scope,
              hint:
                  field.placeholder.isEmpty &&
                      field.type == LibredeskFieldType.link
                  ? 'https://'
                  : field.placeholder,
              error: error,
            ),
          ),
        );
    }
  }

  Future<void> _pickDate(
    LibredeskFormField field,
    TextEditingController controller,
  ) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      firstDate: DateTime(1900),
      lastDate: DateTime(now.year + 50),
      initialDate: DateTime.tryParse(controller.text) ?? now,
    );
    if (picked == null || !mounted) return;
    final text =
        '${picked.year.toString().padLeft(4, '0')}-'
        '${picked.month.toString().padLeft(2, '0')}-'
        '${picked.day.toString().padLeft(2, '0')}';
    controller.text = text;
    _set(field.key, text);
  }
}

InputDecoration _decoration(
  MessengerScope scope, {
  String hint = '',
  String? error,
}) {
  final theme = scope.theme;
  final radius = BorderRadius.circular(
    theme.theme.fieldRadius.clamp(0, 12).toDouble(),
  );
  OutlineInputBorder border(Color color) => OutlineInputBorder(
    borderRadius: radius,
    borderSide: BorderSide(color: color),
  );
  return InputDecoration(
    isDense: true,
    hintText: hint.isEmpty ? null : hint,
    hintStyle: theme.body.copyWith(color: theme.secondaryText),
    errorText: error,
    errorStyle: theme.caption.copyWith(color: theme.error),
    errorMaxLines: 3,
    filled: true,
    fillColor: theme.background,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    border: border(theme.border),
    enabledBorder: border(theme.border),
    focusedBorder: border(theme.accent),
    errorBorder: border(theme.error),
    focusedErrorBorder: border(theme.error),
  );
}

class _Labelled extends StatelessWidget {
  const _Labelled({
    required this.scope,
    required this.label,
    required this.required,
    required this.child,
  });

  final MessengerScope scope;
  final String label;
  final bool required;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 6,
    children: [
      Text.rich(
        TextSpan(
          text: label,
          children: [
            if (required)
              TextSpan(
                text: ' *',
                style: TextStyle(color: scope.theme.error),
              ),
          ],
        ),
        style: scope.theme.caption.copyWith(
          color: scope.theme.body.color,
          fontWeight: FontWeight.w600,
        ),
      ),
      child,
    ],
  );
}
