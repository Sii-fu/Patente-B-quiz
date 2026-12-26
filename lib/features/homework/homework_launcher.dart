import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../models/homework_set.dart';
import '../../models/quiz_session.dart';
import '../../repositories/homework_repository.dart';
import '../quiz/quiz_screen.dart';
import 'homework_localizations.dart';

/// Changes whenever homework may have been started, sent or closed, so open
/// lists know to reload.
final ValueNotifier<int> homeworkChanges = ValueNotifier(0);

/// Starts or continues [homework] and waits until the student leaves the quiz.
/// With [replace], the quiz takes the place of the current screen, so leaving
/// it goes back to the list.
///
/// Returns true when the homework's state changed.
Future<bool> launchHomework(
  BuildContext context,
  HomeworkRepository repository,
  HomeworkSet homework, {
  bool replace = false,
}) async {
  final l10n = AppLocalizations.of(context)!;
  final messenger = ScaffoldMessenger.of(context);
  void show(String text) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  try {
    // Send answers left from an attempt that ran out before starting another.
    final sent = await repository.submitExpiredProgress();
    if (sent.contains(homework.id)) {
      show(l10n.homeworkSavedAnswersSent);
      homeworkChanges.value++;
      return true;
    }

    if (!homework.retryAllowed &&
        !await repository.hasOpenProgress(homework.id)) {
      if (!context.mounted) return false;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(l10n.homeworkStartWarningTitle),
          content: Text(l10n.homeworkStartWarningMessage),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l10n.profileCancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(l10n.homeworkStart),
            ),
          ],
        ),
      );
      if (confirmed != true) return false;
    }

    final attempt = await repository.startAttempt(homework);
    if (!context.mounted) return false;
    final route = MaterialPageRoute<bool>(
      builder: (_) => QuizScreen(
        isExamMode: true,
        quizMode: QuizMode.simulation,
        homeworkSet: homework,
        homeworkAttempt: attempt,
      ),
    );
    await (replace
        ? Navigator.pushReplacement(context, route)
        : Navigator.push(context, route));
    homeworkChanges.value++;
    return true;
  } on HomeworkException catch (e) {
    show(l10n.homeworkErrorMessage(e.error));
    final changed = e.error == HomeworkError.closed ||
        e.error == HomeworkError.attemptUsed;
    if (changed) homeworkChanges.value++;
    return changed;
  } catch (e) {
    debugPrint('Error starting homework: $e');
    show(l10n.homeworkConnectionError);
    return false;
  }
}
