import 'package:flutter/material.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../models/question.dart';
import '../../../homework/homework_ui.dart';

/// Right answer of a question, in the colours used across the app.
class HomeworkAnswerLabel extends StatelessWidget {
  const HomeworkAnswerLabel(this.question, {super.key});

  final Question question;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Text(
      question.isTrue ? l10n.quizAnswerTrue : l10n.quizAnswerFalse,
      style: Theme.of(context).textTheme.labelLarge?.copyWith(
            color: homeworkResultColor(context, good: question.isTrue),
            fontWeight: FontWeight.w700,
          ),
    );
  }
}
