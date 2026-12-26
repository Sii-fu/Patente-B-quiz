import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../models/homework_score.dart';
import '../../models/homework_set.dart';
import '../../models/question.dart';
import '../../models/quiz_session.dart';
import '../../repositories/homework_repository.dart';
import '../quiz/result_review_screen.dart';
import 'homework_launcher.dart';
import 'homework_leaderboard_screen.dart';
import 'homework_localizations.dart';
import 'homework_ui.dart';

/// The student's result, right after the quiz or later from the list.
class HomeworkResultScreen extends StatefulWidget {
  const HomeworkResultScreen({
    super.key,
    required this.homework,
    required this.score,
    this.questions,
    this.userAnswers,
    this.bestScorePercentage,
    this.rank,
  });

  final HomeworkSet homework;
  final HomeworkScore score;

  /// Known right after the quiz; loaded when needed otherwise.
  final List<Question>? questions;
  final Map<int, bool>? userAnswers;

  /// The saved score, when this attempt was a retry.
  final int? bestScorePercentage;
  final int? rank;

  @override
  State<HomeworkResultScreen> createState() => _HomeworkResultScreenState();
}

class _HomeworkResultScreenState extends State<HomeworkResultScreen> {
  final HomeworkRepository _repository = HomeworkRepository();
  late List<Question>? _questions = widget.questions;
  late Map<int, bool>? _answers = widget.userAnswers;
  bool _loadingReview = false;
  bool _starting = false;

  HomeworkSet get _homework => widget.homework;
  HomeworkScore get _score => widget.score;

  static String _duration(int? seconds) {
    if (seconds == null || seconds <= 0) return '-';
    final rest = (seconds % 60).toString().padLeft(2, '0');
    return '${seconds ~/ 60}:$rest';
  }

  Future<void> _review() async {
    if (_loadingReview) return;
    final l10n = AppLocalizations.of(context)!;
    if ((_questions ?? []).isEmpty || _answers == null) {
      setState(() => _loadingReview = true);
      String? problem;
      try {
        final saved = await _repository.getScoreAnswers(_score);
        _questions = saved.questions;
        _answers = saved.answers;
        if (saved.questions.isEmpty) problem = l10n.quizNoQuestions;
      } catch (e) {
        debugPrint('Error loading homework answers: $e');
        problem = l10n.homeworkConnectionError;
      }
      if (!mounted) return;
      setState(() => _loadingReview = false);
      if (problem != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(problem)));
        return;
      }
    }
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => ResultReviewScreen(
          questions: _questions!,
          userAnswers: _answers!,
          correctCount: _score.correctAnswers,
          errorsCount: _score.mistakes,
          isPassed: _score.isPassed,
          durationSeconds: _score.durationSeconds ?? 0,
          quizMode: QuizMode.simulation,
        ),
      ),
    );
  }

  Future<void> _retry() async {
    if (_starting) return;
    setState(() => _starting = true);
    final changed =
        await launchHomework(context, _repository, _homework, replace: true);
    // Still here means the quiz didn't open.
    if (!mounted) return;
    if (changed) {
      Navigator.pop(context);
    } else {
      setState(() => _starting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final color = homeworkResultColor(context, good: _score.isPassed);
    final best = widget.bestScorePercentage ?? 0;
    final canRetry = _homework.retryAllowed && !_homework.hasEnded;

    Widget row(String label, String value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                value,
                style: theme.textTheme.bodyLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
        );

    return Scaffold(
      appBar: AppBar(title: Text(l10n.hwResults)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            _homework.title,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          Text(
            '${_score.scorePercentage}%',
            textAlign: TextAlign.center,
            style: theme.textTheme.displayMedium
                ?.copyWith(color: color, fontWeight: FontWeight.w700),
          ),
          Text(
            _score.isPassed ? l10n.hwPassed : l10n.hwNotPassed,
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge
                ?.copyWith(color: color, fontWeight: FontWeight.w700),
          ),
          if (!_score.isPassed) ...[
            const SizedBox(height: 4),
            Text(
              l10n.hwPassRule,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          if (best > _score.scorePercentage) ...[
            const SizedBox(height: 8),
            Text(
              l10n.homeworkBestScoreKept(best),
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          ],
          const SizedBox(height: 20),
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Column(
                children: [
                  row(l10n.resultCorrect, '${_score.correctAnswers}'),
                  row(l10n.resultErrors, '${_score.wrongAnswers}'),
                  if (_score.skippedAnswers > 0)
                    row(l10n.quizUnanswered, '${_score.skippedAnswers}'),
                  row(l10n.resultTime, _duration(_score.durationSeconds)),
                  if (widget.rank != null)
                    row(l10n.homeworkRank, '${widget.rank}'),
                  row(
                    l10n.homeworkSubmitted,
                    formatHomeworkTime(context, _score.submittedAt),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _loadingReview ? null : _review,
            icon: _loadingReview
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.fact_check_outlined),
            label: Text(l10n.homeworkReviewAnswers),
          ),
          const SizedBox(height: 4),
          if (canRetry) ...[
            OutlinedButton.icon(
              onPressed: _starting ? null : _retry,
              icon: const Icon(Icons.replay),
              label: Text(l10n.homeworkRetry),
            ),
            const SizedBox(height: 4),
          ],
          OutlinedButton.icon(
            onPressed: () => Navigator.push<void>(
              context,
              MaterialPageRoute(
                builder: (_) => HomeworkLeaderboardScreen(homework: _homework),
              ),
            ),
            icon: const Icon(Icons.leaderboard_outlined),
            label: Text(l10n.homeworkLeaderboard),
          ),
          const SizedBox(height: 4),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l10n.homeworkBackToList),
          ),
        ],
      ),
    );
  }
}
