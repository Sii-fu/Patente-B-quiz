import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../l10n/app_localizations.dart';
import '../../models/homework_score.dart';
import '../../models/homework_set.dart';

/// Small pieces shared by the student and admin homework screens.

/// "today, 18:00", "tomorrow, 08:30" or "Thu 3 Sep, 18:00".
String formatHomeworkTime(BuildContext context, DateTime value) {
  final l10n = AppLocalizations.of(context)!;
  final locale = Localizations.localeOf(context).toString();
  final local = value.toLocal();
  final now = DateTime.now();
  final time = DateFormat('HH:mm', locale).format(local);
  final days = DateTime.utc(local.year, local.month, local.day)
      .difference(DateTime.utc(now.year, now.month, now.day))
      .inDays;
  return switch (days) {
    0 => l10n.hwTodayAt(time),
    1 => l10n.hwTomorrowAt(time),
    -1 => l10n.hwYesterdayAt(time),
    _ => DateFormat(
        local.year == now.year ? 'EEE d MMM, HH:mm' : 'd MMM yyyy, HH:mm',
        locale,
      ).format(local),
  };
}

/// Same rule as the driving exam: at most 1 mistake in 10, and a question
/// without an answer is a mistake.
extension HomeworkScoreResult on HomeworkScore {
  int get mistakes => wrongAnswers + skippedAnswers;
  bool get isPassed => totalQuestions > 0 && mistakes * 10 <= totalQuestions;
}

/// Colour readable as text on a card, in light and dark mode.
Color homeworkResultColor(BuildContext context, {required bool good}) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  if (good) return dark ? const Color(0xFF7FD6A8) : const Color(0xFF1B6E3C);
  return dark ? const Color(0xFFFF9AA5) : const Color(0xFFB3162A);
}

class HomeworkPill extends StatelessWidget {
  const HomeworkPill(this.text, {super.key, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
      ),
    );
  }
}

/// An icon with one line of information.
class HomeworkInfoLine extends StatelessWidget {
  const HomeworkInfoLine({
    super.key,
    required this.icon,
    required this.text,
    this.color,
    this.bold = false,
  });

  final IconData icon;
  final String text;
  final Color? color;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = color ?? theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 18, color: foreground),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: foreground,
                fontWeight: bold ? FontWeight.w700 : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// When the homework opens or closes, in words.
String homeworkTimingText(BuildContext context, HomeworkSet homework) {
  final l10n = AppLocalizations.of(context)!;
  final start = homework.startsAt;
  final end = homework.endsAt;
  if (start != null && start.isAfter(DateTime.now())) {
    return l10n.hwStarts(formatHomeworkTime(context, start));
  }
  if (end == null) return l10n.hwNoDeadline;
  final when = formatHomeworkTime(context, end);
  return homework.hasEnded ? l10n.hwEnded(when) : l10n.hwEnds(when);
}

/// Centered message for an empty or failed homework list. Scrolls, so pulling
/// down to refresh still works.
class HomeworkMessage extends StatelessWidget {
  const HomeworkMessage({
    super.key,
    required this.icon,
    required this.text,
    this.onRetry,
  });

  final IconData icon;
  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 72),
      children: [
        Icon(icon, size: 48, color: theme.colorScheme.onSurfaceVariant),
        const SizedBox(height: 16),
        Text(
          text,
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium,
        ),
        if (onRetry != null) ...[
          const SizedBox(height: 20),
          Center(
            child: FilledButton.tonal(
              onPressed: onRetry,
              child: Text(AppLocalizations.of(context)!.retry),
            ),
          ),
        ],
      ],
    );
  }
}
