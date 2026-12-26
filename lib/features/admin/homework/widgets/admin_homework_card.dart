import 'package:flutter/material.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../models/homework_results.dart';
import '../../../../models/homework_set.dart';
import '../../../homework/homework_ui.dart';

enum _MenuAction { edit, duplicate, delete }

/// One homework in the admin list: what it is, when it runs, how many students
/// have done it, and one main button. Everything else is in the menu.
class AdminHomeworkCard extends StatelessWidget {
  const AdminHomeworkCard({
    super.key,
    required this.homework,
    required this.progress,
    required this.onEdit,
    required this.onDuplicate,
    required this.onDelete,
    required this.onResults,
  });

  final HomeworkSet homework;

  /// Null when the counts couldn't be loaded.
  final HomeworkProgressCount? progress;
  final VoidCallback onEdit;
  final VoidCallback onDuplicate;
  final VoidCallback onDelete;
  final VoidCallback onResults;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final lifecycle = homework.lifecycle;
    final hasOpened = lifecycle == HomeworkLifecycle.active ||
        lifecycle == HomeworkLifecycle.completed;
    final count = progress;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: hasOpened ? onResults : onEdit,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 4, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      homework.title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  PopupMenuButton<_MenuAction>(
                    onSelected: (action) => switch (action) {
                      _MenuAction.edit => onEdit(),
                      _MenuAction.duplicate => onDuplicate(),
                      _MenuAction.delete => onDelete(),
                    },
                    itemBuilder: (_) => [
                      _item(_MenuAction.edit, Icons.edit_outlined,
                          l10n.adminEdit),
                      _item(_MenuAction.duplicate, Icons.copy_outlined,
                          l10n.hwAdminDuplicate),
                      _item(_MenuAction.delete, Icons.delete_outline,
                          l10n.adminDelete, scheme.error),
                    ],
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (lifecycle == HomeworkLifecycle.draft)
                      HomeworkInfoLine(
                        icon: Icons.visibility_off_outlined,
                        text: l10n.hwAdminNotPublished,
                      )
                    else
                      HomeworkInfoLine(
                        icon: Icons.schedule,
                        text: homeworkTimingText(context, homework),
                      ),
                    HomeworkInfoLine(
                      icon: Icons.quiz_outlined,
                      text: l10n.hwQuestionsAndTime(
                        homework.questionCount ?? 0,
                        homework.timeLimitMinutes,
                      ),
                    ),
                    if (hasOpened) ...[
                      HomeworkInfoLine(
                        icon: Icons.groups_outlined,
                        text: count == null
                            ? l10n.hwAdminSubmissions(homework.submissionCount)
                            : l10n.hwAdminStudentsDone(count.done, count.total),
                      ),
                      if (count != null && count.total > 0) ...[
                        const SizedBox(height: 10),
                        LinearProgressIndicator(
                          value: count.done / count.total,
                          minHeight: 6,
                          borderRadius: BorderRadius.circular(3),
                          backgroundColor: scheme.surfaceContainerHighest,
                        ),
                      ],
                    ],
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: hasOpened
                          ? FilledButton.tonal(
                              onPressed: onResults,
                              child: Text(l10n.hwAdminSeeResults),
                            )
                          : OutlinedButton(
                              onPressed: onEdit,
                              child: Text(l10n.adminEdit),
                            ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  PopupMenuItem<_MenuAction> _item(
    _MenuAction action,
    IconData icon,
    String label, [
    Color? color,
  ]) =>
      PopupMenuItem(
        value: action,
        child: Row(
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: 12),
            Text(label, style: TextStyle(color: color)),
          ],
        ),
      );
}
