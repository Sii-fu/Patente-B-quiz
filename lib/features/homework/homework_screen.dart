import 'dart:async';

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../models/homework_score.dart';
import '../../models/homework_set.dart';
import '../../repositories/homework_repository.dart';
import 'homework_details_screen.dart';
import 'homework_launcher.dart';
import 'homework_localizations.dart';
import 'homework_result_screen.dart';
import 'homework_ui.dart';

enum _Tab { todo, upcoming, done }

/// The student's homework: what to do now, what is coming, what is finished.
class HomeworkScreen extends StatefulWidget {
  const HomeworkScreen({super.key});

  @override
  State<HomeworkScreen> createState() => _HomeworkScreenState();
}

class _HomeworkScreenState extends State<HomeworkScreen> {
  final HomeworkRepository _repository = HomeworkRepository();
  Timer? _clock;

  bool _loading = true;
  bool _failed = false;
  bool _starting = false;

  List<HomeworkSet> _all = [];
  Map<String, HomeworkScore> _scores = {};
  Map<String, int> _ranks = {};

  /// Homework with an attempt still running on this phone.
  Set<String> _open = {};

  @override
  void initState() {
    super.initState();
    _load();
    homeworkChanges.addListener(_reload);
    // Moves homework between tabs when it opens or closes.
    _clock = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    homeworkChanges.removeListener(_reload);
    _clock?.cancel();
    super.dispose();
  }

  void _reload() => _load(quiet: true);

  Future<void> _load({bool quiet = false}) async {
    if (!quiet) {
      setState(() {
        _loading = true;
        _failed = false;
      });
    }
    try {
      await _repository.submitExpiredProgress();
    } catch (e) {
      // Still saved on the phone; tried again next time.
      debugPrint('Error sending saved homework answers: $e');
    }
    try {
      final (all, scores, ranks) = await (
        _repository.getPublishedHomeworkSets(),
        _repository.getCurrentUserHomeworkScoreMap(),
        _repository.getCurrentUserRanks(),
      ).wait;
      final open = <String>{};
      for (final homework in all) {
        if (homework.lifecycle == HomeworkLifecycle.active &&
            await _repository.hasOpenProgress(homework.id)) {
          open.add(homework.id);
        }
      }
      if (!mounted) return;
      setState(() {
        _all = all;
        _scores = scores;
        _ranks = ranks;
        _open = open;
        _loading = false;
        _failed = false;
      });
    } catch (e) {
      debugPrint('Error loading homework: $e');
      if (!mounted) return;
      if (quiet && _all.isNotEmpty) {
        // Keep showing what is already there.
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              AppLocalizations.of(context)!.homeworkConnectionError,
            ),
          ),
        );
        return;
      }
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  _Tab _tabOf(HomeworkSet homework) {
    if (_scores.containsKey(homework.id)) return _Tab.done;
    return switch (homework.lifecycle) {
      HomeworkLifecycle.upcoming => _Tab.upcoming,
      HomeworkLifecycle.completed => _Tab.done,
      _ => _Tab.todo,
    };
  }

  List<HomeworkSet> _itemsFor(_Tab tab) {
    final items = _all.where((h) => _tabOf(h) == tab).toList();
    switch (tab) {
      case _Tab.todo: // closing first
        items.sort((a, b) => (a.endsAt ?? DateTime(9999))
            .compareTo(b.endsAt ?? DateTime(9999)));
      case _Tab.upcoming: // opening first
        items.sort((a, b) => (a.startsAt ?? a.createdAt)
            .compareTo(b.startsAt ?? b.createdAt));
      case _Tab.done: // latest first
        DateTime when(HomeworkSet h) =>
            _scores[h.id]?.submittedAt ?? h.endsAt ?? h.createdAt;
        items.sort((a, b) => when(b).compareTo(when(a)));
    }
    return items;
  }

  // ── Actions ───────────────────────────────────────────────────────────────

  Future<void> _start(HomeworkSet homework) async {
    if (_starting) return;
    setState(() => _starting = true);
    await launchHomework(context, _repository, homework);
    if (mounted) setState(() => _starting = false);
  }

  void _openHomework(HomeworkSet homework) {
    final score = _scores[homework.id];
    Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => score == null
            ? HomeworkDetailsScreen(
                homework: homework,
                hasOpenAttempt: _open.contains(homework.id),
              )
            : HomeworkResultScreen(
                homework: homework,
                score: score,
                rank: _ranks[homework.id],
              ),
      ),
    );
  }

  // ── UI ────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final bar = Theme.of(context).appBarTheme.foregroundColor;
    final todo = _itemsFor(_Tab.todo).length;

    return DefaultTabController(
      length: _Tab.values.length,
      child: Scaffold(
        appBar: AppBar(
          title: Text(l10n.homeworkTitle),
          bottom: TabBar(
            labelColor: bar,
            unselectedLabelColor: bar?.withValues(alpha: 0.8),
            indicatorColor: bar,
            dividerColor: Colors.transparent,
            tabs: [
              Tab(text: todo == 0 ? l10n.hwTodo : '${l10n.hwTodo} ($todo)'),
              Tab(text: l10n.homeworkUpcoming),
              Tab(text: l10n.hwDone),
            ],
          ),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                children: [for (final tab in _Tab.values) _list(tab, l10n)],
              ),
      ),
    );
  }

  Widget _list(_Tab tab, AppLocalizations l10n) {
    final items = _itemsFor(tab);
    return RefreshIndicator(
      onRefresh: () => _load(quiet: true),
      child: _failed
          ? HomeworkMessage(
              icon: Icons.cloud_off_outlined,
              text: l10n.homeworkConnectionError,
              onRetry: _load,
            )
          : items.isEmpty
              ? HomeworkMessage(
                  icon: tab == _Tab.todo
                      ? Icons.task_alt
                      : Icons.assignment_outlined,
                  text: switch (tab) {
                    _Tab.todo => l10n.hwNothingTodo,
                    _Tab.upcoming => l10n.hwNothingUpcoming,
                    _Tab.done => l10n.hwNothingDone,
                  },
                )
              : ListView.builder(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
                  itemCount: items.length,
                  itemBuilder: (_, i) => _card(items[i], tab, l10n),
                ),
    );
  }

  Widget _card(HomeworkSet homework, _Tab tab, AppLocalizations l10n) {
    final theme = Theme.of(context);
    final score = _scores[homework.id];
    final left = homework.endsAt?.difference(DateTime.now());
    final urgent =
        tab == _Tab.todo && left != null && left < const Duration(hours: 24);
    final canRetry =
        score != null && homework.retryAllowed && !homework.hasEnded;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openHomework(homework),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      homework.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ),
                  if (tab == _Tab.done) ...[
                    const SizedBox(width: 12),
                    if (score == null)
                      HomeworkPill(
                        l10n.hwMissed,
                        color: theme.colorScheme.onSurfaceVariant,
                      )
                    else
                      HomeworkPill(
                        score.isPassed ? l10n.hwPassed : l10n.hwNotPassed,
                        color:
                            homeworkResultColor(context, good: score.isPassed),
                      ),
                  ],
                ],
              ),
              if (score != null) ...[
                const SizedBox(height: 8),
                Text(
                  [
                    '${score.scorePercentage}%',
                    l10n.hwMistakes(score.mistakes),
                    if (_ranks[homework.id] case final rank?)
                      l10n.hwRankShort(rank),
                  ].join(' · '),
                  style: theme.textTheme.bodyLarge
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
              ],
              HomeworkInfoLine(
                icon: Icons.schedule,
                text: urgent
                    ? '${homeworkTimingText(context, homework)} '
                        '(${l10n.hwTimeLeft(_short(left))})'
                    : homeworkTimingText(context, homework),
                color:
                    urgent ? homeworkResultColor(context, good: false) : null,
                bold: urgent,
              ),
              if (score == null)
                HomeworkInfoLine(
                  icon: Icons.quiz_outlined,
                  text: l10n.hwQuestionsAndTime(
                    homework.questionCount ?? 0,
                    homework.timeLimitMinutes,
                  ),
                ),
              if (tab == _Tab.todo) ...[
                if (!homework.retryAllowed)
                  HomeworkInfoLine(
                    icon: Icons.looks_one_outlined,
                    text: l10n.hwOneAttempt,
                  ),
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: _starting ? null : () => _start(homework),
                  child: Text(
                    _open.contains(homework.id)
                        ? l10n.hwContinue
                        : l10n.homeworkStartLabel,
                  ),
                ),
              ],
              if (score != null) ...[
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.tonal(
                        onPressed: () => _openHomework(homework),
                        child: Text(l10n.hwSeeResult),
                      ),
                    ),
                    if (canRetry) ...[
                      const SizedBox(width: 12),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _starting ? null : () => _start(homework),
                          child: Text(
                            _open.contains(homework.id)
                                ? l10n.hwContinue
                                : l10n.homeworkRetry,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// "5h 20m" or "12m".
  static String _short(Duration left) {
    final minutes = left.isNegative ? 0 : left.inMinutes;
    return minutes >= 60
        ? '${minutes ~/ 60}h ${minutes % 60}m'
        : '${minutes}m';
  }
}
