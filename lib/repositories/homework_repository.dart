import 'dart:math';

import 'package:flutter/foundation.dart' show debugPrint, visibleForTesting;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/homework_results.dart';
import '../models/homework_set.dart';
import '../models/homework_score.dart';
import '../models/question.dart';
import '../models/theory_card.dart';
import '../models/theory_chapter.dart';
import '../services/homework_progress_store.dart';

class HomeworkRepository {
  HomeworkRepository({SupabaseClient? supabaseClient})
      : _supabase = supabaseClient ?? Supabase.instance.client;

  final SupabaseClient _supabase;
  final HomeworkProgressStore _progressStore = HomeworkProgressStore();

  String get _userId {
    final id = _supabase.auth.currentUser?.id;
    if (id == null) throw Exception('User not authenticated.');
    return id;
  }

  /// All homework with its number of submissions, for the admin list.
  Future<List<HomeworkSet>> getHomeworkSets() async {
    final response = await _supabase
        .from('homework_sets')
        .select('*, homework_scores(count)')
        .order('created_at', ascending: false);
    final rows = List<Map<String, dynamic>>.from(response);
    return rows.map(HomeworkSet.fromJson).toList();
  }

  /// Homework id -> how many students have done it, out of how many. Empty
  /// when it can't be loaded, so the list still opens.
  Future<Map<String, HomeworkProgressCount>> getHomeworkProgress() async {
    try {
      final response = await _supabase.rpc('admin_homework_progress');
      return {
        for (final row in List<Map<String, dynamic>>.from(response as List))
          row['homework_id'].toString(): (
            done: (row['done'] as num).toInt(),
            total: (row['total'] as num).toInt(),
          ),
      };
    } catch (e) {
      debugPrint('Error loading homework progress: $e');
      return {};
    }
  }

  /// Who did it, who didn't, and the most-missed questions (admins only).
  Future<HomeworkResults> getHomeworkResults(String homeworkId) async {
    final response = await _supabase.rpc(
      'admin_homework_results',
      params: {'p_homework_id': homeworkId},
    );
    return HomeworkResults.fromJson(Map<String, dynamic>.from(response as Map));
  }

  Future<HomeworkSet?> getHomeworkSetById(String homeworkSetId) async {
    try {
      final response = await _supabase
          .from('homework_sets')
          .select()
          .eq('id', homeworkSetId)
          .single();
      return HomeworkSet.fromJson(Map<String, dynamic>.from(response));
    } catch (e) {
      debugPrint('Error fetching homework set by id: $e');
      return null;
    }
  }

  Future<List<HomeworkSet>> getPublishedHomeworkSets() async {
    final response = await _supabase
        .from('homework_sets')
        .select()
        .neq('status', 'draft')
        .order('start_at', ascending: true)
        .order('created_at', ascending: false);
    final rows = List<Map<String, dynamic>>.from(response);
    return rows.map(HomeworkSet.fromJson).toList();
  }

  Future<Map<String, HomeworkScore>> getCurrentUserHomeworkScoreMap({
    List<String>? homeworkIds,
  }) async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return <String, HomeworkScore>{};

    var query = _supabase.from('homework_scores').select().eq('user_id', userId);
    if (homeworkIds != null && homeworkIds.isNotEmpty) {
      query = query.inFilter('homework_id', homeworkIds);
    }
    final rows = List<Map<String, dynamic>>.from(await query);
    return {
      for (final score in rows.map(HomeworkScore.fromJson))
        score.homeworkSetId: score,
    };
  }

  Future<HomeworkScore?> getCurrentUserHomeworkScore(String homeworkId) async {
    final map = await getCurrentUserHomeworkScoreMap(homeworkIds: <String>[homeworkId]);
    return map[homeworkId];
  }

  /// Best score per student, best first. Names come from the database function
  /// because students can't read each other's profiles.
  Future<List<HomeworkScore>> getHomeworkLeaderboard(
    String homeworkId, {
    int limit = 100,
  }) async {
    final response = await _supabase.rpc(
      'get_homework_leaderboard',
      params: {'p_homework_id': homeworkId, 'p_limit': limit},
    );
    final rows = List<Map<String, dynamic>>.from(response as List);
    return rows.map(HomeworkScore.fromJson).toList();
  }

  /// Homework id -> the current student's rank.
  Future<Map<String, int>> getCurrentUserRanks() async {
    try {
      final response = await _supabase.rpc('get_my_homework_ranks');
      final rows = List<Map<String, dynamic>>.from(response as List);
      return {
        for (final row in rows)
          row['homework_id'].toString(): (row['rank'] as num).toInt(),
      };
    } catch (e) {
      debugPrint('Error fetching homework ranks: $e');
      return <String, int>{};
    }
  }

  Future<List<Question>> getHomeworkQuestions(String homeworkSetId) async {
    final links = await _supabase
        .from('homework_questions')
        .select('question_id, order_index')
        .eq('homework_id', homeworkSetId)
        .order('order_index', ascending: true)
        .order('id', ascending: true);
    return _getQuestionsInOrder(
      List<Map<String, dynamic>>.from(links)
          .map((row) => row['question_id'] as int?)
          .whereType<int>()
          .toList(),
    );
  }

  Future<List<Question>> _getQuestionsInOrder(List<int> ids) async {
    if (ids.isEmpty) return [];
    final response =
        await _supabase.from('questions').select().inFilter('id', ids);
    final byId = {
      for (final row in List<Map<String, dynamic>>.from(response))
        row['id'] as int: Question.fromJson(row),
    };
    return ids.map((id) => byId[id]).whereType<Question>().toList();
  }

  /// The questions and given answers of a finished homework, for the review.
  Future<({List<Question> questions, Map<int, bool> answers})> getScoreAnswers(
    HomeworkScore score,
  ) async {
    final sessionId = score.sessionId;
    if (sessionId == null) return (questions: <Question>[], answers: <int, bool>{});
    final rows = List<Map<String, dynamic>>.from(
      await _supabase
          .from('quiz_answers')
          .select('question_id, selected_true, is_correct')
          .eq('session_id', sessionId)
          .order('id', ascending: true),
    );
    final questions = await _getQuestionsInOrder(
      rows.map((row) => row['question_id'] as int).toList(),
    );
    final byId = {for (final row in rows) row['question_id'] as int: row};
    final answers = <int, bool>{};
    for (var i = 0; i < questions.length; i++) {
      final row = byId[questions[i].id]!;
      final selected = row['selected_true'] as bool;
      // Unanswered questions are stored as "false" and wrong. That can't have
      // been a real answer when "false" is right, so leave it unanswered.
      final unanswered =
          row['is_correct'] != true && selected == questions[i].isTrue;
      if (!unanswered) answers[i] = selected;
    }
    return (questions: questions, answers: answers);
  }

  /// Answers saved on this phone for an attempt whose time is still running.
  Future<bool> hasOpenProgress(String homeworkId) async {
    final saved = await _progressStore.load(_userId, homeworkId);
    return saved != null && !saved.isExpired;
  }

  /// Starts an attempt, or continues the open one with the same clock.
  Future<HomeworkAttempt> startAttempt(HomeworkSet homework) async {
    final Map<String, dynamic> data;
    try {
      data = Map<String, dynamic>.from(
        await _supabase.rpc(
          'start_homework',
          params: {'p_homework_id': homework.id},
        ) as Map,
      );
    } on PostgrestException catch (e) {
      throw HomeworkException.from(e);
    }

    final attemptId = data['attempt_id'] as String;
    final deadline = DateTime.now()
        .add(Duration(seconds: (data['seconds_left'] as num).toInt()));
    var ids = List<int>.from(data['question_ids'] as List);

    final saved = await _progressStore.load(_userId, homework.id);
    final continued = saved != null && saved.attemptId == attemptId;
    if (continued) {
      ids = saved.questionIds;
    } else if (homework.shuffleQuestions) {
      ids.shuffle();
    }

    final questions = await _getQuestionsInOrder(ids);
    if (questions.isEmpty) {
      throw const HomeworkException(HomeworkError.noQuestions);
    }
    final progress = HomeworkProgress(
      attemptId: attemptId,
      homeworkId: homework.id,
      deadline: deadline,
      questionIds: questions.map((q) => q.id).toList(),
      answers: continued ? saved.answers : null,
    );
    await _progressStore.save(_userId, progress);
    return HomeworkAttempt(
      progress: progress,
      questions: questions,
      timeLimitSeconds: (data['time_limit_seconds'] as num).toInt(),
    );
  }

  Future<void> saveProgress(HomeworkProgress progress) =>
      _progressStore.save(_userId, progress);

  /// Sends the answers. The database works out the score, and sending the same
  /// attempt twice returns the first result.
  Future<HomeworkAttemptResult> submitAttempt(HomeworkProgress progress) async {
    final userId = _userId;
    try {
      final data = Map<String, dynamic>.from(
        await _supabase.rpc(
          'submit_homework',
          params: {
            'p_attempt_id': progress.attemptId,
            'p_answers':
                progress.answers.map((id, value) => MapEntry('$id', value)),
          },
        ) as Map,
      );
      await _progressStore.remove(userId, progress.homeworkId);
      return HomeworkAttemptResult(
        score: HomeworkScore.fromJson({
          ...data,
          'id': progress.attemptId,
          'homework_id': progress.homeworkId,
          'user_id': userId,
        }),
        bestScorePercentage: (data['best_score'] as num).round(),
      );
    } on PostgrestException catch (e) {
      final error = HomeworkException.from(e);
      if (error.error == HomeworkError.attemptInvalid) {
        await _progressStore.remove(userId, progress.homeworkId);
      }
      throw error;
    }
  }

  /// Sends saved answers whose time ran out while the app was closed or
  /// offline. Returns the homework ids that were sent.
  Future<Set<String>> submitExpiredProgress() async {
    final sent = <String>{};
    for (final progress in await _progressStore.loadAll(_userId)) {
      if (!progress.isExpired) continue;
      try {
        await submitAttempt(progress);
        sent.add(progress.homeworkId);
      } on HomeworkException catch (e) {
        // Too late to count: the saved copy is already removed.
        if (e.error != HomeworkError.attemptInvalid) rethrow;
      }
    }
    return sent;
  }

  /// Creates ([homeworkSetId] null) or updates homework together with its
  /// questions, in one step.
  Future<void> saveHomework({
    String? homeworkSetId,
    required String title,
    String? description,
    required int timeLimitMinutes,
    required bool startNow,
    DateTime? startsAt,
    DateTime? endsAt,
    required bool shuffleQuestions,
    required bool retryAllowed,
    required bool isDraft,
    required List<int> questionIds,
  }) async {
    await _supabase.rpc('admin_save_homework', params: {
      'p_id': homeworkSetId,
      'p_title': title,
      'p_description': description,
      'p_time_limit_minutes': timeLimitMinutes,
      'p_start_now': startNow,
      // Always UTC: a local time without its zone is read as UTC.
      'p_start_at': startsAt?.toUtc().toIso8601String(),
      'p_end_at': endsAt?.toUtc().toIso8601String(),
      'p_shuffle_questions': shuffleQuestions,
      'p_retry_allowed': retryAllowed,
      'p_is_draft': isDraft,
      'p_question_ids': questionIds,
    });
  }

  Future<bool> deleteHomework(String homeworkSetId) async {
    try {
      await _supabase
          .rpc('admin_delete_homework', params: {'p_id': homeworkSetId});
      return true;
    } catch (e) {
      debugPrint('Error deleting homework: $e');
      return false;
    }
  }

  Future<List<TheoryChapter>> getTheoryChapters() async {
    final response = await _supabase
        .from('theory_chapters')
        .select()
        .order('id', ascending: true);
    final rows = List<Map<String, dynamic>>.from(response);
    return rows.map(TheoryChapter.fromJson).toList();
  }

  Future<List<TheoryCard>> getTheoryCardsByChapter(int chapterId) async {
    final response = await _supabase
        .from('theory_cards')
        .select()
        .eq('chapter_id', chapterId)
        .order('id', ascending: true);
    final rows = List<Map<String, dynamic>>.from(response);
    return rows.map(TheoryCard.fromJson).toList();
  }

  Future<List<Question>> getQuestionsBySubtopicPaged({
    required int subtopicId,
    String? searchQuery,
    int limit = 50,
    int offset = 0,
  }) async {
    var query = _supabase
        .from('questions')
        .select()
        .eq('subtopic_id', subtopicId);

    if (searchQuery != null && searchQuery.trim().isNotEmpty) {
      // Quoted, so commas and brackets in the search don't break the filter.
      final q = searchQuery
          .trim()
          .replaceAll(r'\', r'\\')
          .replaceAll('"', r'\"');
      query = query.or(
        'text_it.ilike."%$q%",text_en.ilike."%$q%",text_bn.ilike."%$q%"',
      );
    }

    final response = await query
        .order('id', ascending: true)
        .range(offset, offset + limit - 1);
    final rows = List<Map<String, dynamic>>.from(response);
    return rows.map(Question.fromJson).toList();
  }

  /// Random questions from the whole question bank.
  Future<List<Question>> getRandomQuestionsToFill({
    required List<int> selectedQuestionIds,
    required int targetCount,
  }) async {
    if (targetCount <= selectedQuestionIds.length) return [];
    final response = await _supabase.rpc('admin_random_questions', params: {
      'p_exclude': selectedQuestionIds,
      'p_count': targetCount - selectedQuestionIds.length,
    });
    return List<Map<String, dynamic>>.from(response as List)
        .map(Question.fromJson)
        .toList();
  }

  /// Random questions from these chapters only, shared equally between them.
  /// Returns fewer when the chapters don't have enough.
  Future<List<Question>> getRandomQuestionsFromChapters({
    required Set<int> chapterIds,
    required Set<int> selectedQuestionIds,
    required int count,
  }) async {
    if (count <= 0 || chapterIds.isEmpty) return [];
    // A chapter's questions hang on its theory cards.
    final cards = await _supabase
        .from('theory_cards')
        .select('chapter_id, subtopic_id')
        .inFilter('chapter_id', chapterIds.toList())
        .not('subtopic_id', 'is', null);
    final chapterOf = {
      for (final card in List<Map<String, dynamic>>.from(cards))
        card['subtopic_id'] as int: card['chapter_id'] as int,
    };
    if (chapterOf.isEmpty) return [];

    // The server returns at most 1000 rows at a time.
    const pageSize = 1000;
    final idsByChapter = <int, List<int>>{};
    for (var from = 0;; from += pageSize) {
      final rows = List<Map<String, dynamic>>.from(
        await _supabase
            .from('questions')
            .select('id, subtopic_id')
            .inFilter('subtopic_id', chapterOf.keys.toList())
            .order('id', ascending: true)
            .range(from, from + pageSize - 1),
      );
      for (final row in rows) {
        final id = row['id'] as int;
        if (selectedQuestionIds.contains(id)) continue;
        idsByChapter
            .putIfAbsent(chapterOf[row['subtopic_id']]!, () => [])
            .add(id);
      }
      if (rows.length < pageSize) break;
    }
    return _getQuestionsInOrder(
      pickEvenly(idsByChapter.values, count, Random()),
    );
  }

  /// Takes [count] random ids, one from each group in turn, in random order.
  @visibleForTesting
  static List<int> pickEvenly(
    Iterable<List<int>> groups,
    int count,
    Random random,
  ) {
    final pools = [
      for (final group in groups) [...group]..shuffle(random),
    ]..shuffle(random);
    final picked = <int>[];
    while (picked.length < count && pools.any((p) => p.isNotEmpty)) {
      for (final pool in pools) {
        if (picked.length == count) break;
        if (pool.isNotEmpty) picked.add(pool.removeLast());
      }
    }
    return picked..shuffle(random);
  }
}

enum HomeworkError { notOpen, closed, attemptUsed, attemptInvalid, noQuestions, other }

class HomeworkException implements Exception {
  const HomeworkException(this.error, [this.message = '']);

  factory HomeworkException.from(PostgrestException e) {
    final error = switch (e.message) {
      'homework_not_open' => HomeworkError.notOpen,
      'homework_closed' => HomeworkError.closed,
      'homework_attempt_used' => HomeworkError.attemptUsed,
      'homework_attempt_invalid' => HomeworkError.attemptInvalid,
      'homework_no_questions' => HomeworkError.noQuestions,
      _ => HomeworkError.other,
    };
    return HomeworkException(error, e.message);
  }

  final HomeworkError error;
  final String message;

  @override
  String toString() => message.isEmpty ? error.name : message;
}

class HomeworkAttempt {
  const HomeworkAttempt({
    required this.progress,
    required this.questions,
    required this.timeLimitSeconds,
  });

  final HomeworkProgress progress;
  final List<Question> questions;
  final int timeLimitSeconds;
}

class HomeworkAttemptResult {
  const HomeworkAttemptResult({
    required this.score,
    required this.bestScorePercentage,
  });

  /// This attempt.
  final HomeworkScore score;

  /// The score kept for the leaderboard.
  final int bestScorePercentage;
}
