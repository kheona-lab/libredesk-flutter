import 'package:material_ui/material_ui.dart';

import '../api/models.dart';
import 'libredesk_messenger.dart';

/// A satisfaction survey in a conversation, as Libredesk's web widget shows
/// it: five faces from poor to excellent, an optional comment, then thanks
/// with what was sent.
class SurveyCard extends StatefulWidget {
  /// Creates the card.
  const SurveyCard({super.key, required this.scope, required this.message});

  /// The messenger around it.
  final MessengerScope scope;

  /// The message carrying the survey.
  final LibredeskMessage message;

  /// The faces, from 1 (poor) to 5 (excellent): the web widget's.
  static const faces = ['😢', '😕', '😊', '😃', '🤩'];

  @override
  State<SurveyCard> createState() => _SurveyCardState();
}

class _SurveyCardState extends State<SurveyCard> {
  final _feedback = TextEditingController();
  int _rating = 0;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _feedback.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _feedback.dispose();
    super.dispose();
  }

  bool get _ready => _rating > 0 || _feedback.text.trim().isNotEmpty;

  Future<void> _send() async {
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await widget.scope.controller.answerSurvey(
        widget.message,
        rating: _rating,
        feedback: _feedback.text,
      );
    } on Object catch (error) {
      if (mounted) setState(() => _error = widget.scope.strings.error(error));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scope = widget.scope;
    final theme = scope.theme;
    final survey = widget.message.survey!;
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: FractionallySizedBox(
        widthFactor: 0.85,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: theme.background,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: theme.border),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: AnimatedSwitcher(
                duration: MediaQuery.disableAnimationsOf(context)
                    ? Duration.zero
                    : const Duration(milliseconds: 200),
                child: survey.submitted
                    ? _thanks(survey)
                    : _form(context, survey),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _thanks(LibredeskSurvey survey) {
    final theme = widget.scope.theme;
    final strings = widget.scope.strings;
    final rating = survey.rating;
    return Semantics(
      key: const ValueKey('thanks'),
      liveRegion: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(strings.surveyThanks, style: theme.body),
          if (rating >= 1 && rating <= 5) ...[
            const SizedBox(height: 8),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: SurveyCard.faces[rating - 1],
                    style: const TextStyle(fontSize: 20),
                  ),
                  TextSpan(
                    text: '  ${strings.ratings[rating - 1]}',
                    style: theme.caption,
                  ),
                ],
              ),
            ),
          ],
          if (survey.feedback.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              '“${survey.feedback}”',
              textAlign: TextAlign.center,
              style: theme.caption.copyWith(fontStyle: FontStyle.italic),
            ),
          ],
        ],
      ),
    );
  }

  Widget _form(BuildContext context, LibredeskSurvey survey) {
    final scope = widget.scope;
    final theme = scope.theme;
    final strings = scope.strings;
    return Column(
      key: const ValueKey('form'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(strings.rateConversation, style: theme.body),
        const SizedBox(height: 12),
        Row(
          children: [
            for (var value = 1; value <= 5; value++)
              Expanded(child: _face(value)),
          ],
        ),
        const SizedBox(height: 16),
        Text(strings.surveyFeedback, style: theme.caption),
        const SizedBox(height: 6),
        TextField(
          controller: _feedback,
          enabled: !_sending,
          minLines: 2,
          maxLines: 5,
          maxLength: LibredeskSurvey.maxFeedback,
          style: theme.body,
          decoration: InputDecoration(
            hintText: strings.surveyFeedbackHint,
            isDense: true,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: theme.border),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: theme.border),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: theme.accent),
            ),
          ),
        ),
        if (_error case final error?) ...[
          Semantics(
            liveRegion: true,
            child: Text(
              error,
              style: theme.caption.copyWith(color: theme.error),
            ),
          ),
          const SizedBox(height: 8),
        ],
        PrimaryButton(
          scope: scope,
          label: strings.sendFeedback,
          onPressed: _ready && !_sending ? () => _send() : null,
        ),
      ],
    );
  }

  Widget _face(int value) {
    final theme = widget.scope.theme;
    final name = widget.scope.strings.ratings[value - 1];
    final selected = _rating == value;
    return Semantics(
      button: true,
      selected: selected,
      label: name,
      excludeSemantics: true,
      child: InkWell(
        key: ValueKey('libredesk-survey-$value'),
        borderRadius: BorderRadius.circular(8),
        onTap: _sending ? null : () => setState(() => _rating = value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          margin: const EdgeInsets.symmetric(horizontal: 2),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: selected ? theme.surface : null,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: selected ? theme.accent : const Color(0x00000000),
            ),
          ),
          child: Column(
            children: [
              Text(
                SurveyCard.faces[value - 1],
                style: const TextStyle(fontSize: 22),
              ),
              const SizedBox(height: 4),
              // A long name ("Excellent", "Très bien") shrinks to fit its fifth of the row rather than being cut.
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(name, maxLines: 1, style: theme.caption),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
