import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../l10n/app_localizations.dart';
import '../../models/homework_score.dart';
import '../../models/homework_set.dart';
import '../../repositories/homework_repository.dart';
import 'homework_localizations.dart';
import 'homework_ui.dart';

/// Best score of every student who did the homework, best first.
class HomeworkLeaderboardScreen extends StatefulWidget {
  const HomeworkLeaderboardScreen({super.key, required this.homework});

  final HomeworkSet homework;

  @override
  State<HomeworkLeaderboardScreen> createState() =>
      _HomeworkLeaderboardScreenState();
}

class _HomeworkLeaderboardScreenState extends State<HomeworkLeaderboardScreen> {
  final HomeworkRepository _repository = HomeworkRepository();

  List<HomeworkScore>? _rows;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_failed) setState(() => _failed = false);
    try {
      final rows = await _repository.getHomeworkLeaderboard(widget.homework.id);
      if (mounted) setState(() => _rows = rows);
    } catch (e) {
      debugPrint('Error loading homework leaderboard: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final rows = _rows;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.homeworkLeaderboard)),
      body: _failed
          ? HomeworkMessage(
              icon: Icons.cloud_off_outlined,
              text: l10n.homeworkConnectionError,
              onRetry: _load,
            )
          : rows == null
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: rows.isEmpty
                      ? HomeworkMessage(
                          icon: Icons.leaderboard_outlined,
                          text: l10n.hwResultsNobodyYet,
                        )
                      : ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          itemCount: rows.length,
                          separatorBuilder: (_, _) =>
                              const Divider(height: 1, indent: 64),
                          itemBuilder: (_, i) => _row(i, rows[i], l10n),
                        ),
                ),
    );
  }

  Widget _row(int index, HomeworkScore score, AppLocalizations l10n) {
    final theme = Theme.of(context);
    final isMe =
        score.userId == Supabase.instance.client.auth.currentUser?.id;
    final name = (score.userDisplayName ?? '').trim();
    return ListTile(
      tileColor: isMe
          ? theme.colorScheme.primaryContainer.withValues(alpha: 0.45)
          : null,
      leading: SizedBox(
        width: 32,
        child: Text(
          '${index + 1}',
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: index < 3 || isMe ? FontWeight.w700 : null,
          ),
        ),
      ),
      title: Text(
        [
          name.isEmpty ? l10n.hwResultsNoName : name,
          if (isMe) '(${l10n.hwYou})',
        ].join(' '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: isMe ? const TextStyle(fontWeight: FontWeight.w700) : null,
      ),
      subtitle: Text(l10n.hwMistakes(score.mistakes)),
      trailing: Text(
        '${score.scorePercentage}%',
        style: theme.textTheme.titleMedium?.copyWith(
          color: homeworkResultColor(context, good: score.isPassed),
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
