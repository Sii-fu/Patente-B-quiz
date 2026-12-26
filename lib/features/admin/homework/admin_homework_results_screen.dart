import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../models/homework_results.dart';
import '../../../models/homework_score.dart';
import '../../../models/homework_set.dart';
import '../../../repositories/homework_repository.dart';
import '../../homework/homework_ui.dart';
import '../services/admin_repository.dart';
import '../users/student_actions.dart';
import '../widgets/admin_ui.dart';
import 'widgets/homework_error_text.dart';

/// Who did the homework, who didn't, and which questions went wrong most.
class AdminHomeworkResultsScreen extends StatefulWidget {
  const AdminHomeworkResultsScreen({super.key, required this.homework});

  final HomeworkSet homework;

  @override
  State<AdminHomeworkResultsScreen> createState() =>
      _AdminHomeworkResultsScreenState();
}

class _AdminHomeworkResultsScreenState
    extends State<AdminHomeworkResultsScreen> {
  final HomeworkRepository _repository = HomeworkRepository();
  late final StudentActions _actions = StudentActions(AdminRepository());

  HomeworkResults? _results;
  Object? _error;

  HomeworkSet get _homework => widget.homework;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_error != null) setState(() => _error = null);
    try {
      final results = await _repository.getHomeworkResults(_homework.id);
      if (mounted) setState(() => _results = results);
    } catch (e) {
      debugPrint('Error loading homework results: $e');
      if (mounted) setState(() => _error = e);
    }
  }

  void _whatsApp(HomeworkAbsentee student) {
    final l10n = AppLocalizations.of(context)!;
    final end = _homework.endsAt;
    // A reminder only makes sense while the homework can still be done.
    final text = _homework.hasEnded
        ? null
        : l10n.hwReminderText(
            student.name ?? '',
            _homework.title,
            end == null
                ? l10n.hwNoDeadline
                : formatHomeworkTime(context, end),
          ).replaceFirst(' ,', ','); // when the student has no name
    _actions.whatsApp(context, student.phone!, text: text);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final bar = Theme.of(context).appBarTheme.foregroundColor;
    final results = _results;

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: Text(l10n.hwResults),
          bottom: results == null
              ? null
              : TabBar(
                  labelColor: bar,
                  unselectedLabelColor: bar?.withValues(alpha: 0.8),
                  indicatorColor: bar,
                  dividerColor: Colors.transparent,
                  tabs: [
                    Tab(text: '${l10n.hwDone} (${results.done.length})'),
                    Tab(
                      text:
                          '${l10n.hwResultsNotDone} (${results.notDone.length})',
                    ),
                    Tab(text: l10n.hwResultsMistakes),
                  ],
                ),
        ),
        body: results == null
            ? _error == null
                ? const Center(child: CircularProgressIndicator())
                : AdminMessage(
                    icon: Icons.cloud_off_outlined,
                    title: homeworkErrorText(context, _error!),
                    actionLabel: l10n.retry,
                    onAction: _load,
                    isError: true,
                  )
            : Column(
                children: [
                  _summary(results, l10n),
                  Expanded(
                    child: TabBarView(
                      children: [
                        _tab(
                          results.done.length,
                          l10n.hwResultsNobodyYet,
                          (i) => _doneRow(i, results.done[i], l10n),
                        ),
                        _tab(
                          results.notDone.length,
                          l10n.hwResultsEveryoneDone,
                          (i) => _notDoneRow(results.notDone[i], l10n),
                        ),
                        _tab(
                          results.missedQuestions.length,
                          l10n.hwResultsNoMistakes,
                          (i) => _questionRow(results.missedQuestions[i], l10n),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _summary(HomeworkResults results, AppLocalizations l10n) {
    final theme = Theme.of(context);
    final done = results.done;
    final average = done.isEmpty
        ? null
        : done.fold<double>(0, (sum, s) => sum + s.score) / done.length;

    Widget number(String value, String label) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                value,
                style: theme.textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              Text(
                label,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        );

    return Material(
      color: theme.colorScheme.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _homework.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 2),
            Text(
              homeworkTimingText(context, _homework),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                number(
                  '${done.length}/${done.length + results.notDone.length}',
                  l10n.hwDone,
                ),
                number(
                  average == null ? '-' : '${average.round()}%',
                  l10n.hwResultsAverage,
                ),
                number(
                  '${done.where((s) => s.isPassed).length}/${done.length}',
                  l10n.hwResultsPassed,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _tab(int count, String empty, Widget Function(int index) row) =>
      RefreshIndicator(
        onRefresh: _load,
        child: count == 0
            ? ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                children: [
                  AdminMessage(icon: Icons.inbox_outlined, title: empty),
                ],
              )
            : ListView.separated(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(vertical: 8),
                itemCount: count,
                separatorBuilder: (_, _) =>
                    const Divider(height: 1, indent: 16, endIndent: 16),
                itemBuilder: (_, i) => row(i),
              ),
      );

  Widget _doneRow(int index, HomeworkScore score, AppLocalizations l10n) {
    final theme = Theme.of(context);
    final color = homeworkResultColor(context, good: score.isPassed);
    return ListTile(
      leading: SizedBox(
        width: 32,
        child: Text(
          '${index + 1}',
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium,
        ),
      ),
      title: Text(score.userDisplayName ?? l10n.hwResultsNoName),
      subtitle: Text(
        [
          l10n.hwMistakes(score.mistakes),
          l10n.hwResultsTries(score.attemptsCount),
          formatHomeworkTime(context, score.submittedAt),
        ].join(' · '),
      ),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(
            '${score.scorePercentage}%',
            style: theme.textTheme.titleMedium?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            score.isPassed ? l10n.hwPassed : l10n.hwNotPassed,
            style: theme.textTheme.bodySmall?.copyWith(color: color),
          ),
        ],
      ),
    );
  }

  Widget _notDoneRow(HomeworkAbsentee student, AppLocalizations l10n) {
    final phone = (student.phone ?? '').trim();
    return ListTile(
      title: Text(student.name ?? l10n.hwResultsNoName),
      subtitle: Text(phone.isEmpty ? l10n.hwResultsNoPhone : phone),
      trailing: phone.isEmpty
          ? null
          : IconButton.filledTonal(
              tooltip: _homework.hasEnded
                  ? l10n.adminWhatsApp
                  : l10n.hwResultsRemind,
              icon: const Icon(Icons.chat_outlined),
              onPressed: () => _whatsApp(student),
            ),
    );
  }

  Widget _questionRow(MissedQuestion question, AppLocalizations l10n) {
    final theme = Theme.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    final red = homeworkResultColor(context, good: false);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(question.getText(lang), style: theme.textTheme.bodyLarge),
          const SizedBox(height: 6),
          Text(
            '${l10n.quizRightAnswer}: '
            '${question.isTrue ? l10n.quizAnswerTrue : l10n.quizAnswerFalse}',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          LinearProgressIndicator(
            value: question.missed / question.answered,
            minHeight: 6,
            borderRadius: BorderRadius.circular(3),
            color: red,
            backgroundColor: theme.colorScheme.surfaceContainerHighest,
          ),
          const SizedBox(height: 6),
          Text(
            l10n.hwResultsMissedBy(question.missed, question.answered),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: red,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
