import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../models/homework_set.dart';
import '../../repositories/homework_repository.dart';
import 'homework_launcher.dart';
import 'homework_ui.dart';

/// What a student should know before starting a homework. Finished homework
/// opens the result screen instead.
class HomeworkDetailsScreen extends StatefulWidget {
  const HomeworkDetailsScreen({
    super.key,
    required this.homework,
    this.hasOpenAttempt = false,
  });

  final HomeworkSet homework;
  final bool hasOpenAttempt;

  @override
  State<HomeworkDetailsScreen> createState() => _HomeworkDetailsScreenState();
}

class _HomeworkDetailsScreenState extends State<HomeworkDetailsScreen> {
  final HomeworkRepository _repository = HomeworkRepository();
  bool _starting = false;

  Future<void> _start() async {
    if (_starting) return;
    setState(() => _starting = true);
    final changed = await launchHomework(
      context,
      _repository,
      widget.homework,
      replace: true,
    );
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
    final homework = widget.homework;
    final note = (homework.description ?? '').trim();
    final isActive = homework.lifecycle == HomeworkLifecycle.active;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.homeworkTitle)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (homework.hasEnded)
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: HomeworkPill(
                  l10n.hwMissed,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          Text(
            homework.title,
            style: theme.textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          if (note.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(note, style: theme.textTheme.bodyLarge),
          ],
          const SizedBox(height: 16),
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
              child: Column(
                children: [
                  if (homework.lifecycle == HomeworkLifecycle.upcoming &&
                      homework.endsAt != null) ...[
                    HomeworkInfoLine(
                      icon: Icons.play_circle_outline,
                      text: homeworkTimingText(context, homework),
                      bold: true,
                    ),
                    HomeworkInfoLine(
                      icon: Icons.schedule,
                      text: l10n.hwEnds(
                        formatHomeworkTime(context, homework.endsAt!),
                      ),
                    ),
                  ] else
                    HomeworkInfoLine(
                      icon: Icons.schedule,
                      text: homeworkTimingText(context, homework),
                      bold: true,
                    ),
                  HomeworkInfoLine(
                    icon: Icons.quiz_outlined,
                    text: l10n.hwQuestionsInfo(homework.questionCount ?? 0),
                  ),
                  HomeworkInfoLine(
                    icon: Icons.timer_outlined,
                    text: l10n.hwTimeLimitInfo(homework.timeLimitMinutes),
                  ),
                  HomeworkInfoLine(
                    icon: homework.retryAllowed
                        ? Icons.replay
                        : Icons.looks_one_outlined,
                    text: homework.retryAllowed
                        ? l10n.hwRetryUntilEnd
                        : l10n.hwOneAttempt,
                  ),
                  HomeworkInfoLine(
                    icon: Icons.flag_outlined,
                    text: l10n.hwPassRule,
                  ),
                ],
              ),
            ),
          ),
          if (isActive) ...[
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _starting ? null : _start,
              child: Text(
                widget.hasOpenAttempt
                    ? l10n.hwContinue
                    : l10n.homeworkStartLabel,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
